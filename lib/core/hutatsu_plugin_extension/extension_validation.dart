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
    // Noncharacter BMP (FDD0-FDEF, FFFE/FFFF) dan blok Specials
    // tak terlihat (FFF0-FFF8; FFF9-FFFC ada di set di bawah).
    // FFFD (replacement character, terlihat) tetap sah.
    if (unit >= 0xfdd0 && unit <= 0xfdef) return false;
    if (unit >= 0xfff0 && unit <= 0xfff8) return false;
    if (unit == 0xfffe || unit == 0xffff) return false;
    // Variation selector BMP (termasuk FE0F).
    if (unit >= 0xfe00 && unit <= 0xfe0f) return false;
    if (_invisibleOrBidi.contains(unit)) return false;
  }
  return true;
}

bool _astralInvisible(int codePoint) {
  // Noncharacter di semua plane: xxFFFE/xxFFFF untuk tiap plane
  // (1FFFE/1FFFF, 2FFFE, ..., 10FFFE/10FFFF).
  if ((codePoint & 0xffff) >= 0xfffe) return true;
  // Egyptian hieroglyph format controls (joiner tak terlihat).
  if (codePoint >= 0x13430 && codePoint <= 0x13438) return true;
  // Tag characters + variation selector suplemen.
  if (codePoint >= 0xe0000 && codePoint <= 0xe01ef) return true;
  // Penanda musik tak terlihat (begin/end beam/tie/slur/phrase).
  if (codePoint >= 0x1d173 && codePoint <= 0x1d17a) return true;
  // Shorthand format controls (letter overlap dsb, tak terlihat).
  if (codePoint >= 0x1bca0 && codePoint <= 0x1bca3) return true;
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
  0x1680, // ogham space mark (spasi tak terlihat sbg pemisah)
  0x17b4, 0x17b5, // khmer inherent aq/aa
  0x180b, 0x180c, 0x180d, // mongolian free variation selector
  0x180e, // mongolian vowel separator
  0x180f, // mongolian free variation selector empat
  0x200b, 0x200c, 0x200d, 0x200e, 0x200f, // zwsp/zwnj/zwj/lrm/rlm
  0x202a, 0x202b, 0x202c, 0x202d, 0x202e, // bidi embedding/override
  0x2060, 0x2061, 0x2062, 0x2063, 0x2064, 0x2065, // word joiner + invisible
  0x2066, 0x2067, 0x2068, 0x2069, // bidi isolates
  0x206a, 0x206b, 0x206c, 0x206d, 0x206e, 0x206f, // format usang
  0x2800, // braille blank
  0x3164, // hangul filler
  0xfeff, // BOM / zero width no-break space
  0xffa0, // halfwidth hangul filler
  0xfff9, 0xfffa, 0xfffb, // interlinear annotation anchor
  0xfffc, // object replacement character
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
  'passphrase',
  'passcode',
  'passkey',
  'pwd',
  'apikey',
  'accesskey',
  'authkey',
  'encryptionkey',
  'signingkey',
  'masterkey',
  'sessionkey',
  'sessionid',
  'sessioncookie',
  'accesstoken',
  'refreshtoken',
  'authtoken',
  'sessiontoken',
  'privatekey',
  'clientsecret',
  'authorization',
  'signature',
  'cookie',
  'oauth',
  'jwt',
];

const Set<String> _credentialExact = <String>{
  'token',
  'tokens',
  'auth',
  'pwd',
  'pass',
  'otp',
  'secret',
  'session',
  'bearer',
  'key',
  'jwt',
  'sig',
};

/// Token kata field: pisah non-alfanumerik, camelCase, dan batas
/// huruf-digit (`token123` -> [token, 123], `resetPass` ->
/// [reset, pass], `secretary` tetap satu token jinak).
List<String> _fieldTokens(String field) {
  final tokens = <String>[];
  final buffer = StringBuffer();
  void flush() {
    if (buffer.isNotEmpty) {
      tokens.add(buffer.toString().toLowerCase());
      buffer.clear();
    }
  }

  final units = field.codeUnits;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    final isDigit = unit >= 0x30 && unit <= 0x39;
    final isUpper = unit >= 0x41 && unit <= 0x5a;
    final isLower = unit >= 0x61 && unit <= 0x7a;
    if (!isDigit && !isUpper && !isLower) {
      flush();
      continue;
    }
    if (buffer.isNotEmpty) {
      final prev = buffer.toString().codeUnits.last;
      final prevDigit = prev >= 0x30 && prev <= 0x39;
      final prevUpper = prev >= 0x41 && prev <= 0x5a;
      final prevLower = prev >= 0x61 && prev <= 0x7a;
      // Batas huruf<->digit dan lower->Upper (camelCase). Rangkaian
      // Upper diikuti lower (OTPValue) dipisah sebelum Upper
      // terakhir: [OTP, Value].
      final nextIsLower =
          i + 1 < units.length && units[i + 1] >= 0x61 && units[i + 1] <= 0x7a;
      if (prevDigit != isDigit ||
          (prevLower && isUpper) ||
          (prevUpper && isUpper && nextIsLower)) {
        flush();
      }
    }
    buffer.writeCharCode(unit);
  }
  flush();
  return tokens;
}

/// True bila [normalized] memuat senyawa token kredensial:
/// `token`/`tokens`/`token123`/`usertoken` iya, kata jinak
/// `tokenizer`/`tokenize` (token+ize...) tidak.
bool _hasCredentialTokenCompound(String normalized) {
  var from = 0;
  while (true) {
    final index = normalized.indexOf('token', from);
    if (index < 0) return false;
    final rest = normalized.substring(index + 5);
    if (!rest.startsWith('ize')) return true;
    from = index + 5;
  }
}

/// True bila [normalized] memuat `secret` sebagai kredensial:
/// persis/berakhiran secret (`clientsecret`), atau secret diikuti
/// akhiran kredensial/digit (`secretkey`, `secret123`). Kata jinak
/// `secretary` dan slug `secretinvasion` (secret-invasion /
/// secret.invasion) BUKAN kredensial.
bool _hasCredentialSecretCompound(String normalized) {
  if (normalized == 'secret') return true;
  if (normalized.length > 6 && normalized.endsWith('secret')) return true;
  return RegExp(r'secret(?=[0-9]|key|token|code|value|id|hash|salt)')
      .hasMatch(normalized);
}

/// True bila nama field/query mengisyaratkan kredensial.
///
/// Nama jinak sengaja TIDAK tertangkap: `author`/`compass`/
/// `passport`/`monkey`/`pinterest`/`keyboard`/`tokenizer`/
/// `secretary` sah — jarumnya senyawa spesifik dan token kata
/// utuh, bukan substring pendek (`pass`/`otp`/`auth`/`key` hanya
/// sebagai token utuh, jadi compass/footpath/author/monkey aman).
bool hutatsuExtPluginFieldIsCredential(String field) {
  final normalized = hutatsuExtPluginNormalizeField(field);
  if (_credentialExact.contains(normalized)) return true;
  for (final needle in _credentialNeedles) {
    if (normalized.contains(needle)) return true;
  }
  if (_hasCredentialTokenCompound(normalized)) return true;
  if (_hasCredentialSecretCompound(normalized)) return true;
  // OTP sebagai awalan/akhiran senyawa (otpcode, myotp); substring
  // tengah kata jinak (footpath, footprint, hotpot) tidak.
  if (normalized.startsWith('otp') || normalized.endsWith('otp')) {
    return true;
  }
  // Token kata utuh: pass/otp/auth/key/session/bearer/sig hanya
  // bila berdiri sendiri sebagai kata (reset_pass, myOtp,
  // api_key, session_id), bukan di tengah compass/author/monkey.
  const tokenWords = <String>{
    'pass',
    'otp',
    'auth',
    'key',
    'session',
    'bearer',
    'sig',
    'secret',
    'token',
    'tokens',
  };
  // `secret` sebagai token hanya kredensial bila sendirian atau
  // diikuti kata kredensial; secret.invasion/secret-invasion
  // (token [secret, invasion]) adalah slug judul jinak.
  const secretFollowers = <String>{
    'key',
    'token',
    'tokens',
    'code',
    'value',
    'id',
    'hash',
    'salt',
  };
  final tokens = _fieldTokens(field);
  for (var i = 0; i < tokens.length; i++) {
    final token = tokens[i];
    if (token == 'secret') {
      if (tokens.length == 1) return true;
      if (i + 1 < tokens.length && secretFollowers.contains(tokens[i + 1])) {
        return true;
      }
      continue;
    }
    if (tokenWords.contains(token)) return true;
  }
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
  'tokens',
  'accesstoken',
  'refreshtoken',
  'authtoken',
  'password',
  'passwd',
  'passphrase',
  'passcode',
  'passkey',
  'pass',
  'otp',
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
  'sessioncookie',
  'auth',
  'jwt',
  'signature',
};

/// Senyawa segmen path dua kata: `api-token`, `user-token`,
/// `secret-key`, `password-reset`, `reset-password`,
/// `session-cookie` ditolak; slug judul `secret-invasion` tidak.
const Set<String> _credentialPathPairs = <String>{
  'apitoken', 'usertoken', 'accesstoken', 'authtoken',
  'refreshtoken', 'sessiontoken', 'jwttoken', 'bearertoken',
  'secretkey', 'apikey', 'accesskey', 'authkey', 'privatekey',
  'encryptionkey', 'signingkey', 'masterkey', 'sessionkey',
  'clientsecret', 'awsaccesskeyid', 'passwordreset',
  'resetpassword', 'sessioncookie', 'forgotpassword',
  'changepassword', 'passwordchange', 'otpcode', 'passcode',
  // Bentuk terbalik/tanpa pemisah dari senyawa yang sama:
  // cookiesession == cookie-session, resetpass == reset-pass.
  'cookiesession', 'resetpass', 'passreset', 'cookiejar',
  'authsession', 'sessionauth', 'cookieauth', 'authcookie',
  'passauth', 'authpass', 'sessionpass', 'passsession',
  'cookiepass', 'passcookie',
};

/// Ekstensi file yang dibuang dari segmen path sebelum cek:
/// `credentials.json` == `credentials`, `secret.txt` == `secret`.
/// Titik lain BUKAN ekstensi: `secret.invasion` diperlakukan sama
/// seperti slug `secret-invasion` yang jinak.
const Set<String> _pathFileExtensions = <String>{
  'json', 'txt', 'xml', 'zip', 'php', 'html', 'htm', 'js', 'css',
  'vtt', 'srt', 'm3u8', 'mp4', 'jpg', 'jpeg', 'png', 'webp', 'gif',
  'yaml', 'yml', 'ini', 'env', 'bak', 'sql', 'db',
};

bool _pathSegmentIsCredential(String decodedSegment) {
  final tokens = _fieldTokens(decodedSegment);
  // Buang ekstensi file di ekor (boleh berlapis: x.json.bak).
  while (tokens.length > 1 && _pathFileExtensions.contains(tokens.last)) {
    tokens.removeLast();
  }
  final normalized = tokens.join();
  if (_credentialPathSegments.contains(normalized)) return true;
  if (_credentialPathPairs.contains(normalized)) return true;
  // Kata kredensial kuat sebagai token kata di segmen mana pun:
  // password-reset, reset-password, forgot-password, otp-verify,
  // passphrase-login. Token utuh saja, jadi passport/compass/
  // secretary/tokenizer tetap jinak.
  // Token pendek pass/cookie/session/auth juga kredensial bila
  // berdiri utuh dalam segmen senyawa, urutan apa pun:
  // cookie-session, reset-pass, pass-reset, cookie-jar,
  // cookie-session.json (ekstensi sudah dibuang di atas),
  // user-auth, auth-callback. Token utuh saja: author (auth di
  // dalam kata), compass/passport (pass), monkey, tokenizer,
  // secretary, dan slug secret-invasion tetap jinak.
  const strongTokens = <String>{
    'credential',
    'credentials',
    'password',
    'passwd',
    'passphrase',
    'passcode',
    'passkey',
    'otp',
    'pass',
    'cookie',
    'cookies',
    'session',
    'auth',
  };
  for (final token in tokens) {
    if (strongTokens.contains(token)) return true;
  }
  // Senyawa token/secret sama seperti field: token123/tokens
  // ditolak, tokenizer/secretary/secret-invasion/secret.invasion
  // sah.
  if (_hasCredentialTokenCompound(normalized)) return true;
  if (_hasCredentialSecretCompound(normalized)) return true;
  // secret sebagai token tunggal sesudah ekstensi dibuang sudah
  // tertangkap set segmen; secret+slug jinak lolos di atas.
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

