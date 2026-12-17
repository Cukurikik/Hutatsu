/// Katalog ekstensi resmi Hutatsu — klaster C (film + drakor).
///
/// Fondasi data murni (tanpa UI, tanpa network). Isi katalog berasal dari
/// inspeksi read-only 15 Des 2026 (`INSPEKSI-KLASTER-FILM.md`): 8/8 situs
/// hidup dan rantai GET daftar→cari→detail→episode/server terbukti, tetapi
/// URL sumber kelompok MuviPro-ajax BELUM terbukti (butuh POST
/// `admin-ajax.php`, di luar izin probe GET-only) dan HLS langsung hanya
/// terbukti di drakorid. Status itu dinyatakan apa adanya per entri lewat
/// [HutatsuExtCatalogEntry.validationStatus] — katalog ini bukan klaim
/// bahwa ekstensi per-situs sudah hidup.
///
/// Blacklist tetap tidak masuk katalog: `animeindo.cloud` (403 Cloudflare)
/// dan `myanimeku.com` (halaman DEMO palsu).
library;

/// Kategori konten entri katalog.
enum HutatsuExtCategory { film, drakor }

/// Mekanisme pengambilan URL sumber yang terbaca dari inspeksi.
///
/// * [muviProAjax]: sumber dimuat via POST `wp-admin/admin-ajax.php`
///   (`action=muvipro_player_content`); belum diuji ke situs asli.
/// * [embed]: URL embed pihak ketiga terlihat langsung di HTML
///   (iframe / `data-embed` / `data-iframe` base64); isi embed belum tentu
///   terbukti bisa diputar.
/// * [directHls]: URL HLS `.m3u8` langsung terlihat (base64 di iframe).
enum HutatsuExtMechanism { muviProAjax, embed, directHls }

/// Mode subtitle yang dinyatakan situs.
///
/// Tidak ada file `.srt`/`.vtt` terpisah yang terbukti di situs mana pun
/// pada klaster ini, jadi model ini tidak pernah mengarang URL file
/// subtitle: [hardsub] berarti subtitle menyatu di video/embed,
/// [softsubUi] berarti situs menyediakan UI pemilih subtitle tetapi URL
/// filenya belum terbukti dari HTML statis.
enum HutatsuExtSubtitleMode { hardsub, softsubUi }

/// Perkiraan kesulitan membangun ekstensi per situs (dari inspeksi).
enum HutatsuExtDifficulty { easy, easyMedium, medium, mediumHard }

/// Status validasi jujur dari inspeksi GET-only.
enum HutatsuExtValidationStatus {
  /// Rantai GET terbukti sampai halaman episode/server, tetapi URL sumber
  /// belum terlihat (kelompok MuviPro-ajax, butuh POST).
  chainProvenSourceUnproven,

  /// URL embed terlihat di HTML; direct stream di dalam embed belum
  /// terbukti (terobfuskasi / redirect iklan / butuh JS).
  embedUrlProven,

  /// URL HLS langsung terlihat dan terdecode dari halaman watch.
  directHlsProven,
}

/// Satu entri katalog ekstensi resmi.
class HutatsuExtCatalogEntry {
  const HutatsuExtCatalogEntry({
    required this.id,
    required this.name,
    required this.baseUrls,
    required this.mirrorGroup,
    required this.language,
    required this.category,
    required this.mechanism,
    required this.subtitleMode,
    required this.subtitleModeConfirmed,
    required this.difficulty,
    required this.validationStatus,
    required this.nsfw,
    required this.note,
  });

  /// Id stabil, huruf kecil, unik di katalog (mis. `drakorid`).
  final String id;

  /// Nama tampil.
  final String name;

  /// Base URL https; yang pertama adalah utama, sisanya cadangan.
  final List<Uri> baseUrls;

  /// Grup mirror/feed bersama, atau null bila berdiri sendiri.
  ///
  /// Entri se-grup berbagi extractor, BUKAN katalog yang identik:
  /// katalog tiap domain tetap diperlakukan terpisah.
  final String? mirrorGroup;

  /// Bahasa konten (BCP-47 sederhana, mis. `id`).
  final String language;

  final HutatsuExtCategory category;
  final HutatsuExtMechanism mechanism;
  final HutatsuExtSubtitleMode subtitleMode;

  /// True hanya bila mode subtitle terbukti, bukan sekadar diduga dari
  /// branding "sub indo". Klaster C: semuanya belum terbukti penuh.
  final bool subtitleModeConfirmed;

  final HutatsuExtDifficulty difficulty;
  final HutatsuExtValidationStatus validationStatus;

  /// Eksplisit per entri; klaster C semuanya false. Gate tetap memeriksa
  /// field ini — jangan jadikan default diam-diam.
  final bool nsfw;

  /// Catatan jujur singkat dari inspeksi (mirror, anomali, risiko).
  final String note;

  Uri get primaryBaseUrl => baseUrls.first;
}

/// Domain blacklist tetap: terblokir (403) atau palsu. Tidak boleh masuk
/// katalog, index, maupun gate — termasuk subdomainnya.
const Set<String> hutatsuExtBlacklistedHosts = <String>{
  'animeindo.cloud',
  'myanimeku.com',
};

/// True bila [host] adalah domain blacklist atau subdomainnya.
/// Perbandingan tidak peka huruf besar/kecil dan titik akhir diabaikan.
bool isHutatsuExtBlacklistedHost(String host) {
  var normalized = host.trim().toLowerCase();
  if (normalized.endsWith('.')) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  if (normalized.isEmpty) return false;
  for (final blocked in hutatsuExtBlacklistedHosts) {
    if (normalized == blocked || normalized.endsWith('.$blocked')) {
      return true;
    }
  }
  return false;
}

/// Katalog klaster C: 8 situs film/drakor hasil inspeksi 15 Des 2026.
///
/// Urutan mengikuti tabel inspeksi. Satu extractor MuviPro melayani
/// lk21layarkacafilm + klikxxi.app + klikxxi.cc + indoxxidlix (ajax) dan
/// idlix (varian embed-langsung), tetapi katalognya tidak disatukan.
final List<HutatsuExtCatalogEntry> hutatsuExtClusterCCatalog =
    List<HutatsuExtCatalogEntry>.unmodifiable(<HutatsuExtCatalogEntry>[
  HutatsuExtCatalogEntry(
    id: 'lk21layarkacafilm',
    name: 'LK21 Layarkaca21',
    baseUrls: <Uri>[Uri.parse('https://lk21layarkacafilm.net/')],
    mirrorGroup: 'lk21-indoxxidlix',
    language: 'id',
    category: HutatsuExtCategory.film,
    mechanism: HutatsuExtMechanism.muviProAjax,
    subtitleMode: HutatsuExtSubtitleMode.hardsub,
    subtitleModeConfirmed: false,
    difficulty: HutatsuExtDifficulty.medium,
    validationStatus: HutatsuExtValidationStatus.chainProvenSourceUnproven,
    nsfw: false,
    note: 'MuviPro ajax 4 server; mirror kuat indoxxidlix (GA + katalog '
        'sama), tampak subset TV dari database yang sama. Data episode '
        'kotor (slug duplikat) — parser jangan percaya <title>.',
  ),
  HutatsuExtCatalogEntry(
    id: 'klikxxi-app',
    name: 'KlikXXI (.app)',
    baseUrls: <Uri>[Uri.parse('https://klikxxi.app/')],
    mirrorGroup: null,
    language: 'id',
    category: HutatsuExtCategory.film,
    mechanism: HutatsuExtMechanism.muviProAjax,
    subtitleMode: HutatsuExtSubtitleMode.hardsub,
    subtitleModeConfirmed: false,
    difficulty: HutatsuExtDifficulty.medium,
    validationStatus: HutatsuExtValidationStatus.chainProvenSourceUnproven,
    nsfw: false,
    note: 'MuviPro ajax 5 server, terlambat di klaster. Keluarga/feed '
        'sama dengan klikxxi.cc tetapi database dan konfigurasi terpisah '
        '— BUKAN mirror persis, katalog jangan disatukan.',
  ),
  HutatsuExtCatalogEntry(
    id: 'bioskopkeren',
    name: 'BioskopKeren',
    baseUrls: <Uri>[Uri.parse('https://bioskopkeren.top/')],
    mirrorGroup: null,
    language: 'id',
    category: HutatsuExtCategory.film,
    mechanism: HutatsuExtMechanism.embed,
    subtitleMode: HutatsuExtSubtitleMode.hardsub,
    subtitleModeConfirmed: false,
    difficulty: HutatsuExtDifficulty.mediumHard,
    validationStatus: HutatsuExtValidationStatus.embedUrlProven,
    nsfw: false,
    note: 'Embed putarin terlihat di data-embed dan metadata paling rapi '
        'di klaster, tetapi isi embed terenkripsi + gerbang iklan JS: '
        'HLS langsung belum terbukti.',
  ),
  HutatsuExtCatalogEntry(
    id: 'kitanonton2',
    name: 'KitaNonton',
    baseUrls: <Uri>[Uri.parse('https://kitanonton2.living/')],
    mirrorGroup: null,
    language: 'id',
    category: HutatsuExtCategory.film,
    mechanism: HutatsuExtMechanism.embed,
    subtitleMode: HutatsuExtSubtitleMode.softsubUi,
    subtitleModeConfirmed: false,
    difficulty: HutatsuExtDifficulty.mediumHard,
    validationStatus: HutatsuExtValidationStatus.embedUrlProven,
    nsfw: false,
    note: 'Dua server data-iframe base64 (Abyss + IP mentah — IP jangan '
        'dijadikan andalan). UI softsub ada, URL file subtitle belum '
        'terbukti; direct stream terobfuskasi.',
  ),
  HutatsuExtCatalogEntry(
    id: 'idlix',
    name: 'Idlix',
    baseUrls: <Uri>[Uri.parse('https://idlix.casa/')],
    mirrorGroup: null,
    language: 'id',
    category: HutatsuExtCategory.film,
    mechanism: HutatsuExtMechanism.embed,
    subtitleMode: HutatsuExtSubtitleMode.hardsub,
    subtitleModeConfirmed: false,
    difficulty: HutatsuExtDifficulty.easyMedium,
    validationStatus: HutatsuExtValidationStatus.embedUrlProven,
    nsfw: false,
    note: 'MuviPro varian embed-langsung: iframe listeamed di HTML '
        'episode tanpa ajax. GET embed redirect iklan — isi embed dan '
        'HLS belum terbukti.',
  ),
  HutatsuExtCatalogEntry(
    id: 'klikxxi-cc',
    name: 'KlikXXI (.cc)',
    baseUrls: <Uri>[Uri.parse('https://klikxxi.cc/')],
    mirrorGroup: 'idmuvi-feed',
    language: 'id',
    category: HutatsuExtCategory.film,
    mechanism: HutatsuExtMechanism.muviProAjax,
    subtitleMode: HutatsuExtSubtitleMode.hardsub,
    subtitleModeConfirmed: false,
    difficulty: HutatsuExtDifficulty.medium,
    validationStatus: HutatsuExtValidationStatus.chainProvenSourceUnproven,
    nsfw: false,
    note: 'MuviPro ajax 3 server, metadata lengkap. Se-feed idmuvi '
        'dengan indoxxidlix; bukan mirror persis klikxxi.app.',
  ),
  HutatsuExtCatalogEntry(
    id: 'indoxxidlix',
    name: 'IndoXXI Idlix',
    baseUrls: <Uri>[Uri.parse('https://indoxxidlix.tech/')],
    mirrorGroup: 'lk21-indoxxidlix',
    language: 'id',
    category: HutatsuExtCategory.film,
    mechanism: HutatsuExtMechanism.muviProAjax,
    subtitleMode: HutatsuExtSubtitleMode.hardsub,
    subtitleModeConfirmed: false,
    difficulty: HutatsuExtDifficulty.medium,
    validationStatus: HutatsuExtValidationStatus.chainProvenSourceUnproven,
    nsfw: false,
    note: 'MuviPro ajax 3 server; mirror kuat lk21layarkacafilm '
        '(GA sama) — satu extractor, dua domain.',
  ),
  HutatsuExtCatalogEntry(
    id: 'drakorid',
    name: 'Drakor.id',
    baseUrls: <Uri>[Uri.parse('https://drakorid.to/')],
    mirrorGroup: null,
    language: 'id',
    category: HutatsuExtCategory.drakor,
    mechanism: HutatsuExtMechanism.directHls,
    subtitleMode: HutatsuExtSubtitleMode.hardsub,
    subtitleModeConfirmed: false,
    difficulty: HutatsuExtDifficulty.easy,
    validationStatus: HutatsuExtValidationStatus.directHlsProven,
    nsfw: false,
    note: 'Satu-satunya HLS langsung terbukti: iframe base64 berisi '
        'm3u8 token+expires, wajib diambil segar per episode. Kebutuhan '
        'Referer untuk HLS belum diuji.',
  ),
]);

/// Masalah integritas katalog; daftar kosong berarti katalog sehat.
/// Fail-closed: entri bermasalah harus diperbaiki/dibuang, bukan
/// ditoleransi diam-diam saat runtime.
List<String> hutatsuExtCatalogProblems(
  List<HutatsuExtCatalogEntry> entries,
) {
  final problems = <String>[];
  final seenIds = <String>{};
  final idPattern = RegExp(r'^[a-z0-9][a-z0-9._-]*$');
  for (final entry in entries) {
    if (!idPattern.hasMatch(entry.id)) {
      problems.add('${entry.id}: id tidak valid');
    }
    if (!seenIds.add(entry.id)) {
      problems.add('${entry.id}: id duplikat');
    }
    if (entry.name.trim().isEmpty) {
      problems.add('${entry.id}: nama kosong');
    }
    if (entry.baseUrls.isEmpty) {
      problems.add('${entry.id}: baseUrls kosong');
    }
    for (final url in entry.baseUrls) {
      if (url.scheme != 'https' || url.host.isEmpty) {
        problems.add('${entry.id}: baseUrl bukan https: $url');
      }
      if (isHutatsuExtBlacklistedHost(url.host)) {
        problems.add('${entry.id}: baseUrl domain blacklist: ${url.host}');
      }
    }
    if (entry.language.trim().isEmpty) {
      problems.add('${entry.id}: bahasa kosong');
    }
  }
  return problems;
}
