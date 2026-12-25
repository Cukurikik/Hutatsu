import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

import 'sync_engine.dart';
import 'sync_rows.dart';
import 'sync_types.dart';

/// Cross-device Detail handoff (phone <-> TV) over the existing C5
/// sync engine. No new backend and no new collection: the C3 RPC
/// allowlists a fixed set of collections, and `categories` is the
/// one collection whose readers already discriminate rows by a
/// `_kind` payload field (category vs assignment), so a third kind
/// rides it without any other reader ever seeing a handoff row as
/// a category. A dedicated collection would need a server RPC
/// change; that is recorded as a caveat, not silently assumed.
///
/// One handoff item per profile. Two devices publishing from the
/// same base version therefore meet the engine's explicit-conflict
/// path: neither overwrites the other silently, and the offer UI
/// asks the viewer which side to keep.
///
/// Payload is minimal by construction (whitelist in [toPayload]):
/// title identity, the selected episode/chapter identity, tab,
/// season, sub/dub category and a scroll fraction. Never a stream
/// URL, credential, token or raw history. The item URL is the
/// Detail page identity other synced rows (my-list/history)
/// already carry; credential-bearing URLs are refused.
const String kDetailHandoffKind = 'detail_handoff';
const String kDetailHandoffCollection = 'categories';

/// A handoff older than this is stale browsing, not a resume
/// offer; it is hidden (not deleted — the publishing device may
/// still refresh it).
const Duration kDetailHandoffMaxAge = Duration(days: 7);

/// Small tolerance for a publishing device whose clock runs
/// slightly ahead of the receiving device: a handoff stamped a
/// few minutes in the future is still a current position, not
/// a forged one. Beyond this it is not offered.
const Duration kDetailHandoffClockSkew = Duration(minutes: 5);

enum DetailHandoffOrigin { phone, tv }

class DetailHandoff {
  const DetailHandoff({
    required this.profileId,
    required this.sourceId,
    required this.itemId,
    required this.itemUrl,
    required this.title,
    required this.type,
    required this.isAdult,
    required this.episodeId,
    required this.episodeNumber,
    required this.season,
    required this.category,
    required this.tab,
    required this.scrollFraction,
    required this.originDeviceId,
    required this.origin,
    required this.updatedAtMs,
  });

  /// Null = default profile, spelled by absence in the payload
  /// exactly like every other synced row.
  final String? profileId;
  final String sourceId;
  final String itemId;
  final String itemUrl;
  final String title;

  /// ProviderType name: anime / movie / manga / novel.
  final String type;
  final bool isAdult;
  final String? episodeId;
  final double? episodeNumber;
  final int season;

  /// 'sub' | 'dub'.
  final String category;

  /// Detail tab 0..2 (Overview / Episodes|Chapters / Comments on
  /// phone; the TV section index is mapped onto the same range).
  final int tab;
  final double scrollFraction;
  final String originDeviceId;
  final DetailHandoffOrigin origin;
  final int updatedAtMs;

  String get syncItemId => detailHandoffItemId(profileId);

  Map<String, dynamic> toPayload() => {
    '_kind': kDetailHandoffKind,
    'v': 1,
    if (profileId != null) 'profile_id': profileId,
    'source_id': sourceId,
    'item_id': itemId,
    'item_url': itemUrl,
    'title': title,
    'type': type,
    'is_adult': isAdult,
    if (episodeId != null) 'episode_id': episodeId,
    if (episodeNumber != null) 'episode_number': episodeNumber,
    'season': season,
    'category': category,
    'tab': tab,
    'scroll_fraction': scrollFraction,
    'origin_device_id': originDeviceId,
    'origin': origin.name,
    'updated_at_ms': updatedAtMs,
  };

  /// Strict parse: anything malformed, oversized or carrying a
  /// credential-looking URL is not a handoff at all (null), never
  /// a partially trusted one.
  static DetailHandoff? fromPayload(Object? raw) {
    if (raw is! Map) return null;
    if (raw['_kind'] != kDetailHandoffKind || raw['v'] != 1) return null;
    String? capped(Object? v, int max) =>
        v is String && v.isNotEmpty && v.length <= max ? v : null;
    final sourceId = capped(raw['source_id'], 256);
    final itemId = capped(raw['item_id'], 512);
    final itemUrl = capped(raw['item_url'], 2048);
    final title = capped(raw['title'], 300);
    final type = raw['type'];
    final originDeviceId = capped(raw['origin_device_id'], 128);
    final updatedAtMs = raw['updated_at_ms'];
    if (sourceId == null ||
        itemId == null ||
        itemUrl == null ||
        title == null ||
        originDeviceId == null ||
        updatedAtMs is! num ||
        !updatedAtMs.isFinite ||
        updatedAtMs <= 0) {
      return null;
    }
    if (type is! String ||
        !const {'anime', 'movie', 'manga', 'novel'}.contains(type)) {
      return null;
    }
    if (!isSafeHandoffItemUrl(itemUrl)) return null;
    if (_hasBidiOrControl(title)) return null;
    final profileRaw = raw['profile_id'];
    if (profileRaw != null && capped(profileRaw, 128) == null) return null;
    final episodeRaw = raw['episode_id'];
    if (episodeRaw != null && capped(episodeRaw, 512) == null) return null;
    final numberRaw = raw['episode_number'];
    if (numberRaw != null &&
        (numberRaw is! num || !numberRaw.isFinite || numberRaw < 0)) {
      return null;
    }
    final seasonRaw = raw['season'];
    final tabRaw = raw['tab'];
    final scrollRaw = raw['scroll_fraction'];
    final category = raw['category'];
    final origin = raw['origin'];
    return DetailHandoff(
      profileId: profileRaw as String?,
      sourceId: sourceId,
      itemId: itemId,
      itemUrl: itemUrl,
      title: title,
      type: type,
      // Only an explicit false is "not adult"; a missing/garbled
      // flag is treated as adult so the offer stays fail-closed.
      isAdult: raw['is_adult'] != false,
      episodeId: episodeRaw as String?,
      episodeNumber: (numberRaw as num?)?.toDouble(),
      // Non-finite season/tab are garbled like a non-num (default),
      // never a toInt() throw out of this strict parse.
      season: seasonRaw is num && seasonRaw.isFinite
          ? seasonRaw.toInt().clamp(1, 999)
          : 1,
      category: category == 'dub' ? 'dub' : 'sub',
      tab: tabRaw is num && tabRaw.isFinite ? tabRaw.toInt().clamp(0, 2) : 0,
      scrollFraction: scrollRaw is num && scrollRaw.isFinite
          ? scrollRaw.toDouble().clamp(0.0, 1.0)
          : 0,
      originDeviceId: originDeviceId,
      origin: origin == 'tv'
          ? DetailHandoffOrigin.tv
          : DetailHandoffOrigin.phone,
      updatedAtMs: updatedAtMs.toInt(),
    );
  }
}

bool _hasBidiOrControl(String s) {
  for (final unit in s.codeUnits) {
    if (unit < 0x20 || unit == 0x7f) return true;
    // Bidi controls / isolates and zero-width marks that can
    // disguise a title in the offer banner.
    if ((unit >= 0x202a && unit <= 0x202e) ||
        (unit >= 0x2066 && unit <= 0x2069) ||
        unit == 0x200b ||
        unit == 0xfeff) {
      return true;
    }
  }
  return false;
}

/// Detail-page identity URLs only: http(s) source pages and the
/// catalogue id schemes. Userinfo, fragments, stream playlist /
/// manifest addresses and credential-like query keys are refused
/// so a handoff can never smuggle a token or a signed (or plain)
/// stream address to the other device.
bool isSafeHandoffItemUrl(String url) {
  if (url.isEmpty || url.length > 2048 || url.trim() != url) return false;
  if (_hasBidiOrControl(url)) return false;
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  if (uri.userInfo.isNotEmpty || uri.hasFragment) return false;
  const schemes = {'http', 'https', 'zm', 'mal', 'al', 'tmdb', 'simkl', 'wp'};
  if (!schemes.contains(uri.scheme)) return false;
  if ((uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isEmpty) {
    return false;
  }
  // A playlist/manifest is a stream address, never a Detail
  // identity — refused even bare, with no query at all, and
  // also when hidden in a query value or behind ';' path
  // parameters / repeated percent-encoding.
  final streamExt = RegExp(r'\.(m3u8|mpd)(?![a-z0-9])');
  if (streamExt.hasMatch(_decodedLower(uri.path))) return false;
  for (final value in uri.queryParameters.values) {
    if (streamExt.hasMatch(_decodedLower(value))) return false;
  }
  for (final k in uri.queryParameters.keys) {
    if (_isCredentialQueryKey(k)) return false;
  }
  // Uri does not split ';'-separated parameters; a credential
  // key hiding behind one is still a credential key.
  if (uri.query.contains(';')) {
    for (final part in uri.query.split(';')) {
      if (_isCredentialQueryKey(part.split('=').first)) return false;
    }
  }
  return true;
}

/// Credential/signed-URL query keys, matched on a compacted key
/// (lowercase, separators stripped) so spelling variants —
/// `access-token`, `accessToken`, `X-Amz-Signature`,
/// `session_id` — cannot slip past an exact-match list.
/// Fragments are chosen so ordinary Detail parameters such as
/// `author` or `season` stay allowed.
/// Lowercase with bounded repeated percent-decoding, so a
/// double-encoded spelling cannot hide from the checks above.
String _decodedLower(String raw) {
  var value = raw.toLowerCase();
  for (var i = 0; i < 3 && value.contains('%'); i++) {
    try {
      final decoded = Uri.decodeComponent(value);
      if (decoded == value) break;
      value = decoded.toLowerCase();
    } on ArgumentError {
      break;
    }
  }
  return value;
}

bool _isCredentialQueryKey(String rawKey) {
  final key = _decodedLower(rawKey);
  final compact = key.replaceAll(RegExp(r'[^a-z0-9]'), '');
  if (compact.isEmpty) return false;
  const exactKeys = {
    'auth',
    'authcode',
    'authkey',
    'authorization',
    'bearer',
    'cookie',
    'csrf',
    'expires',
    'expiry',
    'googleaccessid',
    'hash',
    'jwt',
    'key',
    'keypairid',
    'policy',
    'privatekey',
    'pwd',
    'seckey',
    'sid',
    'sig',
    'signed',
    'signingkey',
    'xsrf',
  };
  if (exactKeys.contains(compact)) return true;
  // Signed-URL parameter families: every X-Amz-* / X-Goog-*
  // parameter only appears on a presigned address.
  if (compact.startsWith('xamz') || compact.startsWith('xgoog')) {
    return true;
  }
  if (compact.startsWith('jwt') ||
      compact.startsWith('policy') ||
      compact.startsWith('hdn')) {
    return true;
  }
  const fragments = [
    'accesskey',
    'apikey',
    'credential',
    'oauth',
    'passwd',
    'password',
    'secret',
    'session',
    'sessid',
    'signature',
    'token',
  ];
  return fragments.any(compact.contains);
}

String detailHandoffItemId(String? profileId) =>
    syncItemId(['detail_handoff', profileId ?? '']);

/// Gate snapshot for the handoff layer, read fresh on every
/// publish/fetch. The engine re-checks its own gate (signed-in,
/// identity loaded, incognito, guest) at enqueue/push/pull;
/// this layer adds the profile match so a handoff fetched
/// before a profile switch can never render under the new
/// profile. Age gate deleted by owner order: no age leg
/// here; identity/incognito/guest stay fail-closed.
class DetailHandoffGate {
  const DetailHandoffGate({
    required this.profileId,
    required this.identityLoaded,
    required this.incognito,
    required this.isGuest,
  });

  /// Active profile id, null for the default profile.
  final String? profileId;
  final bool identityLoaded;
  final bool incognito;
  final bool isGuest;

  bool get closed => !identityLoaded || incognito || isGuest;

  /// May this gate publish [handoff] / be offered [handoff]?
  /// Adult titles additionally require a loaded identity
  /// (already implied by [closed]); the explicit check keeps the
  /// rule visible if the gate ever loosens.
  bool allows(DetailHandoff handoff) =>
      !closed &&
      handoff.profileId == profileId &&
      (!handoff.isAdult || identityLoaded);
}

sealed class DetailHandoffOffer {
  const DetailHandoffOffer();
}

/// Nothing to offer: gate closed, no handoff, own device, stale,
/// dismissed, malformed, or sync unavailable. The UI renders
/// nothing — never a guessed or partial offer.
class DetailHandoffNone extends DetailHandoffOffer {
  const DetailHandoffNone();
}

class DetailHandoffAvailable extends DetailHandoffOffer {
  const DetailHandoffAvailable(this.handoff);
  final DetailHandoff handoff;
}

/// Both devices published from the same base. [local] is this
/// device's side, [server] the other device's; either may be
/// null when that side was a delete or unparseable. Resolution
/// is explicit only.
class DetailHandoffConflict extends DetailHandoffOffer {
  const DetailHandoffConflict({required this.local, required this.server});
  final DetailHandoff? local;
  final DetailHandoff? server;
}

/// Local dismissal memory: dismissing an offer on this device
/// must not delete the handoff for the other device, so the
/// dismissed identity (profile + origin + updated_at) is kept
/// locally only.
abstract interface class DetailHandoffDismissals {
  Future<bool> isDismissed(DetailHandoff handoff);
  Future<void> dismiss(DetailHandoff handoff);
}

String _dismissalKey(DetailHandoff h) =>
    '${h.profileId ?? ''}|${h.originDeviceId}|${h.updatedAtMs}';

/// Fail-closed view of the dismissal box (siklus191).
/// When the box is already open with a foreign value type,
/// dismissals read as not dismissed and writes are
/// zero-write, so a damaged or foreign box degrades to
/// showing the offer again instead of throwing. A stored
/// non-bool value is corruption and also reads as not
/// dismissed; the next explicit dismiss overwrites it.
class _DismissalBox {
  const _DismissalBox(this._raw);
  final Box _raw;
  static _DismissalBox of<E>(Box<E> box) => _DismissalBox(box);
  dynamic get(dynamic key) => _raw.get(key);
  Future<void> put(dynamic key, dynamic value) => _raw.put(key, value);
}

class HiveDetailHandoffDismissals implements DetailHandoffDismissals {
  static const String boxName = 'detail_handoff_local';

  /// Whitelist adapter: only a box opened as dynamic/Object?/Object is
  /// touched. A foreign-typed box yields null, so reads fail closed to
  /// not-dismissed and writes are skipped without reopening or mutating
  /// the foreign box. `Hive.box` plain (dynamic) throws on
  /// Object?/Object/foreign.
  Future<_DismissalBox?> _boxOrNull() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final open in <_DismissalBox Function()>[
      () => _DismissalBox.of(Hive.box<dynamic>(boxName)),
      () => _DismissalBox.of(Hive.box<Object?>(boxName)),
      () => _DismissalBox.of(Hive.box<Object>(boxName)),
    ]) {
      try {
        return open();
      } catch (_) {
        // Wrong box type; try the next whitelisted type.
      }
    }
    return null;
  }

  @override
  Future<bool> isDismissed(DetailHandoff handoff) async =>
      (await _boxOrNull())?.get(_dismissalKey(handoff)) == true;

  @override
  Future<void> dismiss(DetailHandoff handoff) async {
    final box = await _boxOrNull();
    if (box == null) return;
    try {
      await box.put(_dismissalKey(handoff), true);
    } catch (_) {
      // Dismissal memory is local-only and optional; never abort.
    }
  }
}

class MemoryDetailHandoffDismissals implements DetailHandoffDismissals {
  final Set<String> _keys = {};
  @override
  Future<bool> isDismissed(DetailHandoff handoff) async =>
      _keys.contains(_dismissalKey(handoff));
  @override
  Future<void> dismiss(DetailHandoff handoff) async =>
      _keys.add(_dismissalKey(handoff));
}

class DetailHandoffService {
  DetailHandoffService({
    SyncEngine? engine,
    required DetailHandoffGate Function() gate,
    required Future<String> Function() deviceId,
    DetailHandoffDismissals? dismissals,
    DateTime Function()? now,
  }) : _engine = engine,
       _gate = gate,
       _deviceId = deviceId,
       _dismissals = dismissals ?? HiveDetailHandoffDismissals(),
       _now = now ?? DateTime.now;

  final SyncEngine? _engine;
  final DetailHandoffGate Function() _gate;
  final Future<String> Function() _deviceId;
  final DetailHandoffDismissals _dismissals;
  final DateTime Function() _now;

  SyncEngine get _sync => requireSyncEngine(_engine);

  /// Publishes the current Detail position. Fail-closed: a
  /// closed gate, a profile mismatch or an unsafe payload
  /// publishes nothing and throws nothing into the UI (browsing
  /// must never break because handoff could not sync). Returns
  /// whether the mutation was queued.
  Future<bool> publish(DetailHandoff handoff) async {
    if (!_gate().allows(handoff)) return false;
    if (!isSafeHandoffItemUrl(handoff.itemUrl)) return false;
    try {
      await _sync.enqueueUpsert(
        collection: kDetailHandoffCollection,
        itemId: handoff.syncItemId,
        payload: handoff.toPayload(),
      );
      return true;
    } on SyncException {
      return false;
    }
  }

  /// Fetches the offer for the active profile after a sync run.
  /// Any gate block or sync failure is [DetailHandoffNone]:
  /// a stale mirror is never presented as the other device's
  /// current position.
  Future<DetailHandoffOffer> fetchOffer() async {
    final gate = _gate();
    if (gate.closed) return const DetailHandoffNone();
    final SyncEngine engine;
    try {
      engine = _sync;
    } on SyncException {
      return const DetailHandoffNone();
    }
    final result = await engine.syncNow();
    if (result.errorCode != null && result.errorCode != 'lease_held') {
      return const DetailHandoffNone();
    }
    // Re-gate after the network: a profile switch or incognito
    // toggle mid-fetch closes the offer.
    final gateAfter = _gate();
    if (gateAfter.closed || gateAfter.profileId != gate.profileId) {
      return const DetailHandoffNone();
    }
    final itemId = detailHandoffItemId(gate.profileId);
    for (final conflict in await engine.conflicts()) {
      if (conflict.collection == kDetailHandoffCollection &&
          conflict.itemId == itemId) {
        final local = DetailHandoff.fromPayload(conflict.localPayload);
        final server = DetailHandoff.fromPayload(conflict.serverPayload);
        // A conflict whose sides do not belong to this profile
        // is not ours to resolve or reveal.
        if ((local != null && !gateAfter.allows(local)) ||
            (server != null && !gateAfter.allows(server))) {
          return const DetailHandoffNone();
        }
        return DetailHandoffConflict(local: local, server: server);
      }
    }
    final List<SyncEffectiveItem> items;
    try {
      items = await engine.effectiveItems(kDetailHandoffCollection);
    } on SyncException {
      return const DetailHandoffNone();
    }
    for (final item in items) {
      if (item.itemId != itemId || item.deleted || item.payload == null) {
        continue;
      }
      final handoff = DetailHandoff.fromPayload(item.payload);
      if (handoff == null || !gateAfter.allows(handoff)) {
        return const DetailHandoffNone();
      }
      if (handoff.originDeviceId == await _deviceId()) {
        return const DetailHandoffNone();
      }
      final ageMs = _now().millisecondsSinceEpoch - handoff.updatedAtMs;
      if (ageMs < -kDetailHandoffClockSkew.inMilliseconds ||
          ageMs > kDetailHandoffMaxAge.inMilliseconds) {
        return const DetailHandoffNone();
      }
      if (await _dismissals.isDismissed(handoff)) {
        return const DetailHandoffNone();
      }
      return DetailHandoffAvailable(handoff);
    }
    return const DetailHandoffNone();
  }

  Future<void> dismiss(DetailHandoff handoff) =>
      _dismissals.dismiss(handoff);

  /// Re-gate at the moment the viewer taps Open: the gate may
  /// have closed (incognito, guest, profile switch) since
  /// the offer rendered, and a stale banner must never navigate.
  bool allowsNow(DetailHandoff handoff) => _gate().allows(handoff);

  /// Explicit conflict resolution, re-gated: keep this device's
  /// side (re-queued over the server version by the engine) or
  /// keep the other device's side (local side dropped).
  Future<bool> resolveConflict({required bool keepLocal}) async {
    final gate = _gate();
    if (gate.closed) return false;
    try {
      final itemId = detailHandoffItemId(gate.profileId);
      if (keepLocal) {
        await _sync.resolveConflictKeepLocal(
          kDetailHandoffCollection,
          itemId,
        );
      } else {
        await _sync.resolveConflictKeepServer(
          kDetailHandoffCollection,
          itemId,
        );
      }
      return true;
    } on SyncException {
      return false;
    }
  }
}
