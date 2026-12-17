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

/// Klasifikasi satu URL sumber plugin. Urutan di dalam
/// fungsi ini hanya mengklasifikasi; gate memeriksa semua
/// URL untuk non-https/userinfo/privat lebih dulu, baru
/// blacklist, sesuai urutan fail-closed yang ditetapkan.
HutatsuPluginUrlClass hutatsuPluginClassifyUrl(String rawInput) {
  final raw = rawInput.trim();
  final parsed = Uri.tryParse(raw);
  // Skema bukan https atau user-info selalu kelas pertama,
  // walau hostnya blacklist: urutan gate non-https dulu.
  if (parsed == null ||
      parsed.scheme.toLowerCase() != 'https' ||
      parsed.userInfo.isNotEmpty ||
      raw.contains('\\') ||
      raw.contains('#') ||
      // Plugin tanpa kredensial: query kredensial
      // (?token=, ?apiKey=, termasuk persen-encoded yang
      // didekode queryParameters) tidak pernah sah.
      parsed.queryParameters.keys.any(hutatsuPluginIsCredentialName)) {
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
String? hutatsuPluginCanonicalHttpsUrl(String raw) {
  if (hutatsuPluginClassifyUrl(raw) != HutatsuPluginUrlClass.ok) {
    return null;
  }
  return hutatsuExtACanonicalHttpsUrl(raw.trim());
}
