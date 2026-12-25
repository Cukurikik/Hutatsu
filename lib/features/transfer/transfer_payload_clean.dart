part of 'transfer_payload.dart';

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
    this.dropOutOfRange = false,
    this.httpsOnly = false,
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

  /// Release year: wrong type or outside 1900..2100 drops, never clamps.
  final bool dropOutOfRange;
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
    'genres': _Spec(_FieldKind.stringList, maxLength: 64),
    // AY11: catalogue tags/creators ride the saved row like
    // genres; without allowlisting them the production toJson
    // row shape is refused whole (release-year fill included).
    'tags': _Spec(_FieldKind.stringList, maxLength: 64),
    'creators': _Spec(_FieldKind.stringList, maxLength: 128),
    'status': _shortStr,
    'score': _Spec(_FieldKind.integer, min: 0, max: 100),
    'releaseYear': _Spec(_FieldKind.integer, min: 1900, max: 2100, dropOutOfRange: true),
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
      if (spec.dropOutOfRange) {
        return value is num &&
                value.isFinite &&
                value == value.truncate() &&
                value >= spec.min! &&
                value <= spec.max!
            ? value.toInt()
            : null;
      }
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
    // Siklus253: posterAccent bool nyata ada di allowlist
    // tapi dulu tanpa spec, jadi payload membuangnya
    // diam-diam sesudah snapshot membawanya.
    'posterAccent': _bool,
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

/// Siklus252: tipe skalar settings yang tersimpan harus
/// cocok dengan spec kunci yang sama yang dipakai payload
/// membersihkannya; salah-tipe berarti ekspor akan
/// kehilangan nilai itu diam-diam. Kunci tanpa spec dan
/// nilai absen tidak dipaksa di sini.
bool transferSettingsScalarTypeMatches(
  String box,
  String key,
  Object? value,
) {
  if (value == null) return true;
  final spec = _settingsSpecs[box]?[key];
  if (spec == null) return true;
  final typeOk = switch (spec.kind) {
    _FieldKind.string || _FieldKind.url => value is String,
    _FieldKind.boolean => value is bool,
    _FieldKind.integer ||
    _FieldKind.number ||
    _FieldKind.timestamp =>
      value is num,
    _FieldKind.stringList =>
      value is List && value.every((item) => item is String),
  };
  if (!typeOk) return false;
  // Siklus255: num luar rentang spec/non-finite/integer
  // pecahan dulu lolos snapshot lalu diclamp/dipotong/
  // dibuang _cleanValue diam-diam; nilai harus persis
  // rentang spec yang sama, sah bertahan apa adanya.
  if (spec.kind == _FieldKind.integer ||
      spec.kind == _FieldKind.number) {
    final numValue = value as num;
    if (!numValue.isFinite) return false;
    if (spec.kind == _FieldKind.integer &&
        numValue != numValue.truncate()) {
      return false;
    }
    if (spec.min != null && numValue < spec.min!) return false;
    if (spec.max != null && numValue > spec.max!) return false;
  }
  // Siklus254: enum salah-isi bertipe benar dulu lolos
  // snapshot lalu dibuang _cleanSettings diam-diam;
  // nilai harus persis allowlist payload yang sama.
  final enumValues = _settingsEnumAllowlist[box]?[key];
  if (enumValues != null) return enumValues.contains(value);
  if (box == 'locale_prefs') return _allowedLocales.contains(value);
  if (box == 'nav_prefs' && key == 'start') {
    return _allowedTabs.contains(value);
  }
  if (box == 'nav_prefs' && key == 'style') {
    return value == 'dock' || value == 'liquid';
  }
  if (box == 'nav_prefs' && key == 'tabs') {
    // Siklus256: tabs duplikat/kosong/>5 dulu lolos
    // snapshot lalu didedupe/dipotong/dibuang
    // _cleanSettings diam-diam; bentuk harus persis
    // yang payload pertahankan, sah bertahan apa adanya.
    final tabs = value as List;
    return tabs.isNotEmpty &&
        tabs.length <= 5 &&
        tabs.toSet().length == tabs.length &&
        tabs.every(_allowedTabs.contains);
  }
  if (box == 'reader_prefs' && key == 'fontFamily') {
    return _allowedReaderFonts.contains(value);
  }
  return true;
}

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

