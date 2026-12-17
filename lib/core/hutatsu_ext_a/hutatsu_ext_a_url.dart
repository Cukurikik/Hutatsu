/// Normalisasi host + URL HTTPS kanonik klaster A.
///
/// Satu pintu untuk semua permukaan kepercayaan (katalog,
/// index, gate, parser): host dibandingkan dalam bentuk
/// kanoniknya, bukan teks mentah, sehingga varian yang
/// menunjuk host yang sama tidak bisa menyelundup melewati
/// blacklist/privat — trailing dot (`animeindo.cloud.`),
/// titik Unicode (U+3002/U+FF0E/U+FF61), persen-encoding di
/// authority (`%61nimeindo.cloud`, `animeindo.cloud%2e`),
/// backslash, dan huruf besar semuanya dinormalisasi atau
/// ditolak sebelum perbandingan apa pun.
///
/// Fail-closed: host non-ASCII ditolak (IDN wajib punycode
/// `xn--`), host IP literal/alternatif ditolak seluruhnya
/// (dotted-quad, IPv6, desimal tunggal `2130706433`, hex
/// `0x7f000001`, oktal, bentuk pendek `127.1`), begitu pula
/// loopback/privat/link-local bernama (`localhost`,
/// `*.local`, `*.internal`, label tunggal).
library;

/// Batas panjang URL yang diterima di semua permukaan.
const int hutatsuExtAMaxUrlLength = 4096;

final RegExp _labelPattern = RegExp(r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?$');
final RegExp _tldPattern = RegExp(r'^([a-z]{2,}|xn--[a-z0-9-]{2,})$');
final RegExp _numericLabel = RegExp(r'^(0[xX][0-9a-fA-F]+|[0-9]+)$');
final RegExp _percentEscape = RegExp(r'%([0-9a-fA-F]{2})');

const Set<String> _privateSuffixes = {
  'localhost',
  'local',
  'internal',
  'intranet',
  'home',
  'lan',
  'corp',
  'invalid',
  'test',
  'example',
  'onion',
  // Suffix special-use lain: reverse-DNS .arpa (termasuk
  // in-addr.arpa/ip6.arpa/home.arpa), .localdomain, dan
  // .alt (nama alternatif non-DNS) tidak pernah host
  // publik yang boleh diambil ekstensi.
  'arpa',
  'localdomain',
  'alt',
};

/// Bentuk kanonik host, atau null bila host tidak boleh
/// dipakai sama sekali (non-ASCII, `%`, backslash, IP
/// literal/alternatif, privat/loopback/link-local bernama,
/// label rusak, tanpa titik).
///
/// Titik Unicode dilipat menjadi `.` dan satu trailing dot
/// dibuang SEBELUM validasi, jadi `animeindo。cloud.` dan
/// `animeindo.cloud` menghasilkan bentuk yang sama.
String? hutatsuExtANormalizeHost(String rawHost) {
  var host = rawHost.trim().toLowerCase();
  if (host.isEmpty || host.length > 254) return null;
  // Backslash, persen, user-info, port, IPv6, spasi/kontrol:
  // tidak pernah sah di host mentah permukaan ini.
  if (host.contains('\\') ||
      host.contains('%') ||
      host.contains('@') ||
      host.contains(':') ||
      host.contains('[') ||
      host.contains(']') ||
      host.contains('_')) {
    return null;
  }
  host = host
      .replaceAll('。', '.')
      .replaceAll('．', '.')
      .replaceAll('｡', '.');
  // Satu trailing dot adalah FQDN sah dan dikanonikkan;
  // dua atau lebih berarti label kosong, ditolak di bawah.
  if (host.endsWith('.')) host = host.substring(0, host.length - 1);
  if (host.isEmpty || host.length > 253) return null;
  for (final unit in host.codeUnits) {
    // Non-ASCII (termasuk homograf dan titik Unicode lain
    // yang tidak dilipat di atas) ditolak: punycode saja.
    if (unit < 0x21 || unit > 0x7e) return null;
  }
  final labels = host.split('.');
  if (labels.length < 2) return null; // label tunggal/localhost
  for (final label in labels) {
    if (label.isEmpty || label.length > 63) return null;
    if (!_labelPattern.hasMatch(label)) return null;
  }
  if (!_tldPattern.hasMatch(labels.last)) return null;
  // IP literal & alternatif: semua label numerik (desimal,
  // oktal berawalan 0, hex 0x) dalam jumlah berapa pun —
  // 127.0.0.1, 127.1, 0177.0.0.1, 0x7f.1, 2130706433
  // (label tunggal sudah gugur), 3232235521 — ditolak
  // seluruhnya, bukan hanya rentang privatnya, supaya
  // tidak ada celah tafsir resolver.
  if (labels.every(_numericLabel.hasMatch)) return null;
  // TLD cadangan/privat (local, internal, onion, test,
  // example, invalid, ...) tidak pernah host publik sah.
  if (_privateSuffixes.contains(labels.last)) return null;
  if (labels.contains('localhost')) return null;
  return host;
}

/// True bila host (dalam bentuk apa pun) adalah host
/// privat/loopback/link-local/IP alternatif atau tidak
/// ternormalisasi. Host publik sah mengembalikan false.
bool hutatsuExtAIsPrivateOrInvalidHost(String rawHost) =>
    hutatsuExtANormalizeHost(rawHost) == null;

/// Authority mentah dari URL absolut `scheme://authority/...`,
/// atau null bila bentuknya bukan itu. Dipakai untuk menolak
/// `%`/`@`/backslash di authority SEBELUM [Uri] menafsirkannya
/// (Uri diam-diam mendekode `%61` menjadi `a` di host).
String? _rawAuthority(String raw) {
  final schemeEnd = raw.indexOf('://');
  if (schemeEnd < 0) return null;
  final rest = raw.substring(schemeEnd + 3);
  var end = rest.length;
  for (final sep in ['/', '?', '#']) {
    final i = rest.indexOf(sep);
    if (i >= 0 && i < end) end = i;
  }
  return rest.substring(0, end);
}

bool _hasBadPercentEscape(String value) {
  for (var i = 0; i < value.length; i++) {
    if (value[i] != '%') continue;
    if (i + 2 >= value.length ||
        !_percentEscape.hasMatch(value.substring(i, i + 3))) {
      return true;
    }
    final byte = int.parse(value.substring(i + 1, i + 3), radix: 16);
    // Kontrol, backslash, dan NUL ter-encode tidak pernah sah.
    if (byte < 0x20 || byte == 0x7f || byte == 0x5c) return true;
    i += 2;
  }
  return false;
}

/// URL HTTPS kanonik, atau null bila ditolak.
///
/// Kanonik berarti: skema `https` huruf kecil, host bentuk
/// [hutatsuExtANormalizeHost], port 443 dibuang, path
/// dot-segment dinormalisasi (termasuk `%2e`), persen-escape
/// huruf tak-tercadang didekode dan sisanya huruf besar,
/// path kosong menjadi `/`. Ditolak: skema lain/relatif/
/// protocol-relative, user-info, backslash di mana pun,
/// spasi/kontrol mentah, `%` di authority, host privat/
/// IP/blacklist-agnostik (blacklist dicek pemanggil pada
/// host kanonik), port di luar 1..65535.
String? hutatsuExtACanonicalHttpsUrl(String rawInput) {
  final raw = rawInput.trim();
  if (raw.isEmpty || raw.length > hutatsuExtAMaxUrlLength) return null;
  if (raw.contains('\\')) return null;
  for (final unit in raw.codeUnits) {
    if (unit <= 0x20 || unit == 0x7f) return null;
  }
  if (_hasBadPercentEscape(raw)) return null;
  final authority = _rawAuthority(raw);
  if (authority == null || authority.isEmpty) return null;
  if (authority.contains('%') || authority.contains('@')) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null) return null;
  if (uri.scheme.toLowerCase() != 'https') return null;
  if (uri.userInfo.isNotEmpty) return null;
  // Host mentah dari authority (tanpa port) yang
  // dinormalisasi, bukan uri.host yang sudah didekode Uri.
  var rawHost = authority;
  final colon = authority.lastIndexOf(':');
  if (colon >= 0) {
    rawHost = authority.substring(0, colon);
    final portText = authority.substring(colon + 1);
    final port = int.tryParse(portText);
    if (port == null || port < 1 || port > 65535) return null;
    // Port ditulis dengan nol di depan / tanda ditolak.
    if (portText != port.toString()) return null;
  }
  final host = hutatsuExtANormalizeHost(rawHost);
  if (host == null) return null;
  // uri.host harus setuju dengan host kanonik selain
  // trailing dot / titik Unicode yang sudah dilipat;
  // ketidaksetujuan berarti tafsir Uri menyimpang.
  final uriHost = hutatsuExtANormalizeHost(uri.host);
  if (uriHost != null && uriHost != host) return null;
  final normalized = uri.normalizePath();
  // Rakit sebagai teks: konstruktor Uri(path:) akan
  // meng-encode ulang persen yang sudah kanonik (%2F).
  final buffer = StringBuffer('https://$host');
  if (uri.hasPort && uri.port != 443) buffer.write(':${uri.port}');
  buffer.write(normalized.path.isEmpty ? '/' : normalized.path);
  if (normalized.hasQuery) buffer.write('?${normalized.query}');
  if (normalized.hasFragment) buffer.write('#${normalized.fragment}');
  return buffer.toString();
}

/// True bila [raw] adalah URL HTTPS bersih (lihat
/// [hutatsuExtACanonicalHttpsUrl]).
bool hutatsuExtAIsCleanHttpsUrl(String raw) =>
    hutatsuExtACanonicalHttpsUrl(raw) != null;

/// Host kanonik dari URL HTTPS bersih, atau null.
String? hutatsuExtACanonicalHttpsHost(String raw) {
  final canonical = hutatsuExtACanonicalHttpsUrl(raw);
  if (canonical == null) return null;
  return Uri.parse(canonical).host;
}

/// Host ternormalisasi dari URL mentah untuk klasifikasi
/// penolakan (blacklist vs privat), termasuk varian yang
/// URL kanoniknya ditolak karena `%` di authority: host
/// mentah dilipat dulu, lalu host hasil tafsir [Uri].
/// Null berarti host tidak ternormalisasi (privat/IP/rusak).
String? hutatsuExtANormalizedUrlHost(String rawInput) {
  final raw = rawInput.trim();
  final authority = _rawAuthority(raw);
  if (authority != null && authority.isNotEmpty) {
    var hostPart = authority;
    final at = hostPart.lastIndexOf('@');
    if (at >= 0) hostPart = hostPart.substring(at + 1);
    final colon = hostPart.lastIndexOf(':');
    if (colon >= 0 && !hostPart.contains(']')) {
      hostPart = hostPart.substring(0, colon);
    }
    final normalized = hutatsuExtANormalizeHost(hostPart);
    if (normalized != null) return normalized;
  }
  final uriHost = Uri.tryParse(raw)?.host ?? '';
  if (uriHost.isEmpty) return null;
  return hutatsuExtANormalizeHost(uriHost);
}
