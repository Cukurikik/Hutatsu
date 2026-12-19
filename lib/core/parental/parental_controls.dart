/// Local parental controls foundation (Audit Skills B18).
///
/// Conservative by construction:
///
/// * Default OFF. Nothing here restricts anyone until a parent
///   explicitly opts a profile in ([ParentalPolicy.enabled]).
/// * Fail-closed. An unloaded profile identity, a malformed stored
///   policy, or an unknown content age rating under an age gate all
///   resolve to the strictest outcome, never to "allowed".
/// * Incognito cannot bypass. Every check runs identically with
///   incognito on; incognito only suppresses *recording* (the local
///   report), never enforcement. Time limits in incognito are
///   enforced from the in-memory [ParentalSession] counter.
/// * Local only. Policies, the parent PIN verifier, and day reports
///   live in a device-local Hive box. This library imports no
///   network/sync code and a report carries counts only — no title
///   ids, no titles, nothing that could leave the device.
/// * The parent PIN is never stored or logged in plaintext: only a
///   salted PBKDF2-HMAC-SHA256 verifier (same parameters as the
///   offline profile PIN), compared in constant time, with attempt
///   rate limiting.
///
/// Product numbers (default limits, window presets, report
/// retention) are an owner decision; this foundation ships no
/// invented defaults beyond "off until a parent sets it".
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:hive/hive.dart';
import 'package:pointycastle/export.dart';

import '../hive/safe_box.dart';
import '../profiles/profile_scope.dart';

/// What the gate is being asked about.
enum ParentalAction { watch, download, extension }

/// Why the gate is closed, in the order checks run.
enum ParentalBlock {
  /// Profile identity has not loaded; strictest limits apply.
  identityNotLoaded,

  /// Outside the parent-set allowed window.
  outsideAllowedWindow,

  /// The parent-set daily limit is used up.
  dailyLimitReached,

  /// Content rating is above (or unknown under) the age gate.
  ageGate,

  /// Whitelist is on and this title/source is not on it.
  notWhitelisted,

  /// Downloads are blocked for this profile.
  downloadsBlocked,

  /// Extension install/activation is blocked for this profile.
  extensionsBlocked,
}

/// Coarse content age rating for the local age gate. [unknown] is
/// its own value on purpose: under an age gate it blocks, because
/// "unrated" must not read as "safe for children".
enum ParentalAgeRating {
  unknown(-1),
  all(0),
  seven(7),
  thirteen(13),
  sixteen(16),
  eighteen(18);

  const ParentalAgeRating(this.years);
  final int years;

  static ParentalAgeRating parse(Object? raw) {
    if (raw is int) {
      for (final value in values) {
        if (value.years == raw && value != unknown) return value;
      }
    }
    return unknown;
  }
}

const int _maxWhitelistEntries = 500;
const int _maxIdLength = 256;

/// One profile's parental policy. Immutable; the parent edits it
/// behind the PIN (UI is a follow-up) and the store persists it
/// locally per profile.
class ParentalPolicy {
  const ParentalPolicy({
    this.enabled = false,
    this.dailyLimitMinutes,
    this.windowStartMinute,
    this.windowEndMinute,
    this.whitelistEnabled = false,
    this.whitelistTitleIds = const {},
    this.whitelistSourceIds = const {},
    this.blockDownloads = false,
    this.blockExtensions = false,
    this.maxAgeRating,
    this.reportEnabled = false,
  });

  /// Opt-in master switch. Default false: no restriction at all.
  final bool enabled;

  /// Parent-set daily cap in minutes, or null for no cap. Zero is
  /// a real cap (nothing today), not "unset".
  final int? dailyLimitMinutes;

  /// Allowed window as minutes-of-day [start, end). Both set or
  /// both null. A window wrapping midnight (start > end) is
  /// allowed and means e.g. 20:00-07:00 is the *allowed* span the
  /// parent chose; start == end is malformed, never "all day".
  final int? windowStartMinute;
  final int? windowEndMinute;

  /// Whitelist mode: only listed titles may be watched/downloaded.
  /// Fail-closed — an empty whitelist allows nothing.
  final bool whitelistEnabled;
  final Set<String> whitelistTitleIds;

  /// Optional source restriction; when non-empty (and whitelist
  /// mode on) the source must also be listed.
  final Set<String> whitelistSourceIds;

  final bool blockDownloads;
  final bool blockExtensions;

  /// Age gate ceiling, or null for no age gate beyond the app's
  /// existing Kids rules.
  final ParentalAgeRating? maxAgeRating;

  /// Local day report on/off (parent opt-in, on-device only).
  final bool reportEnabled;

  /// The strictest possible policy: used whenever identity or the
  /// stored policy cannot be trusted.
  static const ParentalPolicy strictest = ParentalPolicy(
    enabled: true,
    dailyLimitMinutes: 0,
    whitelistEnabled: true,
    blockDownloads: true,
    blockExtensions: true,
    maxAgeRating: ParentalAgeRating.all,
  );

  static const ParentalPolicy disabled = ParentalPolicy();

  /// Sentinel distinguishing "argument omitted" from explicit null
  /// (clear the cap/window/age gate) in [copyWith].
  static const Object _unset = Object();

  /// Copy with edited fields; whitelist sets are carried over
  /// untouched unless explicitly replaced, so a settings edit can
  /// never silently drop the parent's whitelist.
  ParentalPolicy copyWith({
    bool? enabled,
    Object? dailyLimitMinutes = _unset,
    Object? windowStartMinute = _unset,
    Object? windowEndMinute = _unset,
    bool? whitelistEnabled,
    Set<String>? whitelistTitleIds,
    Set<String>? whitelistSourceIds,
    bool? blockDownloads,
    bool? blockExtensions,
    Object? maxAgeRating = _unset,
    bool? reportEnabled,
  }) => ParentalPolicy(
    enabled: enabled ?? this.enabled,
    dailyLimitMinutes: identical(dailyLimitMinutes, _unset)
        ? this.dailyLimitMinutes
        : dailyLimitMinutes as int?,
    windowStartMinute: identical(windowStartMinute, _unset)
        ? this.windowStartMinute
        : windowStartMinute as int?,
    windowEndMinute: identical(windowEndMinute, _unset)
        ? this.windowEndMinute
        : windowEndMinute as int?,
    whitelistEnabled: whitelistEnabled ?? this.whitelistEnabled,
    whitelistTitleIds: whitelistTitleIds ?? this.whitelistTitleIds,
    whitelistSourceIds: whitelistSourceIds ?? this.whitelistSourceIds,
    blockDownloads: blockDownloads ?? this.blockDownloads,
    blockExtensions: blockExtensions ?? this.blockExtensions,
    maxAgeRating: identical(maxAgeRating, _unset)
        ? this.maxAgeRating
        : maxAgeRating as ParentalAgeRating?,
    reportEnabled: reportEnabled ?? this.reportEnabled,
  );

  Map<String, Object?> toJson() => {
    'v': 1,
    'enabled': enabled,
    'dailyLimitMinutes': dailyLimitMinutes,
    'windowStartMinute': windowStartMinute,
    'windowEndMinute': windowEndMinute,
    'whitelistEnabled': whitelistEnabled,
    'whitelistTitleIds': whitelistTitleIds.toList()..sort(),
    'whitelistSourceIds': whitelistSourceIds.toList()..sort(),
    'blockDownloads': blockDownloads,
    'blockExtensions': blockExtensions,
    'maxAgeYears': maxAgeRating?.years,
    'reportEnabled': reportEnabled,
  };

  /// Strict decode. ANY malformed field returns [strictest]: a
  /// corrupt or hand-edited policy must tighten, never loosen.
  /// In particular `enabled` must be the boolean true to enable,
  /// and a non-boolean `enabled` is corruption, not "off".
  static ParentalPolicy fromJson(Object? raw) {
    if (raw is! Map) return strictest;
    final enabled = raw['enabled'];
    if (enabled is! bool) return strictest;
    if (!enabled) {
      // A disabled policy restricts nothing; still validate the
      // shape so corruption is not silently carried forward.
      return _decode(raw, enabled: false) ?? strictest;
    }
    return _decode(raw, enabled: true) ?? strictest;
  }

  static ParentalPolicy? _decode(Map raw, {required bool enabled}) {
    if (raw['v'] != 1) return null;
    final limit = raw['dailyLimitMinutes'];
    if (limit != null && (limit is! int || limit < 0 || limit > 1440)) {
      return null;
    }
    final start = raw['windowStartMinute'];
    final end = raw['windowEndMinute'];
    if ((start == null) != (end == null)) return null;
    if (start != null &&
        (start is! int ||
            end is! int ||
            start < 0 ||
            start > 1439 ||
            end < 0 ||
            end > 1439 ||
            start == end)) {
      return null;
    }
    final titles = _idSet(raw['whitelistTitleIds']);
    final sources = _idSet(raw['whitelistSourceIds']);
    if (titles == null || sources == null) return null;
    for (final key in const [
      'whitelistEnabled',
      'blockDownloads',
      'blockExtensions',
      'reportEnabled',
    ]) {
      if (raw[key] is! bool) return null;
    }
    final maxAgeYears = raw['maxAgeYears'];
    ParentalAgeRating? maxAge;
    if (maxAgeYears != null) {
      maxAge = ParentalAgeRating.parse(maxAgeYears);
      if (maxAge == ParentalAgeRating.unknown) return null;
    }
    return ParentalPolicy(
      enabled: enabled,
      dailyLimitMinutes: limit as int?,
      windowStartMinute: start as int?,
      windowEndMinute: end as int?,
      whitelistEnabled: raw['whitelistEnabled'] as bool,
      whitelistTitleIds: titles,
      whitelistSourceIds: sources,
      blockDownloads: raw['blockDownloads'] as bool,
      blockExtensions: raw['blockExtensions'] as bool,
      maxAgeRating: maxAge,
      reportEnabled: raw['reportEnabled'] as bool,
    );
  }

  static Set<String>? _idSet(Object? raw) {
    if (raw is! List || raw.length > _maxWhitelistEntries) return null;
    final out = <String>{};
    for (final entry in raw) {
      if (entry is! String ||
          entry.isEmpty ||
          entry.length > _maxIdLength ||
          profileTextHasUnsafeChars(entry)) {
        return null;
      }
      out.add(entry);
    }
    return out;
  }
}

/// The facts the gate decides on, captured at one instant.
class ParentalFacts {
  const ParentalFacts({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    required this.now,
    this.usedMinutesToday = 0,
    this.titleId,
    this.sourceId,
    this.contentAgeRating = ParentalAgeRating.unknown,
  });

  final bool identityLoaded;
  final bool isKids;

  /// Recorded for report suppression only; never loosens a check.
  final bool incognito;
  final DateTime now;
  final int usedMinutesToday;
  final String? titleId;
  final String? sourceId;
  final ParentalAgeRating contentAgeRating;
}

bool _insideWindow(int minute, int start, int end) {
  if (start < end) return minute >= start && minute < end;
  // Wraps midnight.
  return minute >= start || minute < end;
}

/// The gate. Returns the first block, or null when allowed.
///
/// Order: identity (strictest) → opt-in → action blocks → window
/// → daily limit → age gate → whitelist. Incognito is deliberately
/// absent from the decision: it cannot bypass any of it.
ParentalBlock? parentalEvaluate(
  ParentalPolicy policy,
  ParentalFacts facts,
  ParentalAction action,
) {
  if (!facts.identityLoaded) return ParentalBlock.identityNotLoaded;
  if (!policy.enabled) return null;
  if (action == ParentalAction.download && policy.blockDownloads) {
    return ParentalBlock.downloadsBlocked;
  }
  if (action == ParentalAction.extension && policy.blockExtensions) {
    return ParentalBlock.extensionsBlocked;
  }
  final start = policy.windowStartMinute;
  final end = policy.windowEndMinute;
  if (start != null && end != null) {
    final minute = facts.now.hour * 60 + facts.now.minute;
    if (!_insideWindow(minute, start, end)) {
      return ParentalBlock.outsideAllowedWindow;
    }
  }
  final limit = policy.dailyLimitMinutes;
  if (limit != null && facts.usedMinutesToday >= limit) {
    return ParentalBlock.dailyLimitReached;
  }
  if (action != ParentalAction.extension) {
    final maxAge = policy.maxAgeRating;
    if (maxAge != null &&
        (facts.contentAgeRating == ParentalAgeRating.unknown ||
            facts.contentAgeRating.years > maxAge.years)) {
      return ParentalBlock.ageGate;
    }
    if (policy.whitelistEnabled) {
      final title = facts.titleId;
      if (title == null || !policy.whitelistTitleIds.contains(title)) {
        return ParentalBlock.notWhitelisted;
      }
      if (policy.whitelistSourceIds.isNotEmpty) {
        final source = facts.sourceId;
        if (source == null || !policy.whitelistSourceIds.contains(source)) {
          return ParentalBlock.notWhitelisted;
        }
      }
    }
  }
  return null;
}

/// In-memory session/usage counter for one profile.
///
/// * Switching profile resets the session: elapsed time and any
///   parent-granted state never carry across profiles.
/// * Used minutes are monotonic within a day: a device clock moved
///   backwards never refunds time, and the day only rolls forward.
/// * This counter is what enforces the limit in incognito, where
///   nothing is persisted.
class ParentalSession {
  String? _profileKey;
  String? _dayKey;
  int _sessionSeconds = 0;
  int _maxUsedMinutesToday = 0;

  String? get profileKey => _profileKey;
  int get sessionSeconds => _sessionSeconds;
  int get usedMinutesToday => _maxUsedMinutesToday;

  static String dayKeyOf(DateTime now) =>
      '${now.year}-${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';

  /// Begin (or restart) a session for [profileKey]. Always resets
  /// session elapsed; [persistedUsedMinutes] seeds today's usage
  /// from the local report when not incognito.
  void start(
    String profileKey,
    DateTime now, {
    int persistedUsedMinutes = 0,
  }) {
    _profileKey = profileKey;
    _dayKey = dayKeyOf(now);
    _sessionSeconds = 0;
    _maxUsedMinutesToday = persistedUsedMinutes < 0
        ? 0
        : persistedUsedMinutes;
  }

  /// Profile switch / logout: no session state survives.
  void reset() {
    _profileKey = null;
    _dayKey = null;
    _sessionSeconds = 0;
    _maxUsedMinutesToday = 0;
  }

  /// Advance usage by [elapsedSeconds] of active watch/read time
  /// at wall-clock [now]. Negative elapsed (clock games) is
  /// ignored; a later day resets today's counter, an earlier day
  /// (clock moved back) does not.
  void tick(int elapsedSeconds, DateTime now) {
    if (_profileKey == null) return;
    final today = dayKeyOf(now);
    if (_dayKey != null && today.compareTo(_dayKey!) > 0) {
      _dayKey = today;
      _maxUsedMinutesToday = 0;
      _sessionSeconds = 0;
    }
    if (elapsedSeconds <= 0) return;
    _sessionSeconds += elapsedSeconds;
    final used = _sessionSeconds ~/ 60;
    if (used > _maxUsedMinutesToday) _maxUsedMinutesToday = used;
  }
}

/// One day of local-only report data for one profile: counts and
/// minutes only. No titles, no title ids, no timestamps finer
/// than the day — there is nothing here worth sending anywhere,
/// and nothing in this library can send it.
class ParentalDayReport {
  const ParentalDayReport({
    required this.dayKey,
    this.minutesUsed = 0,
    this.sessions = 0,
    this.blocked = const {},
  });

  final String dayKey;
  final int minutesUsed;
  final int sessions;
  final Map<ParentalBlock, int> blocked;

  ParentalDayReport recordBlock(ParentalBlock block) => ParentalDayReport(
    dayKey: dayKey,
    minutesUsed: minutesUsed,
    sessions: sessions,
    blocked: {...blocked, block: (blocked[block] ?? 0) + 1},
  );

  Map<String, Object?> toJson() => {
    'day': dayKey,
    'minutes': minutesUsed,
    'sessions': sessions,
    'blocked': {
      for (final entry in blocked.entries) entry.key.name: entry.value,
    },
  };

  static ParentalDayReport? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final day = raw['day'];
    final minutes = raw['minutes'];
    final sessions = raw['sessions'];
    final blockedRaw = raw['blocked'];
    if (day is! String ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day) ||
        minutes is! int ||
        minutes < 0 ||
        minutes > 1440 ||
        sessions is! int ||
        sessions < 0 ||
        blockedRaw is! Map) {
      return null;
    }
    final blocked = <ParentalBlock, int>{};
    for (final entry in blockedRaw.entries) {
      final block = ParentalBlock.values
          .where((value) => value.name == entry.key)
          .firstOrNull;
      if (block == null || entry.value is! int || (entry.value as int) < 0) {
        return null;
      }
      blocked[block] = entry.value as int;
    }
    return ParentalDayReport(
      dayKey: day,
      minutesUsed: minutes,
      sessions: sessions,
      blocked: blocked,
    );
  }
}

/// Keep at most [keepDays] most recent day reports. Retention is
/// a product number for the owner; the cap exists so the local
/// box cannot grow without bound.
List<ParentalDayReport> pruneParentalReports(
  List<ParentalDayReport> reports, {
  int keepDays = 90,
}) {
  final sorted = [...reports]..sort((a, b) => b.dayKey.compareTo(a.dayKey));
  return sorted.take(keepDays).toList();
}

/// Salted PBKDF2 verifier for the parent PIN. The PIN itself is
/// never stored, returned, or included in [toString]/JSON.
class ParentalPinVerifier {
  const ParentalPinVerifier._({
    required this.saltB64,
    required this.hashB64,
    required this.iterations,
    required this.attempts,
    required this.lockedUntilMs,
  });

  final String saltB64;
  final String hashB64;
  final int iterations;
  final int attempts;
  final int lockedUntilMs;

  static const int _iterations = 100000;
  static const int _maxAttempts = 5;
  static const int _lockoutMs = 300000;
  static final RegExp _pinPattern = RegExp(r'^(?:[0-9]{4}|[0-9]{6})$');

  static bool isValidPinFormat(String pin) => _pinPattern.hasMatch(pin);

  static Future<ParentalPinVerifier> create(String pin) async {
    if (!isValidPinFormat(pin)) {
      throw const FormatException('parental_pin_format');
    }
    final random = Random.secure();
    final salt = Uint8List.fromList(
      List.generate(16, (_) => random.nextInt(256)),
    );
    final hash = await _derive(pin, salt, _iterations);
    return ParentalPinVerifier._(
      saltB64: base64Encode(salt),
      hashB64: base64Encode(hash),
      iterations: _iterations,
      attempts: 0,
      lockedUntilMs: 0,
    );
  }

  /// Verify [pin] at [nowMs]. Returns the (possibly updated)
  /// verifier to persist plus whether the PIN matched, so attempt
  /// counting survives restarts. While locked out, even the
  /// correct PIN is refused.
  Future<({ParentalPinVerifier verifier, bool ok})> verify(
    String pin,
    int nowMs,
  ) async {
    if (lockedUntilMs > nowMs || !isValidPinFormat(pin)) {
      return (verifier: this, ok: false);
    }
    final expected = base64Decode(hashB64);
    final actual = await _derive(pin, base64Decode(saltB64), iterations);
    var different = actual.length ^ expected.length;
    for (var i = 0; i < min(actual.length, expected.length); i++) {
      different |= actual[i] ^ expected[i];
    }
    if (different == 0) {
      return (
        verifier: ParentalPinVerifier._(
          saltB64: saltB64,
          hashB64: hashB64,
          iterations: iterations,
          attempts: 0,
          lockedUntilMs: 0,
        ),
        ok: true,
      );
    }
    final nextAttempts = attempts + 1;
    return (
      verifier: ParentalPinVerifier._(
        saltB64: saltB64,
        hashB64: hashB64,
        iterations: iterations,
        attempts: nextAttempts,
        lockedUntilMs: nextAttempts >= _maxAttempts ? nowMs + _lockoutMs : 0,
      ),
      ok: false,
    );
  }

  Map<String, Object?> toJson() => {
    'v': 1,
    'salt': saltB64,
    'hash': hashB64,
    'iterations': iterations,
    'attempts': attempts,
    'lockedUntilMs': lockedUntilMs,
  };

  /// Strict decode; malformed input throws so the caller treats
  /// the PIN as unset-but-locked rather than "no PIN, come in".
  static ParentalPinVerifier fromJson(Object? raw) {
    if (raw is! Map ||
        raw['v'] != 1 ||
        raw['salt'] is! String ||
        raw['hash'] is! String ||
        raw['iterations'] is! int ||
        (raw['iterations'] as int) < 10000 ||
        raw['attempts'] is! int ||
        (raw['attempts'] as int) < 0 ||
        raw['lockedUntilMs'] is! int ||
        base64Decode(raw['salt'] as String).length != 16 ||
        base64Decode(raw['hash'] as String).length != 32) {
      throw const FormatException('parental_pin_verifier');
    }
    return ParentalPinVerifier._(
      saltB64: raw['salt'] as String,
      hashB64: raw['hash'] as String,
      iterations: raw['iterations'] as int,
      attempts: raw['attempts'] as int,
      lockedUntilMs: raw['lockedUntilMs'] as int,
    );
  }

  @override
  String toString() => 'ParentalPinVerifier(redacted)';

  static Future<Uint8List> _derive(
    String pin,
    Uint8List salt,
    int iterations,
  ) => Isolate.run(() {
    final derivator = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
      ..init(Pbkdf2Parameters(salt, iterations, 32));
    return derivator.process(Uint8List.fromList(utf8.encode(pin)));
  });
}

/// Device-local store: one Hive box, per-profile keys, no sync.
/// A deleted profile's rows are removed through [forgetProfile],
/// called from the existing profile-deletion coordinator — this
/// store does not run its own purge.
class ParentalControlsStore {
  static const String boxName = 'parental_controls';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  Box get _box => Hive.box(boxName);

  String _policyKey(String profileId) => 'policy:$profileId';
  String _pinKey(String profileId) => 'pin:$profileId';
  String _reportKey(String profileId) => 'report:$profileId';

  /// Absent policy = parent never opted in = disabled. Present
  /// but malformed = strictest. Invalid profile id = strictest.
  ParentalPolicy policyFor(String profileId) {
    if (!isValidProfileId(profileId)) return ParentalPolicy.strictest;
    // A quarantined (unreadable, reopened-empty) box must not
    // read as "parent never opted in": strictest until the next
    // launch reads the box cleanly or the parent re-saves.
    if (quarantinedBoxes.contains(boxName)) {
      return ParentalPolicy.strictest;
    }
    final raw = _box.get(_policyKey(profileId));
    if (raw == null) return ParentalPolicy.disabled;
    return ParentalPolicy.fromJson(raw);
  }

  Future<void> savePolicy(String profileId, ParentalPolicy policy) async {
    if (!isValidProfileId(profileId)) {
      throw const FormatException('parental_profile_id');
    }
    await _box.put(_policyKey(profileId), policy.toJson());
  }

  /// Null when no PIN is set. A malformed verifier throws: the
  /// settings surface must stay locked, not open.
  ParentalPinVerifier? pinFor(String profileId) {
    if (!isValidProfileId(profileId)) {
      throw const FormatException('parental_profile_id');
    }
    final raw = _box.get(_pinKey(profileId));
    if (raw == null) return null;
    return ParentalPinVerifier.fromJson(raw);
  }

  Future<void> savePin(String profileId, ParentalPinVerifier verifier) async {
    if (!isValidProfileId(profileId)) {
      throw const FormatException('parental_profile_id');
    }
    await _box.put(_pinKey(profileId), verifier.toJson());
  }

  List<ParentalDayReport> reportsFor(String profileId) {
    if (!isValidProfileId(profileId)) return const [];
    final raw = _box.get(_reportKey(profileId));
    if (raw is! List) return const [];
    return [
      for (final entry in raw) ?ParentalDayReport.fromJson(entry),
    ];
  }

  /// Persist [report] for its day. Incognito and report-off are
  /// enforced here, at the write seam, so no caller can record a
  /// session the parent/child was promised would not be recorded.
  Future<void> recordReport(
    String profileId,
    ParentalDayReport report, {
    required bool incognito,
  }) async {
    if (incognito || !isValidProfileId(profileId)) return;
    final policy = policyFor(profileId);
    if (!policy.enabled || !policy.reportEnabled) return;
    final kept = pruneParentalReports([
      report,
      for (final existing in reportsFor(profileId))
        if (existing.dayKey != report.dayKey) existing,
    ]);
    await _box.put(
      _reportKey(profileId),
      kept.map((entry) => entry.toJson()).toList(),
    );
  }

  Future<void> forgetProfile(String profileId) async {
    await _box.delete(_policyKey(profileId));
    await _box.delete(_pinKey(profileId));
    await _box.delete(_reportKey(profileId));
  }
}
