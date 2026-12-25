import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

import 'sync_types.dart';

/// B3: personal rating / note / tags, opt-in per sync collection,
/// with field-level last-writer-wins (LWW) + per-field tombstones.
///
/// This layer rides INSIDE the existing C5 payloads under the
/// reserved [kPersonalFieldsKey] key, so the C2 Worker / C3 RPC
/// allowlist, chunking, idempotency ledger and item tombstones are
/// reused unchanged — no new server collection, no new secret, and
/// `server/` is untouched. The owner gate on data scope is honoured
/// by construction: opt-in defaults OFF for every collection, and
/// nothing in this file ever turns it on.
///
/// Privacy invariants:
/// * A payload carrying personal fields is stripped before enqueue
///   unless that collection is opted in for the current
///   account+profile (see SyncEngine).
/// * Incognito / guest / identity-not-loaded / signed-out
///   all fail closed through the same [SyncGateState] the engine
///   uses; incognito edits are never persisted here.
/// * Note/tag content is never logged. Errors carry stable codes
///   only, exactly like [SyncException].
/// * Caps reject explicitly; values are never truncated to fit.
const String kPersonalFieldsKey = 'personal_fields';

abstract final class PersonalFieldLimits {
  /// Rating is a half-step score in (0, 10]. Clearing a rating is a
  /// tombstone, not a 0, so "unrated" and "rated zero" never alias.
  static const double minRating = 0.5;
  static const double maxRating = 10;
  static const int maxNoteRunes = 2000;
  static const int maxTags = 20;
  static const int maxTagRunes = 40;
  static const int maxOriginIdLength = 64;
  static const int maxItemKeyLength = 512;

  /// Annotations kept per account+profile+collection. Beyond this,
  /// new items are rejected explicitly; updates and deletes of
  /// existing items always work so the cap can never trap data.
  static const int maxAnnotationsPerCollection = 5000;

  /// A field stamp further than this ahead of the local clock is
  /// treated as poisoned (a broken clock must not win LWW forever).
  static const int maxFutureSkewMs = 7 * 24 * 60 * 60 * 1000;
}

enum PersonalField { rating, note, tags }

/// One field's value plus its LWW stamp. [deleted] is the field
/// tombstone: it carries no value, and an older value arriving
/// later can never resurrect the field (anti-resurrect). A NEWER
/// value legitimately re-creates the field — that is a deliberate
/// re-add after the delete, not a resurrection.
class StampedPersonalValue<T> {
  const StampedPersonalValue({
    required this.value,
    required this.updatedAtMs,
    required this.originId,
    this.deleted = false,
  });

  final T? value;
  final int updatedAtMs;

  /// Stable per-install id of the writer; only a tie-breaker, never
  /// an identity claim and never a secret.
  final String originId;
  final bool deleted;

  Map<String, dynamic> toWire() => {
    if (deleted) 'deleted': true else 'value': value,
    'at': updatedAtMs,
    'origin': originId,
  };

  @override
  bool operator ==(Object other) =>
      other is StampedPersonalValue<T> &&
      other.deleted == deleted &&
      other.updatedAtMs == updatedAtMs &&
      other.originId == originId &&
      syncPayloadDeepEquals(other.value, value);

  @override
  int get hashCode => Object.hash(deleted, updatedAtMs, originId, '$value');
}

/// The three personal fields of one item, each independently
/// stamped so concurrent edits to DIFFERENT fields merge cleanly
/// and concurrent edits to the SAME field resolve by LWW.
class PersonalAnnotation {
  const PersonalAnnotation({this.rating, this.note, this.tags});

  final StampedPersonalValue<double>? rating;
  final StampedPersonalValue<String>? note;
  final StampedPersonalValue<List<String>>? tags;

  bool get isEmpty => rating == null && note == null && tags == null;

  double? get visibleRating =>
      rating == null || rating!.deleted ? null : rating!.value;
  String? get visibleNote =>
      note == null || note!.deleted ? null : note!.value;
  List<String> get visibleTags =>
      tags == null || tags!.deleted ? const [] : tags!.value ?? const [];

  PersonalAnnotation copyWith({
    StampedPersonalValue<double>? rating,
    StampedPersonalValue<String>? note,
    StampedPersonalValue<List<String>>? tags,
  }) => PersonalAnnotation(
    rating: rating ?? this.rating,
    note: note ?? this.note,
    tags: tags ?? this.tags,
  );

  Map<String, dynamic> toWire() => {
    'v': 1,
    if (rating != null) 'rating': rating!.toWire(),
    if (note != null) 'note': note!.toWire(),
    if (tags != null) 'tags': tags!.toWire(),
  };

  @override
  bool operator ==(Object other) =>
      other is PersonalAnnotation &&
      other.rating == rating &&
      other.note == note &&
      other.tags == tags;

  @override
  int get hashCode => Object.hash(rating, note, tags);
}

// ── validation / normalisation ────────────────────────────────────

final RegExp _originPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$');

bool _hasUnsafeText(String text, {bool allowNewline = false}) =>
    text.runes.any(
      (r) =>
          (r < 0x20 && !(allowNewline && (r == 0x0a || r == 0x09))) ||
          (r >= 0x7f && r <= 0x9f) ||
          r == 0x061c ||
          r == 0x200e ||
          r == 0x200f ||
          (r >= 0x202a && r <= 0x202e) ||
          (r >= 0x2066 && r <= 0x2069) ||
          r == 0xfeff,
    );

/// Normalised rating or null when invalid (out of range, not a
/// half step, NaN/infinite). Never clamps: an invalid rating is an
/// explicit rejection, not a silently different score.
double? normalizePersonalRating(Object? raw) {
  if (raw is! num || !raw.isFinite) return null;
  final value = raw.toDouble();
  if (value < PersonalFieldLimits.minRating ||
      value > PersonalFieldLimits.maxRating) {
    return null;
  }
  if ((value * 2) != (value * 2).roundToDouble()) return null;
  return value;
}

String? normalizePersonalNote(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim();
  if (value.isEmpty) return null;
  if (value.runes.length > PersonalFieldLimits.maxNoteRunes) return null;
  if (_hasUnsafeText(value, allowNewline: true)) return null;
  return value;
}

/// Tags: trimmed, de-duplicated case-insensitively (first spelling
/// wins), order preserved. Null when any tag is invalid or the cap
/// is exceeded — never silently dropped or truncated.
List<String>? normalizePersonalTags(Object? raw) {
  if (raw is! List) return null;
  if (raw.length > PersonalFieldLimits.maxTags) return null;
  final seen = <String>{};
  final out = <String>[];
  for (final entry in raw) {
    if (entry is! String) return null;
    final tag = entry.trim();
    if (tag.isEmpty || tag.runes.length > PersonalFieldLimits.maxTagRunes) {
      return null;
    }
    if (_hasUnsafeText(tag)) return null;
    if (seen.add(tag.toLowerCase())) out.add(tag);
  }
  return out;
}

bool _validStamp(Object? at, Object? origin, int nowMs) {
  if (at is! num || !at.isFinite || origin is! String) return false;
  final atMs = at.toInt();
  if (atMs <= 0 || at.toDouble() != atMs.toDouble()) return false;
  if (atMs > nowMs + PersonalFieldLimits.maxFutureSkewMs) return false;
  return _originPattern.hasMatch(origin);
}

/// Parses one stamped field from untrusted wire data. An invalid
/// field parses to null (dropped) rather than poisoning the whole
/// annotation: a peer on a newer build, or a corrupt row, must not
/// take the other two fields down with it.
StampedPersonalValue<T>? _parseField<T>(
  Object? raw,
  T? Function(Object? value) normalize,
  int nowMs,
) {
  if (raw is! Map) return null;
  if (!_validStamp(raw['at'], raw['origin'], nowMs)) return null;
  final atMs = (raw['at'] as num).toInt();
  final origin = raw['origin'] as String;
  if (raw['deleted'] == true) {
    return StampedPersonalValue<T>(
      value: null,
      updatedAtMs: atMs,
      originId: origin,
      deleted: true,
    );
  }
  if (raw['deleted'] != null && raw['deleted'] != false) return null;
  final value = normalize(raw['value']);
  if (value == null) return null;
  return StampedPersonalValue<T>(
    value: value,
    updatedAtMs: atMs,
    originId: origin,
  );
}

/// Parses the wire annotation; null when absent or not a v1 object.
/// Unknown keys are ignored (forward compatibility), known fields
/// are validated per-field.
PersonalAnnotation? personalAnnotationFromWire(Object? raw, {int? nowMs}) {
  if (raw is! Map || raw['v'] != 1) return null;
  final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
  final annotation = PersonalAnnotation(
    rating: _parseField<double>(raw['rating'], normalizePersonalRating, now),
    note: _parseField<String>(raw['note'], normalizePersonalNote, now),
    tags: _parseField<List<String>>(raw['tags'], normalizePersonalTags, now),
  );
  return annotation.isEmpty ? null : annotation;
}

/// Strict validation for a payload WE are about to enqueue: unlike
/// remote parsing, our own malformed personal fields are an
/// explicit error, never a silent drop. Throws [SyncException]
/// with a stable code; the message never carries note/tag content.
void validatePersonalFieldsInPayload(Map<String, dynamic> payload) {
  final raw = payload[kPersonalFieldsKey];
  if (raw == null) return;
  if (raw is! Map || raw['v'] != 1) {
    throw const SyncException('invalid_request');
  }
  const known = {'v', 'rating', 'note', 'tags'};
  if (raw.keys.any((k) => !known.contains(k))) {
    throw const SyncException('invalid_request');
  }
  final now = DateTime.now().millisecondsSinceEpoch;
  var fields = 0;
  void check<T>(String name, T? Function(Object?) normalize) {
    final field = raw[name];
    if (field == null) return;
    fields++;
    if (_parseField<T>(field, normalize, now) == null) {
      throw const SyncException('invalid_request');
    }
    // A tombstone carrying a value, or a value field carrying
    // extra keys, is malformed on our side even though the remote
    // parser would tolerate it.
    final map = field as Map;
    const fieldKeys = {'value', 'deleted', 'at', 'origin'};
    if (map.keys.any((k) => !fieldKeys.contains(k)) ||
        (map['deleted'] == true && map.containsKey('value'))) {
      throw const SyncException('invalid_request');
    }
  }

  check<double>('rating', normalizePersonalRating);
  check<String>('note', normalizePersonalNote);
  check<List<String>>('tags', normalizePersonalTags);
  if (fields == 0) throw const SyncException('invalid_request');
}

// ── field-level LWW merge ─────────────────────────────────────────

/// Deep equality for JSON-shaped payload values. Numbers compare
/// across int/double because jsonb round-trips may change the
/// spelling of the same number.
bool syncPayloadDeepEquals(Object? a, Object? b) {
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !syncPayloadDeepEquals(a[key], b[key])) {
        return false;
      }
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!syncPayloadDeepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is num && b is num) return a == b;
  return a == b;
}

/// Picks the LWW winner of two stamps of the same field.
/// Order: newer stamp wins; on a tie the tombstone wins
/// (anti-resurrect — a delete and a value written in the same
/// millisecond must not flip a coin per device); then the
/// lexicographically greater origin id; then the greater canonical
/// value encoding. Every step is deterministic, so all devices
/// converge on the same winner without coordination.
StampedPersonalValue<T>? mergePersonalField<T>(
  StampedPersonalValue<T>? a,
  StampedPersonalValue<T>? b,
) {
  if (a == null) return b;
  if (b == null) return a;
  if (a.updatedAtMs != b.updatedAtMs) {
    return a.updatedAtMs > b.updatedAtMs ? a : b;
  }
  if (a.deleted != b.deleted) return a.deleted ? a : b;
  final byOrigin = a.originId.compareTo(b.originId);
  if (byOrigin != 0) return byOrigin > 0 ? a : b;
  final byValue = jsonEncode(a.value).compareTo(jsonEncode(b.value));
  return byValue >= 0 ? a : b;
}

PersonalAnnotation mergePersonalAnnotations(
  PersonalAnnotation? a,
  PersonalAnnotation? b,
) => PersonalAnnotation(
  rating: mergePersonalField(a?.rating, b?.rating),
  note: mergePersonalField(a?.note, b?.note),
  tags: mergePersonalField(a?.tags, b?.tags),
);

/// Copy of [payload] without personal fields. The result is what
/// may leave the device when the collection is not opted in, and
/// what row stores may persist locally.
Map<String, dynamic> stripPersonalFields(Map<String, dynamic> payload) => {
  for (final entry in payload.entries)
    if (entry.key != kPersonalFieldsKey) entry.key: entry.value,
};

bool payloadHasPersonalFields(Map<String, dynamic>? payload) =>
    payload != null && payload.containsKey(kPersonalFieldsKey);

PersonalAnnotation? personalAnnotationOf(
  Map<String, dynamic>? payload, {
  int? nowMs,
}) => payload == null
    ? null
    : personalAnnotationFromWire(payload[kPersonalFieldsKey], nowMs: nowMs);

/// Field-level merge of two versions of one item payload.
///
/// Returns the merged payload ONLY when the non-personal parts are
/// already identical — personal fields are the one part of the
/// payload with an owner-approved merge rule (B3); every other
/// divergence stays an explicit conflict for a human resolution,
/// exactly as C5 shipped. Returns null when auto-merge is not
/// allowed. The merged payload keeps the server's non-personal
/// spelling and the LWW winner of each personal field (tombstones
/// included, so a delete propagates instead of resurrecting).
Map<String, dynamic>? mergePersonalPayloads(
  Map<String, dynamic>? local,
  Map<String, dynamic>? server, {
  int? nowMs,
}) {
  if (local == null || server == null) return null;
  if (!syncPayloadDeepEquals(
    stripPersonalFields(local),
    stripPersonalFields(server),
  )) {
    return null;
  }
  final merged = mergePersonalAnnotations(
    personalAnnotationOf(local, nowMs: nowMs),
    personalAnnotationOf(server, nowMs: nowMs),
  );
  final out = stripPersonalFields(server);
  if (!merged.isEmpty) out[kPersonalFieldsKey] = merged.toWire();
  return out;
}

// ── opt-in + annotation store ─────────────────────────────────────

/// Per-account+profile store for personal annotations and the
/// per-collection sync opt-in.
///
/// Scoping is the privacy boundary: every key embeds the account
/// id and profile id (length-prefixed, then hashed when oversized),
/// so one account/profile can never read, export or merge another
/// bucket's notes. An identity change observed by any async
/// operation purges the previous ACCOUNT's bucket outright and
/// notifies [onIdentityChanged] so the engine can strip queued
/// personal fields written under the previous identity; a profile
/// switch keeps the other profile's bucket sealed (unreadable
/// under the new profile) and likewise strips the queue. Profile
/// deletion and logout purge explicitly via [purgeProfile] /
/// [purgeAccount].
class PersonalAnnotationStore {
  PersonalAnnotationStore({
    required SyncGateState Function() gate,
    required String Function() currentProfileId,
    String? originId,
    DateTime Function() now = DateTime.now,
    Future<void> Function(String? collection)? onIdentityChanged,
    int maxAnnotationsPerCollection =
        PersonalFieldLimits.maxAnnotationsPerCollection,
  }) : _gate = gate,
       _currentProfileId = currentProfileId,
       _originIdOverride = originId,
       _now = now,
       _onIdentityChanged = onIdentityChanged,
       _maxAnnotations = maxAnnotationsPerCollection;

  static const String boxName = 'personal_annotation_sync_v1';

  /// Production instance installed by DI, mirroring
  /// `SyncEngine.shared`. Remotes without an explicit store use
  /// this; when null they simply carry no personal fields.
  static PersonalAnnotationStore? shared;

  final SyncGateState Function() _gate;
  final String Function() _currentProfileId;
  final String? _originIdOverride;
  final DateTime Function() _now;
  Future<void> Function(String? collection)? _onIdentityChanged;
  final int _maxAnnotations;

  /// Wired by DI after the engine exists (the engine needs this
  /// store's opt-in answer first, so construction is two-phase).
  set onIdentityChanged(Future<void> Function(String? collection)? callback) =>
      _onIdentityChanged = callback;

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  /// jarum141: the box may already be open as a typed box. A
  /// plain `Hive.box(boxName)` then throws HiveError, aborting
  /// the documented every-doubt-answers-false opt-in read and
  /// the unopened origin/read degradations. Only the untyped /
  /// Object spellings can hold our bool + JSON-text values; any
  /// other open type reads as absent and refuses writes.
  Box<dynamic>? get _boxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return Hive.box<dynamic>(boxName);
    } on HiveError {
      // Fall through to the Object spellings.
    }
    try {
      return Hive.box<Object?>(boxName);
    } on HiveError {
      // Fall through.
    }
    try {
      return Hive.box<Object>(boxName);
    } on HiveError {
      return null;
    }
  }

  Box<dynamic> get _boxForWrite {
    final box = _boxOrNull;
    if (box == null) {
      // jarum141: never write into a foreign-typed box, and
      // never let an opt-in/annotation/purge look persisted or
      // cleaned when it was not.
      throw const SyncException('sync_unavailable');
    }
    return box;
  }

  String get _userId => _gate().userId ?? '';
  String get _profileId => _currentProfileId();
  String get _identity => '$_userId|$_profileId';

  static String _segment(String value) => '${value.length}:$value';

  String _key(String kind, String userId, String profileId, String rest) {
    final raw =
        'pa1:$kind:${_segment(userId)}:${_segment(profileId)}:'
        '${_segment(rest)}';
    // Hash long keys deterministically; the length-prefixed raw
    // form is already collision-free, the hash only bounds bytes.
    return raw.length <= 200
        ? raw
        : 'pa1h:$kind:${sha256.convert(utf8.encode(raw))}';
  }

  String _optInKey(String collection) =>
      _key('opt', _userId, _profileId, collection);
  String _annotationKey(String collection, String itemKey) =>
      _key('ann', _userId, _profileId, '$collection\u0000$itemKey');
  String _bucketPrefix(String kind, String userId, String profileId) =>
      'pa1:$kind:${_segment(userId)}:${_segment(profileId)}:';

  /// Stable per-install writer id, generated once and kept in the
  /// box. It is a tie-breaker only — random, not derived from any
  /// account, device serial or secret.
  String get originId {
    final override = _originIdOverride;
    if (override != null) return override;
    final box = _boxOrNull;
    if (box == null) return 'unopened';
    final existing = box.get('pa1:origin');
    if (existing is String && _originPattern.hasMatch(existing)) {
      return existing;
    }
    final random = Random.secure();
    final generated =
        'd${List.generate(16, (_) => random.nextInt(16).toRadixString(16)).join()}';
    // Fire-and-forget persistence: the in-memory box value is set
    // synchronously by Hive before the write future completes.
    box.put('pa1:origin', generated);
    return generated;
  }

  void _requireGate() {
    final block = _gate().block;
    if (block != null) {
      throw SyncException(
        block == SyncGateBlock.signInRequired
            ? 'sign_in_required'
            : 'gate_blocked',
        block: block,
      );
    }
  }

  void _requireCollection(String collection) {
    if (!kSyncCollections.contains(collection)) {
      throw const SyncException('invalid_request');
    }
  }

  void _requireItemKey(String itemKey) {
    if (itemKey.isEmpty ||
        itemKey.length > PersonalFieldLimits.maxItemKeyLength ||
        _hasUnsafeText(itemKey)) {
      throw const SyncException('invalid_request');
    }
  }

  /// Identity-change guard, run by every async operation. A
  /// changed account purges the previous account's whole bucket
  /// (annotations + opt-ins) before anything else happens; any
  /// identity change also strips queued personal fields via the
  /// engine callback. While the identity is unproven (gate
  /// blocked) the guard still records nothing new — fail closed.
  Future<void> _guardIdentity() async {
    await init();
    final box = _boxForWrite;
    final identity = _identity;
    final previous = box.get('pa1:last_identity');
    if (previous is String && previous != identity) {
      final previousUser = previous.split('|').first;
      if (previousUser.isNotEmpty && previousUser != _userId) {
        await purgeAccount(previousUser);
      }
      await _onIdentityChanged?.call(null);
    }
    if (_userId.isNotEmpty) {
      await box.put('pa1:last_identity', identity);
    }
  }

  /// True only when [collection] is opted in for the CURRENT
  /// account+profile and the identity guard has seen this exact
  /// identity. Synchronous because the engine consults it on the
  /// enqueue path; every doubt (box closed, identity drift, gate
  /// blocked) answers false.
  bool isOptedIn(String collection) {
    final box = _boxOrNull;
    if (box == null || !kSyncCollections.contains(collection)) return false;
    if (_gate().block != null) return false;
    if (box.get('pa1:last_identity') != _identity) return false;
    return box.get(_optInKey(collection)) == true;
  }

  /// Turns sync of personal fields on/off for one collection.
  /// Enabling requires a fully allowed gate (signed in, identity
  /// loaded, not incognito/guest). Disabling is always
  /// allowed — withdrawing consent must never be gated — and
  /// strips queued personal fields for the collection via the
  /// engine callback so nothing already queued can still leave.
  /// Disabling does NOT delete fields already synced to the
  /// server; deleting those is the explicit per-field tombstone
  /// flow while still opted in (owner data-scope caveat).
  Future<void> setOptIn(String collection, bool enabled) async {
    _requireCollection(collection);
    await _guardIdentity();
    if (enabled) _requireGate();
    if (_userId.isEmpty && enabled) {
      throw const SyncException('sign_in_required');
    }
    if (_userId.isNotEmpty) {
      await _boxForWrite.put(_optInKey(collection), enabled);
    }
    if (!enabled) await _onIdentityChanged?.call(collection);
  }

  /// Stored form wraps the wire annotation with its bucket
  /// attribution, so counts and purges stay exact even when the
  /// Hive key itself had to be hashed for length.
  String _encodeStored(String collection, PersonalAnnotation annotation) =>
      jsonEncode({
        'u': _userId,
        'p': _profileId,
        'c': collection,
        'a': annotation.toWire(),
      });

  Map<String, dynamic>? _decodeStored(Object? raw) {
    if (raw is! String) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map
          ? decoded.map((k, v) => MapEntry('$k', v))
          : null;
    } catch (_) {
      return null;
    }
  }

  PersonalAnnotation? _read(String collection, String itemKey) {
    final box = _boxOrNull;
    if (box == null) return null;
    final stored = _decodeStored(box.get(_annotationKey(collection, itemKey)));
    if (stored == null ||
        stored['u'] != _userId ||
        stored['p'] != _profileId ||
        stored['c'] != collection) {
      return null;
    }
    return personalAnnotationFromWire(
      stored['a'],
      nowMs: _now().millisecondsSinceEpoch,
    );
  }

  /// Current annotation for one item, or null. Reading requires
  /// the allowed gate too: notes must not surface under
  /// incognito, guest or an unloaded identity.
  Future<PersonalAnnotation?> annotation(
    String collection,
    String itemKey,
  ) async {
    _requireCollection(collection);
    _requireItemKey(itemKey);
    await _guardIdentity();
    _requireGate();
    return _read(collection, itemKey);
  }

  Future<PersonalAnnotation> _writeField<T>(
    String collection,
    String itemKey,
    PersonalAnnotation Function(
      PersonalAnnotation current,
      StampedPersonalValue<T> stamp,
    )
    apply,
    T? normalizedValue, {
    required bool deleted,
  }) async {
    _requireCollection(collection);
    _requireItemKey(itemKey);
    await _guardIdentity();
    _requireGate();
    final existing = _read(collection, itemKey);
    if (existing == null &&
        _countAnnotations(collection) >= _maxAnnotations) {
      throw const SyncException('payload_too_large');
    }
    // Monotonic per annotation: a device clock that moved
    // backwards must not stamp a fresh edit older than the field
    // it replaces, or LWW would silently revert it on next merge.
    var stampMs = _now().millisecondsSinceEpoch;
    for (final prior in [
      existing?.rating?.updatedAtMs,
      existing?.note?.updatedAtMs,
      existing?.tags?.updatedAtMs,
    ]) {
      if (prior != null && prior >= stampMs) stampMs = prior + 1;
    }
    final stamp = StampedPersonalValue<T>(
      value: deleted ? null : normalizedValue,
      updatedAtMs: stampMs,
      originId: originId,
      deleted: deleted,
    );
    final next = apply(existing ?? const PersonalAnnotation(), stamp);
    await _boxForWrite.put(
      _annotationKey(collection, itemKey),
      _encodeStored(collection, next),
    );
    return next;
  }

  int _countAnnotations(String collection) {
    final box = _boxOrNull;
    if (box == null) return 0;
    var count = 0;
    for (final key in box.keys) {
      if (key is! String ||
          !(key.startsWith('pa1:ann:') || key.startsWith('pa1h:ann:'))) {
        continue;
      }
      final stored = _decodeStored(box.get(key));
      if (stored != null &&
          stored['u'] == _userId &&
          stored['p'] == _profileId &&
          stored['c'] == collection) {
        count++;
      }
    }
    return count;
  }

  Future<PersonalAnnotation> setRating(
    String collection,
    String itemKey,
    double rating,
  ) {
    final normalized = normalizePersonalRating(rating);
    if (normalized == null) {
      throw const SyncException('invalid_request');
    }
    return _writeField<double>(
      collection,
      itemKey,
      (current, stamp) => current.copyWith(rating: stamp),
      normalized,
      deleted: false,
    );
  }

  Future<PersonalAnnotation> setNote(
    String collection,
    String itemKey,
    String note,
  ) {
    final normalized = normalizePersonalNote(note);
    if (normalized == null) {
      throw const SyncException('invalid_request');
    }
    return _writeField<String>(
      collection,
      itemKey,
      (current, stamp) => current.copyWith(note: stamp),
      normalized,
      deleted: false,
    );
  }

  Future<PersonalAnnotation> setTags(
    String collection,
    String itemKey,
    List<String> tags,
  ) {
    final normalized = normalizePersonalTags(tags);
    if (normalized == null) {
      throw const SyncException('invalid_request');
    }
    return _writeField<List<String>>(
      collection,
      itemKey,
      (current, stamp) => current.copyWith(tags: stamp),
      normalized,
      deleted: false,
    );
  }

  /// Deletes one field as a tombstone (propagates on next sync
  /// while opted in; an older value can never resurrect it).
  Future<PersonalAnnotation> clearField(
    String collection,
    String itemKey,
    PersonalField field,
  ) => switch (field) {
    PersonalField.rating => _writeField<double>(
      collection,
      itemKey,
      (current, stamp) => current.copyWith(rating: stamp),
      null,
      deleted: true,
    ),
    PersonalField.note => _writeField<String>(
      collection,
      itemKey,
      (current, stamp) => current.copyWith(note: stamp),
      null,
      deleted: true,
    ),
    PersonalField.tags => _writeField<List<String>>(
      collection,
      itemKey,
      (current, stamp) => current.copyWith(tags: stamp),
      null,
      deleted: true,
    ),
  };

  /// Wire form to embed in a payload, or null when the collection
  /// is not opted in / no annotation exists. This is the only
  /// export path, and it re-checks opt-in + gate every call.
  Future<Map<String, dynamic>?> exportWire(
    String collection,
    String itemKey,
  ) async {
    _requireCollection(collection);
    _requireItemKey(itemKey);
    await _guardIdentity();
    if (!isOptedIn(collection)) return null;
    final current = _read(collection, itemKey);
    return current == null || current.isEmpty ? null : current.toWire();
  }

  /// Merges a remote annotation (from a pulled payload) into the
  /// local bucket, field by field. Refused entirely when the
  /// collection is not opted in or the gate blocks: opting out
  /// means remote notes are neither imported nor displayed.
  /// Returns the merged annotation, or null when refused/absent.
  Future<PersonalAnnotation?> mergeRemote(
    String collection,
    String itemKey,
    PersonalAnnotation? remote,
  ) async {
    _requireCollection(collection);
    _requireItemKey(itemKey);
    await _guardIdentity();
    if (remote == null || !isOptedIn(collection)) return null;
    final existing = _read(collection, itemKey);
    if (existing == null &&
        _countAnnotations(collection) >= _maxAnnotations) {
      return null;
    }
    final merged = mergePersonalAnnotations(existing, remote);
    if (merged.isEmpty) return null;
    if (merged == existing) return existing;
    await _boxForWrite.put(
      _annotationKey(collection, itemKey),
      _encodeStored(collection, merged),
    );
    return merged;
  }

  /// Drops one profile's bucket for [owner] (profile deletion).
  /// Attribution comes from the stored wrapper, so hashed keys
  /// purge exactly and other profiles are untouched.
  Future<void> purgeProfile(String owner, String profileId) async {
    await init();
    final box = _boxForWrite;
    final optPrefix = _bucketPrefix('opt', owner, profileId);
    for (final key in box.keys.toList()) {
      if (key is! String) continue;
      if (key.startsWith(optPrefix)) {
        await box.delete(key);
        continue;
      }
      if (key.startsWith('pa1:ann:') || key.startsWith('pa1h:ann:')) {
        final stored = _decodeStored(box.get(key));
        if (stored != null &&
            stored['u'] == owner &&
            stored['p'] == profileId) {
          await box.delete(key);
        }
      }
    }
  }

  /// Drops every bucket of one account (logout / account switch).
  Future<void> purgeAccount(String owner) async {
    await init();
    if (owner.isEmpty) return;
    final box = _boxForWrite;
    final optPrefix = 'pa1:opt:${_segment(owner)}:';
    for (final key in box.keys.toList()) {
      if (key is! String) continue;
      if (key.startsWith(optPrefix)) {
        await box.delete(key);
        continue;
      }
      if (key.startsWith('pa1:ann:') || key.startsWith('pa1h:ann:')) {
        final stored = _decodeStored(box.get(key));
        if (stored != null && stored['u'] == owner) {
          await box.delete(key);
        }
      }
    }
    final last = box.get('pa1:last_identity');
    if (last is String && last.split('|').first == owner) {
      await box.delete('pa1:last_identity');
    }
  }
}

