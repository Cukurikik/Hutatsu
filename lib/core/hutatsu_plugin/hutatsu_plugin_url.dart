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

bool _hasCredentialPathSegment(Uri parsed) {
  for (final segment in parsed.pathSegments) {
    // pathSegments sudah persen-didekode Uri.
    for (final part in segment.split(';')) {
      final eq = part.indexOf('=');
      final candidate = eq >= 0 ? part.substring(0, eq) : part;
      for (final token in candidate.split(RegExp(r'[^A-Za-z0-9]+'))) {
        if (token.isNotEmpty && hutatsuPluginIsCredentialName(token)) {
          return true;
        }
      }
      // Bentuk menyatu tanpa pemisah, mis. accessToken.zip
      // atau xAmzSignature: jarum substring menangkapnya,
      // sedangkan nama persis pendek tidak (author aman).
      if (hutatsuPluginIsCredentialName(candidate)) return true;
    }
  }
  return false;
}

bool _hasCredentialQuery(Uri parsed) {
  final rawQuery = parsed.query;
  if (rawQuery.isEmpty) return false;
  String decoded;
  try {
    // Dekode dulu supaya pemisah ter-encode (%3B/%26)
    // tidak menyelundupkan entri kredensial kedua.
    decoded = Uri.decodeQueryComponent(rawQuery);
  } on FormatException {
    return true;
  } on ArgumentError {
    return true;
  }
  for (final entry in decoded.split(RegExp(r'[&;]'))) {
    if (entry.isEmpty) continue;
    final eq = entry.indexOf('=');
    final key = eq >= 0 ? entry.substring(0, eq) : entry;
    if (hutatsuPluginIsCredentialName(key)) return true;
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
      parsed.scheme.toLowerCase() != 'https' ||
      parsed.userInfo.isNotEmpty ||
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
