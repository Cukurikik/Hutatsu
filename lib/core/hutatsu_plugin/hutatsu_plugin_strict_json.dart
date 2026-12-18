/// Pemeriksaan JSON ketat bersama manifest/index plugin:
/// kunci duplikat dari teks mentah, field kredensial di
/// kedalaman mana pun, dan tanggal `generatedAt` ketat
/// berzona waktu. Pola sama dengan index hutatsu_ext_a.
library;

/// Hasil pindai kunci JSON mentah sebelum jsonDecode:
/// decoder Dart diam-diam memakai nilai terakhir untuk
/// kunci duplikat, jadi duplikat wajib ditolak dari teks
/// mentahnya. Kunci dibandingkan sesudah escape didekode,
/// sehingga `"id"` dan `"\u0069d"` adalah kunci sama.
enum HutatsuPluginJsonKeyScan { ok, duplicate, malformed }

class _JsonKeyScanner {
  _JsonKeyScanner(this.raw);

  final String raw;
  int _pos = 0;

  static const int _maxDepth = 64;

  HutatsuPluginJsonKeyScan scan() {
    final result = _value(0);
    if (result != HutatsuPluginJsonKeyScan.ok) return result;
    _skipWhitespace();
    return _pos == raw.length
        ? HutatsuPluginJsonKeyScan.ok
        : HutatsuPluginJsonKeyScan.malformed;
  }

  void _skipWhitespace() {
    while (_pos < raw.length) {
      final unit = raw.codeUnitAt(_pos);
      if (unit != 0x20 && unit != 0x09 && unit != 0x0a && unit != 0x0d) {
        return;
      }
      _pos++;
    }
  }

  bool _consume(String char) {
    _skipWhitespace();
    if (_pos < raw.length && raw[_pos] == char) {
      _pos++;
      return true;
    }
    return false;
  }

  HutatsuPluginJsonKeyScan _value(int depth) {
    if (depth > _maxDepth) return HutatsuPluginJsonKeyScan.malformed;
    _skipWhitespace();
    if (_pos >= raw.length) return HutatsuPluginJsonKeyScan.malformed;
    final char = raw[_pos];
    if (char == '{') return _object(depth);
    if (char == '[') return _array(depth);
    if (char == '"') {
      return _string() == null
          ? HutatsuPluginJsonKeyScan.malformed
          : HutatsuPluginJsonKeyScan.ok;
    }
    final start = _pos;
    while (_pos < raw.length && !',}] \t\n\r'.contains(raw[_pos])) {
      _pos++;
    }
    return _pos > start
        ? HutatsuPluginJsonKeyScan.ok
        : HutatsuPluginJsonKeyScan.malformed;
  }

  HutatsuPluginJsonKeyScan _object(int depth) {
    _pos++;
    final keys = <String>{};
    if (_consume('}')) return HutatsuPluginJsonKeyScan.ok;
    while (true) {
      _skipWhitespace();
      if (_pos >= raw.length || raw[_pos] != '"') {
        return HutatsuPluginJsonKeyScan.malformed;
      }
      final key = _string();
      if (key == null) return HutatsuPluginJsonKeyScan.malformed;
      if (!keys.add(key)) return HutatsuPluginJsonKeyScan.duplicate;
      if (!_consume(':')) return HutatsuPluginJsonKeyScan.malformed;
      final value = _value(depth + 1);
      if (value != HutatsuPluginJsonKeyScan.ok) return value;
      if (_consume(',')) continue;
      if (_consume('}')) return HutatsuPluginJsonKeyScan.ok;
      return HutatsuPluginJsonKeyScan.malformed;
    }
  }

  HutatsuPluginJsonKeyScan _array(int depth) {
    _pos++;
    if (_consume(']')) return HutatsuPluginJsonKeyScan.ok;
    while (true) {
      final value = _value(depth + 1);
      if (value != HutatsuPluginJsonKeyScan.ok) return value;
      if (_consume(',')) continue;
      if (_consume(']')) return HutatsuPluginJsonKeyScan.ok;
      return HutatsuPluginJsonKeyScan.malformed;
    }
  }

  String? _string() {
    _pos++;
    final buffer = StringBuffer();
    while (_pos < raw.length) {
      final unit = raw.codeUnitAt(_pos);
      if (unit == 0x22) {
        _pos++;
        return buffer.toString();
      }
      if (unit < 0x20) return null;
      if (unit != 0x5c) {
        buffer.writeCharCode(unit);
        _pos++;
        continue;
      }
      _pos++;
      if (_pos >= raw.length) return null;
      final escape = raw[_pos];
      _pos++;
      switch (escape) {
        case '"':
          buffer.write('"');
        case '\\':
          buffer.write('\\');
        case '/':
          buffer.write('/');
        case 'b':
          buffer.write('\b');
        case 'f':
          buffer.write('\f');
        case 'n':
          buffer.write('\n');
        case 'r':
          buffer.write('\r');
        case 't':
          buffer.write('\t');
        case 'u':
          final first = _hex4();
          if (first == null) return null;
          if (first >= 0xd800 &&
              first <= 0xdbff &&
              raw.startsWith('\\u', _pos)) {
            final saved = _pos;
            _pos += 2;
            final second = _hex4();
            if (second != null && second >= 0xdc00 && second <= 0xdfff) {
              buffer.writeCharCode(
                0x10000 + ((first - 0xd800) << 10) + (second - 0xdc00),
              );
            } else {
              _pos = saved;
              buffer.writeCharCode(first);
            }
          } else {
            buffer.writeCharCode(first);
          }
        default:
          return null;
      }
    }
    return null;
  }

  int? _hex4() {
    if (_pos + 4 > raw.length) return null;
    // Validasi digit hex eksplisit: int.tryParse radix 16
    // menerima tanda dan spasi ('-123', '+123', ' 123')
    // yang bukan escape JSON sah dan bisa menghasilkan
    // code unit negatif yang meng-crash writeCharCode.
    var value = 0;
    for (var i = 0; i < 4; i++) {
      final unit = raw.codeUnitAt(_pos + i);
      final int digit;
      if (unit >= 0x30 && unit <= 0x39) {
        digit = unit - 0x30;
      } else if (unit >= 0x41 && unit <= 0x46) {
        digit = unit - 0x41 + 10;
      } else if (unit >= 0x61 && unit <= 0x66) {
        digit = unit - 0x61 + 10;
      } else {
        return null;
      }
      value = value * 16 + digit;
    }
    _pos += 4;
    return value;
  }
}

HutatsuPluginJsonKeyScan hutatsuPluginScanJsonKeys(String raw) =>
    _JsonKeyScanner(raw).scan();

/// Plugin TANPA kredensial: nama field/kemampuan yang
/// mengandung unsur kredensial ditolak di mana pun ia
/// muncul. Nama ditokenisasi per pemisah apa pun
/// (`_`, `-`, `.`, spasi, `+`, `[]`, dan non-alfanumerik
/// lain), per batas camelCase termasuk akronim
/// (`otpCode` -> otp/code, `OTPCode` -> OTP/code,
/// `myOtp` -> my/otp, `passPhrase` -> pass/phrase), dan
/// per batas huruf-digit (`otp123` -> otp/123,
/// `pin1234` -> pin/1234). Tiap token dibandingkan
/// persis dengan nama kredensial pendek, sehingga
/// `x-otp`, `pass[]`, dan `data[pass]` tertangkap,
/// sedangkan `compass`, `passport`, `author`, `monkey`,
/// `passage`, dan `pinterest` tetap sah karena unsur
/// miripnya bukan token tersendiri. Bentuk gabungan
/// tanpa pemisah juga diperiksa (`p+ass` sesudah dekode
/// query menjadi `p ass`, gabungannya `pass`;
/// `apiToken`/`client_secret` kena jarum gabungan).
/// Senyawa menyatu didekomposisi persis
/// awalan/inti/akhiran, bukan substring bebas.
const List<String> _credentialNeedles = [
  'credential',
  'token',
  'password',
  'passwd',
  'passphrase',
  'secret',
  'apikey',
  'accesskey',
  'privatekey',
  'authorization',
  'signature',
  'cookie',
  'sessionid',
  'bearer',
  'authentication',
  'oauth',
  'csrf',
  'xsrf',
  'verificationcode',
];

/// Nama persis yang kredensial walau pendek: hanya
/// dibandingkan per token utuh (bukan substring) supaya
/// `author` tidak kena `auth`, `monkey` tidak kena
/// `key`, `compass`/`passport`/`passage` tidak kena
/// `pass`, dan `pinterest`/`spinning`/`hotpot` tidak
/// kena `pin`/`otp`. Senyawa menyatu tidak dienumerasi
/// satu-satu: ia didekomposisi persis di bawah.
const Set<String> _credentialExactNames = {
  'auth',
  'oauth',
  'sig',
  'key',
  'session',
  'access',
  'passwd',
  'pwd',
  'pass',
  'jwt',
  'otp',
  'pin',
  'totp',
  'mfa',
  'private',
  'csrf',
  'xsrf',
  'nonce',
};

/// Dekomposisi senyawa nama ternormalisasi persis:
/// awalan `my`/`user`/`x`/kosong + inti kredensial +
/// akhiran `code`/`value`/`data`/`key`/`id`/kosong,
/// menghabiskan seluruh nama (bukan substring bebas).
/// Kombinasi apa pun tertangkap (`mypin`, `userotp`,
/// `totpvalue`, `otpdata`, `myotpcode`, `xauthkey`),
/// sedangkan `compass` (awalan `com`), `passport`/
/// `passage` (akhiran `port`/`age`), `author`
/// (akhiran `or`), `monkey` (tanpa inti),
/// `pinterest`/`pinboard`/`spinning`/`hotpot` tetap
/// sah karena tidak terdekomposisi persis.
const List<String> _credentialPrefixes = ['my', 'user', 'x', ''];
const List<String> _credentialCores = [
  'otp',
  'pin',
  'totp',
  'mfa',
  'pass',
  'auth',
  'token',
  'secret',
  'password',
  'session',
  'jwt',
  'csrf',
  'xsrf',
  'nonce',
];
const List<String> _credentialSuffixes = [
  'code',
  'value',
  'data',
  'key',
  'id',
  '',
];

bool _isCredentialCompound(String normalized) {
  for (final prefix in _credentialPrefixes) {
    if (!normalized.startsWith(prefix)) continue;
    final rest = normalized.substring(prefix.length);
    for (final core in _credentialCores) {
      if (!rest.startsWith(core)) continue;
      if (_credentialSuffixes.contains(rest.substring(core.length))) {
        return true;
      }
    }
  }
  return false;
}

bool _isUpperUnit(int unit) => unit >= 0x41 && unit <= 0x5a;
bool _isLowerUnit(int unit) => unit >= 0x61 && unit <= 0x7a;
bool _isDigitUnit(int unit) => unit >= 0x30 && unit <= 0x39;
bool _isAlnumUnit(int unit) =>
    _isUpperUnit(unit) || _isLowerUnit(unit) || _isDigitUnit(unit);

/// Token alfanumerik [name] huruf kecil, dipecah pada
/// pemisah, batas camelCase/akronim, dan batas
/// huruf-digit. Token digit murni ikut dikembalikan;
/// ia tidak pernah sama dengan nama persis.
List<String> _credentialTokens(String name) {
  final tokens = <String>[];
  var start = -1;
  void flush(int end) {
    if (start >= 0 && end > start) {
      tokens.add(name.substring(start, end).toLowerCase());
    }
    start = -1;
  }

  for (var i = 0; i < name.length; i++) {
    final unit = name.codeUnitAt(i);
    if (!_isAlnumUnit(unit)) {
      flush(i);
      continue;
    }
    if (start < 0) {
      start = i;
      continue;
    }
    final prev = name.codeUnitAt(i - 1);
    final nextIsLower =
        i + 1 < name.length && _isLowerUnit(name.codeUnitAt(i + 1));
    final boundary = (_isDigitUnit(prev) != _isDigitUnit(unit)) ||
        (_isLowerUnit(prev) && _isUpperUnit(unit)) ||
        // Akronim: OTPCode -> OTP/Code, XAmz -> X/Amz.
        (_isUpperUnit(prev) && _isUpperUnit(unit) && nextIsLower);
    if (boundary) {
      flush(i);
      start = i;
    }
  }
  flush(name.length);
  return tokens;
}

String _normalizeKey(String key) =>
    key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

bool hutatsuPluginIsCredentialName(String name) {
  for (final token in _credentialTokens(name)) {
    if (_credentialExactNames.contains(token)) return true;
    // Token senyawa menyatu, termasuk sebelum digit
    // ekor: otpcode2 -> token otpcode, mypin2 -> mypin.
    if (_isCredentialCompound(token)) return true;
  }
  final normalized = _normalizeKey(name);
  // Gabungan utuh: p+ass/p ass -> pass, o-t-p -> otp,
  // my-otp-code/my.otpcode -> myotpcode.
  if (_credentialExactNames.contains(normalized)) return true;
  if (_isCredentialCompound(normalized)) return true;
  return _credentialNeedles.any(normalized.contains);
}

/// Nama kontrol host: parameter/provides/query fetch
/// tidak boleh membelokkan target/metode/header/redirect
/// rencana host atau menyelundupkan kode/jalur file.
/// Dibandingkan per token (pemisah, camelCase, batas
/// digit), sehingga bentuk senyawa `fetchUrl`,
/// `redirectUri`, `callback_url`, dan `catalogUrl2`
/// tertangkap, sedangkan kata menyatu yang hanya
/// mengandung unsur mirip (`prefetch`, `targeting`
/// sebagai satu token utuh tanpa token kontrol) tidak
/// otomatis tertangkap.
const Set<String> _hostControlNames = {
  'url',
  'uri',
  'host',
  'hostname',
  'header',
  'headers',
  'method',
  'script',
  'code',
  'eval',
  'command',
  'path',
  'file',
  'filepath',
  'runtime',
  'entry',
  'artifact',
  'redirect',
  'proxy',
  'endpoint',
  'callback',
  'webhook',
  'target',
  'destination',
  'fetch',
  'download',
  'upload',
  'body',
  'referer',
  'referrer',
  'origin',
  'port',
  'scheme',
  'href',
  'src',
  'action',
};

bool hutatsuPluginIsHostControlName(String name) =>
    _credentialTokens(name).any(_hostControlNames.contains);

/// True bila struktur JSON terdekode memuat kunci
/// kredensial di kedalaman mana pun (objek/list bersarang).
/// Iteratif dengan batas kedalaman 64 (sama dengan pindai
/// kunci mentah), batas node, dan deteksi siklus identitas:
/// map buatan manual yang sangat dalam atau siklik wajib
/// ditolak fail-closed, bukan stack-overflow/hang.
bool hutatsuPluginHasCredentialField(Object? value) {
  // Penanda keluar (depth -1) melepas identitas dari jalur
  // aktif: sub-struktur bersama (DAG) sah, siklus di jalur
  // yang sama ditolak.
  final stack = <(Object?, int)>[(value, 0)];
  final onPath = <Object>{};
  var nodes = 0;
  while (stack.isNotEmpty) {
    final (current, depth) = stack.removeLast();
    if (depth < 0) {
      onPath.remove(current);
      continue;
    }
    if (depth > 64) return true;
    if (++nodes > 100000) return true;
    if (current is Map) {
      if (!onPath.add(current)) return true;
      stack.add((current, -1));
      for (final entry in current.entries) {
        final key = entry.key;
        if (key is String && hutatsuPluginIsCredentialName(key)) {
          return true;
        }
        stack.add((entry.value, depth + 1));
      }
    } else if (current is List) {
      if (!onPath.add(current)) return true;
      stack.add((current, -1));
      for (final item in current) {
        stack.add((item, depth + 1));
      }
    }
  }
  return false;
}

/// Tanggal ketat: hanya `YYYY-MM-DDTHH:MM:SS(.fff)?(Z|±HH:MM)`.
/// Bentuk longgar yang diterima DateTime.tryParse (tanpa T,
/// tanpa zona waktu, offset tanpa titik dua, tanggal
/// mustahil yang digeser diam-diam seperti 30 Feb) ditolak.
final RegExp _strictDateTime = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})'
  r'(\.\d{1,6})?(Z|([+-])(\d{2}):(\d{2}))$',
);

DateTime? hutatsuPluginParseStrictDateTime(String raw) {
  final m = _strictDateTime.firstMatch(raw);
  if (m == null) return null;
  final year = int.parse(m.group(1)!);
  final month = int.parse(m.group(2)!);
  final day = int.parse(m.group(3)!);
  final hour = int.parse(m.group(4)!);
  final minute = int.parse(m.group(5)!);
  final second = int.parse(m.group(6)!);
  if (year < 2020 || year > 2100) return null;
  if (month < 1 || month > 12 || hour > 23 || minute > 59 || second > 59) {
    return null;
  }
  final leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
  const daysInMonth = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  final maxDay = month == 2 && leap ? 29 : daysInMonth[month - 1];
  if (day < 1 || day > maxDay) return null;
  if (m.group(8) != 'Z') {
    final offHour = int.parse(m.group(10)!);
    final offMinute = int.parse(m.group(11)!);
    if (offHour > 14 || offMinute > 59) return null;
    if (offHour == 14 && offMinute != 0) return null;
  }
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return null;
  final utc = parsed.toUtc();
  if (m.group(8) == 'Z' &&
      (utc.year != year ||
          utc.month != month ||
          utc.day != day ||
          utc.hour != hour ||
          utc.minute != minute ||
          utc.second != second)) {
    return null;
  }
  return parsed;
}
