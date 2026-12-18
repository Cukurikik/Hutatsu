/// Klasifikasi URL sumber plugin di atas normalisasi
/// kanonik hutatsu_ext_a yang sudah teruji: satu pintu
/// untuk manifest, index, dan gate, sehingga varian host
/// yang sama (trailing dot, titik Unicode, persen-encoding
/// di authority, huruf besar) tidak bisa menyelundup
/// melewati blacklist domain animeindo.cloud dan
/// myanimeku.com termasuk subdomainnya.
library;

import '../hutatsu_ext_a/hutatsu_ext_a_catalog.dart';
import '../hutatsu_ext_a/hutatsu_ext_a_url.dart';
import 'hutatsu_plugin_strict_json.dart';

export '../hutatsu_ext_a/hutatsu_ext_a_catalog.dart'
    show hutatsuExtABlacklistHosts, hutatsuExtAIsBlacklistedHost;
export '../hutatsu_ext_a/hutatsu_ext_a_url.dart'
    show hutatsuExtACanonicalHttpsUrl, hutatsuExtAIsCleanHttpsUrl;

/// Blacklist domain plugin: sama dengan blacklist
/// ekstensi (animeindo.cloud + myanimeku.com, termasuk
/// subdomain), dibandingkan pada host kanonik.
const Set<String> hutatsuPluginBlacklistHosts = hutatsuExtABlacklistHosts;

bool hutatsuPluginIsBlacklistedHost(String host) =>
    hutatsuExtAIsBlacklistedHost(host);

enum HutatsuPluginUrlClass {
  /// HTTPS absolut bersih, host publik, bukan blacklist.
  ok,

  /// Bukan HTTPS absolut bersih: skema lain/relatif,
  /// user-info, backslash, kontrol, fragmen, port rusak.
  nonHttpsOrUserinfo,

  /// Host privat/loopback/link-local/IP literal/alternatif
  /// atau tidak ternormalisasi.
  privateOrInvalidHost,

  /// Host blacklist (termasuk subdomain dan varian
  /// ternormalisasi seperti trailing dot/titik Unicode).
  blacklistedHost,
}

/// Peran URL menentukan keketatan query: entry/artifact
/// adalah URL yang akan diambil/di-eksekusi seam
/// pemasangan, jadi query apa pun (termasuk yang tampak
/// jinak seperti `?v=2`) dan parameter matrix `;...`
/// ditolak seluruhnya — fail-closed sederhana, tanpa
/// daftar jarum yang bisa dilewati varian baru
/// (`auth`, `access_key`, `X-Amz-Signature`, pemisah
/// `;`, persen-encoding). Homepage hanya tautan tampil,
/// query non-kredensial boleh, tetapi query kredensial
/// (termasuk varian di atas dan pemisah `;`) tetap
/// ditolak. Segmen path kredensial (`/token/...`,
/// `/auth/...`, `;token=...`) ditolak di semua peran.
enum HutatsuPluginUrlRole { entryOrArtifact, homepage }

/// Batas dekode persen berulang: double/triple-encoding
/// seperti `%2574oken` (dekode sekali `%74oken`, dua kali
/// `token`) wajib tertangkap di path, query, dan homepage,
/// tanpa loop tak terbatas pada input berlapis-lapis.
const int _maxPercentDecodeLayers = 8;

final RegExp _percentHex = RegExp(r'%[0-9A-Fa-f]{2}');

/// Semua varian dekode [start] lapis demi lapis (termasuk
/// [start] sendiri), atau null bila satu lapis rusak
/// (persen-hex yang bukan UTF-8 sah) atau encoding masih
/// berlapis sesudah batas — fail-closed. Berhenti bila
/// tidak ada `%XX` lagi (dan, untuk query, tidak ada `+`
/// lagi), sehingga persen literal jinak (`100%`, hasil
/// dekode `100%25`) sah. Query selalu lewat
/// decodeQueryComponent, jadi plus-encoding tertangkap
/// walau tanpa persen-encoding.
List<String>? _percentDecodedVariants(
  String start, {
  bool query = false,
}) {
  final variants = <String>[start];
  var current = start;
  for (var layer = 0; layer < _maxPercentDecodeLayers; layer++) {
    final hasPercent = _percentHex.hasMatch(current);
    // Plus-encoding query wajib didekode SELALU, walau
    // tanpa %XX: `pass+word` dan `p+ass` adalah kunci
    // kredensial sesudah decodeQueryComponent, bukan
    // nama jinak ber-plus. Di path plus tetap literal,
    // tetapi tokenisasi nama memperlakukannya sebagai
    // pemisah, jadi bentuk yang sama tetap tertangkap.
    final hasPlus = query && current.contains('+');
    if (!hasPercent && !hasPlus) break;
    try {
      current = query
          ? Uri.decodeQueryComponent(current)
          : Uri.decodeComponent(current);
    } on FormatException {
      if (hasPlus && !hasPercent) {
        // Persen literal rusak di nilai jinak (mis.
        // `q=100%+off`): plus tetap didekode manual,
        // jangan tolak homepage hanya karena itu.
        current = current.replaceAll('+', ' ');
      } else {
        return null;
      }
    } on ArgumentError {
      if (hasPlus && !hasPercent) {
        current = current.replaceAll('+', ' ');
      } else {
        return null;
      }
    }
    variants.add(current);
  }
  // Masih ter-encode sesudah batas lapis: tolak, jangan
  // biarkan lapis berikutnya menyembunyikan kredensial.
  if (_percentHex.hasMatch(current)) return null;
  return variants;
}

/// Teks URL tidak aman: kontrol, bidi/zero-width/invisible,
/// pemisah baris/paragraf, tag/variation selector, dan
/// surrogate tunggal. Bentuk mentah maupun hasil dekode
/// persen berlapis wajib ditolak: URL tampil tidak boleh
/// menyamar, dan surrogate tunggal membuat
/// [Uri.pathSegments] melempar FormatException (crash
/// parser, bukan penolakan jujur) bila tidak disaring dulu.
bool _hasUnsafeUrlText(String value) {
  for (final rune in value.runes) {
    if (rune < 0x20 || (rune >= 0x7f && rune <= 0x9f)) return true;
    if (rune == 0x00ad ||
        rune == 0x034f ||
        rune == 0x061c ||
        (rune >= 0x180b && rune <= 0x180e) ||
        (rune >= 0x200b && rune <= 0x200f) ||
        rune == 0x2028 ||
        rune == 0x2029 ||
        (rune >= 0x202a && rune <= 0x202e) ||
        (rune >= 0x2060 && rune <= 0x206f) ||
        (rune >= 0xfff9 && rune <= 0xfffb) ||
        rune == 0xfeff ||
        (rune >= 0xfe00 && rune <= 0xfe0f) ||
        rune == 0xe0001 ||
        (rune >= 0xe0020 && rune <= 0xe007f) ||
        (rune >= 0xe0100 && rune <= 0xe01ef) ||
        (rune >= 0xd800 && rune <= 0xdfff)) {
      return true;
    }
  }
  return false;
}

bool _segmentHasCredential(String segment) {
  for (final part in segment.split(';')) {
    final eq = part.indexOf('=');
    final candidate = eq >= 0 ? part.substring(0, eq) : part;
    for (final token in candidate.split(RegExp(r'[^A-Za-z0-9]+'))) {
      if (token.isNotEmpty && hutatsuPluginIsCredentialName(token)) {
        return true;
      }
    }
    // Bentuk camelCase/menyatu, mis. otpCode.zip,
    // passPhrase, atau xAmzSignature: tokenisasi
    // separator/camelCase/digit per token menangkapnya,
    // sedangkan compass/passport/author tetap aman.
    if (hutatsuPluginIsCredentialName(candidate)) return true;
  }
  return false;
}

bool _hasCredentialPathSegment(Uri parsed) {
  final List<String> segments;
  try {
    segments = parsed.pathSegments;
  } on FormatException {
    // Persen-encoding UTF-8 rusak (mis. surrogate
    // ter-encode %ED%A0%80): tolak jujur, jangan crash.
    return true;
  }
  for (final segment in segments) {
    // pathSegments sudah persen-didekode Uri sekali;
    // varian berikutnya menangkap double-encoding
    // (`%2574oken` -> `%74oken` -> `token`) dan pemisah
    // ter-encode berlapis (`%252F`/`%253B`/`%253D`).
    final variants = _percentDecodedVariants(segment);
    if (variants == null) return true;
    if (variants.any(_hasUnsafeUrlText)) return true;
    if (variants.any(_segmentHasCredential)) return true;
  }
  return false;
}

bool _hasCredentialQuery(Uri parsed) {
  final rawQuery = parsed.query;
  if (rawQuery.isEmpty) return false;
  // Dekode berulang terbatas supaya pemisah ter-encode
  // (%3B/%26) maupun double-encoding (%2526/%253D dan
  // kunci %2574oken) tidak menyelundupkan entri
  // kredensial kedua; tiap lapis diperiksa.
  final variants = _percentDecodedVariants(rawQuery, query: true);
  if (variants == null) return true;
  if (variants.any(_hasUnsafeUrlText)) return true;
  for (final decoded in variants) {
    for (final entry in decoded.split(RegExp(r'[&;]'))) {
      if (entry.isEmpty) continue;
      final eq = entry.indexOf('=');
      final key = eq >= 0 ? entry.substring(0, eq) : entry;
      if (hutatsuPluginIsCredentialName(key)) return true;
      // Kunci berlapis di dalam satu entri, mis. kunci
      // yang baru menjadi kredensial sesudah dekode
      // tambahan di luar varian query utuh.
      final keyVariants = _percentDecodedVariants(key, query: true);
      if (keyVariants == null) return true;
      if (keyVariants.any(hutatsuPluginIsCredentialName)) return true;
    }
  }
  return false;
}

/// Klasifikasi satu URL sumber plugin. Urutan di dalam
/// fungsi ini hanya mengklasifikasi; gate memeriksa semua
/// URL untuk non-https/userinfo/privat lebih dulu, baru
/// blacklist, sesuai urutan fail-closed yang ditetapkan.
HutatsuPluginUrlClass hutatsuPluginClassifyUrl(
  String rawInput, {
  HutatsuPluginUrlRole role = HutatsuPluginUrlRole.entryOrArtifact,
}) {
  final raw = rawInput.trim();
  final parsed = Uri.tryParse(raw);
  // Skema bukan https atau user-info selalu kelas pertama,
  // walau hostnya blacklist: urutan gate non-https dulu.
  if (parsed == null ||
      _hasUnsafeUrlText(raw) ||
      parsed.scheme.toLowerCase() != 'https' ||
      parsed.userInfo.isNotEmpty ||
      // Port eksplisit non-443 ditolak di semua peran:
      // entry/artefak/homepage plugin hanya layanan HTTPS
      // standar, bukan layanan lain di host yang sama
      // (selaras validator reader/sync/metadata). Port
      // 443 eksplisit lolos klasifikasi lalu dikanonikkan
      // hilang; gate manual tetap menolak bentuk :443
      // sebagai non-kanonik.
      (parsed.hasPort && parsed.port != 443) ||
      raw.contains('\\') ||
      raw.contains('#') ||
      // Plugin tanpa kredensial: entry/artifact tanpa
      // query/matrix sama sekali; homepage tanpa query
      // kredensial; path kredensial tidak pernah sah.
      (role == HutatsuPluginUrlRole.entryOrArtifact &&
          (raw.contains('?') || parsed.path.contains(';'))) ||
      _hasCredentialQuery(parsed) ||
      _hasCredentialPathSegment(parsed)) {
    // Fragmen pada URL https bersih tetap non-https-bersih;
    // host blacklist berfragmen tidak naik kelas blacklist.
    return HutatsuPluginUrlClass.nonHttpsOrUserinfo;
  }
  final canonical = hutatsuExtACanonicalHttpsUrl(raw);
  if (canonical == null) {
    final host = hutatsuExtANormalizedUrlHost(raw);
    if (host != null && hutatsuExtAIsBlacklistedHost(host)) {
      // Mis. persen-encoding di authority host blacklist:
      // skema https tanpa user-info, jadi kelas blacklist.
      return HutatsuPluginUrlClass.blacklistedHost;
    }
    if (parsed.host.isNotEmpty && host == null) {
      return HutatsuPluginUrlClass.privateOrInvalidHost;
    }
    return HutatsuPluginUrlClass.nonHttpsOrUserinfo;
  }
  if (hutatsuExtAIsBlacklistedHost(Uri.parse(canonical).host)) {
    return HutatsuPluginUrlClass.blacklistedHost;
  }
  return HutatsuPluginUrlClass.ok;
}

/// URL HTTPS kanonik plugin, atau null bila ditolak
/// (termasuk blacklist dan fragmen).
String? hutatsuPluginCanonicalHttpsUrl(
  String raw, {
  HutatsuPluginUrlRole role = HutatsuPluginUrlRole.entryOrArtifact,
}) {
  if (hutatsuPluginClassifyUrl(raw, role: role) !=
      HutatsuPluginUrlClass.ok) {
    return null;
  }
  return hutatsuExtACanonicalHttpsUrl(raw.trim());
}
