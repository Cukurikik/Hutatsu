/// Profil katalog ekstensi deklaratif plugin Hutatsu
/// (P13 antrean plugin 16).
///
/// Profil adalah DATA di dalam entry terverifikasi hash:
/// daftar sumber katalog ekstensi per-situs yang plugin
/// deklarasikan (id situs, label, URL index HTTPS,
/// kategori, bahasa, flag NSFW) beserta tingkat
/// kepercayaan yang DIKLAIM plugin. Ini BUKAN pengambil
/// index dan BUKAN kode: plugin tidak menyerahkan
/// template, header, kredensial, atau kode; host yang
/// mengambil index dari jalurnya sendiri sesudah planner
/// katalog menyaring sumber ini.
///
/// Kepercayaan tidak pernah lahir dari klaim plugin
/// sendiri. Sumber `officialManaged` hanya berarti
/// plugin MENGAJUKAN dirinya sebagai sumber resmi
/// per-situs yang terkelola otomatis; planner hanya
/// mengabulkannya bila host menyatakan id sumber itu
/// terverifikasi resmi (index resmi terkelola milik
/// aplikasi). Klaim resmi tanpa verifikasi host dibuang,
/// bukan diturunkan diam-diam menjadi komunitas. Sumber
/// `community` tidak pernah otomatis: pengguna
/// mengunduh/memasang sendiri dari aplikasi, labelnya
/// belum terverifikasi, dan auto-update/refresh otomatis
/// untuk komunitas ditolak di parser, bukan sekadar
/// dimatikan planner.
///
/// Fail-closed: hanya kind=extension dengan hook
/// catalogProvide (hook pendamping hanya searchProvide,
/// mediaResolve, networkFetch untuk operasi deklaratif;
/// unduhan/notifikasi/storage ditolak), field tertutup,
/// tanpa field kredensial, URL index HTTPS kanonik
/// bersih tanpa query (host privat/blacklist ditolak
/// klasifikasi URL fondasi), kategori enum tertutup,
/// label bersih bukan klaim resmi Hutatsu, dan semua
/// batas jumlah ditegakkan parser. Sumber yang bisa
/// memuat katalog NSFW wajib menyatakan `nsfw: true`
/// eksplisit; planner menyaringnya bila toggle 18+ mati
/// dan profil Kids/incognito tidak pernah sampai ke
/// planner yang lolos.
library;

import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';
import '../hutatsu_plugin_url.dart';
import '../metadata/hutatsu_plugin_poster.dart';

/// Tingkat kepercayaan sumber katalog yang diklaim
/// plugin di entry. Klaim saja tidak cukup untuk
/// `officialManaged`: planner mewajibkan verifikasi
/// host sebelum sumber diperlakukan resmi/otomatis.
enum HutatsuPluginExtCatalogTrust {
  /// Sumber resmi per-situs target aplikasi, terkelola
  /// otomatis (unduh/pasang/update latar oleh host)
  /// HANYA sesudah host memverifikasi id sumber ini.
  officialManaged,

  /// Sumber komunitas: tidak otomatis, pengguna
  /// unduh/pasang sendiri dari aplikasi, label belum
  /// terverifikasi, tanpa auto-update.
  community,
}

extension HutatsuPluginExtCatalogTrustInfo
    on HutatsuPluginExtCatalogTrust {
  String get wireName => name;
}

HutatsuPluginExtCatalogTrust?
    hutatsuPluginExtCatalogTrustFromWire(String raw) {
  for (final trust in HutatsuPluginExtCatalogTrust.values) {
    if (trust.wireName == raw) return trust;
  }
  return null;
}

/// Kategori isi katalog ekstensi. Enum tertutup:
/// kategori di luar daftar ini ditolak parser, bukan
/// diteruskan sebagai teks bebas ke permukaan tampil.
enum HutatsuPluginExtCatalogCategory {
  anime,
  manga,
  lightNovel,
  movie,
  series,
}

extension HutatsuPluginExtCatalogCategoryInfo
    on HutatsuPluginExtCatalogCategory {
  String get wireName => name;
}

HutatsuPluginExtCatalogCategory?
    hutatsuPluginExtCatalogCategoryFromWire(String raw) {
  for (final category in HutatsuPluginExtCatalogCategory.values) {
    if (category.wireName == raw) return category;
  }
  return null;
}

const int hutatsuPluginExtCatalogMaxSources = 16;
const int hutatsuPluginExtCatalogMaxLabelLength = 64;
const int hutatsuPluginExtCatalogMaxLanguages = 8;
const int hutatsuPluginExtCatalogMinRefreshHours = 6;
const int hutatsuPluginExtCatalogMaxRefreshHours = 168;
const int hutatsuPluginExtCatalogMaxIndexUrlLength = 512;

/// Hook yang boleh menyertai deklarasi katalog:
/// catalogProvide wajib, sisanya hanya hook operasi
/// deklaratif ekstensi yang sudah ada. Hook unduhan,
/// notifikasi, dan storage adalah permukaan yang tidak
/// dibutuhkan deklarasi sumber, jadi ditolak.
const Set<HutatsuPluginCapability>
    hutatsuPluginExtCatalogAllowedHooks = {
  HutatsuPluginCapability.catalogProvide,
  HutatsuPluginCapability.searchProvide,
  HutatsuPluginCapability.mediaResolve,
  HutatsuPluginCapability.networkFetch,
};

/// Satu sumber katalog ekstensi terdeklarasi; tak bisa
/// diubah. [indexUrl] sudah bentuk kanonik HTTPS bersih
/// dari klasifikasi URL fondasi, bukan teks mentah
/// entry.
class HutatsuPluginExtCatalogSource {
  HutatsuPluginExtCatalogSource({
    required this.id,
    required this.siteId,
    required this.label,
    required this.declaredTrust,
    required this.indexUrl,
    required Set<HutatsuPluginExtCatalogCategory> categories,
    required List<String> languages,
    this.nsfw = false,
    this.autoUpdate = false,
    this.refreshIntervalHours,
  })  : categories = Set.unmodifiable(categories),
        languages = List.unmodifiable(languages);

  final String id;

  /// Id situs per-situs sumber ini (satu sumber satu
  /// situs); unik di dalam profil.
  final String siteId;
  final String label;

  /// Klaim kepercayaan plugin; bukan keputusan akhir.
  /// Planner yang menentukan perlakuan resmi/komunitas
  /// sesudah verifikasi host.
  final HutatsuPluginExtCatalogTrust declaredTrust;

  /// URL index katalog kanonik; host yang mengambilnya
  /// lewat jalur tepercaya sendiri, plugin tidak
  /// pernah mengambil apa pun.
  final String indexUrl;
  final Set<HutatsuPluginExtCatalogCategory> categories;

  /// Tag bahasa BCP-47 sederhana isi katalog.
  final List<String> languages;

  /// Sumber ini bisa memuat katalog NSFW. Wajib
  /// eksplisit di entry; planner menyaring sumber ini
  /// bila toggle 18+ mati.
  final bool nsfw;

  /// Auto-update yang dinyatakan plugin. Hanya sah
  /// untuk klaim officialManaged dan hanya berlaku
  /// sesudah verifikasi host; komunitas yang
  /// menyatakannya ditolak parser.
  final bool autoUpdate;

  /// Interval refresh index otomatis (jam). Hanya sah
  /// untuk klaim officialManaged; komunitas refresh
  /// manual oleh pengguna.
  final int? refreshIntervalHours;
}

/// Profil katalog ekstensi terverifikasi dari entry;
/// tak bisa diubah. Urutan [sources] adalah urutan
/// deklarasi plugin, bukan peringkat kepercayaan.
class HutatsuPluginExtCatalogProfile {
  HutatsuPluginExtCatalogProfile({
    required List<HutatsuPluginExtCatalogSource> sources,
    this.allowCommunitySources = true,
  }) : sources = List.unmodifiable(sources);

  final List<HutatsuPluginExtCatalogSource> sources;

  /// Plugin menyatakan profilnya tidak menerima sumber
  /// komunitas sama sekali; sumber komunitas di profil
  /// seperti itu ditolak parser (kontradiksi), dan
  /// planner tetap bisa mematikan komunitas dari sisi
  /// host walau profil mengizinkannya.
  final bool allowCommunitySources;

  HutatsuPluginExtCatalogSource? sourceById(String id) {
    for (final source in sources) {
      if (source.id == id) return source;
    }
    return null;
  }
}

const Set<String> _catalogFields = {
  'sources',
  'allowCommunitySources',
};

const Set<String> _sourceFields = {
  'id',
  'siteId',
  'label',
  'declaredTrust',
  'indexUrl',
  'categories',
  'languages',
  'nsfw',
  'autoUpdate',
  'refreshIntervalHours',
};

final RegExp _sourceIdPattern = RegExp(r'^[a-z][a-z0-9-]{0,47}$');

/// Parse blok `extensionCatalog` entry. Null bila
/// bentuk apa pun tidak sah (pemanggil memetakan ke
/// reject entry). [hooks] wajib memuat catalogProvide
/// dan hanya hook operasi ekstensi yang diizinkan.
HutatsuPluginExtCatalogProfile?
    hutatsuPluginParseExtCatalogProfile(
  Object? raw,
  List<HutatsuPluginCapability> hooks,
) {
  if (!hooks.contains(HutatsuPluginCapability.catalogProvide) ||
      hooks.any(
        (hook) => !hutatsuPluginExtCatalogAllowedHooks.contains(hook),
      )) {
    return null;
  }
  if (raw is! Map<String, dynamic>) return null;
  if (hutatsuPluginHasCredentialField(raw)) return null;
  for (final key in raw.keys) {
    if (!_catalogFields.contains(key)) return null;
  }
  var allowCommunitySources = true;
  if (raw.containsKey('allowCommunitySources')) {
    final value = raw['allowCommunitySources'];
    if (value is! bool) return null;
    allowCommunitySources = value;
  }
  final sourcesRaw = raw['sources'];
  if (sourcesRaw is! List ||
      sourcesRaw.isEmpty ||
      sourcesRaw.length > hutatsuPluginExtCatalogMaxSources) {
    return null;
  }
  final sources = <HutatsuPluginExtCatalogSource>[];
  final seenIds = <String>{};
  final seenSiteIds = <String>{};
  final seenIndexUrls = <String>{};
  for (final sourceRaw in sourcesRaw) {
    final source = _parseSource(sourceRaw);
    if (source == null ||
        !seenIds.add(source.id) ||
        !seenSiteIds.add(source.siteId) ||
        !seenIndexUrls.add(source.indexUrl)) {
      return null;
    }
    if (!allowCommunitySources &&
        source.declaredTrust ==
            HutatsuPluginExtCatalogTrust.community) {
      return null;
    }
    sources.add(source);
  }
  return HutatsuPluginExtCatalogProfile(
    sources: sources,
    allowCommunitySources: allowCommunitySources,
  );
}

HutatsuPluginExtCatalogSource? _parseSource(Object? raw) {
  if (raw is! Map<String, dynamic>) return null;
  if (hutatsuPluginHasCredentialField(raw)) return null;
  for (final key in raw.keys) {
    if (!_sourceFields.contains(key)) return null;
  }
  final id = raw['id'];
  if (id is! String || !_sourceIdPattern.hasMatch(id)) return null;
  final siteId = raw['siteId'];
  if (siteId is! String || !_sourceIdPattern.hasMatch(siteId)) {
    return null;
  }
  final label = raw['label'];
  if (label is! String ||
      !hutatsuPluginIsValidText(
        label,
        hutatsuPluginExtCatalogMaxLabelLength,
      ) ||
      hutatsuPluginIsCredentialName(label) ||
      _labelClaimsOfficial(label)) {
    return null;
  }
  // Tingkat kepercayaan wajib dinyatakan eksplisit:
  // planner tidak menebak apakah sumber mengajukan diri
  // sebagai resmi terkelola atau komunitas manual.
  final trustRaw = raw['declaredTrust'];
  final declaredTrust = trustRaw is String
      ? hutatsuPluginExtCatalogTrustFromWire(trustRaw)
      : null;
  if (declaredTrust == null) return null;
  final indexUrlRaw = raw['indexUrl'];
  if (indexUrlRaw is! String ||
      indexUrlRaw.length > hutatsuPluginExtCatalogMaxIndexUrlLength) {
    return null;
  }
  // URL index adalah URL yang akan diambil host: peran
  // entryOrArtifact (tanpa query/matrix/fragmen,
  // host publik bukan blacklist) dan wajib sudah
  // kanonik persis, varian ternormalisasi ditolak
  // supaya yang ditampilkan/disetujui sama dengan yang
  // diambil.
  final indexUrl = hutatsuPluginCanonicalHttpsUrl(indexUrlRaw);
  if (indexUrl == null || indexUrl != indexUrlRaw) return null;
  final categories = _parseCategories(raw['categories']);
  if (categories == null) return null;
  final languages = _parseLanguages(raw['languages']);
  if (languages == null) return null;
  var nsfw = false;
  if (raw.containsKey('nsfw')) {
    final value = raw['nsfw'];
    if (value is! bool) return null;
    nsfw = value;
  }
  // Auto-update bawaan hanya untuk klaim resmi
  // terkelola; komunitas tidak pernah otomatis dan
  // menyatakannya adalah kontradiksi yang ditolak,
  // bukan dimatikan diam-diam.
  var autoUpdate =
      declaredTrust == HutatsuPluginExtCatalogTrust.officialManaged;
  if (raw.containsKey('autoUpdate')) {
    final value = raw['autoUpdate'];
    if (value is! bool) return null;
    if (value &&
        declaredTrust == HutatsuPluginExtCatalogTrust.community) {
      return null;
    }
    autoUpdate = value;
  }
  int? refreshIntervalHours;
  if (raw.containsKey('refreshIntervalHours')) {
    final value = raw['refreshIntervalHours'];
    if (declaredTrust == HutatsuPluginExtCatalogTrust.community ||
        value is! int ||
        value < hutatsuPluginExtCatalogMinRefreshHours ||
        value > hutatsuPluginExtCatalogMaxRefreshHours) {
      return null;
    }
    refreshIntervalHours = value;
  }
  return HutatsuPluginExtCatalogSource(
    id: id,
    siteId: siteId,
    label: label,
    declaredTrust: declaredTrust,
    indexUrl: indexUrl,
    categories: categories,
    languages: languages,
    nsfw: nsfw,
    autoUpdate: autoUpdate,
    refreshIntervalHours: refreshIntervalHours,
  );
}

Set<HutatsuPluginExtCatalogCategory>? _parseCategories(Object? raw) {
  if (raw is! List ||
      raw.isEmpty ||
      raw.length > HutatsuPluginExtCatalogCategory.values.length) {
    return null;
  }
  final categories = <HutatsuPluginExtCatalogCategory>{};
  for (final categoryRaw in raw) {
    final category = categoryRaw is String
        ? hutatsuPluginExtCatalogCategoryFromWire(categoryRaw)
        : null;
    if (category == null || !categories.add(category)) return null;
  }
  return categories;
}

List<String>? _parseLanguages(Object? raw) {
  if (raw is! List ||
      raw.isEmpty ||
      raw.length > hutatsuPluginExtCatalogMaxLanguages) {
    return null;
  }
  final languages = <String>[];
  final seen = <String>{};
  for (final languageRaw in raw) {
    if (languageRaw is! String ||
        !hutatsuPluginPosterIsValidLanguageTag(languageRaw) ||
        !seen.add(languageRaw.toLowerCase())) {
      return null;
    }
    languages.add(languageRaw);
  }
  return languages;
}

/// Label sumber adalah teks plugin: kata resmi/official
/// di dalamnya adalah klaim kepercayaan yang hanya
/// boleh lahir dari label kepercayaan planner sesudah
/// verifikasi host, jadi ditolak untuk semua sumber
/// (komunitas maupun pengaju resmi).
bool _labelClaimsOfficial(String label) {
  final tokens = label
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((token) => token.isNotEmpty);
  return tokens.any(
    (token) => token == 'official' || token == 'resmi',
  );
}
