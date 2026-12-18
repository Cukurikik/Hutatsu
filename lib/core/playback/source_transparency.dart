/// Detail source transparency: what each source reports for one
/// episode — availability, quality and subtitle languages — plus
/// the last source that returned playable links for the title.
///
/// Fail-closed by construction, following the plugin/Echo gate
/// pattern: an unloaded identity, a Kids profile, the isolated
/// guest bucket, incognito, or an adult title without the 18+
/// source toggle all mean NO probe and NO rows. NSFW sources are
/// filtered out of the candidate list itself, so they are never
/// probed and never named while the toggle is off.
///
/// Probing is rate-limited here, not by callers: results are
/// cached per profile/title/episode for [SourceProbeGate.ttl],
/// one check per key runs at a time (single-flight), at most
/// [SourceProbeGate.maxConcurrent] checks run app-wide, failures
/// back off exponentially, and a 429 cools the offending source
/// down for at least [SourceProbeGate.rateLimitCooldown]
/// (longer when the server sent Retry-After).
///
/// Nothing secret is ever kept: rows hold a source id, a display
/// name, sanitized quality/subtitle labels and timestamps. Stream
/// URLs, headers and provider labels never enter a row, the cache
/// or the persisted last-successful record, and the title key is
/// a hash, so a signed show URL cannot leak into storage either.
/// Unknown stays unknown: a quality or subtitle list that was
/// never resolved is null, never an invented label.
library;

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:hive/hive.dart';

import '../hive/hive_key.dart';
import '../hive/safe_box.dart';
import '../models/video_source.dart';
import '../profiles/profile_scope.dart';
import '../time/clock.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// One source's reported state for the episode being shown.
enum SourceTransparencyHealth {
  /// Never checked (or the check never reached it).
  unknown,

  /// A check is asking it right now.
  checking,

  /// It lists the episode and returned playable links.
  available,

  /// It answered a search/probe recently; episode not confirmed.
  responding,

  /// It answered, but slowly.
  slow,

  /// It does not list the episode, or returned no playable links.
  unavailable,

  /// Not asked: blocked/unhealthy/over budget, by design.
  skipped,

  /// It rate-limited us; cooling down, not being probed.
  rateLimited,
}

/// Why the whole section is refused. Null means allowed.
enum SourceTransparencyBlock {
  unknownContext,
  kids,
  guest,
  incognito,
  adultTitle,
}

/// The privacy context a check runs under, captured live at the
/// moment of the check and re-read before anything is shown or
/// recorded. [identityKey] binds a result to one viewer
/// (owner + data profile); a change mid-check discards it.
class SourceTransparencyContext {
  const SourceTransparencyContext({
    required this.identityLoaded,
    required this.isKids,
    required this.isGuest,
    required this.isIncognito,
    required this.adultToggle18,
    required this.titleAdult,
    required this.profileId,
    required this.identityKey,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool isGuest;
  final bool isIncognito;

  /// The explicit 18+ source toggle.
  final bool adultToggle18;

  /// The title itself is adult-marked (flag or adult genre).
  final bool titleAdult;

  /// Data profile the result belongs to; null when unknown.
  final ProfileId? profileId;

  /// Owner + data profile, for change detection. Never persisted.
  final String identityKey;

  SourceTransparencyBlock? get block {
    if (!identityLoaded || profileId == null || identityKey.isEmpty) {
      return SourceTransparencyBlock.unknownContext;
    }
    if (isKids) return SourceTransparencyBlock.kids;
    if (isGuest || profileId == kGuestProfileId) {
      return SourceTransparencyBlock.guest;
    }
    if (isIncognito) return SourceTransparencyBlock.incognito;
    if (titleAdult && !adultToggle18) {
      return SourceTransparencyBlock.adultTitle;
    }
    return null;
  }

  bool get allowed => block == null;
}

/// Strip control/bidi characters, collapse whitespace and cap the
/// length. Null when nothing displayable remains, or when the
/// value looks like a URL / carries a query string — a source
/// name, quality or language never legitimately does, and a
/// signed URL must never reach the UI through one of these.
String? sanitizeTransparencyLabel(String? raw, {int maxLength = 80}) {
  if (raw == null) return null;
  var s = stripUnsafeProfileChars(raw).replaceAll(RegExp(r'\s+'), ' ').trim();
  if (s.isEmpty || s.length > maxLength) return null;
  final lower = s.toLowerCase();
  if (lower.contains('://') ||
      s.contains('?') ||
      s.contains('=') ||
      lower.contains('token') ||
      lower.contains('signature') ||
      lower.contains('authorization')) {
    return null;
  }
  return s;
}

final RegExp _qualityChars = RegExp(r'^[A-Za-z0-9 .+\-/()]+$');
final RegExp _qualityToken = RegExp(
  r'(\d{3,4}\s?p|4k|8k|uhd|fhd|hd|sd|cam|web-?dl|bluray|hdtv)',
  caseSensitive: false,
);

/// A provider-reported quality, or null when it is missing or not
/// recognizably a quality. Never invents a resolution.
String? sanitizeQualityLabel(String? raw) {
  final s = sanitizeTransparencyLabel(raw, maxLength: 24);
  if (s == null || !_qualityChars.hasMatch(s)) return null;
  if (!_qualityToken.hasMatch(s)) return null;
  return s;
}

int _qualityRank(String q) {
  final m = RegExp(r'(\d{3,4})\s?p', caseSensitive: false).firstMatch(q);
  if (m != null) return int.parse(m.group(1)!);
  final lower = q.toLowerCase();
  if (lower.contains('8k')) return 4320;
  if (lower.contains('4k') || lower.contains('uhd')) return 2160;
  if (lower.contains('fhd')) return 1080;
  if (lower.contains('hd')) return 720;
  if (lower.contains('sd')) return 480;
  return 0;
}

/// Distinct reported qualities, best first. Empty when the
/// provider reported none — the caller shows "unknown", because
/// links existing says nothing about their resolution.
List<String> summarizeQualities(List<VideoSource> streams) {
  final seen = <String, String>{};
  for (final s in streams) {
    final q = sanitizeQualityLabel(s.quality);
    if (q != null) seen.putIfAbsent(q.toLowerCase(), () => q);
  }
  final out = seen.values.toList()
    ..sort((a, b) {
      final byRank = _qualityRank(b).compareTo(_qualityRank(a));
      return byRank != 0 ? byRank : a.compareTo(b);
    });
  return List.unmodifiable(out.take(8));
}

/// Distinct subtitle languages across [streams], in first-seen
/// order. Empty means none were reported with the links.
List<String> summarizeSubtitleLanguages(List<VideoSource> streams) {
  final seen = <String, String>{};
  for (final s in streams) {
    for (final sub in s.subtitles) {
      final lang = sanitizeTransparencyLabel(
        sub.label ?? sub.lang,
        maxLength: 40,
      );
      if (lang != null) seen.putIfAbsent(lang.toLowerCase(), () => lang);
    }
  }
  return List.unmodifiable(seen.values.take(12));
}

/// One row of the transparency list. [qualities] and
/// [subtitleLanguages] are null while unknown; an empty list is
/// a checked answer ("none reported"), which is different.
class SourceTransparencyRow {
  const SourceTransparencyRow({
    required this.sourceId,
    required this.name,
    this.health = SourceTransparencyHealth.unknown,
    this.qualities,
    this.subtitleLanguages,
    this.checkedAt,
    this.isLastSuccessful = false,
  });

  final EntityId sourceId;
  final String name;
  final SourceTransparencyHealth health;
  final List<String>? qualities;
  final List<String>? subtitleLanguages;
  final DateTime? checkedAt;
  final bool isLastSuccessful;

  SourceTransparencyRow copyWith({
    SourceTransparencyHealth? health,
    List<String>? qualities,
    List<String>? subtitleLanguages,
    DateTime? checkedAt,
    bool? isLastSuccessful,
  }) => SourceTransparencyRow(
    sourceId: sourceId,
    name: name,
    health: health ?? this.health,
    qualities: qualities ?? this.qualities,
    subtitleLanguages: subtitleLanguages ?? this.subtitleLanguages,
    checkedAt: checkedAt ?? this.checkedAt,
    isLastSuccessful: isLastSuccessful ?? this.isLastSuccessful,
  );
}

/// A finished (or partial) check, as cached.
class SourceTransparencySnapshot {
  const SourceTransparencySnapshot({
    required this.rows,
    required this.checkedAt,
    required this.complete,
  });

  final List<SourceTransparencyRow> rows;
  final DateTime checkedAt;

  /// True when every visible candidate was asked. An auto-check
  /// of just the current source is partial, and the check button
  /// always re-runs past it.
  final bool complete;
}

/// The last source that returned playable links for a title.
/// Name/id, quality and time only — never a stream URL.
class LastSuccessfulSource {
  const LastSuccessfulSource({
    required this.sourceId,
    required this.name,
    this.quality,
    this.at,
  });

  final EntityId sourceId;
  final String name;
  final String? quality;

  /// Null when only the source is remembered (legacy winner
  /// record without a usable timestamp).
  final DateTime? at;
}

/// Hash key for one title under one source. Hashing always —
/// not only when long — keeps a signed show URL out of storage
/// keys and cache keys alike.
String sourceTransparencyTitleKey(SourceId sourceId, ShowUrl showUrl) =>
    sha256.convert(utf8.encode('$sourceId::$showUrl')).toString();

/// Per-profile persistence for [LastSuccessfulSource].
class LastSuccessfulSourceStore {
  LastSuccessfulSourceStore({Clock? clock})
    : _clock = clock ?? const SystemClock();

  final Clock _clock;

  static const String boxName = 'detail_source_transparency';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  Box? get _box => Hive.isBoxOpen(boxName) ? Hive.box(boxName) : null;

  String _key(ProfileId profileId, String titleKey) =>
      profileScopedKey(profileId, hiveKey('last::$titleKey'));

  LastSuccessfulSource? read(ProfileId profileId, String titleKey) {
    if (profileId == kGuestProfileId) return null;
    final raw = _box?.get(_key(profileId, titleKey));
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);
    final id = m['sourceId'];
    final name = sanitizeTransparencyLabel(m['name'] as String?);
    if (id is! String || id.isEmpty || id.length > 200 || name == null) {
      return null;
    }
    final atMs = (m['atMs'] as num?)?.toInt();
    final at = atMs == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(atMs);
    // A timestamp far in the future is corrupt, not evidence.
    if (at != null &&
        at.isAfter(_clock.now().add(const Duration(days: 1)))) {
      return null;
    }
    return LastSuccessfulSource(
      sourceId: EntityId(id),
      name: name,
      quality: sanitizeQualityLabel(m['quality'] as String?),
      at: at,
    );
  }

  /// Record a success. Refuses the guest bucket and anything
  /// that does not sanitize — the record can only ever hold
  /// id, name, quality and time.
  Future<void> record(
    ProfileId profileId,
    String titleKey,
    LastSuccessfulSource value,
  ) async {
    final box = _box;
    if (box == null || profileId == kGuestProfileId) return;
    final name = sanitizeTransparencyLabel(value.name);
    if (name == null || value.sourceId.isEmpty) return;
    await box.put(_key(profileId, titleKey), {
      'sourceId': value.sourceId,
      'name': name,
      'quality': sanitizeQualityLabel(value.quality),
      'atMs': (value.at ?? _clock.now()).millisecondsSinceEpoch,
    });
  }
}

/// Retry-After carried by [error], when it is a rate limit at
/// all. Null means "not a rate limit we can recognize".
/// Recognizes the app's own `rate_limited:<seconds>` spelling,
/// a bare 429 status in a provider/Dio error string, and a
/// `retry-after: <seconds>` fragment when one is present.
Duration? sourceProbeRateLimitRetryAfter(Object error) {
  final text = error.toString();
  final own = RegExp(r'rate_limited:(\d+)').firstMatch(text);
  if (own != null) return Duration(seconds: int.parse(own.group(1)!));
  final lower = text.toLowerCase();
  final is429 =
      RegExp(r'\b429\b').hasMatch(text) ||
      lower.contains('rate limit') ||
      lower.contains('rate-limit') ||
      lower.contains('too many requests');
  if (!is429) return null;
  final retry = RegExp(
    r'retry[- ]after[:=]?\s*(\d+)',
    caseSensitive: false,
  ).firstMatch(text);
  return retry == null
      ? Duration.zero
      : Duration(seconds: int.parse(retry.group(1)!));
}

/// Cache + single-flight + concurrency + backoff + 429 cooldown
/// for transparency checks. One shared instance in production;
/// tests build their own with a fake clock.
class SourceProbeGate {
  SourceProbeGate({
    Clock? clock,
    this.ttl = const Duration(minutes: 10),
    this.maxConcurrent = 2,
  }) : _clock = clock ?? const SystemClock();

  final Clock _clock;

  /// How long a finished check is reused instead of re-probing.
  final Duration ttl;

  /// Checks running at once, app-wide. A detail page opening
  /// while two others check shows cached/unknown rows and the
  /// button, rather than queueing a third sweep.
  final int maxConcurrent;

  /// Minimum cooldown after a 429, whatever Retry-After said.
  static const Duration rateLimitCooldown = Duration(minutes: 15);

  /// Longest cooldown honored from a Retry-After.
  static const Duration maxRateLimitCooldown = Duration(hours: 24);

  final _cache = <String, SourceTransparencySnapshot>{};
  final _inFlight = <String>{};
  final _cooldownUntil = <String, DateTime>{};
  final _failures = <String, int>{};
  final _nextAllowed = <String, DateTime>{};
  var _active = 0;

  DateTime now() => _clock.now();

  /// A fresh cached snapshot for [key], or null.
  SourceTransparencySnapshot? cached(String key) {
    final hit = _cache[key];
    if (hit == null) return null;
    if (now().difference(hit.checkedAt) >= ttl) return null;
    return hit;
  }

  /// When [sourceId] may be probed again after a 429, or null
  /// when it is not cooling down.
  DateTime? cooldownUntil(EntityId sourceId) {
    final until = _cooldownUntil[sourceId];
    if (until == null || !until.isAfter(now())) return null;
    return until;
  }

  bool isCoolingDown(EntityId sourceId) => cooldownUntil(sourceId) != null;

  /// Record a 429 against [sourceId]: no probe of it until the
  /// cooldown ends, however the check was triggered.
  void noteRateLimited(EntityId sourceId, {Duration? retryAfter}) {
    var cooldown = retryAfter ?? Duration.zero;
    if (cooldown < rateLimitCooldown) cooldown = rateLimitCooldown;
    if (cooldown > maxRateLimitCooldown) cooldown = maxRateLimitCooldown;
    final until = now().add(cooldown);
    final existing = _cooldownUntil[sourceId];
    if (existing == null || until.isAfter(existing)) {
      _cooldownUntil[sourceId] = until;
    }
  }

  /// When a failed check for [key] may run again, or null.
  DateTime? backoffUntil(String key) {
    final until = _nextAllowed[key];
    if (until == null || !until.isAfter(now())) return null;
    return until;
  }

  /// Begin a check for [key], or null when one is already
  /// running for it, the concurrency cap is full, a fresh cache
  /// entry exists (unless [force]), or failure backoff applies.
  /// [force] (the check button) bypasses the cache only — never
  /// single-flight, the cap, backoff or a 429 cooldown.
  SourceProbeLease? tryBegin(String key, {bool force = false}) {
    if (_inFlight.contains(key)) return null;
    if (_active >= maxConcurrent) return null;
    if (!force && cached(key) != null) return null;
    if (backoffUntil(key) != null) return null;
    _inFlight.add(key);
    _active++;
    return SourceProbeLease._(this, key);
  }

  void _end(String key) {
    _inFlight.remove(key);
    if (_active > 0) _active--;
  }

  void _finish(String key, SourceTransparencySnapshot snapshot) {
    _cache[key] = snapshot;
    _failures.remove(key);
    _nextAllowed.remove(key);
    _end(key);
  }

  void _fail(String key) {
    final failures = (_failures[key] ?? 0) + 1;
    _failures[key] = failures;
    // 30s, 60s, 120s … capped at 10 minutes.
    var seconds = 30 << (failures - 1);
    if (seconds > 600) seconds = 600;
    _nextAllowed[key] = now().add(Duration(seconds: seconds));
    _end(key);
  }
}

/// One running check. Exactly one of [finish], [fail] or
/// [release] takes effect; later calls are no-ops, so a
/// cancelled check racing its own completion cannot cache or
/// back off twice.
class SourceProbeLease {
  SourceProbeLease._(this._gate, this._key);

  final SourceProbeGate _gate;
  final String _key;
  var _done = false;

  void finish(SourceTransparencySnapshot snapshot) {
    if (_done) return;
    _done = true;
    _gate._finish(_key, snapshot);
  }

  void fail() {
    if (_done) return;
    _done = true;
    _gate._fail(_key);
  }

  /// Cancelled: no cache write, no backoff.
  void release() {
    if (_done) return;
    _done = true;
    _gate._end(_key);
  }
}

/// One candidate's probe verdict, as the runner consumes it.
/// [checking] rows are progress only; a verdict has it false.
typedef SourceProbeEvent = ({
  EntityId id,
  bool checking,
  bool skipped,
  bool hasEpisode,
});

/// Orchestrates one transparency check over injected seams, so
/// the rate-limit/cancellation rules are testable without the
/// resolver or the network.
class SourceTransparencyRunner {
  SourceTransparencyRunner({
    required this.gate,
    this.maxStreamResolves = 3,
    this.streamTimeout = const Duration(seconds: 12),
    this.probeTimeout = const Duration(seconds: 25),
  });

  final SourceProbeGate gate;

  /// Stream resolves per full check. Resolving links is the
  /// expensive half; quality/subtitles for the first few
  /// available sources answer the question without asking every
  /// mirror host. The rest stay honestly unknown.
  final int maxStreamResolves;
  final Duration streamTimeout;
  final Duration probeTimeout;

  /// Run a check. Returns the snapshot to show, or null when
  /// the gate refused (already running / capped / backing off /
  /// fresh cache without [force]) or the check was cancelled.
  ///
  /// [probeStream] is the candidate sweep (null for a direct
  /// source, where resolving links is the whole check).
  /// [autoSourceId] limits a non-[full] check to that one source
  /// — the matched/current one — so merely opening Detail never
  /// sweeps every installed source; the full sweep is the check
  /// button's job. [cancelled] is polled between every step and
  /// before [onSuccess] records anything.
  Future<SourceTransparencySnapshot?> run({
    required String key,
    required List<SourceTransparencyRow> initialRows,
    required Future<List<VideoSource>> Function(EntityId id) resolveStreams,
    Stream<SourceProbeEvent> Function()? probeStream,
    EntityId? autoSourceId,
    bool full = false,
    bool force = false,
    required bool Function() cancelled,
    void Function(List<SourceTransparencyRow> rows)? onUpdate,
    void Function(SourceTransparencyRow row)? onSuccess,
  }) async {
    final lease = gate.tryBegin(key, force: force);
    if (lease == null) return null;
    final rows = <EntityId, SourceTransparencyRow>{
      for (final r in initialRows) r.sourceId: r,
    };
    final order = [for (final r in initialRows) r.sourceId];
    void publish() => onUpdate?.call(
      List.unmodifiable([for (final id in order) rows[id]!]),
    );
    var anySuccess = false;
    var anyFailure = false;
    try {
      final available = <EntityId>[];
      if (full && probeStream != null) {
        final done = Completer<void>();
        late final StreamSubscription<SourceProbeEvent> sub;
        sub = probeStream().listen(
          (event) {
            final row = rows[event.id];
            if (row == null || cancelled()) return;
            if (event.checking) {
              rows[event.id] = row.copyWith(
                health: SourceTransparencyHealth.checking,
              );
            } else if (event.skipped) {
              rows[event.id] = row.copyWith(
                health: SourceTransparencyHealth.skipped,
                checkedAt: gate.now(),
              );
            } else if (event.hasEpisode) {
              rows[event.id] = row.copyWith(
                health: SourceTransparencyHealth.available,
                checkedAt: gate.now(),
              );
              if (!available.contains(event.id)) available.add(event.id);
            } else {
              rows[event.id] = row.copyWith(
                health: SourceTransparencyHealth.unavailable,
                checkedAt: gate.now(),
              );
            }
            publish();
          },
          onError: (_) {
            if (!done.isCompleted) done.complete();
          },
          onDone: () {
            if (!done.isCompleted) done.complete();
          },
        );
        try {
          await done.future.timeout(probeTimeout);
        } on TimeoutException {
          // Remaining candidates stay unknown, not unavailable:
          // the sweep ran out of budget, they never answered.
        } finally {
          await sub.cancel();
        }
        // Checking rows that never got a verdict revert to
        // unknown — "being asked" is not an answer.
        for (final id in order) {
          if (rows[id]!.health == SourceTransparencyHealth.checking) {
            rows[id] = rows[id]!.copyWith(
              health: SourceTransparencyHealth.unknown,
            );
          }
        }
        publish();
        // Candidate order decides which available sources get
        // their links resolved, not answer order.
        available.sort(
          (a, b) => order.indexOf(a).compareTo(order.indexOf(b)),
        );
      } else if (autoSourceId != null && rows.containsKey(autoSourceId)) {
        available.add(autoSourceId);
      } else if (full) {
        available.addAll(order);
      }

      final resolveCap = full ? maxStreamResolves : 1;
      var resolved = 0;
      for (final id in available) {
        if (cancelled()) {
          lease.release();
          return null;
        }
        if (resolved >= resolveCap) break;
        final row = rows[id]!;
        if (gate.isCoolingDown(id)) {
          rows[id] = row.copyWith(
            health: SourceTransparencyHealth.rateLimited,
            checkedAt: gate.now(),
          );
          publish();
          continue;
        }
        resolved++;
        rows[id] = row.copyWith(
          health: SourceTransparencyHealth.checking,
        );
        publish();
        try {
          final streams = await resolveStreams(id).timeout(streamTimeout);
          if (cancelled()) {
            lease.release();
            return null;
          }
          if (streams.isEmpty) {
            anyFailure = true;
            rows[id] = row.copyWith(
              health: SourceTransparencyHealth.unavailable,
              qualities: const [],
              subtitleLanguages: const [],
              checkedAt: gate.now(),
            );
          } else {
            final doneRow = row.copyWith(
              health: SourceTransparencyHealth.available,
              qualities: summarizeQualities(streams),
              subtitleLanguages: summarizeSubtitleLanguages(streams),
              checkedAt: gate.now(),
            );
            rows[id] = doneRow;
            if (!anySuccess) {
              anySuccess = true;
              onSuccess?.call(doneRow);
            }
          }
        } catch (e) {
          if (cancelled()) {
            lease.release();
            return null;
          }
          anyFailure = true;
          final retryAfter = sourceProbeRateLimitRetryAfter(e);
          if (retryAfter != null) {
            gate.noteRateLimited(id, retryAfter: retryAfter);
            rows[id] = row.copyWith(
              health: SourceTransparencyHealth.rateLimited,
              checkedAt: gate.now(),
            );
          } else {
            rows[id] = row.copyWith(
              health: SourceTransparencyHealth.unavailable,
              checkedAt: gate.now(),
            );
          }
        }
        publish();
      }

      if (cancelled()) {
        lease.release();
        return null;
      }
      final snapshot = SourceTransparencySnapshot(
        rows: List.unmodifiable([for (final id in order) rows[id]!]),
        checkedAt: gate.now(),
        complete: full || order.length <= 1,
      );
      // A check where everything asked failed backs off instead
      // of caching the failure as a fresh answer.
      if (anyFailure && !anySuccess && available.isNotEmpty) {
        lease.fail();
      } else {
        lease.finish(snapshot);
      }
      return snapshot;
    } catch (_) {
      lease.release();
      return null;
    }
  }
}
