import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/collections/dedupe.dart';
import '../../core/collections/reconcile_order.dart';
import '../../core/collections/stable_sort.dart';
import '../../core/hive/hive_key.dart';
import '../../core/models/media_item.dart' show parseReleaseYearValue;
import '../../core/network/public_https_url.dart';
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
    'posterAccent',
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

/// Normalized (lowercase, spaces/symbols removed) key names that must never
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

/// Normalization removes every non-alphanumeric character, so
/// `access token`, `access.token`, `cover-headers`, and
/// `cover headers` cannot slip past the forbidden scan by
/// respelling a credential field with spaces or symbols.
String _normalizeKey(String key) =>
    _foldMarkerText(key).replaceAll(RegExp(r'[^a-z0-9]'), '');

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
    this.dropAboveMax = false,
    this.wholeOnly = false,
    this.httpsOnly = false,
    this.strictRange = false,
  });
  final _FieldKind kind;
  final num? min;
  final num? max;
  final int maxLength;

  /// Image fields (cover/banner/thumbnail) are fetched
  /// automatically by the receiver, so they must be https: a
  /// peer-chosen plaintext fetch is a downgrade the row does not
  /// need. The row itself still transfers without the image.
  final bool httpsOnly;

  /// Tracker ids below 1 are not ids at all and drop; ordinary
  /// numeric settings/rows clamp up to their minimum instead.
  final bool dropBelowMin;

  /// A release year above the believable range is not a year at all:
  /// drop it rather than clamping to a fabricated one.
  final bool dropAboveMax;

  /// A fractional value is not a year: drop `2020.5` instead of
  /// truncating it to a year nobody proved.
  final bool wholeOnly;
  /// Integer must be integral and inside [min]..[max] exactly;
  /// out-of-range or fractional values drop instead of clamping
  /// (a release year of 1800 clamped to 1900 would invent a
  /// year the sender never stated).
  final bool strictRange;
}

const _idStr = _Spec(_FieldKind.string, maxLength: 1024);
const _shortStr = _Spec(_FieldKind.string, maxLength: 64);
const _titleStr = _Spec(_FieldKind.string, maxLength: 512);
const _url = _Spec(_FieldKind.url, maxLength: 4096);
const _imageUrl = _Spec(_FieldKind.url, maxLength: 4096, httpsOnly: true);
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
/// Release year, same believable range the model stores
/// (kMinReleaseYear..kMaxReleaseYear); out-of-range or fractional
/// drops whole, never clamps to a fabricated year.
const _releaseYear = _Spec(
  _FieldKind.integer,
  min: 1900,
  max: 2100,
  dropBelowMin: true,
  dropAboveMax: true,
  wholeOnly: true,
  strictRange: true,
);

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
    'cover': _imageUrl,
    'banner': _imageUrl,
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
    'releaseYear': _releaseYear,
    'genres': _Spec(_FieldKind.stringList, maxLength: 64),
    'status': _shortStr,
    'score': _Spec(_FieldKind.integer, min: 0, max: 100),
    'isAdult': _bool,
  },
  'history': {
    'sourceId': _idStr,
    'showId': _idStr,
    'showTitle': _titleStr,
    'cover': _imageUrl,
    'thumbnail': _imageUrl,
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
    'cover': _imageUrl,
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
  // Wildcard DNS services that resolve an IP encoded in the
  // hostname itself (127.0.0.1.nip.io, 192-168-1-9.sslip.io):
  // the literal host looks public while the answer is loopback
  // or LAN. Known services are refused by suffix, and an
  // internal dotted/dashed quad embedded in any hostname is
  // refused whatever service would resolve it.
  const wildcardSuffixes = [
    'nip.io',
    'sslip.io',
    'xip.io',
    'traefik.me',
    'localtest.me',
    'lvh.me',
    'vcap.me',
  ];
  if (wildcardSuffixes.any((suffix) => h == suffix || h.endsWith('.$suffix'))) {
    return true;
  }
  // An internal address embedded at ANY position of the
  // hostname is refused, not just as the first four labels, and
  // in every inet_aton spelling a wildcard-DNS service accepts:
  // the dotted quad (`evil.127.0.0.1.example.com`), the dashed
  // quad (`x-127-0-0-1.example.com`), the short forms whose last
  // part fills the remaining bytes (`127.1`, `192.168.1`,
  // `10.1`, hex/octal `0x7f.1` / `0177.1`), and mixed dash/dot
  // forms (`127-0.0.1`, `127.0-0-1`). Splitting on both
  // separators and scanning every 2-4 segment window catches
  // all of them with the one numeric parser. The honest cost
  // is false positives: a legitimate hostname that merely
  // contains an internal-looking window (a version label
  // shaped like `10.1`) loses its cover/url here, while the
  // row itself still transfers. A public address embedded the
  // same way is allowed, and an ambiguous short window whose
  // first segment cannot be a first octet (`2024.12`, a date
  // subdomain) is not refused on ambiguity alone. Residual,
  // stated plainly: an unknown wildcard service encoding an
  // address in some other form this check does not recognise
  // (for example a 0/8 or multicast address as a single
  // integer label) is not caught by the window scan; the known
  // wildcard services above are refused by suffix whatever
  // encoding they use.
  final labels = h.split('.');
  final segments = h
      .split(RegExp(r'[-.]'))
      .where((segment) => segment.isNotEmpty)
      .toList();
  for (var size = 2; size <= 4; size++) {
    for (var i = 0; i + size <= segments.length; i++) {
      final window = segments.sublist(i, i + size);
      final addr = _numericIpv4(window.join('.'));
      if (addr == null) continue;
      if (addr >= 0 && _isInternalIpv4(addr)) return true;
      if (addr < 0) {
        final first = _atonPart(window.first);
        if (size == 4 || (first != null && first <= 255)) return true;
      }
    }
  }
  for (final label in labels) {
    for (final dashed in RegExp(
      r'(\d{1,3})-(\d{1,3})-(\d{1,3})-(\d{1,3})',
    ).allMatches(label)) {
      final octets = [for (var i = 1; i <= 4; i++) int.parse(dashed.group(i)!)];
      if (octets.any((o) => o > 255)) return true;
      final addr =
          (octets[0] << 24) | (octets[1] << 16) | (octets[2] << 8) | octets[3];
      if (_isInternalIpv4(addr)) return true;
    }
    // Single-integer label (`2130706433.example.com`,
    // `0x7f000001.example.com`): the other encoding wildcard
    // services accept. Only the private/loopback ranges are
    // refused, so an ordinary numeric subdomain stays usable.
    final single = _atonPart(label);
    if (single != null && single >= 0x0a000000 && single < 0xe0000000) {
      if (_isInternalIpv4(single)) return true;
    }
  }
  if (h == 'localhost' ||
      h.endsWith('.localhost') ||
      h.endsWith('.local') ||
      h.endsWith('.internal') ||
      h.endsWith('.home.arpa') ||
      h.endsWith('.lan') ||
      h.endsWith('.home') ||
      h.endsWith('.corp') ||
      h.endsWith('.intranet') ||
      h.endsWith('.localdomain') ||
      h.endsWith('.private')) {
    return true;
  }
  // Single-label hostname (`router`, `nas`): intranet only, the
  // same rule isPublicHost applies to third-party fetch URLs.
  if (!h.contains('.') && !h.contains(':')) return true;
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
        (groups[0] & 0xffc0) == 0xfec0 || // fec0::/10 site-local
        (groups[0] & 0xfe00) == 0xfc00 || // fc00::/7 unique-local
        (groups[0] & 0xff00) == 0xff00 || // multicast
        // NAT64 (well-known 64:ff9b::/96 and local-use
        // 64:ff9b:1::/48) and SIIT ::ffff:0:0/96 translate to an
        // embedded IPv4; a transferred cover has no business
        // naming a translator at all, public embedded or not.
        (groups[0] == 0x0064 && groups[1] == 0xff9b) ||
        prefix(const [0, 0, 0, 0, 0xffff, 0]) ||
        prefix(const [0x2001, 0x0000]) || // Teredo 2001::/32 tunnel
        prefix(const [0x2001, 0x0db8]); // documentation
  }
  final numeric = _numericIpv4(h);
  if (numeric != null) return numeric < 0 || _isInternalIpv4(numeric);
  return false;
}

bool _safeUrl(Object? value, {bool allowZm = true, bool httpsOnly = false}) {
  if (value is! String || value.isEmpty || value.length > 4096) return false;
  if (value.contains(RegExp(r'[\s\x00-\x1f\x7f]'))) return false;
  // Protocol-relative (`//host/...`) and backslash variants inherit
  // whatever scheme opens them; userinfo (`https://user@host`)
  // disguises the real host. Neither may ride in a transfer row.
  if (value.startsWith('//') || value.startsWith('\\\\')) return false;
  final uri = Uri.tryParse(value);
  if (uri == null) return false;
  if (uri.userInfo.isNotEmpty) return false;
  if (uri.scheme.isEmpty) return !uri.hasAuthority && !httpsOnly;
  if (uri.scheme == 'zm') return allowZm && !httpsOnly;
  if (uri.scheme != 'http' && uri.scheme != 'https') return false;
  if (httpsOnly && uri.scheme != 'https') return false;
  // Standard port for the scheme only: a transferred cover/url
  // must not aim the receiver at an arbitrary service port.
  if (uri.hasPort && uri.port != (uri.scheme == 'https' ? 443 : 80)) {
    return false;
  }
  if (uri.host.isEmpty) return false;
  // Hostnames only in plain ASCII label form (or an IPv6 literal):
  // underscores, unicode dots, and percent tricks resolve
  // differently across stacks, so a transferred cover may not
  // use them to disguise an internal host.
  if (!uri.host.contains(':') &&
      uri.host.contains(RegExp(r'[^A-Za-z0-9.\-]'))) {
    return false;
  }
  // Aligned with the shared public-host boundary: single-label
  // and intranet-suffix names, ambiguous numeric spellings, and
  // private/reserved literals are refused exactly as for any
  // other third-party-chosen fetch URL, plus the transfer-only
  // translator ranges above.
  return isPublicHost(uri.host) && !_isInternalHost(uri.host);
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
      return _safeUrl(value, httpsOnly: spec.httpsOnly) ? value : null;
    case _FieldKind.boolean:
      return value is bool ? value : null;
    case _FieldKind.integer:
      if (value is! num || !value.isFinite) return null;
      if (spec.wholeOnly && value != value.roundToDouble()) return null;
      if (spec.strictRange) {
        if (value != value.truncate()) return null;
        final v = value.toInt();
        if ((spec.min != null && v < spec.min!) ||
            (spec.max != null && v > spec.max!)) {
          return null;
        }
        return v;
      }
      var v = value.toInt();
      if (spec.min != null && v < spec.min!) {
        if (spec.dropBelowMin) return null;
        v = spec.min!.toInt();
      }
      if (spec.max != null && v > spec.max!) {
        if (spec.dropAboveMax) return null;
        v = spec.max!.toInt();
      }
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

Map<String, dynamic> _withoutNulls(Map<String, dynamic> row) => {
  for (final e in row.entries)
    if (e.value != null) e.key: e.value,
};

/// The existing my-list row plus the sender's proven release year,
/// or null when no fill applies: sender year absent/invalid (already
/// cleaned), existing year already valid in ANY shape the model
/// reads (`2011`, `2011.0`, `'2011'`, `'2011-04-01'` — never
/// replaced), or filling would lose or change anything.
///
/// A production receiver row is `MediaItem.toJson()` verbatim from
/// Hive: many null-valued keys plus `coverHeaders: null`. Nulls
/// carry no data, so the write is the CLEANED row (allowlist only,
/// no nulls — exactly what [isValidTransferWrite] accepts) and
/// dropping a null loses nothing. But cleaning must otherwise be
/// the identity on the existing row, checked twice:
/// - cleaned(merged) == merged without nulls: no non-null field
///   outside the allowlist (`coverHeaders` with headers, a future
///   field) is silently dropped, and no value is truncated,
///   clamped, retyped or stamped on the way through;
/// - cleaned(current) == current without nulls: the journal
///   snapshot of the previous row can be restored verbatim
///   ([isValidJournalRestore] holds the same equality), so a
///   rollback never strands the filled row.
/// Any row failing either check is left completely untouched —
/// the fill is best-effort, the existing row is not ours to edit.
Map<String, dynamic>? _yearFillRow(
  Map<String, dynamic> incoming,
  Map<String, dynamic> current,
  int nowMs,
) {
  final year = incoming['releaseYear'];
  if (year is! int) return null;
  if (parseReleaseYearValue(current['releaseYear']) != null) return null;
  final cleanedCurrent = _cleanRow('myList', current, nowMs: nowMs);
  if (cleanedCurrent == null ||
      !_deepEquals(cleanedCurrent, _withoutNulls(current))) {
    return null;
  }
  final merged = {...current, 'releaseYear': year};
  final cleaned = _cleanRow('myList', merged, nowMs: nowMs);
  if (cleaned == null || !_deepEquals(cleaned, _withoutNulls(merged))) {
    return null;
  }
  return cleaned;
}

/// True when a keyed-row legacy key carries more `::` segments
/// than its shape allows (list status `source::id`, read
/// position `source::show::chapter`). Hashed (`h:`) and bookmark
/// keys carry no `::` identity and are exempt. Shared by row
/// cleaning, export, and journal/commit key validation so an
/// orphan legacy bucket (`a::b`) can neither leak into profile
/// `a`'s export nor be written through it.
bool transferKeyedKeyHasExcessSegments(String collection, String key) {
  if (key.startsWith('h:') || key.startsWith('bookmark:')) return false;
  final segments = key.split('::').length;
  return switch (collection) {
    'listStatus' => segments > 2,
    'readPositions' => segments > 3,
    _ => false,
  };
}

bool _keyedKeyHasExcessSegments(String collection, String key) =>
    transferKeyedKeyHasExcessSegments(collection, key);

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
      (row['key'] as String).startsWith('p:') ||
      _keyedKeyHasExcessSegments(collection, row['key'] as String)) {
    // Keyed rows: the key itself is the legacy Hive key, so a
    // `p:`-prefixed key would land in another profile's bucket
    // when the target is the default profile. Excess `::`
    // segments do the same one level down: a list-status key is
    // `source::id` and a read-position key at most
    // `source::show::chapter`, so `b::s::9` scoped to target
    // `a` is byte-identical to orphan bucket `a::b`'s row.
    return null;
  }
  if (collection == 'listStatus' &&
      !_allowedListStatuses.contains(row['status'])) {
    return null;
  }
  // Adult-marker evidence is read from the RAW row, before
  // truncation/cleaning can erase it (a genre past position 32,
  // a genre item or category padded past 64 chars, a marker in
  // `type`): the cleaned row is stamped `isAdult: true`, so the
  // evidence survives validation into the plan instead of the
  // row arriving at a Kids bucket looking proven-safe. A row
  // that really is adult-marked is adult for every target, not
  // only for Kids; the stamp says so honestly.
  if (_rawRowHasAdultMarker(raw)) row['isAdult'] = true;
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
        _safeUrl(value, allowZm: false, httpsOnly: true) &&
        value.startsWith('https://')) {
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
    'posterAccent': _bool,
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
    this.senderIsKids = false,
    this.targetIsKids = false,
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
  /// and the row is not explicitly proven safe (`isAdult: false`
  /// is the only way in, whoever the sender claims to be). There
  /// is no opt-in that lands adult or unproven content in a Kids
  /// bucket via transfer.
  final int adultRejected;

  /// Rows land in the signed-out guest bucket, not in any account
  /// profile, and no profile definition is created.
  final bool guestBucket;

  /// The sender profile's claimed Kids flag, shown in the preview
  /// for honesty. A claim never opens the adult gate: into a Kids
  /// bucket only rows explicitly proven safe (`isAdult: false`)
  /// land, whoever sent them.
  final bool senderIsKids;

  /// Whether the effective destination bucket is a Kids profile
  /// (the adult gate is on), shown in the preview alongside
  /// [senderIsKids] so both flags are visible before commit.
  final bool targetIsKids;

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
    'senderIsKids': senderIsKids,
    'targetIsKids': targetIsKids,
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

/// Genre/category/type names that are adult content by
/// themselves. A row claiming `isAdult: false` while carrying
/// one of these does not enter a Kids bucket: the explicit
/// marker is stronger evidence than the flag a peer chose to
/// send.
/// Strong markers matched as substrings of the normalized name
/// (lowercase, every separator/space removed), so compounds a
/// provider really emits (`AdultAnimation`, `animehentai`,
/// `ExplicitContent`, `animeadult`), spaced-out spellings
/// (`h e n t a i`, `a d u l t animation`) and letter padding
/// past the cleaning cap (`xxxx...Hentai`) are all caught by
/// the same rule, at any position in the list or string.
const List<String> _adultMarkerSubstrings = [
  'hentai',
  'ecchi',
  'erotic',
  'sexual',
  'nudity',
  'lewd',
  'porn',
  'nsfw',
  'explicit',
  'adult',
  'r18',
  '18plus',
  // Indonesian / provider vocabulary for the same class.
  'dewasa',
  'hardcore',
  'softcore',
  'smutty',
  // Compounds providers emit without a separator
  // (`SexComedy`, `SexAnimation`, `SmutAnime`,
  // `MatureAnimation`): substring, not whole-token, with the
  // innocent names below removed first (`Sussex`,
  // `Middlesex`, `immature` stay innocent).
  'sex',
  'smut',
  'mature',
  'xrated',
];

/// Innocent names that merely contain a strong marker as a
/// substring. `Young Adult` is a legitimate non-adult genre
/// (in every spelling: `YoungAdult`, `young-adult fiction`,
/// `Young Adult Animation`), and `adulthood`/`adulting` are
/// life-stage themes, not adult-content classifications. They
/// are removed before the substring scan, so a real marker
/// beside them (`Young Adult Hentai`) is still caught.
const List<String> _innocentMarkerNames = [
  'youngadult',
  'adulthood',
  'adulting',
  // `asexual` merely contains `sexual`; it is an orientation
  // theme, not a sexual-content classification. A real marker
  // beside it (`Asexual Hentai`) is still caught.
  'asexual',
  // Place names and ordinary words that merely contain `sex`:
  // `Sussex`/`Middlesex`/`Essex`/`Wessex` are counties, a
  // `sextet` is music, a `sextant` is navigation.
  'sussex',
  'middlesex',
  'essex',
  'wessex',
  'sextet',
  'sextant',
  'sextuple',
  // `sexample` is `s` + `example` (the scheme-boundary artifact
  // spelling), not a sex marker; a real marker beside it
  // (`SexampleHentai`) is still caught.
  'sexample',
  // Life-stage words that merely contain `mature`:
  // `immature`/`premature` themes are not a Mature rating.
  'immature',
  'premature',
  'maturation',
];

/// Diacritic and homoglyph folds applied before any adult scan,
/// so a marker respelled with accents (`h\u00e9nta\u00ef`),
/// combining marks, or Cyrillic/Greek lookalike letters
/// (`h\u0435nt\u0430i`) reads as the plain spelling. Keys are
/// the ASCII replacement; values list every folded character.
const Map<String, String> _markerFoldGroups = {
  'a':
      '\u00e0\u00e1\u00e2\u00e3\u00e4\u00e5\u0101\u0103\u0105\u01ce'
      '\u0201\u0203\u1ea1\u1ea3\u1ea5\u1ea7\u1ea9\u1eab\u1ead'
      '\u1eaf\u1eb1\u1eb3\u1eb5\u1eb7\u0430\u03b1',
  'ae': '\u00e6',
  'b': '\u0432',
  'c': '\u00e7\u0107\u0109\u010b\u010d\u0441',
  'd': '\u010f\u0111\u00f0\u0501',
  'e':
      '\u00e8\u00e9\u00ea\u00eb\u0113\u0115\u0117\u0119\u011b'
      '\u01dd\u0205\u0207\u1eb9\u1ebb\u1ebd\u1ebf\u1ec1\u1ec3'
      '\u1ec5\u1ec7\u0435\u0454\u03b5',
  'g': '\u011d\u011f\u0121\u0123',
  'h': '\u0125\u0127\u043d\u04bb',
  'i':
      '\u00ec\u00ed\u00ee\u00ef\u0129\u012b\u012d\u012f\u0131'
      '\u01d0\u0209\u020b\u1ecb\u1ec9\u0456\u03b9',
  'ij': '\u0133',
  'j': '\u0135\u0458',
  'k': '\u0137\u043a\u03ba',
  'l': '\u013a\u013c\u013e\u0140\u0142',
  'm': '\u043c',
  'n': '\u00f1\u0144\u0146\u0148',
  'o':
      '\u00f2\u00f3\u00f4\u00f5\u00f6\u00f8\u014d\u014f\u0151'
      '\u01d2\u020d\u020f\u1ecd\u1ecf\u1ed1\u1ed3\u1ed5\u1ed7'
      '\u1ed9\u1edb\u1edd\u1edf\u1ee1\u1ee3\u01a1\u043e\u03bf',
  'oe': '\u0153',
  'p': '\u0440\u03c1',
  'r': '\u0155\u0157\u0159',
  's': '\u015b\u015d\u015f\u0161\u0219\u0455\u017f',
  'ss': '\u00df',
  't': '\u0163\u0165\u0167\u021b\u0442\u03c4',
  'th': '\u00fe',
  'u':
      '\u00f9\u00fa\u00fb\u00fc\u0169\u016b\u016d\u016f\u0171'
      '\u0173\u01d4\u0215\u0217\u1ee5\u1ee7\u1ee9\u1eeb\u1eed'
      '\u1eef\u1ef1\u01b0',
  'x': '\u0445\u03c7',
  'y': '\u00fd\u00ff\u0177\u0443',
  'z': '\u017a\u017c\u017e',
};

final Map<int, String> _markerFoldRunes = {
  for (final entry in _markerFoldGroups.entries)
    for (final rune in entry.value.runes) rune: entry.key,
};

/// Small-capital and letterlike spellings folded to plain ASCII
/// (\u029C\u1D07\u0274\u1D1B\u1D00\u026A reads as `hentai`).
const Map<int, String> _smallCapsFold = {
  0x1d00: 'a',
  0x0299: 'b',
  0x1d04: 'c',
  0x1d05: 'd',
  0x1d07: 'e',
  0xa730: 'f',
  0x0262: 'g',
  0x029c: 'h',
  0x026a: 'i',
  0x1d0a: 'j',
  0x1d0b: 'k',
  0x029f: 'l',
  0x1d0d: 'm',
  0x0274: 'n',
  0x1d0f: 'o',
  0x1d18: 'p',
  0xa7af: 'q',
  0x0280: 'r',
  0xa731: 's',
  0x1d1b: 't',
  0x1d1c: 'u',
  0x1d20: 'v',
  0x1d21: 'w',
  0x028f: 'y',
  0x1d22: 'z',
  0x210e: 'h',
  0x212c: 'b',
  0x2130: 'e',
  0x2131: 'f',
  0x210b: 'h',
  0x2110: 'i',
  0x2112: 'l',
  0x2133: 'm',
  0x211b: 'r',
  0x212f: 'e',
  0x210a: 'g',
  0x2134: 'o',
  0x212d: 'c',
  0x210c: 'h',
  0x2111: 'i',
  0x211c: 'r',
  0x2128: 'z',
};

/// Folds decorated Unicode letters/digits (mathematical
/// alphanumeric blocks, circled / parenthesized / squared
/// letters, circled digits, small capitals) to plain ASCII,
/// so a marker respelled with them reads as the plain spelling.
/// Returns null when [rune] is not a decorated form.
String? _decoratedFold(int rune) {
  final small = _smallCapsFold[rune];
  if (small != null) return small;
  // Circled, parenthesized, squared, and negative forms: each
  // block is 26 letters in alphabetical order.
  for (final start in const [
    0x24b6, // circled capitals
    0x24d0, // circled small
    0x249c, // parenthesized small
    0x1f150, // negative circled capitals
    0x1f130, // squared capitals
    0x1f170, // negative squared capitals
  ]) {
    if (rune >= start && rune < start + 26) {
      return String.fromCharCode(0x61 + rune - start);
    }
  }
  // Mathematical alphanumeric blocks: 26 capitals + 26 small.
  for (final start in const [
    0x1d400,
    0x1d434,
    0x1d468,
    0x1d49c,
    0x1d4d0,
    0x1d504,
    0x1d538,
    0x1d56c,
    0x1d5a0,
    0x1d5d4,
    0x1d608,
    0x1d63c,
    0x1d670,
  ]) {
    if (rune >= start && rune < start + 52) {
      return String.fromCharCode(0x61 + (rune - start) % 26);
    }
  }
  // Regional indicator symbols (the S/E/X indicators read as
  // `sex`): each block is 26 letters in alphabetical order.
  if (rune >= 0x1f1e6 && rune <= 0x1f1ff) {
    return String.fromCharCode(0x61 + rune - 0x1f1e6);
  }
  // Decimal digits in other scripts (Arabic-Indic, Devanagari,
  // Thai, ...) fold to plain digits, so an 18 in those digits
  // before the CJK prohibited marker reads as `18` plus that
  // marker. Each block is ten digits in order.
  for (final start in const [
    0x0660, // Arabic-Indic
    0x06f0, // Extended Arabic-Indic
    0x07c0, // NKo
    0x0966, // Devanagari
    0x09e6, // Bengali
    0x0a66, // Gurmukhi
    0x0ae6, // Gujarati
    0x0b66, // Oriya
    0x0be6, // Tamil
    0x0c66, // Telugu
    0x0ce6, // Kannada
    0x0d66, // Malayalam
    0x0e50, // Thai
    0x0ed0, // Lao
    0x0f20, // Tibetan
    0x1040, // Myanmar
    0x1090, // Myanmar Shan
    0x17e0, // Khmer
    0x1810, // Mongolian
    0x1946, // Limbu
    0x19d0, // New Tai Lue
    0x1a80, // Tai Tham Hora
    0x1a90, // Tai Tham Tham
    0x1b50, // Balinese
    0x1bb0, // Sundanese
    0x1c40, // Lepcha
    0x1c50, // Ol Chiki
    0xa620, // Vai
    0xa8d0, // Saurashtra
    0xa900, // Kayah Li
    0xa9d0, // Javanese
    0xa9f0, // Myanmar Tai Laing
    0xaa50, // Cham
    0xabf0, // Meetei Mayek
  ]) {
    if (rune >= start && rune < start + 10) return '${rune - start}';
  }
  if (rune == 0x24ea) return '0'; // circled zero
  for (final start in const [0x2460, 0x2474, 0x2488]) {
    if (rune >= start && rune < start + 20) return '${rune - start + 1}';
  }
  for (final start in const [0x2776, 0x2780, 0x278a]) {
    if (rune >= start && rune < start + 10) return '${rune - start + 1}';
  }
  if (rune >= 0x1d7ce && rune <= 0x1d7ff) {
    return '${(rune - 0x1d7ce) % 10}'; // mathematical digits
  }
  return null;
}

/// Lowercases and folds fullwidth forms, diacritics, combining
/// marks, and common Cyrillic/Greek homoglyphs to plain ASCII,
/// so every adult scan below sees one canonical spelling. The
/// leetspeak symbols `@`/`$` fold to `a`/`s` here; digit
/// leetspeak is handled as a scan variant in [_adultMarkerName]
/// because real markers (`r18`, `18plus`) contain digits.
String _foldMarkerText(String value) {
  // Percent-encoded spellings (`%68%65%6E%74%61%69` in an
  // identity or URL field, double-encoded included) decode
  // before scanning; an invalid escape keeps the raw text.
  var text = value;
  for (var i = 0; i < 3 && text.contains('%'); i++) {
    try {
      final decoded = Uri.decodeComponent(text);
      if (decoded == text) break;
      text = decoded;
    } on FormatException {
      break;
    } on ArgumentError {
      break;
    }
  }
  final buffer = StringBuffer();
  for (final rune in text.toLowerCase().runes) {
    final decorated = _decoratedFold(rune);
    if (decorated != null) {
      buffer.write(decorated);
      continue;
    }
    if (rune >= 0x0300 && rune <= 0x036f) continue; // combining mark
    // Zero-width, bidi/format controls, soft hyphen, and
    // variation selectors inserted inside a marker
    // (`18<ZWSP>\u7981`, `\u6210<ZWJ>\u4EBA`,
    // `\u6210<VS16>\u4EBA`) carry no meaning: drop them so
    // the marker reads as its plain spelling.
    if ((rune >= 0x200b && rune <= 0x200f) ||
        (rune >= 0x202a && rune <= 0x202e) ||
        (rune >= 0x2060 && rune <= 0x2064) ||
        rune == 0xfeff ||
        rune == 0x00ad ||
        rune == 0x180e ||
        (rune >= 0xfe00 && rune <= 0xfe0f) ||
        (rune >= 0xe0100 && rune <= 0xe01ef)) {
      continue;
    }
    // Superscript/subscript digits (`\u00B9\u2078\u7981`
    // is `18\u7981`) fold to plain digits.
    if (rune == 0x2070 || rune == 0x2080) {
      buffer.write('0');
      continue;
    }
    if (rune == 0x00b9) {
      buffer.write('1');
      continue;
    }
    if (rune == 0x00b2) {
      buffer.write('2');
      continue;
    }
    if (rune == 0x00b3) {
      buffer.write('3');
      continue;
    }
    if (rune >= 0x2074 && rune <= 0x2079) {
      buffer.writeCharCode(0x34 + rune - 0x2074);
      continue;
    }
    if (rune >= 0x2081 && rune <= 0x2089) {
      buffer.writeCharCode(0x31 + rune - 0x2081);
      continue;
    }
    if (rune == 0x3000) {
      buffer.write(' ');
      continue;
    }
    if (rune >= 0xff01 && rune <= 0xff5e) {
      final ascii = rune - 0xfee0;
      buffer.writeCharCode(
        ascii >= 0x41 && ascii <= 0x5a ? ascii + 0x20 : ascii,
      );
      continue;
    }
    if (rune == 0x40) {
      buffer.write('a'); // @
      continue;
    }
    if (rune == 0x24) {
      buffer.write('s'); // $
      continue;
    }
    if (rune == 0x00a7) {
      buffer.write('s'); // section sign leetspeak
      continue;
    }
    final folded = _markerFoldRunes[rune];
    if (folded != null) {
      buffer.write(folded);
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

String _normalizeMarkerName(String value) =>
    _foldMarkerText(value).replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Whether one marker value names adult content. The value may
/// be a string, a list of strings/maps at any position/length,
/// a single map (`genres: {name: Hentai}` — the shape some
/// providers emit, which string-list cleaning would silently
/// drop), or a map keyed by the marker itself
/// (`{hentai: true}`). Nesting past the payload depth cap is
/// treated as a marker: the gate fails closed rather than
/// recursing on a crafted row.
bool _adultMarkerName(Object? value, [int depth = 0]) {
  if (depth > transferMaxDepth) return true;
  if (value is List) {
    return value.any((item) => _adultMarkerName(item, depth + 1));
  }
  if (value is Map) {
    for (final entry in value.entries) {
      if (_adultMarkerName(entry.value, depth + 1)) return true;
      if (_adultMarkerName('${entry.key}', depth + 1) &&
          _flagTruthy(entry.value, depth + 1)) {
        return true;
      }
    }
    return false;
  }
  if (value is! String) return false;
  final folded = _foldMarkerText(value);
  // Strip a URL scheme only in its exact delimited form
  // (`http://` / `https://`): `https://example.com` must not
  // read as `httpsexamplecom` (a `sex` across the scheme
  // boundary), while a compound that merely starts with the
  // scheme letters (`HttpSexComedy`, `HttpsmutAnime`) or a
  // compound host (`http://sexcdn...`, `http://sexcomedy...`)
  // keeps every letter and is caught in full.
  var scanText = folded.trimLeft();
  if (scanText.startsWith('https://')) {
    scanText = scanText.substring('https://'.length);
  } else if (scanText.startsWith('http://')) {
    scanText = scanText.substring('http://'.length);
  }
  // CJK/Korean adult classifications normalization would erase:
  // `18\u7981` (18-and-over prohibited), `\u6210\u4EBA` (adult),
  // `18\u6B73\u4EE5\u4E0A` (18 and over), and Korean
  // `\uC131\uC778` (adult). Other-script digits already folded
  // to plain digits above, so they read as `18` here too.
  final cjkCompact = scanText.replaceAll(
    RegExp(r'[^a-z0-9\u7981\u6210\u4EBA\u6B72\u6B73\u4EE5\u4E0A\uC131\uC778]'),
    '',
  );
  if (cjkCompact.contains('18\u7981') ||
      cjkCompact.contains('\u6210\u4EBA') ||
      cjkCompact.contains('18\u6B73') ||
      cjkCompact.contains('18\u6B72') ||
      cjkCompact.contains('\uC131\uC778')) {
    return true;
  }
  final tokens = scanText
      .split(RegExp(r'[^a-z0-9+]+'))
      .where((token) => token.isNotEmpty);
  // Whole-token markers that are not safe as substrings
  // (`xxxHOLiC` is a real, non-adult title shape).
  if (tokens.any(
    (token) =>
        token == 'xxx' ||
        token == 'smut' ||
        // Whole token only: `Sussex`/`Middlesex` stay innocent.
        token == 'sex' ||
        token == 'mature' ||
        token == '18+' ||
        token == 'r18+',
  )) {
    return true;
  }
  final normalized = scanText.replaceAll(RegExp(r'[^a-z0-9]'), '');
  // Leetspeak respellings (`h3ntai`, `3cchi`, `s3xual`,
  // `nud1ty`) fold digits back to letters as extra scan
  // variants; `1` is tried as both `i` and `l`. The plain
  // spelling is always scanned too, so digit markers (`r18`)
  // keep working.
  String leetFold(String input, String one) => input
      .replaceAll('0', 'o')
      .replaceAll('1', one)
      .replaceAll('3', 'e')
      .replaceAll('4', 'a')
      .replaceAll('5', 's')
      .replaceAll('7', 't');
  // Symbol leetspeak as an extra variant only, so the plain
  // separators keep their meaning (`Young|Adult`, `(Action)`):
  // `\u20ACcchi`, `(cchi`, `nud|ty`, `nud!ty`, `l\u20ACwd`,
  // and `><` as `x` (`se><ual`, `s3></`).
  final symbolNormalized = scanText
      .replaceAll('><', 'x')
      .replaceAll('\u20AC', 'e')
      .replaceAll('(', 'e')
      .replaceAll('|', 'i')
      .replaceAll('!', 'i')
      .replaceAll(RegExp(r'[^a-z0-9]'), '');
  for (final variant in [
    normalized,
    leetFold(normalized, 'i'),
    leetFold(normalized, 'l'),
    symbolNormalized,
    leetFold(symbolNormalized, 'i'),
    leetFold(symbolNormalized, 'l'),
  ]) {
    var scanned = variant;
    for (final innocent in _innocentMarkerNames) {
      scanned = scanned.replaceAll(innocent, '');
    }
    // The symbol variant turns a separator into a letter
    // (`Young|Adult` -> `young i adult`); that spelling of the
    // innocent genre is removed too.
    scanned = scanned.replaceAll(RegExp(r'young[a-z]adult'), '');
    if (_adultMarkerSubstrings.any(scanned.contains)) return true;
  }
  return false;
}

/// Whether a raw adult-flag value is truthy in any spelling a
/// provider emits: `true`, a positive number, `true`/`yes`/
/// `on`/`1`, or any of those wrapped in a list/map.
bool _flagTruthy(Object? value, [int depth = 0]) {
  if (depth > transferMaxDepth) return true;
  if (value is bool) return value;
  // A negative sentinel (`adultsOnly: -1`) is unknown, not
  // safe: fail closed. Only an explicit zero is off.
  if (value is num) return !value.isFinite || value != 0;
  if (value is String) {
    final normalized = _normalizeMarkerName(value);
    return const {
          'true',
          'yes',
          '1',
          'on',
          'enabled',
          'enable',
          'y',
          't',
          'mature',
          'restricted',
          // Descriptor values providers emit for these flags
          // (`nudity: full`, `sexual: frequent`,
          // `erotic: present`, `isExplicit: graphic`, and the
          // genres-map form `{Ecchi: present}`).
          'present',
          'full',
          'frequent',
          'graphic',
          // Descriptor scale values (`nudity: strong`,
          // `sexual: severe`, `erotic: high`,
          // `isExplicit: some`).
          'strong',
          'severe',
          'high',
          'some',
          // More descriptor scale values (`nudity: moderate`,
          // `sexual: partial`, `erotic: pervasive`,
          // `isExplicit: intense`, `hasNudity: detected`).
          'moderate',
          'partial',
          'pervasive',
          'intense',
          'detected',
        }.contains(normalized) ||
        _adultMarkerName(value);
  }
  if (value is List) {
    return value.any((item) => _flagTruthy(item, depth + 1));
  }
  if (value is Map) {
    return value.values.any((item) => _flagTruthy(item, depth + 1));
  }
  return false;
}

/// Whether a raw `nsfw` value marks the row adult. The field
/// follows MyAnimeList semantics (`white` / `gray` / `black`),
/// so anything that is not an explicitly safe state is adult:
/// `black`, `gray`, `on`, `[true]`, and any other named state
/// a peer invents. Only `white`/`false`/`off`/`0` (and their
/// list-wrapped forms) are safe.
bool _nsfwFlagAdult(Object? value, [int depth = 0]) {
  if (depth > transferMaxDepth) return true;
  // The field is present but carries no safe proof (`null`,
  // `[]`, `{}`, `''`): fail closed for a Kids bucket rather
  // than reading an absent state as a safe one.
  if (value == null) return true;
  if (value is bool) return value;
  // `nsfw: -1` is an unknown sentinel, not a safe state.
  if (value is num) return !value.isFinite || value != 0;
  if (value is String) {
    final normalized = _normalizeMarkerName(value);
    if (normalized.isEmpty) return true;
    return !const {
      'white',
      'false',
      'no',
      '0',
      'off',
      'safe',
      'none',
      'green',
      'clear',
    }.contains(normalized);
  }
  if (value is List) {
    return value.isEmpty ||
        value.any((item) => _nsfwFlagAdult(item, depth + 1));
  }
  if (value is Map) {
    return value.isEmpty ||
        value.values.any((item) => _nsfwFlagAdult(item, depth + 1));
  }
  return true;
}

/// Whether a rating/classification string is a known adult
/// code in any spelling, consistently for every rating field
/// name (`rating`, `contentRating`, `ageRating`,
/// `maturityRating`, `maturity`, `classification`): `AO`,
/// `Rx`, bare `18`/`18+`, `Mature` (incl. `Mature 17+`),
/// `TV-MA`, `NC-17`, `R+`, `MA15+`, `CERO Z`, `X-rated` and
/// its reversed spellings (`Rated X`, `rated-x`, `X Rating`,
/// `X certificate`, `Certificate X`), the compounds `X18`,
/// `18R`, `AO18`, `Rx18`, and bare `R`/`X`.
/// Compared on the folded, separator-free form, so `TV - MA`,
/// `CERO-Z`, and fullwidth spellings count too.
bool _adultRatingCode(String value) {
  final folded = _foldMarkerText(value);
  final normalized = folded.replaceAll(RegExp(r'[^a-z0-9]'), '');
  if (normalized.startsWith('mature') ||
      normalized.contains('tvma') ||
      normalized.contains('nc17') ||
      normalized.contains('ceroz') ||
      normalized.contains('ma15') ||
      normalized.contains('xrated') ||
      const {'ao', 'rx', '18', 'x', 'r'}.contains(normalized)) {
    return true;
  }
  final tokens = folded
      .split(RegExp(r'[^a-z0-9+]+'))
      .where((token) => token.isNotEmpty)
      .toList();
  // Reversed X forms as adjacent tokens, so an innocent word
  // that merely starts with `x` (`Rated Xylophone`) stays safe,
  // plus the separator-free compounds (`RatedX`, `XRating`,
  // `XCertificate`, `CertificateX`).
  for (var i = 0; i + 1 < tokens.length; i++) {
    if (const {
      'rated x',
      'x rating',
      'x certificate',
      'certificate x',
      'x certification',
      'certification x',
    }.contains('${tokens[i]} ${tokens[i + 1]}')) {
      return true;
    }
  }
  if (const {
    'ratedx',
    'xrating',
    'xcertificate',
    'certificatex',
    'xcertification',
    'certificationx',
  }.contains(normalized)) {
    return true;
  }
  return tokens.any(
    (token) => const {
      'ao',
      'rx',
      '18',
      '18+',
      'r+',
      'ma15+',
      'mature',
      // Compound adult codes, whole-token only.
      'x18',
      'x18+',
      '18r',
      'ao18',
      'ao18+',
      'rx18',
      'rx18+',
    }.contains(token),
  );
}

/// Whether a raw age-rating value (`contentRating`,
/// `ageRating`, `minimumAge`, ...) puts the row at 18 or
/// over: a number >= 18, or a string naming an age in
/// 18..99 (`18`, `18+`, `R18+`, `ages 18 and up`), or an
/// adult marker name, in any list/map wrapping.
bool _ageRatingAdult(Object? value, [int depth = 0]) {
  if (depth > transferMaxDepth) return true;
  if (value is bool) return value;
  if (value is num) return value.isFinite && value >= 18;
  if (value is String) {
    if (_adultMarkerName(value) || _adultRatingCode(value)) return true;
    for (final run in RegExp(r'\d+').allMatches(_foldMarkerText(value))) {
      final age = int.tryParse(run.group(0)!);
      if (age != null && age >= 18 && age <= 99) return true;
    }
    return false;
  }
  if (value is List) {
    return value.any((item) => _ageRatingAdult(item, depth + 1));
  }
  if (value is Map) {
    return value.values.any((item) => _ageRatingAdult(item, depth + 1));
  }
  return false;
}

/// Whether a raw generic rating/classification value names
/// adult content, with the same code table as the age-rating
/// fields. A bare number here is usually a score, not an age,
/// so only the exact adult code `18` counts numerically.
bool _genericRatingAdult(Object? value, [int depth = 0]) {
  if (depth > transferMaxDepth) return true;
  if (value is num) return value == 18;
  if (value is String) {
    if (_adultRatingCode(value)) return true;
    return _adultMarkerName(value);
  }
  if (value is List) {
    return value.any((item) => _genericRatingAdult(item, depth + 1));
  }
  if (value is Map) {
    return value.values.any((item) => _genericRatingAdult(item, depth + 1));
  }
  return false;
}

/// Whether a raw `esrb` value is an adult ESRB rating: the
/// shared age-rating codes plus bare `M` (Mature 17+), which
/// is only an adult code in this field, not as a generic
/// rating score.
bool _esrbAdult(Object? value, [int depth = 0]) {
  if (depth > transferMaxDepth) return true;
  if (value is String) {
    final tokens = _foldMarkerText(value)
        .split(RegExp(r'[^a-z0-9+]+'))
        .where((token) => token.isNotEmpty);
    if (tokens.contains('m')) return true;
  }
  if (value is List) {
    return value.any((item) => _esrbAdult(item, depth + 1));
  }
  if (value is Map) {
    return value.values.any((item) => _esrbAdult(item, depth + 1));
  }
  return _ageRatingAdult(value, depth);
}

/// Whether a raw `cero` value is an adult CERO rating: the
/// shared age-rating codes plus bare `Z` (18+) and `D` (17+),
/// which are only adult codes in this field.
bool _ceroAdult(Object? value, [int depth = 0]) {
  if (depth > transferMaxDepth) return true;
  if (value is String) {
    final tokens = _foldMarkerText(value)
        .split(RegExp(r'[^a-z0-9+]+'))
        .where((token) => token.isNotEmpty);
    if (tokens.contains('z') || tokens.contains('d')) return true;
  }
  if (value is List) {
    return value.any((item) => _ceroAdult(item, depth + 1));
  }
  if (value is Map) {
    return value.values.any((item) => _ceroAdult(item, depth + 1));
  }
  return _ageRatingAdult(value, depth);
}

/// Whether a raw `maturityLevel` value names adult content:
/// an age/adult rating (`Mature`, `Adult`, `18`) or a
/// descriptor level (`high`, `strong`). A bare number is an
/// age here, so only 18+ counts numerically.
bool _maturityLevelAdult(Object? value, [int depth = 0]) {
  if (depth > transferMaxDepth) return true;
  if (value is num) return value.isFinite && value >= 18;
  if (value is String) {
    return _ageRatingAdult(value, depth) || _flagTruthy(value, depth);
  }
  if (value is List) {
    return value.any((item) => _maturityLevelAdult(item, depth + 1));
  }
  if (value is Map) {
    return value.values
        .any((item) => _maturityLevelAdult(item, depth + 1));
  }
  return false;
}

/// Whether the RAW row carries adult evidence in any field
/// that can mark a row adult, checked before truncation or
/// cleaning can erase it: every `genres` item (past position
/// 32, padded past 64 chars, compound, or in `{name: ...}`
/// map form — cleaning would drop all of those), the
/// classification fields `type`/`category`/`status`/
/// `savedFrom`/`dubBadge`, the identity fields
/// `sourceId`/`id`/`showId`/`key` (a slug naming the marker
/// is the same evidence wherever it sits), a marker segment
/// in a URL field, and raw non-allowlist adult flags/ratings
/// (`nsfw: black`, `adultOnly: true`, `contentRating: R18+`,
/// `minimumAge: 18`) that cleaning would silently drop.
/// Titles are deliberately not scanned: a title is the content
/// itself, not a classification, and the `isAdult` proof gate
/// already governs unproven rows.
bool _rawRowHasAdultMarker(Map<dynamic, dynamic> raw) {
  for (final field in const [
    'genres',
    'type',
    'category',
    'status',
    'savedFrom',
    'dubBadge',
    'sourceId',
    'id',
    'showId',
    'key',
    'episodeId',
    'chapterId',
    'imdbId',
    'url',
    'showUrl',
    'episodeUrl',
    'chapterUrl',
    'cover',
    'banner',
    'thumbnail',
  ]) {
    if (_adultMarkerName(raw[field])) return true;
  }
  for (final entry in raw.entries) {
    final key = _normalizeKey('${entry.key}');
    final value = entry.value;
    if (const {'nsfw', 'isnsfw', 'nsfwflag'}.contains(key)) {
      if (_nsfwFlagAdult(value)) return true;
    } else if (const {
      'adult',
      'isadult',
      'adultonly',
      'isadultonly',
      'adultsonly',
      'isadultsonly',
      'adultcontent',
      'isadultcontent',
      'isexplicit',
      'erotic',
      'sexual',
      'sexualcontent',
      'ecchi',
      'lewd',
      'nudity',
      'mature',
      'ismature',
      'maturecontent',
      'explicit',
      'explicitcontent',
      'hentai',
      'erotica',
      'porn',
      'pornographic',
      'xxx',
      'agerestricted',
      'restricted',
      'iserotic',
      'hasnudity',
      'containsnudity',
      'containssexualcontent',
      'adultflag',
      'foradults',
      'isecchi',
      'lewdcontent',
      'hassexualcontent',
      'eroticcontent',
      'nudityflag',
      'adultcontentflag',
      'containseroticcontent',
      'hasexplicitcontent',
      'haseroticcontent',
      'sexualcontentflag',
      'explicitcontentflag',
      'containsexplicitcontent',
      'adultonlyflag',
    }.contains(key)) {
      if (_flagTruthy(value)) return true;
    } else if (const {
      'contentrating',
      'agerating',
      'maturityrating',
      'minimumage',
      'minage',
      'agelimit',
      'minimumagerating',
      'requiredage',
      'certification',
      'rated',
      'pegi',
      'ageclassification',
      'ratingcode',
      'parentalrating',
      'contentclassification',
      'certificate',
      'fsk',
      'recommendedage',
      'maturityclassification',
    }.contains(key)) {
      if (_ageRatingAdult(value)) return true;
    } else if (key == 'cero') {
      if (_ceroAdult(value)) return true;
    } else if (key == 'esrb') {
      if (_esrbAdult(value)) return true;
    } else if (key == 'maturitylevel') {
      if (_maturityLevelAdult(value)) return true;
    } else if (const {
      'rating',
      'maturity',
      'classification',
    }.contains(key)) {
      if (_genericRatingAdult(value)) return true;
    }
  }
  return false;
}

bool _rowAdultForKids(Map<dynamic, dynamic> row) =>
    row['isAdult'] != false || _rawRowHasAdultMarker(row);

int _updatedAt(Map<String, dynamic> row) {
  final value = row['updatedAt'] ?? row['updatedMs'];
  return value is num ? value.toInt() : 0;
}

/// Order-insensitive deep equality: a stored row's field order
/// depends on whichever writer produced it, so map comparison
/// canonicalizes keys recursively before encoding.
bool _deepEquals(Object? a, Object? b) {
  Object? canonical(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((k) => '$k').toList()..sort();
      return {for (final key in keys) key: canonical(value[key])};
    }
    if (value is List) return [for (final item in value) canonical(item)];
    return value;
  }

  return jsonEncode(canonical(a)) == jsonEncode(canonical(b));
}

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
      // Raw-row adult check BEFORE cleaning/truncation: a
      // crafted payload object that never went through
      // validation cannot hide its marker past the genre cap,
      // inside an over-long item/category, or in `type`.
      if (kidsBucket &&
          collection != 'listStatus' &&
          raw['isAdult'] == false &&
          _rawRowHasAdultMarker(raw)) {
        adultRejected++;
        continue;
      }
      final row = _cleanRow(collection, raw, nowMs: planNowMs);
      if (row == null) {
        rejected++;
      } else if (kidsBucket &&
          (collection == 'listStatus' || _rowAdultForKids(row))) {
        // Adult content never lands in a Kids bucket. Only a row
        // explicitly proven safe (`isAdult: false`, and no known
        // adult genre) may land, whoever sent it: the sender
        // profile's claimed isKids flag is peer-supplied and must
        // not open the gate for its own unflagged rows. List
        // status is withheld entirely: its write value is a bare
        // status string that carries no proof the commit/journal
        // layer could re-verify. Refused rows are counted in the
        // preview, never silently merged.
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
      final yearFill = collection == 'myList' && currentRow != null
          ? _yearFillRow(row, currentRow, planNowMs)
          : null;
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
      } else if (yearFill != null) {
        // Existing wins whole — except a release year it never
        // recorded and the sender proves. [_yearFillRow] only
        // produces a write when cleaning the existing production
        // row is lossless (null-valued keys aside) and the journal
        // can restore the previous row verbatim; anything else
        // stays untouched rather than losing fields.
        updatedRows++;
        writes.add(TransferWrite(box, scopedKey, yearFill));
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
    senderIsKids: senderIsKids,
    targetIsKids: kidsBucket,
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

/// Whether [value] is a profile list a commit/journal may write.
///
/// The list is the whole profile definition set, so it is held to
/// exactly what a legitimate plan produces:
/// - never empty, bounded, unique ids;
/// - every existing definition it keeps is verbatim (null-valued
///   optional fields aside), legacy ids included — name and
///   `isKids` of an existing profile can never be changed here;
/// - a plan write keeps every existing profile and adds at most
///   one new, clean, strictly-valid-id profile (a new legacy id
///   is always refused: scoped keys `p:a::b::...` would
///   prefix-collide with profile `a`'s bucket);
/// - a journal restore is the exact inverse of such a plan: the
///   previous list verbatim, or that list with the one profile
///   the plan added ([addedProfileId], recorded in the journal
///   entry at commit time) removed from the end. Deleting or
///   renaming anything else, or adding a profile beside existing
///   ones, is refused. The one exception is a restore into an
///   empty store, which may bring back a single clean profile.
bool _validProfileList(
  Object? value,
  List<Map<String, dynamic>> existingProfiles, {
  required bool journal,
  String? addedProfileId,
}) {
  if (value is! List || value.isEmpty || value.length > transferMaxProfiles) {
    return false;
  }
  Map<String, dynamic> withoutNulls(Map<String, dynamic> profile) => {
    for (final e in profile.entries)
      if (e.value != null) e.key: e.value,
  };
  final existingById = <String, Map<String, dynamic>>{};
  for (final profile in existingProfiles) {
    final id = profile['id'];
    if (id is String && id.isNotEmpty) existingById[id] = profile;
  }
  final ids = <String>[];
  final seen = <String>{};
  var additions = 0;
  for (final entry in value) {
    if (entry is! Map) return false;
    final profile = Map<String, dynamic>.from(entry);
    final id = profile['id'];
    if (id is! String || id.isEmpty || id.length > 128 || !seen.add(id)) {
      return false;
    }
    ids.add(id);
    final existing = existingById[id];
    if (existing != null) {
      // Existing definition: verbatim or refused. This is what
      // stops a crafted plan/journal flipping a legacy profile's
      // isKids flag or renaming it under the guise of a restore.
      if (!_deepEquals(withoutNulls(existing), withoutNulls(profile))) {
        return false;
      }
      continue;
    }
    additions++;
    // New profile: clean adoptable shape only, strict id only.
    if (!isValidProfileId(id)) return false;
    if (profile.keys.any((k) => !transferProfileFields.contains(k))) {
      return false;
    }
    final name = profile['name'];
    if (name is! String ||
        name.trim().isEmpty ||
        name.length > transferMaxProfileNameLength ||
        profileTextHasUnsafeChars(name)) {
      return false;
    }
    if (!_deepEquals(_cleanProfile(profile), withoutNulls(profile))) {
      return false;
    }
  }
  // Kept existing profiles stay in their stored relative order.
  final keptInValueOrder = [
    for (final id in ids)
      if (existingById.containsKey(id)) id,
  ];
  final keptInExistingOrder = [
    for (final id in existingById.keys)
      if (seen.contains(id)) id,
  ];
  if (!_deepEquals(keptInValueOrder, keptInExistingOrder)) return false;

  final deletions = [
    for (final id in existingById.keys)
      if (!seen.contains(id)) id,
  ];
  if (!journal) {
    return deletions.isEmpty && additions <= 1;
  }
  if (deletions.isEmpty) {
    if (additions == 0) return true;
    // Restore into an empty store: one clean profile only.
    return existingById.isEmpty && additions == 1 && ids.length == 1;
  }
  // Exact inverse of a plan that appended [addedProfileId].
  return additions == 0 &&
      deletions.length == 1 &&
      deletions.single == addedProfileId &&
      existingById.keys.last == addedProfileId;
}

/// Resolves the bucket a library key belongs to, or null when the
/// key shape is not one a plan could have written. A hashed
/// bucket segment (`p:h:<md5>::...`, profile ids of 97-128 chars
/// hash into the scope prefix) is accepted only when a known
/// profile definition hashes to exactly that segment.
({String bucketId, String remainder})? _libraryKeyBucket(
  String collection,
  String key,
  List<Map<String, dynamic>> knownProfiles,
) {
  if (key.isEmpty || key.length > 1024) return null;
  if (!key.startsWith('p:')) {
    if (transferKeyedKeyHasExcessSegments(collection, key)) return null;
    return (bucketId: kDefaultProfileId, remainder: key);
  }
  final sep = key.indexOf('::', 2);
  if (sep <= 2) return null;
  final segment = key.substring(2, sep);
  final remainder = key.substring(sep + 2);
  if (remainder.isEmpty || remainder.startsWith('p:')) return null;
  if (transferKeyedKeyHasExcessSegments(collection, remainder)) return null;
  if (segment == kGuestProfileId || isValidProfileId(segment)) {
    return (bucketId: segment, remainder: remainder);
  }
  if (RegExp(r'^h:[0-9a-f]{32}$').hasMatch(segment)) {
    for (final profile in knownProfiles) {
      final id = profile['id'];
      if (id is String && hiveKey(id, maxBytes: 96) == segment) {
        return (bucketId: id, remainder: remainder);
      }
    }
  }
  return null;
}

bool _isKidsBucket(
  String bucketId,
  List<Map<String, dynamic>> knownProfiles,
) =>
    bucketId != kGuestProfileId &&
    knownProfiles.any(
      (profile) => profile['id'] == bucketId && profile['isKids'] == true,
    );

/// Library-row validation shared by plan writes and journal
/// restores: exactly the payload rules. Allowlisted fields only
/// (a `coverHeaders` or any other extra field refuses the row),
/// safe URLs, no forbidden field under any spelling, identity
/// bound to the key (a hashed `h:` key must be the md5 of this
/// row's own identity), and no adult or unproven row into a
/// known Kids bucket. List status carries no proof in its bare
/// status string, so it never lands in a Kids bucket here.
bool _validLibraryWrite(
  String collection,
  String key,
  Object? value, {
  required bool existed,
  required List<Map<String, dynamic>> knownProfiles,
  bool journal = false,
}) {
  final bucket = _libraryKeyBucket(collection, key, knownProfiles);
  if (bucket == null) return false;
  if (!existed) return true;
  final kidsBucket = _isKidsBucket(bucket.bucketId, knownProfiles);
  if (collection == 'listStatus') {
    return !kidsBucket && _allowedListStatuses.contains(value);
  }
  if (value is! Map) return false;
  // Raw-row adult check BEFORE cleaning/equality, the same
  // gate the plan applies: a hand-crafted plan or journal row
  // hiding its marker past the genre cap, inside an over-long
  // or compound item/category, in `type`/`status`, in a raw
  // flag/rating, or in its identity fields never lands in (or
  // is restored into) a Kids bucket. The write key's remainder
  // is scanned too: a keyed row's value carries no `key`
  // field, so `p:kid::s::hentai::chap1` would otherwise be
  // the one identity the gate never read.
  if (kidsBucket &&
      (_rawRowHasAdultMarker(value) ||
          _adultMarkerName(bucket.remainder))) {
    return false;
  }
  if (scanForbiddenTransferKeys(value).isNotEmpty) return false;
  final row = Map<String, dynamic>.from(value);
  final nowMs = DateTime.now().millisecondsSinceEpoch;
  // A plan write is exactly a cleaned row, nulls and all refused.
  // A journal restore is the exact inverse of a commit, and the
  // previous value it snapshots is the receiver's own Hive row —
  // `MediaItem.toJson()` shape, many null-valued keys included.
  // Nulls carry no data (the profile-list validation already
  // treats them so), so a restore may carry them; every non-null
  // field must still clean to itself, allowlist included, so a
  // crafted journal gains nothing from the tolerance.
  final comparable = journal ? _withoutNulls(row) : row;
  if (collection == 'readPositions') {
    final cleaned = _cleanRow(
      collection,
      {...row, 'key': bucket.remainder},
      nowMs: nowMs,
    );
    if (cleaned == null) return false;
    cleaned.remove('key');
    if (!_deepEquals(cleaned, comparable)) return false;
    return !kidsBucket || !_rowAdultForKids(row);
  }
  final cleaned = _cleanRow(collection, row, nowMs: nowMs);
  if (cleaned == null || !_deepEquals(cleaned, comparable)) return false;
  final idField = collection == 'myList' ? 'id' : 'showId';
  final identity = '${row['sourceId']}::${row[idField]}';
  final bound =
      bucket.remainder == identity ||
      bucket.remainder == hiveKey(identity) ||
      bucket.remainder == 'h:${md5.convert(utf8.encode(identity))}';
  if (!bound) return false;
  return !kidsBucket || !_rowAdultForKids(row);
}

const Map<String, String> _libraryBoxes = {
  'my_list': 'myList',
  'watch_history': 'history',
  'read_history': 'readHistory',
  'read_positions': 'readPositions',
  'list_status': 'listStatus',
};

/// Per-box + per-key + value-shape allowlist for a single Hive
/// write, used by the commit/journal layer as defense in depth:
/// even a hand-crafted plan or journal entry may only write what
/// the plan itself could have produced. [existingProfiles] is the
/// profile list currently stored under a `viewer_profiles` write
/// key; [knownProfiles] is every profile definition on the
/// device (plus any the same plan/journal names), used to tell a
/// Kids bucket and a hashed long-id bucket from an invented one.
bool isValidTransferWrite(
  String box,
  String key,
  Object? value, {
  List<Map<String, dynamic>> existingProfiles = const [],
  List<Map<String, dynamic>>? knownProfiles,
}) {
  final collection = _libraryBoxes[box];
  if (collection != null) {
    return _validLibraryWrite(
      collection,
      key,
      value,
      existed: true,
      knownProfiles: knownProfiles ?? existingProfiles,
    );
  }
  if (box == 'viewer_profiles') {
    if (!key.startsWith('profiles:') || key.length <= 'profiles:'.length) {
      return false;
    }
    if (scanForbiddenTransferKeys(value).isNotEmpty) return false;
    return _validProfileList(value, existingProfiles, journal: false);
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

/// Journal-restore variant of [isValidTransferWrite]: the same
/// validation as a plan write, library rows included, because a
/// crafted journal must not restore a value no real commit could
/// have snapshotted from a payload-shaped row. The honest cost:
/// a pre-existing row outside the transfer allowlist (extra
/// fields such as `coverHeaders`, an http cover, an unproven row
/// in a Kids bucket) cannot be journal-restored, so a commit
/// overwriting it cannot roll back through the journal.
/// [addedProfileId] is the profile the interrupted plan added,
/// recorded in the journal entry at commit time; it is the only
/// profile a restore may remove.
bool isValidJournalRestore(
  String box,
  String key,
  Object? value, {
  required bool existed,
  List<Map<String, dynamic>> existingProfiles = const [],
  List<Map<String, dynamic>>? knownProfiles,
  String? addedProfileId,
}) {
  final collection = _libraryBoxes[box];
  if (collection != null) {
    return _validLibraryWrite(
      collection,
      key,
      value,
      existed: existed,
      knownProfiles: knownProfiles ?? existingProfiles,
      journal: true,
    );
  }
  if (box == 'viewer_profiles') {
    if (!key.startsWith('profiles:') || key.length <= 'profiles:'.length) {
      return false;
    }
    if (!existed) {
      // Deleting the whole list key is the inverse of a plan
      // that created it holding exactly the added profile.
      return existingProfiles.isEmpty ||
          (existingProfiles.length == 1 &&
              existingProfiles.single['id'] == addedProfileId);
    }
    if (scanForbiddenTransferKeys(value).isNotEmpty) return false;
    return _validProfileList(
      value,
      existingProfiles,
      journal: true,
      addedProfileId: addedProfileId,
    );
  }
  if (!transferSettingsAllowlist.containsKey(box)) return false;
  if (!existed) {
    // Deleting a key on rollback: the key itself must still be
    // one a real commit could have written.
    return _settingsSpecs[box]?.containsKey(key) ?? false;
  }
  // Same value validation as a plan write: enum/locale/tab/font
  // allowlists and numeric ranges included, not just the type.
  final cleaned = _cleanSettings({
    box: {key: value},
  });
  return cleaned[box]?[key] != null &&
      _deepEquals(cleaned[box]![key], value);
}
