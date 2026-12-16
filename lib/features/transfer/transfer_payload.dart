import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/collections/dedupe.dart';
import '../../core/collections/reconcile_order.dart';
import '../../core/collections/stable_sort.dart';
import '../../core/hive/hive_key.dart';
import '../../core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'transfer_protocol.dart';

/// Payload construction, receiver-side validation, and the pure merge
/// plan for LAN device transfer.
///
/// Scope of v1, stated honestly in the UI: the selected profile's
/// library/history/reading rows, the profile definition itself
/// (without any PIN or hash — a transferred profile arrives unlocked
/// and the receiver may lock it locally), and an explicit per-key
/// allowlist of harmless settings. Extension/source bundles are NOT
/// in v1: repo URLs from a peer are a supply-chain decision, so
/// sources stay a separate, deliberate install on the new device.
/// Credentials of every kind are excluded by construction (allowlist
/// building) and refused on receipt (forbidden-field scan), so a
/// crafted payload cannot smuggle tokens into the receiver either.
const int transferPayloadVersion = 1;
const String transferPayloadKind = 'hutatsu-transfer';

/// Caps that keep a hostile or broken peer from exhausting the
/// receiver: rows per collection, total rows, string length, and
/// JSON nesting depth.
const int transferMaxRowsPerCollection = 50000;
const int transferMaxTotalRows = 100000;
const int transferMaxStringLength = 16384;
const int transferMaxDepth = 12;

/// Settings that may move, per box and per key. Anything not listed —
/// incognito (`privacy_prefs`), domain overrides, DNS, external
/// player package, extension auto-update, source order, profile
/// definitions via settings — never leaves the sender and is dropped
/// (and counted) if a crafted payload contains it.
const Map<String, Set<String>> transferSettingsAllowlist = {
  'playback_prefs': {
    'defaultQuality',
    'defaultCategory',
    'autoplayNext',
    'autoplayTrailer',
    'trailerHd',
    'defaultSpeed',
    'seekSeconds',
    'tvSeekSeconds',
    'seekButtons',
    'keepScreenOn',
    'playerOrientation',
    'portraitVideoEdgeToEdge',
    'inAppMiniPlayer',
    'autoPip',
    'autoResume',
    'askOnJump',
    'autoAddToMyList',
    'closeConfirmation',
    'gestureControls',
    'swipeSeek',
  },
  'theme_prefs': {
    'accent',
    'amoled',
    'materialYou',
    'adaptiveColour',
    'titleLogo',
    'backgroundColour',
  },
  'locale_prefs': {'locale'},
  'reader_prefs': {
    'fontSize',
    'lineHeight',
    'theme',
    'marginWidth',
    'direction',
    'paperPageTurn',
    'background',
    'showPageNumber',
    'keepScreenOn',
    'fullscreen',
    'volumeKeyPaging',
    'invertVolumeKeys',
    'overscrollChapter',
    'letterSpacing',
    'wordSpacing',
    'autoWebtoon',
    'novelBgOpacity',
    'autoScrollSpeedScale',
    'preloadCount',
    'readingMode',
    'fitMode',
    'mangaBackground',
    'doublePageLandscape',
    'cropBorders',
    'webtoonPageGap',
    'colorFilter',
    'customColorFilter',
    'customFilterColor',
    'customFilterBlend',
    'brightness',
    'orientation',
    'fontFamily',
    'textAlignJustify',
    'paragraphSpacing',
    'novelPaginated',
    'novelPaperPageTurn',
    'textDirection',
  },
  'nav_prefs': {'tabs', 'start', 'keepDockExpanded', 'style'},
  'ui_prefs': {'listAnimStyle'},
  'search_view_prefs': {'layout', 'sort'},
};

/// Profile fields that may move. No PIN, hash, recovery code, or lock
/// state exists in this list, by design.
const Set<String> transferProfileFields = {
  'id',
  'name',
  'bio',
  'avatar',
  'isKids',
  'photoUrl',
  'coverUrl',
  'accentColor',
  'materialYou',
  'amoled',
};

/// Normalized (lowercase, `_`/`-` removed) key names that must never
/// appear anywhere in a transfer payload, at any depth.
const Set<String> transferForbiddenKeys = {
  'accesstoken',
  'refreshtoken',
  'idtoken',
  'session',
  'supabasesession',
  'authcache',
  'authorization',
  'bearer',
  'cookie',
  'cookies',
  'setcookie',
  'password',
  'passwd',
  'pin',
  'pinhash',
  'recoverycode',
  'secret',
  'qrsecret',
  'pairpin',
  'clienttoken',
  'rememberedtoken',
  'privatekey',
  'apikey',
  'clientsecret',
  'userconfig',
  'providersettings',
  'discord',
  'downloadprefs',
  'trustpin',
  'fcmtoken',
  'pushtoken',
  'deviceid',
};

String _normalizeKey(String key) =>
    key.toLowerCase().replaceAll('_', '').replaceAll('-', '');

/// Recursive forbidden-field scan used by tests (bait stores) and by
/// receiver validation. Returns the offending normalized keys found.
Set<String> scanForbiddenTransferKeys(Object? node, [int depth = 0]) {
  final found = <String>{};
  if (depth > transferMaxDepth) return found;
  if (node is Map) {
    for (final entry in node.entries) {
      final key = _normalizeKey('${entry.key}');
      if (transferForbiddenKeys.contains(key)) found.add(key);
      found.addAll(scanForbiddenTransferKeys(entry.value, depth + 1));
    }
  } else if (node is List) {
    for (final item in node) {
      found.addAll(scanForbiddenTransferKeys(item, depth + 1));
    }
  }
  return found;
}


/// Typed field specification for one allowlisted row/settings field.
/// Wrong-typed values are dropped; numeric values are clamped into
/// [min]..[max]; strings longer than [maxLength] are dropped (profile
/// bio is the one truncation, in [_cleanProfile]).
enum _FieldKind { string, url, integer, number, boolean, stringList, timestamp }

class _Spec {
  const _Spec(
    this.kind, {
    this.min,
    this.max,
    this.maxLength = 2048,
    this.dropBelowMin = false,
  });
  final _FieldKind kind;
  final num? min;
  final num? max;
  final int maxLength;

  /// Tracker ids below 1 are not ids at all and drop; ordinary
  /// numeric settings/rows clamp up to their minimum instead.
  final bool dropBelowMin;
}

const _idStr = _Spec(_FieldKind.string, maxLength: 1024);
const _shortStr = _Spec(_FieldKind.string, maxLength: 64);
const _titleStr = _Spec(_FieldKind.string, maxLength: 512);
const _url = _Spec(_FieldKind.url, maxLength: 4096);
const _bool = _Spec(_FieldKind.boolean);
const _count = _Spec(_FieldKind.integer, min: 0, max: 100000);
const _pos = _Spec(_FieldKind.integer, min: 0, max: 10000000);
const _trackerId = _Spec(
  _FieldKind.integer,
  min: 1,
  max: 2147483647,
  dropBelowMin: true,
);
const _stamp = _Spec(_FieldKind.timestamp);

/// Row fields that may move, per collection — an allowlist, never a
/// denylist. Anything else a sender's store contains (tracker tokens,
/// `headers`/`coverHeaders`, repo or stream URLs, credentials under
/// any name) is excluded at build, dropped again on receipt, and
/// cleaned a third time when the plan computes writes, so bait fields
/// are zero bytes in the payload and zero bytes in any Hive write.
/// `coverHeaders` is deliberately absent: it can carry API keys, and a
/// cover that needed it simply falls back on the new device.
/// WatchStatus names a list-status row may carry (mirrors
/// `WatchStatus` in core/models/watch_status.dart).
const Set<String> _allowedListStatuses = {
  'planning',
  'watching',
  'completed',
  'paused',
  'dropped',
};

const Map<String, Map<String, _Spec>> _rowSpecs = {
  'myList': {
    'id': _idStr,
    'title': _titleStr,
    'englishTitle': _titleStr,
    'cover': _url,
    'banner': _url,
    'url': _url,
    'type': _shortStr,
    'sourceId': _idStr,
    'dubBadge': _shortStr,
    'subCount': _count,
    'dubCount': _count,
    'malId': _trackerId,
    'anilistId': _trackerId,
    'tmdbId': _trackerId,
    'tmdbIsTv': _bool,
    'imdbId': _shortStr,
    'savedFrom': _shortStr,
    'savedAtMs': _stamp,
    'genres': _Spec(_FieldKind.stringList, maxLength: 64),
    'status': _shortStr,
    'score': _Spec(_FieldKind.integer, min: 0, max: 100),
    'isAdult': _bool,
  },
  'history': {
    'sourceId': _idStr,
    'showId': _idStr,
    'showTitle': _titleStr,
    'cover': _url,
    'thumbnail': _url,
    'showUrl': _url,
    'category': _shortStr,
    'episodeId': _idStr,
    'episodeNumber': _Spec(_FieldKind.number, min: 0, max: 100000),
    'episodeUrl': _url,
    'positionMs': _Spec(_FieldKind.integer, min: 0, max: 604800000),
    'durationMs': _Spec(_FieldKind.integer, min: 0, max: 604800000),
    'updatedAt': _stamp,
    'malId': _trackerId,
    'isAdult': _bool,
  },
  'readHistory': {
    'sourceId': _idStr,
    'showId': _idStr,
    'showUrl': _url,
    'title': _titleStr,
    'cover': _url,
    'chapterId': _idStr,
    'chapterNumber': _Spec(_FieldKind.number, min: 0, max: 100000),
    'chapterUrl': _url,
    'pos': _pos,
    'total': _pos,
    'updatedMs': _stamp,
    'type': _shortStr,
    'isAdult': _bool,
  },
  'readPositions': {
    'key': _idStr,
    'pos': _pos,
    'total': _pos,
    'read': _bool,
    'sentenceIndex': _pos,
    'isAdult': _bool,
  },
  'listStatus': {'key': _idStr, 'status': _shortStr, 'isAdult': _bool},
};

/// Public view of the row allowlist (field names per collection), so
/// tests and diagnostics can pin exactly what may move.
Map<String, Set<String>> get transferRowAllowlist => {
  for (final entry in _rowSpecs.entries) entry.key: entry.value.keys.toSet(),
};

/// Hosts a transferred row must never point the receiver at: its
/// own loopback/LAN services. A cover or show URL naming an
/// internal host would make this device fetch from the home
/// network (or itself) on a peer's say-so.
bool _isInternalIpv4(int addr) {
  final a = (addr >> 24) & 0xff;
  final b = (addr >> 16) & 0xff;
  return a == 0 ||
      a == 10 ||
      a == 127 ||
      (a == 100 && b >= 64 && b <= 127) ||
      (a == 169 && b == 254) ||
      (a == 172 && b >= 16 && b <= 31) ||
      (a == 192 && b == 0) ||
      (a == 192 && b == 168) ||
      (a == 198 && (b == 18 || b == 19)) ||
      a >= 224;
}

/// Parses one inet_aton-style numeric part: `0x` hex, leading-`0`
/// octal, otherwise decimal. Null when not a clean number.
int? _atonPart(String part) {
  if (part.isEmpty) return null;
  if (part.startsWith('0x')) {
    final digits = part.substring(2);
    if (digits.isEmpty || digits.contains(RegExp(r'[^0-9a-f]'))) return null;
    return int.tryParse(digits, radix: 16);
  }
  if (part.contains(RegExp(r'[^0-9]'))) return null;
  if (part.length > 1 && part.startsWith('0')) {
    if (part.contains(RegExp(r'[89]'))) return null;
    return int.tryParse(part, radix: 8);
  }
  return int.tryParse(part);
}

/// The IPv4 address [host] names in any inet_aton form (dotted
/// quad, short `127.1`, single decimal/octal/hex integer), or null
/// when [host] is not a numeric address at all. A numeric-looking
/// host that does not parse cleanly returns -1: resolvers disagree
/// on those, so they are refused rather than guessed at.
int? _numericIpv4(String host) {
  final parts = host.split('.');
  if (parts.length > 4) return null;
  final values = <int>[];
  for (final part in parts) {
    final value = _atonPart(part);
    if (value == null) {
      // All-numeric/hex labels that failed to parse (e.g. `08.1`,
      // `999.1.1.1` handled below) are ambiguous, not hostnames.
      final numericish = parts.every(
        (p) => p.isNotEmpty && !p.contains(RegExp(r'[^0-9a-fx]')),
      );
      return numericish ? -1 : null;
    }
    values.add(value);
  }
  // inet_aton: the last part fills the remaining bytes.
  for (var i = 0; i < values.length - 1; i++) {
    if (values[i] > 255) return -1;
  }
  final lastBits = 8 * (5 - values.length);
  if (values.last >= (1 << lastBits)) return -1;
  var addr = values.last;
  for (var i = 0; i < values.length - 1; i++) {
    addr |= values[i] << (24 - 8 * i);
  }
  return addr;
}

/// Expands an IPv6 literal to its eight 16-bit groups, or null
/// when it does not parse. Handles `::` compression and a dotted
/// IPv4 tail.
List<int>? _ipv6Groups(String host) {
  var text = host;
  final zone = text.indexOf('%');
  if (zone >= 0) text = text.substring(0, zone);
  if (text.contains('.')) {
    final dot = text.lastIndexOf(':');
    if (dot < 0) return null;
    final v4 = _numericIpv4(text.substring(dot + 1));
    if (v4 == null || v4 < 0) return null;
    text =
        '${text.substring(0, dot + 1)}'
        '${(v4 >> 16).toRadixString(16)}:${(v4 & 0xffff).toRadixString(16)}';
  }
  final halves = text.split('::');
  if (halves.length > 2) return null;
  List<int>? parseSide(String side) {
    if (side.isEmpty) return const [];
    final groups = <int>[];
    for (final part in side.split(':')) {
      if (part.isEmpty ||
          part.length > 4 ||
          part.contains(RegExp(r'[^0-9a-f]'))) {
        return null;
      }
      groups.add(int.parse(part, radix: 16));
    }
    return groups;
  }

  final head = parseSide(halves[0]);
  if (head == null) return null;
  if (halves.length == 1) return head.length == 8 ? head : null;
  final tail = parseSide(halves[1]);
  if (tail == null || head.length + tail.length >= 8) return null;
  return [
    ...head,
    for (var i = head.length + tail.length; i < 8; i++) 0,
    ...tail,
  ];
}

bool _isInternalHost(String host) {
  var h = host.toLowerCase();
  while (h.endsWith('.')) {
    h = h.substring(0, h.length - 1);
  }
  if (h == 'localhost' ||
      h.endsWith('.localhost') ||
      h.endsWith('.local') ||
      h.endsWith('.internal') ||
      h.endsWith('.home.arpa')) {
    return true;
  }
  if (h.contains(':')) {
    final groups = _ipv6Groups(h);
    if (groups == null) return true;
    bool prefix(List<int> head) {
      for (var i = 0; i < head.length; i++) {
        if (groups[i] != head[i]) return false;
      }
      return true;
    }

    final embedded = (groups[6] << 16) | groups[7];
    return prefix(const [0, 0, 0, 0, 0, 0, 0, 0]) ||
        prefix(const [0, 0, 0, 0, 0, 0, 0, 1]) ||
        // IPv4-mapped / IPv4-compatible: judge the embedded IPv4.
        (prefix(const [0, 0, 0, 0, 0, 0xffff]) && _isInternalIpv4(embedded)) ||
        (prefix(const [0, 0, 0, 0, 0, 0]) && _isInternalIpv4(embedded)) ||
        // 6to4 embeds the IPv4 in groups 1-2.
        (groups[0] == 0x2002 &&
            _isInternalIpv4((groups[1] << 16) | groups[2])) ||
        (groups[0] & 0xffc0) == 0xfe80 || // fe80::/10 link-local
        (groups[0] & 0xfe00) == 0xfc00 || // fc00::/7 unique-local
        (groups[0] & 0xff00) == 0xff00 || // multicast
        prefix(const [0x2001, 0x0db8]); // documentation
  }
  final numeric = _numericIpv4(h);
  if (numeric != null) return numeric < 0 || _isInternalIpv4(numeric);
  return false;
}

bool _safeUrl(Object? value, {bool allowZm = true}) {
  if (value is! String || value.isEmpty || value.length > 4096) return false;
  if (value.contains(RegExp(r'[\s\x00-\x1f\x7f]'))) return false;
  // Protocol-relative (`//host/...`) and backslash variants inherit
  // whatever scheme opens them; userinfo (`https://user@host`)
  // disguises the real host. Neither may ride in a transfer row.
  if (value.startsWith('//') || value.startsWith('\\\\')) return false;
  final uri = Uri.tryParse(value);
  if (uri == null) return false;
  if (uri.userInfo.isNotEmpty) return false;
  if (uri.scheme.isEmpty) return !uri.hasAuthority;
  if (uri.scheme == 'zm') return allowZm;
  if (uri.scheme != 'http' && uri.scheme != 'https') return false;
  if (uri.host.isEmpty) return false;
  // Hostnames only in plain ASCII label form (or an IPv6 literal):
  // underscores, unicode dots, and percent tricks resolve
  // differently across stacks, so a transferred cover may not
  // use them to disguise an internal host.
  if (!uri.host.contains(':') &&
      uri.host.contains(RegExp(r'[^A-Za-z0-9.\-]'))) {
    return false;
  }
  return !_isInternalHost(uri.host);
}

/// Validates one value against [spec]; returns the cleaned value or
/// null when the value must be dropped. [nowMs] bounds timestamps so
/// a peer with a skewed or hostile clock cannot win keep-newer
/// forever with a far-future `updatedAt`.
Object? _cleanValue(_Spec spec, Object? value, int nowMs) {
  switch (spec.kind) {
    case _FieldKind.string:
      return value is String && value.length <= spec.maxLength ? value : null;
    case _FieldKind.url:
      return _safeUrl(value) ? value : null;
    case _FieldKind.boolean:
      return value is bool ? value : null;
    case _FieldKind.integer:
      if (value is! num || !value.isFinite) return null;
      var v = value.toInt();
      if (spec.min != null && v < spec.min!) {
        if (spec.dropBelowMin) return null;
        v = spec.min!.toInt();
      }
      if (spec.max != null && v > spec.max!) v = spec.max!.toInt();
      return v;
    case _FieldKind.number:
      if (value is! num || !value.isFinite) return null;
      var v = value.toDouble();
      if (spec.min != null && v < spec.min!) v = spec.min!.toDouble();
      if (spec.max != null && v > spec.max!) v = spec.max!.toDouble();
      return v;
    case _FieldKind.stringList:
      if (value is! List) return null;
      return [
        for (final item in value.take(32))
          if (item is String && item.length <= spec.maxLength) item,
      ];
    case _FieldKind.timestamp:
      if (value is! num || !value.isFinite) return null;
      var v = value.toInt();
      if (v < 0) v = 0;
      if (nowMs > 0 && v > nowMs) v = nowMs;
      return v;
  }
}

/// Cleans one row of [collection] through its field allowlist.
/// Identity fields with the wrong type make the whole row unusable:
/// callers drop it (counted on receipt).
Map<String, dynamic>? _cleanRow(
  String collection,
  Map<dynamic, dynamic> raw, {
  required int nowMs,
}) {
  final specs = _rowSpecs[collection]!;
  final row = <String, dynamic>{};
  for (final entry in specs.entries) {
    if (!raw.containsKey(entry.key)) continue;
    final cleaned = _cleanValue(entry.value, raw[entry.key], nowMs);
    if (cleaned != null) row[entry.key] = cleaned;
  }
  final needsSource =
      collection == 'myList' ||
      collection == 'history' ||
      collection == 'readHistory';
  if (needsSource) {
    final idField = collection == 'myList' ? 'id' : 'showId';
    final source = row['sourceId'];
    final id = row[idField];
    // Identity is joined as `sourceId::id` and, for the default
    // profile, that string IS the Hive key. A sourceId starting
    // `p:` (e.g. `p:kid`, `p:__device_guest__`) would forge
    // another profile's scoped key and inject rows into that
    // bucket; `::` inside either half makes the join ambiguous
    // (a::b + c collides with a + b::c). Both are refused here so
    // build, validation, and the plan's third pass all agree.
    bool badIdentity(Object? value) =>
        value is! String ||
        value.isEmpty ||
        value.startsWith('p:') ||
        value.contains('::');
    if (badIdentity(source) || badIdentity(id)) return null;
  } else if (row['key'] is! String ||
      (row['key'] as String).isEmpty ||
      (row['key'] as String).startsWith('p:')) {
    // Keyed rows: the key itself is the legacy Hive key, so a
    // `p:`-prefixed key would land in another profile's bucket
    // when the target is the default profile.
    return null;
  }
  if (collection == 'listStatus' &&
      !_allowedListStatuses.contains(row['status'])) {
    return null;
  }
  return row;
}

/// Profile bounds mirror ViewerProfileStore (name 24, bio 160,
/// avatar 0..11, at most 4 profiles) without importing the store
/// into the payload layer.
const int transferMaxProfileNameLength = 24;
const int transferMaxProfileBioLength = 160;
const int transferMaxProfiles = 4;

Map<String, dynamic> _cleanProfile(Map<dynamic, dynamic> raw) {
  final profile = <String, dynamic>{};
  final id = raw['id'];
  if (isValidProfileId(id)) profile['id'] = id;
  final name = raw['name'];
  if (name is String) profile['name'] = stripUnsafeProfileChars(name).trim();
  final bio = raw['bio'];
  if (bio is String) {
    final trimmed = stripUnsafeProfileChars(bio).trim();
    profile['bio'] = trimmed.runes.length <= transferMaxProfileBioLength
        ? trimmed
        : String.fromCharCodes(
            trimmed.runes.take(transferMaxProfileBioLength),
          );
  }
  final avatar = raw['avatar'];
  if (avatar is num && avatar.isFinite) {
    profile['avatar'] = avatar.toInt().clamp(0, 11);
  }
  if (raw['isKids'] is bool) profile['isKids'] = raw['isKids'];
  for (final field in const ['photoUrl', 'coverUrl']) {
    final value = raw[field];
    if (value is String &&
        value.length <= 2048 &&
        _safeUrl(value, allowZm: false) &&
        (value.startsWith('http://') || value.startsWith('https://'))) {
      profile[field] = value;
    }
  }
  final accent = raw['accentColor'];
  if (accent is num && accent.isFinite) {
    profile['accentColor'] = accent.toInt().clamp(0, 4294967295);
  }
  if (raw['materialYou'] is bool) profile['materialYou'] = raw['materialYou'];
  if (raw['amoled'] is bool) profile['amoled'] = raw['amoled'];
  return profile;
}

/// Typed specs for every allowlisted settings key, mirroring the
/// prefs getters that will read the written values back (a crafted
/// string where a bool is cast would crash those getters).
const Map<String, Map<String, _Spec>> _settingsSpecs = {
  'playback_prefs': {
    'defaultQuality': _shortStr,
    'defaultCategory': _shortStr,
    'autoplayNext': _bool,
    'autoplayTrailer': _bool,
    'trailerHd': _bool,
    'defaultSpeed': _Spec(_FieldKind.number, min: 0.25, max: 4),
    'seekSeconds': _Spec(_FieldKind.integer, min: 1, max: 120),
    'tvSeekSeconds': _Spec(_FieldKind.integer, min: 1, max: 120),
    'seekButtons': _bool,
    'keepScreenOn': _bool,
    'playerOrientation': _shortStr,
    'portraitVideoEdgeToEdge': _bool,
    'inAppMiniPlayer': _bool,
    'autoPip': _bool,
    'autoResume': _bool,
    'askOnJump': _bool,
    'autoAddToMyList': _bool,
    'closeConfirmation': _shortStr,
    'gestureControls': _bool,
    'swipeSeek': _bool,
  },
  'theme_prefs': {
    'accent': _Spec(_FieldKind.integer, min: 0, max: 4294967295),
    'amoled': _bool,
    'materialYou': _bool,
    'adaptiveColour': _bool,
    'titleLogo': _bool,
    'backgroundColour': _Spec(_FieldKind.integer, min: 0, max: 4294967295),
  },
  'locale_prefs': {'locale': _Spec(_FieldKind.string, maxLength: 16)},
  'reader_prefs': {
    'fontSize': _Spec(_FieldKind.number, min: 8, max: 48),
    'lineHeight': _Spec(_FieldKind.number, min: 1, max: 3),
    'theme': _shortStr,
    'marginWidth': _Spec(_FieldKind.number, min: 0, max: 200),
    'direction': _shortStr,
    'paperPageTurn': _bool,
    'background': _shortStr,
    'showPageNumber': _bool,
    'keepScreenOn': _bool,
    'fullscreen': _bool,
    'volumeKeyPaging': _bool,
    'invertVolumeKeys': _bool,
    'overscrollChapter': _bool,
    'letterSpacing': _Spec(_FieldKind.number, min: -2, max: 10),
    'wordSpacing': _Spec(_FieldKind.number, min: -2, max: 10),
    'autoWebtoon': _bool,
    'novelBgOpacity': _Spec(_FieldKind.number, min: 0, max: 1),
    'autoScrollSpeedScale': _Spec(_FieldKind.number, min: 0.1, max: 10),
    'preloadCount': _Spec(_FieldKind.integer, min: 1, max: 8),
    'readingMode': _shortStr,
    'fitMode': _shortStr,
    'mangaBackground': _shortStr,
    'doublePageLandscape': _bool,
    'cropBorders': _bool,
    'webtoonPageGap': _Spec(_FieldKind.number, min: 0, max: 200),
    'colorFilter': _shortStr,
    'customColorFilter': _bool,
    'customFilterColor': _Spec(_FieldKind.integer, min: 0, max: 4294967295),
    'customFilterBlend': _shortStr,
    'brightness': _Spec(_FieldKind.number, min: -1, max: 1),
    'orientation': _shortStr,
    'fontFamily': _shortStr,
    'textAlignJustify': _bool,
    'paragraphSpacing': _Spec(_FieldKind.number, min: 0, max: 64),
    'novelPaginated': _bool,
    'novelPaperPageTurn': _bool,
    'textDirection': _shortStr,
  },
  'nav_prefs': {
    'tabs': _Spec(_FieldKind.stringList, maxLength: 32),
    'start': _shortStr,
    'keepDockExpanded': _bool,
    'style': _shortStr,
  },
  'ui_prefs': {'listAnimStyle': _shortStr},
  'search_view_prefs': {'layout': _shortStr, 'sort': _shortStr},
};

/// Value allowlists for settings whose readers switch on exact
/// strings: a crafted tab/locale/font value must not land in the
/// receiver's prefs even though the key itself is allowlisted.
/// Mirrors DockTab (nav_prefs), LocaleController.options, and the
/// reader font picker.
const Set<String> _allowedTabs = {
  'home',
  'myList',
  'downloads',
  'history',
  'sources',
  'search',
  'profile',
};
const Set<String> _allowedLocales = {
  'system',
  'en',
  'ja',
  'zh_CN',
  'zh_TW',
  'es',
  'de',
  'fr',
  'it',
  'pt',
  'tr',
  'id',
  'ar',
};
const Set<String> _allowedReaderFonts = {'inter', 'serif', 'system'};

/// Exact value allowlists for enum-like string settings, mirroring
/// the pickers/prefs that write them. A crafted free-form string
/// must not land in the receiver's prefs just because its key is
/// allowlisted; unknown values are dropped, never guessed at.
const Map<String, Map<String, Set<String>>> _settingsEnumAllowlist = {
  'playback_prefs': {
    'defaultQuality': {'auto', 'highest', '1080p', '720p', '480p'},
    'defaultCategory': {'sub', 'dub'},
    'playerOrientation': {'landscape', 'portrait', 'system'},
    'closeConfirmation': {'double_back', 'confirm', 'direct'},
  },
  'reader_prefs': {
    'theme': {'dark', 'black', 'sepia'},
    'direction': {'ltr', 'rtl', 'vertical'},
    'background': {'black', 'dark'},
    'readingMode': {'ltr', 'rtl', 'webtoon'},
    'fitMode': {'contain', 'width', 'height', 'original', 'smart'},
    'mangaBackground': {'black', 'white', 'gray', 'system'},
    'colorFilter': {'none', 'grayscale', 'invert', 'sepia'},
    'customFilterBlend': {
      'default',
      'multiply',
      'screen',
      'overlay',
      'dodge',
      'lighten',
    },
    'orientation': {'system', 'portrait', 'landscape'},
    'textDirection': {'auto', 'ltr', 'rtl'},
  },
  'ui_prefs': {
    'listAnimStyle': {'rise', 'fade', 'zoom'},
  },
  'search_view_prefs': {
    'layout': {'vertical', 'horizontal'},
    'sort': {'bestMatch', 'newest', 'titleAsc', 'titleDesc'},
  },
};

Map<String, Map<String, dynamic>> _cleanSettings(
  Map<dynamic, dynamic> raw, {
  void Function()? onRejected,
}) {
  final out = <String, Map<String, dynamic>>{};
  for (final entry in raw.entries) {
    final specs = _settingsSpecs['${entry.key}'];
    if (specs == null || entry.value is! Map) {
      onRejected?.call();
      continue;
    }
    final box = <String, dynamic>{};
    for (final kv in (entry.value as Map).entries) {
      final key = '${kv.key}';
      final spec = specs[key];
      if (spec == null) {
        onRejected?.call();
        continue;
      }
      var cleaned = _cleanValue(spec, kv.value, 0);
      if (entry.key == 'nav_prefs' && key == 'tabs' && cleaned is List) {
        final seen = <String>{};
        cleaned = [
          for (final tab in cleaned)
            if (tab is String &&
                _allowedTabs.contains(tab) &&
                seen.add(tab))
              tab,
        ].take(5).toList();
      }
      final enumValues = _settingsEnumAllowlist['${entry.key}']?[key];
      if (cleaned == null ||
          (enumValues != null && !enumValues.contains(cleaned)) ||
          (entry.key == 'locale_prefs' &&
              !_allowedLocales.contains(cleaned)) ||
          (entry.key == 'nav_prefs' &&
              key == 'start' &&
              !_allowedTabs.contains(cleaned)) ||
          (entry.key == 'nav_prefs' &&
              key == 'style' &&
              cleaned != 'dock' &&
              cleaned != 'liquid') ||
          (entry.key == 'reader_prefs' &&
              key == 'fontFamily' &&
              !_allowedReaderFonts.contains(cleaned))) {
        onRejected?.call();
        continue;
      }
      // A tabs list that lost non-string entries keeps the strings;
      // an empty result is not a setting worth writing.
      if (cleaned is List && cleaned.isEmpty) {
        onRejected?.call();
        continue;
      }
      box[key] = cleaned;
    }
    if (box.isNotEmpty) out['${entry.key}'] = box;
  }
  return out;
}

/// Snapshot of one device's transferable state, in payload shape.
/// The Hive adapter fills this for the sender; tests fill it directly.
class TransferSnapshot {
  const TransferSnapshot({
    required this.profile,
    this.myList = const [],
    this.history = const [],
    this.readHistory = const [],
    this.readPositions = const [],
    this.listStatus = const [],
    this.settings = const {},
    this.profiles = const [],
    this.profilesKey = '',
    this.bucketId = '',
  });

  final Map<String, dynamic> profile;
  final List<Map<String, dynamic>> myList;
  final List<Map<String, dynamic>> history;
  final List<Map<String, dynamic>> readHistory;

  /// Rows of `{key, pos, total, ...}`; key is the unscoped legacy key.
  final List<Map<String, dynamic>> readPositions;

  /// Rows of `{key, status}`; key is the unscoped legacy key.
  final List<Map<String, dynamic>> listStatus;
  final Map<String, Map<String, dynamic>> settings;

  /// Receiver-side only: existing profile definitions and the Hive
  /// key they live under, so the plan can add (never overwrite) one.
  final List<Map<String, dynamic>> profiles;
  final String profilesKey;

  /// Effective data bucket these rows belong to, when it differs
  /// from [profile]'s id: a signed-out guest with account data on
  /// the device reads/writes the `__device_guest__` bucket, never
  /// the account's. Empty means the profile id itself. The plan
  /// scopes writes to this bucket, so guest import cannot land in
  /// (or read existing rows from) the account bucket.
  final String bucketId;
}

/// Builds the exact payload map the sender seals. Only allowlisted
/// profile/settings fields and identity-bearing rows of the selected
/// profile are included; forbidden keys are stripped recursively.
Map<String, dynamic> buildTransferPayload({
  required TransferSnapshot snapshot,
  required String transferId,
  required int createdAtMs,
}) {
  final profile = _cleanProfile(snapshot.profile);
  final profileId = '${profile['id'] ?? ''}';
  // Bound sender timestamps by the sender clock when it looks like a
  // real epoch; the receiver re-clamps to its own clock regardless.
  final nowMs = createdAtMs > 1000000000000 ? createdAtMs + 300000 : 0;
  List<Map<String, dynamic>> rows(
    String collection,
    List<Map<String, dynamic>> source,
  ) => [
    for (final raw in source)
      if (raw['profileId'] == null || '${raw['profileId']}' == profileId)
        ?_cleanRow(collection, raw, nowMs: nowMs),
  ];
  return {
    'kind': transferPayloadKind,
    'version': transferPayloadVersion,
    'transferId': transferId,
    'createdAtMs': createdAtMs,
    'profile': profile,
    'library': {
      'myList': rows('myList', snapshot.myList),
      'history': rows('history', snapshot.history),
      'readHistory': rows('readHistory', snapshot.readHistory),
      'readPositions': rows('readPositions', snapshot.readPositions),
      'listStatus': rows('listStatus', snapshot.listStatus),
    },
    'settings': _cleanSettings(snapshot.settings),
  };
}

/// A payload that passed receiver validation, with the count of rows
/// or keys dropped during validation (other-profile rows, dangerous
/// URLs already removed by the sender, non-allowlisted settings).
class ValidatedTransferPayload {
  const ValidatedTransferPayload({
    required this.transferId,
    required this.profile,
    required this.snapshot,
    required this.rejected,
  });

  final String transferId;
  final Map<String, dynamic> profile;
  final TransferSnapshot snapshot;
  final int rejected;
}

void _checkDepthAndStrings(Object? node, int depth) {
  if (depth > transferMaxDepth) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  if (node is String && node.length > transferMaxStringLength) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  if (node is Map) {
    for (final value in node.values) {
      _checkDepthAndStrings(value, depth + 1);
    }
  } else if (node is List) {
    for (final value in node) {
      _checkDepthAndStrings(value, depth + 1);
    }
  }
}

/// Validates untrusted payload bytes on the receiver. Version or
/// shape problems refuse the whole payload; individual rows that
/// belong to another profile or lack identity are dropped and
/// counted, never merged into the agreed profile.
ValidatedTransferPayload validateTransferPayload(
  List<int> bytes, {
  int? nowMs,
}) {
  final receiverNowMs =
      nowMs ?? DateTime.now().millisecondsSinceEpoch;
  if (bytes.length > transferMaxPayloadBytes) {
    throw const TransferException(
      'payload_too_large',
      'This library is too large to move in one transfer.',
    );
  }
  Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(bytes));
  } catch (_) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  if (decoded is! Map) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  final raw = Map<String, dynamic>.from(decoded);
  if (raw['kind'] != transferPayloadKind) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  final version = raw['version'];
  if (version is! int || version != transferPayloadVersion) {
    throw const TransferException(
      'bad_version',
      'Update Hutatsu on both devices to move data between them.',
    );
  }
  if (raw.containsKey('sources') || raw.containsKey('bundles')) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  final transferId = raw['transferId'];
  if (transferId is! String ||
      !RegExp(r'^[0-9a-f]{64}$').hasMatch(transferId)) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  _checkDepthAndStrings(raw, 0);
  if (scanForbiddenTransferKeys(raw).isNotEmpty) {
    throw const TransferException(
      'forbidden_field',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  final profileRaw = raw['profile'];
  if (profileRaw is! Map) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  // A wrong-typed isKids must never silently become "not kids":
  // that would strip the Kids restrictions from a child profile.
  if (profileRaw.containsKey('isKids') && profileRaw['isKids'] is! bool) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  for (final field in const ['name', 'bio']) {
    final value = profileRaw[field];
    if (value is String && profileTextHasUnsafeChars(value)) {
      throw const TransferException(
        'bad_payload',
        'Transfer data is damaged. Nothing was changed.',
      );
    }
  }
  final profile = _cleanProfile(profileRaw);
  final profileId = profile['id'];
  final profileName = profile['name'];
  // Name length counts UTF-16 units, exactly like
  // ViewerProfileStore._validName: counting runes here let a
  // 13-emoji name pass validation and then fail adoption after
  // the commit had already landed.
  if (!isValidProfileId(profileId) ||
      profileName is! String ||
      profileName.isEmpty ||
      profileName.length > transferMaxProfileNameLength) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  final library = raw['library'];
  if (library is! Map) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  var rejected = 0;
  var totalRows = 0;
  List<Map<String, dynamic>> collection(String name) {
    final value = library[name];
    if (value == null) return const [];
    if (value is! List || value.length > transferMaxRowsPerCollection) {
      throw const TransferException(
        'bad_payload',
        'Transfer data is damaged. Nothing was changed.',
      );
    }
    totalRows += value.length;
    if (totalRows > transferMaxTotalRows) {
      throw const TransferException(
        'bad_payload',
        'Transfer data is damaged. Nothing was changed.',
      );
    }
    final out = <Map<String, dynamic>>[];
    for (final item in value) {
      if (item is! Map) {
        rejected++;
        continue;
      }
      final rowProfile = item['profileId'];
      final rawKey = item['key'];
      if ((rowProfile != null && '$rowProfile' != profileId) ||
          (rawKey is String && rawKey.startsWith('p:'))) {
        rejected++;
        continue;
      }
      final row = _cleanRow(name, item, nowMs: receiverNowMs);
      if (row == null) {
        rejected++;
        continue;
      }
      out.add(row);
    }
    return out;
  }

  final settingsRaw = raw['settings'];
  final settings = settingsRaw is Map
      ? _cleanSettings(settingsRaw, onRejected: () => rejected++)
      : <String, Map<String, dynamic>>{};
  if (settingsRaw != null && settingsRaw is! Map) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  final snapshot = TransferSnapshot(
    profile: profile,
    myList: collection('myList'),
    history: collection('history'),
    readHistory: collection('readHistory'),
    readPositions: collection('readPositions'),
    listStatus: collection('listStatus'),
    settings: settings,
  );
  return ValidatedTransferPayload(
    transferId: transferId,
    profile: profile,
    rejected: rejected,
    snapshot: snapshot,
  );
}

/// One Hive write the commit will perform, computed by the plan.
class TransferWrite {
  const TransferWrite(this.box, this.key, this.value);
  final String box;
  final String key;
  final Object? value;

  Map<String, dynamic> toJson() => {'box': box, 'key': key, 'value': value};
}

/// Preview numbers, identical to the commit result because both come
/// from the same [TransferMergePlan].
class TransferPreview {
  const TransferPreview({
    required this.newRows,
    required this.updatedRows,
    required this.existingRows,
    required this.conflicts,
    required this.rejected,
    required this.settingsChanged,
    this.settingsKeys = const [],
    required this.profileCreated,
    required this.profileConflict,
    this.adultRejected = 0,
    this.guestBucket = false,
  });

  final int newRows;
  final int updatedRows;
  final int existingRows;
  final int conflicts;
  final int rejected;
  final int settingsChanged;

  /// Sorted `box.key` names of the settings that differ, so the
  /// preview can name exactly what applying settings would change.
  final List<String> settingsKeys;
  final bool profileCreated;
  final bool profileConflict;

  /// Rows refused because the effective bucket is a Kids profile
  /// and the row is adult-flagged, or unflagged from a non-Kids
  /// sender (unproven). There is no opt-in that lands adult or
  /// unproven content in a Kids bucket via transfer.
  final int adultRejected;

  /// Rows land in the signed-out guest bucket, not in any account
  /// profile, and no profile definition is created.
  final bool guestBucket;

  bool get isEmpty => newRows == 0 && updatedRows == 0 && settingsChanged == 0;

  Map<String, dynamic> toJson() => {
    'newRows': newRows,
    'updatedRows': updatedRows,
    'existingRows': existingRows,
    'conflicts': conflicts,
    'rejected': rejected,
    'settingsChanged': settingsChanged,
    'settingsKeys': settingsKeys,
    'profileCreated': profileCreated,
    'profileConflict': profileConflict,
    'adultRejected': adultRejected,
    'guestBucket': guestBucket,
  };
}

/// The single merge plan: preview counts plus the exact writes.
/// Computing it never mutates either snapshot.
class TransferMergePlan {
  const TransferMergePlan({
    required this.transferId,
    required this.preview,
    required this.writes,
    required this.planHash,
  });

  final String transferId;
  final TransferPreview preview;
  final List<TransferWrite> writes;
  final String planHash;
}

String? _identity(Map<String, dynamic> row, String idField) {
  final source = row['sourceId'];
  final id = row[idField];
  if (source is! String || source.isEmpty || id is! String || id.isEmpty) {
    return null;
  }
  return '$source::$id';
}

int _updatedAt(Map<String, dynamic> row) {
  final value = row['updatedAt'] ?? row['updatedMs'];
  return value is num ? value.toInt() : 0;
}

bool _deepEquals(Object? a, Object? b) =>
    jsonEncode(a) == jsonEncode(b);

/// Computes the merge plan for [payload] into the receiver's
/// [current] snapshot, landing rows in [targetProfileId].
///
/// Semantics match the existing backup merge and are stated in the
/// preview: union, never delete; My List / reading positions / list
/// status keep the receiver's existing row; watch and reading
/// history keep the newer `updatedAt` (ties keep the receiver's, so
/// re-running the same transfer is a no-op). Settings writes are
/// included only when [applySettings] was explicitly chosen.
/// Identity, dedupe, ordering, and sorting go through the shared
/// collection primitives so preview and commit cannot drift.
TransferMergePlan computeTransferPlan({
  required ValidatedTransferPayload payload,
  required TransferSnapshot current,
  required String targetProfileId,
  required bool applySettings,
}) {
  if (!isValidProfileId(targetProfileId)) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  // Writes land in the effective bucket of the receiver snapshot
  // (guest bucket for a signed-out guest), which may differ from
  // the profile definition the rows are labelled with.
  final bucketId = current.bucketId.isEmpty
      ? targetProfileId
      : current.bucketId;
  if (bucketId != kGuestProfileId && !isValidProfileId(bucketId)) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  // Kids determination before any collection is planned: the
  // existing target profile's flag, or the sender profile's flag
  // when that profile is the one being created here.
  final existingTarget = current.profiles
      .where((p) => p['id'] is String && p['id'] == targetProfileId)
      .firstOrNull;
  final targetIsKids =
      existingTarget?['isKids'] == true ||
      (existingTarget == null &&
          payload.profile['id'] == targetProfileId &&
          payload.profile['isKids'] == true);
  final isGuestBucket = bucketId == kGuestProfileId;
  // Adult gate follows the EFFECTIVE bucket: rows landing in the
  // guest bucket are not in a Kids profile, whatever target label
  // was chosen. A bucket profile that is Kids gates even when the
  // chosen target label differs.
  final bucketProfile = current.profiles
      .where((p) => p['id'] is String && p['id'] == bucketId)
      .firstOrNull;
  final kidsBucket =
      !isGuestBucket &&
      (targetIsKids || bucketProfile?['isKids'] == true);
  final senderIsKids = payload.profile['isKids'] == true;
  // Legacy profile ids containing ':' (e.g. `a::b`) prefix-collide
  // with a valid bucket: a write for bucket `a` with legacy key
  // `b::x` is byte-identical to bucket `a::b`'s key for `x`. Any
  // write that would fall under another existing profile's prefix
  // is refused, whatever collection it came from.
  final otherPrefixes = [
    for (final p in current.profiles)
      if (p['id'] is String &&
          p['id'] != bucketId &&
          (p['id'] as String).contains(':'))
        'p:${p['id']}::',
  ];
  var adultRejected = 0;
  final writes = <TransferWrite>[];
  var newRows = 0;
  var updatedRows = 0;
  var existingRows = 0;
  var conflicts = 0;
  var rejected = payload.rejected;

  void planCollection({
    required String collection,
    required String box,
    required List<Map<String, dynamic>> incoming,
    required List<Map<String, dynamic>> existing,
    required String? Function(Map<String, dynamic>) identityOf,
    required bool keepNewer,
    required Object? Function(Map<String, dynamic>) valueOf,
  }) {
    // Third cleaning pass: even a payload object constructed without
    // validation cannot put a non-allowlisted field into a write.
    final planNowMs = DateTime.now().millisecondsSinceEpoch;
    // Rows that fail cleaning (e.g. a non-string id in a payload
    // object built without validation) are dropped and counted,
    // never carried raw into a write.
    final cleanedIncoming = <Map<String, dynamic>>[];
    for (final raw in incoming) {
      final row = _cleanRow(collection, raw, nowMs: planNowMs);
      if (row == null) {
        rejected++;
      } else if (kidsBucket &&
          (row['isAdult'] == true ||
              (row['isAdult'] == null && !senderIsKids))) {
        // Adult content never lands in a Kids bucket. History and
        // reading rows carry no adult signal in the store, so from
        // a non-Kids sender only a row explicitly proven safe
        // (`isAdult: false`) may land; unflagged is refused and
        // counted in the preview, never silently merged. A Kids
        // sender's unflagged rows are its own Kids library.
        adultRejected++;
      } else {
        cleanedIncoming.add(row);
      }
    }
    final existingById = <String, Map<String, dynamic>>{};
    for (final row in existing) {
      final id = identityOf(row);
      if (id != null) existingById[id] = row;
    }
    // Incoming duplicates collapse deterministically before counting:
    // keep-newer collections keep the newest copy, others the first.
    final deduped = keepNewer
        ? dedupeBy<Map<String, dynamic>, String>(
            cleanedIncoming,
            identityOf,
            keep: DedupeKeep.best,
            scoreOf: _updatedAt,
          )
        : dedupeBy<Map<String, dynamic>, String>(
            cleanedIncoming,
            identityOf,
          );
    conflicts += cleanedIncoming.length - deduped.length;
    final ordered = stableSorted(
      deduped,
      (a, b) => (identityOf(a) ?? '').compareTo(identityOf(b) ?? ''),
    );
    for (final row in ordered) {
      final id = identityOf(row);
      if (id == null) {
        rejected++;
        continue;
      }
      final scopedKey = profileScopedKey(ProfileId(bucketId), hiveKey(id));
      if (otherPrefixes.any(scopedKey.startsWith)) {
        rejected++;
        continue;
      }
      final currentRow = existingById[id];
      if (currentRow == null) {
        newRows++;
        writes.add(TransferWrite(box, scopedKey, valueOf(row)));
      } else if (keepNewer && _updatedAt(row) > _updatedAt(currentRow)) {
        // mergeBy fold: the newer row wins whole, matching backup.
        final winner = mergeBy<Map<String, dynamic>, String>(
          [currentRow, row],
          identityOf,
          (existingRow, incomingRow) =>
              _updatedAt(incomingRow) > _updatedAt(existingRow)
              ? incomingRow
              : existingRow,
        ).single;
        updatedRows++;
        writes.add(TransferWrite(box, scopedKey, valueOf(winner)));
      } else {
        existingRows++;
        if (!_deepEquals(valueOf(row), valueOf(currentRow))) conflicts++;
      }
    }
  }

  planCollection(
    collection: 'myList',
    box: 'my_list',
    incoming: payload.snapshot.myList,
    existing: current.myList,
    identityOf: (row) => _identity(row, 'id'),
    keepNewer: false,
    valueOf: (row) => Map<String, dynamic>.of(row),
  );
  planCollection(
    collection: 'history',
    box: 'watch_history',
    incoming: payload.snapshot.history,
    existing: current.history,
    identityOf: (row) => _identity(row, 'showId'),
    keepNewer: true,
    valueOf: (row) => Map<String, dynamic>.of(row),
  );
  planCollection(
    collection: 'readHistory',
    box: 'read_history',
    incoming: payload.snapshot.readHistory,
    existing: current.readHistory,
    identityOf: (row) => _identity(row, 'showId'),
    keepNewer: true,
    valueOf: (row) => Map<String, dynamic>.of(row),
  );
  planCollection(
    collection: 'readPositions',
    box: 'read_positions',
    incoming: payload.snapshot.readPositions,
    existing: current.readPositions,
    identityOf: (row) => row['key'] is String && (row['key'] as String).isNotEmpty
        ? row['key'] as String
        : null,
    keepNewer: false,
    valueOf: (row) => Map<String, dynamic>.of(row)..remove('key'),
  );
  planCollection(
    collection: 'listStatus',
    box: 'list_status',
    incoming: payload.snapshot.listStatus,
    existing: current.listStatus,
    identityOf: (row) => row['key'] is String && (row['key'] as String).isNotEmpty
        ? row['key'] as String
        : null,
    keepNewer: false,
    valueOf: (row) => row['status'],
  );

  // Profile: add only when the receiver chose the sender's profile as
  // target and it does not exist yet; never overwrite an existing
  // profile's name/kids flag, and never carry a PIN (none exists in
  // the payload). A differing existing profile is a stated conflict.
  var profileCreated = false;
  var profileConflict = false;
  final existingProfile = current.profiles
      .where((p) => p['id'] is String && p['id'] == targetProfileId)
      .firstOrNull;
  final senderProfileId = payload.profile['id'];
  final senderName = payload.profile['name'];
  final senderBio = payload.profile['bio'];
  // The plan must never promise a profile the store would refuse
  // to adopt after commit (name counted in UTF-16 units like the
  // store, bio in runes, isKids strictly bool).
  final adoptable =
      senderProfileId is String &&
      senderProfileId == targetProfileId &&
      isValidProfileId(senderProfileId) &&
      senderName is String &&
      senderName.trim().isNotEmpty &&
      senderName.trim().length <= transferMaxProfileNameLength &&
      !profileTextHasUnsafeChars(senderName) &&
      (senderBio == null ||
          (senderBio is String &&
              senderBio.trim().runes.length <= transferMaxProfileBioLength &&
              !profileTextHasUnsafeChars(senderBio))) &&
      (!payload.profile.containsKey('isKids') ||
          payload.profile['isKids'] is bool);
  if (existingProfile == null &&
      adoptable &&
      !isGuestBucket &&
      current.profilesKey.isNotEmpty &&
      current.profiles.length < transferMaxProfiles) {
    profileCreated = true;
    writes.add(
      TransferWrite('viewer_profiles', current.profilesKey, [
        for (final p in current.profiles) Map<String, dynamic>.of(p),
        _cleanProfile(payload.profile),
      ]),
    );
  } else if (existingProfile == null &&
      senderProfileId == targetProfileId &&
      !isGuestBucket &&
      (!adoptable || current.profiles.length >= transferMaxProfiles)) {
    // Receiver is at the profile cap, or the sender profile could
    // not be adopted as-is: rows can still land in an existing
    // profile, but no profile is created.
    profileConflict = true;
    conflicts++;
  } else if (existingProfile != null &&
      senderProfileId == targetProfileId &&
      (existingProfile['name'] != payload.profile['name'] ||
          (existingProfile['isKids'] == true) !=
              (payload.profile['isKids'] == true))) {
    profileConflict = true;
    conflicts++;
  }

  var settingsChanged = 0;
  final settingsKeys = <String>[];
  for (final entry in _cleanSettings(payload.snapshot.settings).entries) {
    for (final kv in entry.value.entries) {
      final currentValue = current.settings[entry.key]?[kv.key];
      var value = kv.value;
      // Receiver tab order wins; tabs only the sender has append.
      if (entry.key == 'nav_prefs' &&
          kv.key == 'tabs' &&
          value is List &&
          currentValue is List) {
        final currentTabs = [
          for (final t in currentValue)
            if (t is String && _allowedTabs.contains(t)) t,
        ];
        final union = dedupeBy<String, String>(
          [
            ...currentTabs,
            for (final t in value)
              if (t is String && _allowedTabs.contains(t)) t,
          ],
          (t) => t,
        );
        value = reconcileOrder<String, String>(
          union,
          currentTabs,
          (t) => t,
        ).take(5).toList();
      }
      if (_deepEquals(value, currentValue)) continue;
      settingsChanged++;
      settingsKeys.add('${entry.key}.${kv.key}');
      if (applySettings) {
        writes.add(TransferWrite(entry.key, kv.key, value));
      }
    }
  }

  final preview = TransferPreview(
    newRows: newRows,
    updatedRows: updatedRows,
    existingRows: existingRows,
    conflicts: conflicts,
    rejected: rejected,
    settingsChanged: settingsChanged,
    settingsKeys: List.unmodifiable(settingsKeys..sort()),
    profileCreated: profileCreated,
    profileConflict: profileConflict,
    adultRejected: adultRejected,
    guestBucket: isGuestBucket,
  );
  final canonical = jsonEncode({
    'transferId': payload.transferId,
    'preview': preview.toJson(),
    'writes': [for (final w in writes) w.toJson()],
  });
  return TransferMergePlan(
    transferId: payload.transferId,
    preview: preview,
    writes: List.unmodifiable(writes),
    planHash: sha256.convert(utf8.encode(canonical)).toString(),
  );
}

/// Per-box + per-key + value-shape allowlist for a single Hive
/// write, used by the commit/journal layer as defense in depth:
/// even a hand-crafted plan or journal entry may only write what
/// the plan itself could have produced. Library keys must be
/// unscoped (default bucket) or scoped to a strictly valid bucket
/// (or the guest bucket), and the value must be exactly the
/// cleaned row for that key's identity; settings keys/values must
/// pass the same cleaning as the payload; the profile list must
/// be a bounded list of clean, unique, adoptable profiles.
bool isValidTransferWrite(String box, String key, Object? value) {
  const libraryBoxes = {
    'my_list': 'myList',
    'watch_history': 'history',
    'read_history': 'readHistory',
    'read_positions': 'readPositions',
    'list_status': 'listStatus',
  };
  final collection = libraryBoxes[box];
  if (collection != null) {
    if (key.isEmpty || key.length > 1024) return false;
    var remainder = key;
    if (key.startsWith('p:')) {
      final sep = key.indexOf('::', 2);
      if (sep <= 2) return false;
      final bucket = key.substring(2, sep);
      if (bucket != kGuestProfileId && !isValidProfileId(bucket)) {
        return false;
      }
      remainder = key.substring(sep + 2);
      if (remainder.isEmpty || remainder.startsWith('p:')) return false;
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (collection == 'listStatus') {
      return _allowedListStatuses.contains(value);
    }
    if (value is! Map) return false;
    final row = Map<String, dynamic>.from(value);
    if (collection == 'readPositions') {
      final cleaned = _cleanRow(
        collection,
        {...row, 'key': remainder},
        nowMs: nowMs,
      );
      if (cleaned == null) return false;
      cleaned.remove('key');
      return _deepEquals(cleaned, row);
    }
    final cleaned = _cleanRow(collection, row, nowMs: nowMs);
    if (cleaned == null || !_deepEquals(cleaned, row)) return false;
    final idField = collection == 'myList' ? 'id' : 'showId';
    final identity = '${row['sourceId']}::${row[idField]}';
    return remainder == identity ||
        remainder == hiveKey(identity) ||
        remainder.startsWith('h:');
  }
  if (box == 'viewer_profiles') {
    if (!key.startsWith('profiles:') || key.length <= 'profiles:'.length) {
      return false;
    }
    if (value is! List || value.length > transferMaxProfiles) return false;
    final ids = <String>{};
    for (final entry in value) {
      if (entry is! Map) return false;
      final profile = Map<String, dynamic>.from(entry);
      if (profile.keys.any((k) => !transferProfileFields.contains(k))) {
        return false;
      }
      final cleaned = _cleanProfile(profile);
      // Existing profiles round-trip with explicit nulls for
      // unset optional fields; those are the same profile.
      final withoutNulls = {
        for (final e in profile.entries)
          if (e.value != null) e.key: e.value,
      };
      if (!_deepEquals(cleaned, withoutNulls)) return false;
      final id = profile['id'];
      final name = profile['name'];
      if (!isValidProfileId(id) ||
          name is! String ||
          name.isEmpty ||
          name.length > transferMaxProfileNameLength ||
          !ids.add(id as String)) {
        return false;
      }
    }
    return true;
  }
  if (transferSettingsAllowlist.containsKey(box)) {
    final cleaned = _cleanSettings({
      box: {key: value},
    });
    return cleaned[box]?[key] != null &&
        _deepEquals(cleaned[box]![key], value);
  }
  return false;
}

/// Journal-restore variant of [isValidTransferWrite]: the key
/// must be exactly as strict, but the value is the receiver's own
/// previous row/setting being put back, so it may carry fields
/// the transfer allowlist would strip (e.g. `coverHeaders`).
/// Identity must still match the key, forbidden credential fields
/// are still refused, and settings values must match the type
/// their readers cast to.
bool isValidJournalRestore(
  String box,
  String key,
  Object? value, {
  required bool existed,
}) {
  const libraryBoxes = {
    'my_list': 'myList',
    'watch_history': 'history',
    'read_history': 'readHistory',
    'read_positions': 'readPositions',
    'list_status': 'listStatus',
  };
  final collection = libraryBoxes[box];
  if (collection != null) {
    if (key.isEmpty || key.length > 1024) return false;
    var remainder = key;
    if (key.startsWith('p:')) {
      final sep = key.indexOf('::', 2);
      if (sep <= 2) return false;
      final bucket = key.substring(2, sep);
      if (bucket != kGuestProfileId && !isValidProfileId(bucket)) {
        return false;
      }
      remainder = key.substring(sep + 2);
      if (remainder.isEmpty || remainder.startsWith('p:')) return false;
    }
    if (!existed) return true;
    if (collection == 'listStatus') {
      return _allowedListStatuses.contains(value);
    }
    if (value is! Map) return false;
    if (scanForbiddenTransferKeys(value).isNotEmpty) return false;
    if (collection == 'readPositions') {
      return value['pos'] is num && value['total'] is num;
    }
    final idField = collection == 'myList' ? 'id' : 'showId';
    final source = value['sourceId'];
    final id = value[idField];
    if (source is! String || id is! String) return false;
    final identity = '$source::$id';
    return remainder == identity ||
        remainder == hiveKey(identity) ||
        remainder.startsWith('h:');
  }
  if (box == 'viewer_profiles') {
    if (!key.startsWith('profiles:') || key.length <= 'profiles:'.length) {
      return false;
    }
    if (!existed) return true;
    if (value is! List || value.length > transferMaxProfiles) return false;
    if (scanForbiddenTransferKeys(value).isNotEmpty) return false;
    final ids = <String>{};
    for (final entry in value) {
      if (entry is! Map) return false;
      final id = entry['id'];
      final name = entry['name'];
      if (!isValidProfileId(id) ||
          name is! String ||
          name.isEmpty ||
          name.length > transferMaxProfileNameLength ||
          (entry.containsKey('isKids') && entry['isKids'] is! bool) ||
          !ids.add(id as String)) {
        return false;
      }
    }
    return true;
  }
  final spec = _settingsSpecs[box]?[key];
  if (spec == null) return false;
  if (!existed) return true;
  return switch (spec.kind) {
    _FieldKind.boolean => value is bool,
    _FieldKind.integer ||
    _FieldKind.number ||
    _FieldKind.timestamp => value is num && value.isFinite,
    _FieldKind.string || _FieldKind.url =>
      value is String && value.length <= 4096,
    _FieldKind.stringList =>
      value is List && value.every((item) => item is String),
  };
}
