/// Validasi bersama plugin ekstensi: teks bersih, URL https kanonik,
/// host privat, dan penolakan kredensial.
///
/// Semua fungsi murni dan fail-closed: nilai yang tidak terbukti aman
/// dianggap tidak valid. Tidak ada network di sini.
library;

import '../hutatsu_ext/hutatsu_ext_catalog.dart';

/// Batas panjang teks tampil (judul, label, nama).
const int hutatsuExtPluginMaxTitleLength = 200;

/// True bila [text] bersih untuk ditampilkan/dipercaya sebagai label:
/// tidak kosong sesudah trim, tanpa spasi tepi, tanpa karakter kontrol,
/// bidi, invisible, atau lone surrogate.
bool hutatsuExtPluginTextClean(String text, {int maxLength = 200}) {
  if (text.isEmpty || text.length > maxLength) return false;
  if (text != text.trim()) return false;
  final units = text.codeUnits;
  for (var i = 0; i < units.length; i++) {
    var unit = units[i];
    if (unit >= 0xd800 && unit <= 0xdbff) {
      if (i + 1 >= units.length) return false;
      final next = units[i + 1];
      if (next < 0xdc00 || next > 0xdfff) return false;
      // Code point astral utuh: tag, variation selector suplemen,
      // private-use, dan penanda musik tak terlihat ditolak.
      unit = 0x10000 + ((unit - 0xd800) << 10) + (next - 0xdc00);
      i++;
      if (_astralInvisible(unit)) return false;
      continue;
    }
    if (unit >= 0xdc00 && unit <= 0xdfff) return false;
    // C0 + DEL + C1.
    if (unit < 0x20 || (unit >= 0x7f && unit <= 0x9f)) return false;
    // Spasi non-ASCII (NBSP, en/em space, ideographic, dst):
    // hanya spasi ASCII yang sah sebagai pemisah tampil.
    if (unit == 0x00a0 ||
        (unit >= 0x2000 && unit <= 0x200a) ||
        unit == 0x202f ||
        unit == 0x205f ||
        unit == 0x3000) {
      return false;
    }
    // Private-use BMP.
    if (unit >= 0xe000 && unit <= 0xf8ff) return false;
    // Variation selector BMP (termasuk FE0F).
    if (unit >= 0xfe00 && unit <= 0xfe0f) return false;
    if (_invisibleOrBidi.contains(unit)) return false;
  }
  return true;
}

bool _astralInvisible(int codePoint) {
  // Tag characters + variation selector suplemen.
  if (codePoint >= 0xe0000 && codePoint <= 0xe01ef) return true;
  // Penanda musik tak terlihat (begin/end beam/tie/slur/phrase).
  if (codePoint >= 0x1d173 && codePoint <= 0x1d17a) return true;
  // Private-use astral.
  if (codePoint >= 0xf0000 && codePoint <= 0xffffd) return true;
  if (codePoint >= 0x100000 && codePoint <= 0x10fffd) return true;
  return false;
}

const Set<int> _invisibleOrBidi = <int>{
  0x00ad, // soft hyphen
  0x034f, // combining grapheme joiner
  0x061c, // arabic letter mark
  0x115f, 0x1160, // hangul filler
  0x17b4, 0x17b5, // khmer inherent aq/aa
  0x180e, // mongolian vowel separator
  0x200b, 0x200c, 0x200d, 0x200e, 0x200f, // zwsp/zwnj/zwj/lrm/rlm
  0x202a, 0x202b, 0x202c, 0x202d, 0x202e, // bidi embedding/override
  0x2060, 0x2061, 0x2062, 0x2063, 0x2064, 0x2065, // word joiner + invisible
  0x2066, 0x2067, 0x2068, 0x2069, // bidi isolates
  0x2800, // braille blank
  0x3164, // hangul filler
  0xfeff, // BOM / zero width no-break space
  0xffa0, // halfwidth hangul filler
};

/// Normalisasi nama field untuk deteksi kredensial: huruf kecil,
/// hanya alfanumerik (`api_key`, `apiKey`, `API-KEY` semua jadi
/// `apikey`).
String hutatsuExtPluginNormalizeField(String field) =>
    field.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

const List<String> _credentialNeedles = <String>[
  'credential',
  'password',
  'passwd',
  'pwd',
  'secret',
  'apikey',
  'accesskey',
  'authkey',
  'encryptionkey',
  'signingkey',
  'masterkey',
  'sessionkey',
  'sessionid',
  'accesstoken',
  'refreshtoken',
  'authtoken',
  'sessiontoken',
  'privatekey',
  'clientsecret',
  'authorization',
  'signature',
  'cookie',
  'jwt',
];

const Set<String> _credentialExact = <String>{
  'token',
  'auth',
  'pwd',
  'session',
  'bearer',
  'key',
  'jwt',
  'sig',
};

/// True bila nama field/query mengisyaratkan kredensial.
///
/// Nama jinak sengaja TIDAK tertangkap: `author`/`compass`/
/// `passport`/`monkey`/`pinterest`/`keyboard` sah — jarumnya
/// senyawa spesifik (`authkey`, bukan `auth`/`key` di tengah kata).
bool hutatsuExtPluginFieldIsCredential(String field) {
  final normalized = hutatsuExtPluginNormalizeField(field);
  if (_credentialExact.contains(normalized)) return true;
  for (final needle in _credentialNeedles) {
    if (normalized.contains(needle)) return true;
  }
  // Senyawa berakhiran token: usertoken, jwttoken, dst.
  if (normalized.length > 5 && normalized.endsWith('token')) return true;
  return false;
}

/// Decode persen berulang sampai stabil (maks 4 lapis) agar
/// double-encoding (`%2561pi_key`, `/%2574oken/`) tidak lolos.
/// Null bila encoding rusak / masih ter-encode sesudah 4 lapis.
String? _fullyDecode(String value) {
  var current = value;
  for (var round = 0; round < 4; round++) {
    if (!RegExp(r'%[0-9a-fA-F]{2}').hasMatch(current)) return current;
    try {
      current = Uri.decodeComponent(current);
    } on ArgumentError {
      return null;
    } on FormatException {
      return null;
    }
  }
  return RegExp(r'%[0-9a-fA-F]{2}').hasMatch(current) ? null : current;
}

final RegExp _hostLabelPattern = RegExp(r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?$');
final RegExp _ipv4Pattern = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$');

/// True bila [host] adalah IP privat/loopback/link-local/reserved,
/// nama lokal, atau bentuk IP yang menyamar.
bool hutatsuExtPluginHostIsPrivate(String host) {
  final normalized = host.trim().toLowerCase();
  if (normalized.isEmpty) return true;
  if (normalized == 'localhost' ||
      normalized.endsWith('.localhost') ||
      normalized.endsWith('.local') ||
      normalized.endsWith('.internal') ||
      normalized.endsWith('.lan') ||
      normalized.endsWith('.home') ||
      normalized.endsWith('.corp') ||
      normalized.endsWith('.intranet')) {
    return true;
  }
  // IPv6 apa pun ditolak sebagai host plugin: permukaan terlalu lebar
  // (loopback/link-local/ULA/mapped) untuk kebutuhan ekstensi situs.
  if (normalized.contains(':')) return true;
  final ipv4 = _ipv4Pattern.firstMatch(normalized);
  if (ipv4 != null) {
    final parts = <int>[
      for (var i = 1; i <= 4; i++) int.parse(ipv4.group(i)!),
    ];
    if (parts.any((p) => p > 255)) return true;
    final a = parts[0];
    final b = parts[1];
    if (a == 0 || a == 10 || a == 127) return true;
    if (a == 169 && b == 254) return true;
    if (a == 172 && b >= 16 && b <= 31) return true;
    if (a == 192 && b == 168) return true;
    if (a == 100 && b >= 64 && b <= 127) return true; // CGNAT
    if (a >= 224) return true; // multicast + reserved
    // IP publik pun ditolak: host plugin wajib nama domain, bukan IP
    // mentah (sertifikat + identitas situs tidak bisa dipercaya).
    return true;
  }
  // Bentuk numerik menyamar: 2130706433, 0x7f000001, 0177.0.0.1.
  if (RegExp(r'^[0-9]+$').hasMatch(normalized)) return true;
  if (RegExp(r'^0x[0-9a-f]+$').hasMatch(normalized)) return true;
  if (RegExp(r'^[0-9.]+$').hasMatch(normalized)) return true;
  return false;
}

/// True bila [host] kanonik: label DNS huruf kecil, ada titik,
/// tanpa titik akhir, bukan privat, bukan blacklist.
bool hutatsuExtPluginHostCanonical(String host) {
  if (host.isEmpty || host.length > 253) return false;
  if (host != host.toLowerCase() || host != host.trim()) return false;
  if (host.endsWith('.') || host.startsWith('.') || host.contains('..')) {
    return false;
  }
  if (host.contains('%') || host.contains('_')) return false;
  final labels = host.split('.');
  if (labels.length < 2) return false;
  // TLD numerik = IP menyamar (0x7f.0.0.1, 127.1, dst).
  if (RegExp(r'^[0-9]+$').hasMatch(labels.last)) return false;
  for (final label in labels) {
    if (label.isEmpty || label.length > 63) return false;
    if (!_hostLabelPattern.hasMatch(label)) return false;
  }
  if (hutatsuExtPluginHostIsPrivate(host)) return false;
  return true;
}

/// True bila [host] masuk blacklist tetap hutatsu_ext.
bool hutatsuExtPluginHostBlacklisted(String host) =>
    isHutatsuExtBlacklistedHost(host);

const Set<String> _credentialPathSegments = <String>{
  'credential',
  'credentials',
  'token',
  'accesstoken',
  'refreshtoken',
  'authtoken',
  'password',
  'passwd',
  'secret',
  'clientsecret',
  'apikey',
  'accesskey',
  'authkey',
  'encryptionkey',
  'privatekey',
  'authorization',
  'cookie',
  'session',
  'sessionid',
  'auth',
  'jwt',
  'signature',
};

/// Senyawa segmen path dua kata: `api-token`, `user-token`,
/// `secret-key` ditolak; slug judul `secret-invasion` tidak.
const Set<String> _credentialPathPairs = <String>{
  'apitoken', 'usertoken', 'accesstoken', 'authtoken',
  'refreshtoken', 'sessiontoken', 'jwttoken', 'bearertoken',
  'secretkey', 'apikey', 'accesskey', 'authkey', 'privatekey',
  'encryptionkey', 'signingkey', 'masterkey', 'sessionkey',
  'clientsecret', 'awsaccesskeyid',
};

bool _pathSegmentIsCredential(String decodedSegment) {
  // Ekstensi dibuang: `credentials.json` == `credentials`.
  final base = decodedSegment.toLowerCase().split('.').first;
  final normalized = hutatsuExtPluginNormalizeField(base);
  if (_credentialPathSegments.contains(normalized)) return true;
  if (_credentialPathPairs.contains(normalized)) return true;
  // Senyawa berakhiran token/key dengan awalan dikenal.
  if (normalized.length > 5 && normalized.endsWith('token')) return true;
  return false;
}

/// Alasan URL ditolak; null berarti kanonik.
enum HutatsuExtPluginUrlProblem {
  notHttps,
  userInfo,
  fragment,
  explicitPort,
  badHost,
  privateHost,
  blacklistedHost,
  credentialQuery,
  credentialPath,
  dotSegment,
  backslash,
  tooLong,
  queryNotAllowed,
}

/// Periksa URL https kanonik.
///
/// Kanonik berarti: skema `https` huruf kecil persis, host kanonik,
/// tanpa user-info/fragmen/port eksplisit, path tanpa backslash dan
/// tanpa segmen `.`/`..` (termasuk bentuk persen), query tanpa kunci
/// kredensial. [allowQuery] false untuk baseUrl situs.
HutatsuExtPluginUrlProblem? hutatsuExtPluginUrlProblem(
  Uri url, {
  bool allowQuery = true,
}) {
  final raw = url.toString();
  if (raw.length > 2048) return HutatsuExtPluginUrlProblem.tooLong;
  if (url.scheme != 'https') return HutatsuExtPluginUrlProblem.notHttps;
  if (url.userInfo.isNotEmpty) return HutatsuExtPluginUrlProblem.userInfo;
  if (url.hasFragment) return HutatsuExtPluginUrlProblem.fragment;
  if (url.hasPort) return HutatsuExtPluginUrlProblem.explicitPort;
  if (raw.contains('\\')) return HutatsuExtPluginUrlProblem.backslash;
  final host = url.host;
  if (host.isEmpty) return HutatsuExtPluginUrlProblem.badHost;
  if (hutatsuExtPluginHostBlacklisted(host)) {
    return HutatsuExtPluginUrlProblem.blacklistedHost;
  }
  if (hutatsuExtPluginHostIsPrivate(host)) {
    return HutatsuExtPluginUrlProblem.privateHost;
  }
  if (!hutatsuExtPluginHostCanonical(host)) {
    return HutatsuExtPluginUrlProblem.badHost;
  }
  for (final segment in url.pathSegments) {
    // Decode berulang: `%2574oken` -> `%74oken` -> `token`;
    // `%252e%252e` -> `..` (dot-segment tersamar).
    final decoded = _fullyDecode(segment);
    if (decoded == null) {
      return HutatsuExtPluginUrlProblem.credentialPath;
    }
    final lowered = decoded.toLowerCase();
    if (lowered == '.' || lowered == '..') {
      return HutatsuExtPluginUrlProblem.dotSegment;
    }
    // Segmen path hanya ditolak bila SELURUH segmen (tanpa
    // ekstensi) adalah kata/senyawa kredensial (slug judul
    // seperti `secret-invasion` bukan kredensial).
    if (_pathSegmentIsCredential(decoded)) {
      return HutatsuExtPluginUrlProblem.credentialPath;
    }
  }
  if (url.hasQuery) {
    if (!allowQuery) return HutatsuExtPluginUrlProblem.queryNotAllowed;
    for (final key in url.queryParametersAll.keys) {
      final decoded = _fullyDecode(key);
      if (decoded == null || hutatsuExtPluginFieldIsCredential(decoded)) {
        return HutatsuExtPluginUrlProblem.credentialQuery;
      }
    }
  }
  return null;
}

/// Parse URL dari string mentah manifest/output hook secara ketat:
/// tanpa spasi tepi, tanpa karakter kontrol, dan hasil parse harus
/// persis kanonik. Mengembalikan null bila tidak layak.
Uri? hutatsuExtPluginParseCanonicalUrl(
  String raw, {
  bool allowQuery = true,
}) {
  if (raw.isEmpty || raw != raw.trim() || raw.length > 2048) return null;
  for (final unit in raw.codeUnits) {
    if (unit <= 0x20 || unit == 0x7f) return null;
  }
  if (raw.contains('\\')) return null;
  // Skema + host wajib sudah huruf kecil di teks mentah: bentuk
  // HTTPS://EXAMPLE.COM tidak kanonik walau Uri menormalkannya.
  final schemeEnd = raw.indexOf('://');
  if (schemeEnd <= 0) return null;
  if (raw.substring(0, schemeEnd) != 'https') return null;
  final afterScheme = raw.substring(schemeEnd + 3);
  var authorityEnd = afterScheme.length;
  for (final separator in const <String>['/', '?', '#']) {
    final index = afterScheme.indexOf(separator);
    if (index >= 0 && index < authorityEnd) authorityEnd = index;
  }
  final authority = afterScheme.substring(0, authorityEnd);
  if (authority.isEmpty || authority != authority.toLowerCase()) return null;
  if (authority.contains('@')) return null;
  // Port eksplisit apa pun ditolak di teks mentah, termasuk :443
  // yang dinormalisasi hilang oleh Uri (hasPort jadi false).
  if (authority.contains(':')) return null;
  // Dot-segment di teks mentah ditolak sebelum Uri
  // menormalisasikannya hilang (`/a/../b`, `/%2e%2e/b`).
  final rawPath = afterScheme.substring(authorityEnd).split('?').first;
  for (final segment in rawPath.split('/')) {
    if (segment.isEmpty) continue;
    final decoded = _fullyDecode(segment);
    if (decoded == null) return null;
    final lowered = decoded.toLowerCase();
    if (lowered == '.' || lowered == '..') return null;
  }
  final uri = Uri.tryParse(raw);
  if (uri == null) return null;
  if (hutatsuExtPluginUrlProblem(uri, allowQuery: allowQuery) != null) {
    return null;
  }
  return uri;
}

/// Semver ketat (sama pola dengan index hutatsu_ext).
final RegExp hutatsuExtPluginSemverPattern = RegExp(
  r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)'
  r'(?:-((?:0|[1-9]\d*|\d*[a-zA-Z-][0-9a-zA-Z-]*)'
  r'(?:\.(?:0|[1-9]\d*|\d*[a-zA-Z-][0-9a-zA-Z-]*))*))?'
  r'(?:\+([0-9a-zA-Z-]+(?:\.[0-9a-zA-Z-]+)*))?$',
);

bool hutatsuExtPluginIsSemver(String value) =>
    value.length <= 64 && hutatsuExtPluginSemverPattern.hasMatch(value);

/// Bandingkan dua bilangan desimal tanpa leading zero (pola
/// semver menjaminnya) lewat panjang lalu leksikografik — tidak
/// pernah overflow/crash untuk komponen raksasa (60 digit).
int _compareNumericString(String a, String b) {
  if (a.length != b.length) return a.length.compareTo(b.length);
  return a.compareTo(b);
}

bool _isNumericString(String value) =>
    value.isNotEmpty && value.codeUnits.every((u) => u >= 0x30 && u <= 0x39);

/// Bandingkan dua semver ketat: negatif bila [a] < [b]. Prerelease
/// lebih rendah dari rilis; build metadata diabaikan. Mengembalikan
/// null bila salah satu bukan semver ketat. Tidak pernah melempar,
/// termasuk komponen numerik raksasa.
int? hutatsuExtPluginCompareSemver(String a, String b) {
  if (a.length > 64 || b.length > 64) return null;
  final matchA = hutatsuExtPluginSemverPattern.firstMatch(a);
  final matchB = hutatsuExtPluginSemverPattern.firstMatch(b);
  if (matchA == null || matchB == null) return null;
  for (var i = 1; i <= 3; i++) {
    final cmp =
        _compareNumericString(matchA.group(i)!, matchB.group(i)!);
    if (cmp != 0) return cmp;
  }
  final preA = matchA.group(4);
  final preB = matchB.group(4);
  if (preA == null && preB == null) return 0;
  if (preA == null) return 1;
  if (preB == null) return -1;
  final partsA = preA.split('.');
  final partsB = preB.split('.');
  final length = partsA.length < partsB.length ? partsA.length : partsB.length;
  for (var i = 0; i < length; i++) {
    final partA = partsA[i];
    final partB = partsB[i];
    final numA = _isNumericString(partA);
    final numB = _isNumericString(partB);
    int cmp;
    if (numA && numB) {
      cmp = _compareNumericString(partA, partB);
    } else if (numA) {
      cmp = -1;
    } else if (numB) {
      cmp = 1;
    } else {
      cmp = partA.compareTo(partB);
    }
    if (cmp != 0) return cmp;
  }
  return partsA.length.compareTo(partsB.length);
}
