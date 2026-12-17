/// Katalog ekstensi resmi Hutatsu klaster A (anime + donghua).
///
/// Sumber: inspeksi 15 Des 2026 (INSPEKSI-KLASTER-ANIME,
/// INSPEKSI-KLASTER-DONGHUA1, INSPEKSI-KLASTER-DONGHUA2) +
/// putusan auditor klaster A 18 Des 2026.
///
/// 24 situs diperiksa: 22 hidup masuk katalog, animeindo.cloud
/// blacklist (403 Cloudflare), myanimeku.com registry mati
/// terpisah (salinan DEMO statis) — keduanya di luar katalog.
/// Mirror disatukan hanya yang terbukti satu ekstensi:
/// anichin.my ≈ anichin.co dan lmanime.com = donghuaria.com
/// masing-masing satu entri dua baseURL, sehingga katalog
/// berisi 20 entri menaungi 22 situs. samehadaku / anoboy /
/// anime-indo pipeline konten sama tetapi tetap 3 entri.
///
/// 20 situs terbukti rantai GET sampai URL sumber; animesub
/// dan animeplay sumbernya belum terbukti sehingga gate
/// menahan aktivasinya. Direct MP4 hanya nontonanimeid dan
/// animechina; tidak ada HLS yang teramati. Tidak ada file
/// subtitle terpisah di situs mana pun: semua mode subtitle
/// belum terkonfirmasi ([HutatsuExtASite.subtitleConfirmed]
/// selalu false sampai terbukti di perangkat).
///
/// NSFW belum dinilai per situs. Jangan asal false: setiap
/// entri eksplisit [HutatsuExtANsfw.unassessed] dan gate
/// memperlakukannya konservatif (butuh toggle 18+ profil
/// dewasa, Kids selalu ditolak) sampai ada penilaian nyata.
library;

import 'hutatsu_ext_a_url.dart';

enum HutatsuExtACategory { anime, donghua }

/// Mekanisme sumber yang teramati saat inspeksi.
enum HutatsuExtAMechanism {
  /// Iframe embed langsung di HTML episode.
  iframeEmbed,

  /// Opsi server `<option value="base64(iframe HTML)">`
  /// (tema animestream).
  base64ServerOption,

  /// Pilihan server berupa halaman `/v/N/` (satu GET ekstra).
  serverPageOption,

  /// Iframe same-site `?trembed=..&trid=..` (satu hop ekstra).
  trembedHop,

  /// Direct MP4 terlihat di HTML (`data-embed`/tautan unduh).
  directMp4,

  /// Blogger: tombol server di `onclick="changeServer(...)"`.
  bloggerOnclick,

  /// Meta schema `embedUrl` + `data-video`, tanpa iframe.
  metaEmbedUrl,

  /// JSON tertanam + API JSON situs (donghuanation).
  apiJson,

  /// Data SSR tertanam `videos:[...]` (SvelteKit).
  ssrEmbeddedVideos,

  /// Sumber hanya sesudah JS/API, belum terbukti.
  unprovenJs,
}

enum HutatsuExtASubtitleMode { hardsub, multiSubClaim, unknown }

enum HutatsuExtAValidation {
  /// Rantai GET daftar/cari → detail → episode → URL sumber
  /// terlihat dan menjawab probe ringan.
  proven,

  /// Situs hidup, URL sumber belum terbukti bisa diambil.
  /// Gate menahan aktivasi entri ini.
  sourceUnproven,
}

enum HutatsuExtADifficulty { easy, medium, hard }

/// Penilaian NSFW per entri. Belum ada yang dinilai; nilai
/// ini eksplisit, bukan false bawaan.
enum HutatsuExtANsfw { unassessed, assessedClean, assessedNsfw }

class HutatsuExtASite {
  const HutatsuExtASite({
    required this.id,
    required this.name,
    required this.baseUrls,
    required this.category,
    required this.languages,
    required this.mechanisms,
    required this.subtitleMode,
    required this.validation,
    required this.difficulty,
    this.mirrorGroup,
    this.searchSupported = true,

    /// Pencarian teramati flaky/rate-limit (anoboy 525,
    /// animekhor 429): pemanggil wajib cache + jangan spam.
    this.searchUnstable = false,
    this.requiresReferer = false,
    this.nsfw = HutatsuExtANsfw.unassessed,
  });

  final String id;
  final String name;

  /// Satu entri bisa menaungi dua domain mirror terbukti;
  /// gate memeriksa setiap baseURL, bukan hanya yang pertama.
  final List<String> baseUrls;
  final HutatsuExtACategory category;
  final List<String> languages;
  final List<HutatsuExtAMechanism> mechanisms;
  final HutatsuExtASubtitleMode subtitleMode;

  /// Selalu false saat ini: nol file subtitle terpisah
  /// teramati, klaim hardsub/multi-sub belum terverifikasi
  /// visual di perangkat.
  final bool subtitleConfirmed = false;
  final HutatsuExtAValidation validation;
  final HutatsuExtADifficulty difficulty;
  final String? mirrorGroup;
  final bool searchSupported;
  final bool searchUnstable;
  final bool requiresReferer;
  final HutatsuExtANsfw nsfw;

  bool get activationHeld =>
      validation == HutatsuExtAValidation.sourceUnproven;
}

/// Domain yang tidak boleh masuk katalog/index/gate, termasuk
/// subdomainnya. animeindo.cloud: 403 Cloudflare (blacklist
/// aturan owner). myanimeku.com: registry mati/DEMO palsu,
/// dicatat terpisah dari blacklist Cloudflare.
const Set<String> hutatsuExtABlacklistHosts = {
  'animeindo.cloud',
  'myanimeku.com',
};

/// Perbandingan blacklist pada host KANONIK: trailing dot,
/// titik Unicode, dan huruf besar dilipat dulu, jadi
/// `animeindo.cloud.`, `ANIMEINDO。CLOUD`, dan
/// `x.animeindo.cloud.` semuanya tertangkap. Host yang
/// tidak ternormalisasi (persen, non-ASCII, IP) bukan
/// "bersih" — pemanggil wajib menolaknya lewat
/// [hutatsuExtANormalizeHost]/URL kanonik; fungsi ini hanya
/// menjawab blacklist, dan untuk host rusak mengembalikan
/// true agar tidak ada jalur yang menganggapnya lolos.
bool hutatsuExtAIsBlacklistedHost(String host) {
  final h = hutatsuExtANormalizeHost(host);
  if (h == null) return true;
  return hutatsuExtABlacklistHosts.any((b) => h == b || h.endsWith('.$b'));
}

const List<HutatsuExtASite> hutatsuExtACatalog = [
  // ---- Anime (8 situs hidup) ----
  HutatsuExtASite(
    id: 'samehadaku',
    name: 'Samehadaku',
    baseUrls: ['https://samehadaku.li'],
    category: HutatsuExtACategory.anime,
    languages: ['id'],
    mechanisms: [
      HutatsuExtAMechanism.iframeEmbed,
      HutatsuExtAMechanism.base64ServerOption,
    ],
    subtitleMode: HutatsuExtASubtitleMode.hardsub,
    validation: HutatsuExtAValidation.proven,
    difficulty: HutatsuExtADifficulty.medium,
    mirrorGroup: 'pipeline-samehadaku',
  ),
  HutatsuExtASite(
    id: 'anoboy',
    name: 'Anoboy',
    baseUrls: ['https://anoboy.be'],
    category: HutatsuExtACategory.anime,
    languages: ['id'],
    mechanisms: [
      HutatsuExtAMechanism.iframeEmbed,
      HutatsuExtAMechanism.base64ServerOption,
    ],
    subtitleMode: HutatsuExtASubtitleMode.hardsub,
    validation: HutatsuExtAValidation.proven,
    difficulty: HutatsuExtADifficulty.medium,
    mirrorGroup: 'pipeline-samehadaku',
    searchUnstable: true,
  ),
  HutatsuExtASite(
    id: 'animesub',
    name: 'AnimeSub',
    baseUrls: ['https://animesub.web.id'],
    category: HutatsuExtACategory.anime,
    languages: ['id'],
    mechanisms: [HutatsuExtAMechanism.unprovenJs],
    subtitleMode: HutatsuExtASubtitleMode.unknown,
    validation: HutatsuExtAValidation.sourceUnproven,
    difficulty: HutatsuExtADifficulty.hard,
    searchSupported: false,
  ),
  HutatsuExtASite(
    id: 'animeplay',
    name: 'AnimePlay',
    baseUrls: ['https://animeplay.org'],
    category: HutatsuExtACategory.anime,
    languages: ['id'],
    mechanisms: [HutatsuExtAMechanism.iframeEmbed],
    subtitleMode: HutatsuExtASubtitleMode.unknown,
    validation: HutatsuExtAValidation.sourceUnproven,
    difficulty: HutatsuExtADifficulty.hard,
  ),
  HutatsuExtASite(
    id: 'anime-indo',
    name: 'Anime-Indo',
    baseUrls: ['https://anime-indo.lol'],
    category: HutatsuExtACategory.anime,
    languages: ['id'],
    mechanisms: [HutatsuExtAMechanism.iframeEmbed],
    subtitleMode: HutatsuExtASubtitleMode.hardsub,
    validation: HutatsuExtAValidation.proven,
    difficulty: HutatsuExtADifficulty.medium,
    mirrorGroup: 'pipeline-samehadaku',
    requiresReferer: true,
  ),
  HutatsuExtASite(
    id: 'otakudesu-monster',
    name: 'Otakudesu Monster',
    baseUrls: ['https://otakudesu.monster'],
    category: HutatsuExtACategory.anime,
    languages: ['id'],
    mechanisms: [HutatsuExtAMechanism.iframeEmbed],
    subtitleMode: HutatsuExtASubtitleMode.hardsub,
    validation: HutatsuExtAValidation.proven,
    difficulty: HutatsuExtADifficulty.easy,
  ),
  HutatsuExtASite(
    id: 'otakudesu-me-uk',
    name: 'Otakudesu ME UK',
    baseUrls: ['https://otakudesu.me.uk'],
    category: HutatsuExtACategory.anime,
    languages: ['id'],
    mechanisms: [
      HutatsuExtAMechanism.iframeEmbed,
      HutatsuExtAMechanism.base64ServerOption,
    ],
    subtitleMode: HutatsuExtASubtitleMode.hardsub,
    validation: HutatsuExtAValidation.proven,
    difficulty: HutatsuExtADifficulty.medium,
  ),
  HutatsuExtASite(
    id: 'nontonanimeid',
    name: 'NontonAnimeID',
    baseUrls: ['https://nontonanimeid.my.id'],
    category: HutatsuExtACategory.anime,
    languages: ['id'],
    mechanisms: [HutatsuExtAMechanism.directMp4],
    subtitleMode: HutatsuExtASubtitleMode.hardsub,
    validation: HutatsuExtAValidation.proven,
    difficulty: HutatsuExtADifficulty.easy,
  ),
  // ---- Donghua klaster 1 (7 situs, anichin.my/.co satu entri) ----
  HutatsuExtASite(
    id: 'anichin',
    name: 'Anichin',
    baseUrls: ['https://anichin.my', 'https://anichin.co'],
    category: HutatsuExtACategory.donghua,
    languages: ['id'],
    mechanisms: [
      HutatsuExtAMechanism.iframeEmbed,
      HutatsuExtAMechanism.base64ServerOption,
    ],
    subtitleMode: HutatsuExtASubtitleMode.hardsub,
    validation: HutatsuExtAValidation.proven,
    difficulty: HutatsuExtADifficulty.easy,
    mirrorGroup: 'anichin-my-co',
  ),
  HutatsuExtASite(
    id: 'animexin',
    name: 'AnimeXin',
    baseUrls: ['https://animexin.dev'],
    category: HutatsuExtACategory.donghua,
    languages: ['id', 'en'],
    mechanisms: [
      HutatsuExtAMechanism.iframeEmbed,
      HutatsuExtAMechanism.base64ServerOption,
    ],
    subtitleMode: HutatsuExtASubtitleMode.multiSubClaim,
    validation: HutatsuExtAValidation.proven,
    difficulty: HutatsuExtADifficulty.easy,
  ),
  HutatsuExtASite(
    id: 'nontondonghua',
    name: 'NontonDonghua',
    baseUrls: ['https://nontondonghua.com'],
    category: HutatsuExtACategory.donghua,
    languages: ['id'],
    mechanisms: [
      HutatsuExtAMechanism.iframeEmbed,
      HutatsuExtAMechanism.base64ServerOption,
    ],
    subtitleMode: HutatsuExtASubtitleMode.hardsub,
    validation: HutatsuExtAValidation.proven,
    difficulty: HutatsuExtADifficulty.easy,
  ),
  HutatsuExtASite(
    id: 'anichin-co-uk',
    name: 'Anichin UK',
    baseUrls: ['https://anichin.co.uk'],
    category: HutatsuExtACategory.donghua,
    languages: ['id'],
    mechanisms: [HutatsuExtAMechanism.trembedHop],
    subtitleMode: HutatsuExtASubtitleMode.hardsub,
    validation: HutatsuExtAValidation.proven,
    difficulty: HutatsuExtADifficulty.medium,
  ),
  HutatsuExtASite(
    id: 'donghuanation',
    name: 'DonghuaNation',
    baseUrls: ['https://donghuanation.com'],
    category: HutatsuExtACategory.donghua,
    languages: ['id', 'en', 'zh'],
    mechanisms: [HutatsuExtAMechanism.apiJson],
    subtitleMode: HutatsuExtASubtitleMode.multiSubClaim,
    validation: HutatsuExtAValidation.proven,
    difficulty: HutatsuExtADifficulty.medium,
    searchSupported: false,
  ),
  HutatsuExtASite(
    id: 'donghuazone',
    name: 'DonghuaZone',
    baseUrls: ['https://www.donghuazone.com'],
    category: HutatsuExtACategory.donghua,
    languages: ['id', 'en'],
    mechanisms: [HutatsuExtAMechanism.bloggerOnclick],
    subtitleMode: HutatsuExtASubtitleMode.multiSubClaim,
    validation: HutatsuExtAValidation.proven,
    difficulty: HutatsuExtADifficulty.medium,
  ),
  // ---- Donghua klaster 2 (7 situs, lmanime=donghuaria satu entri) ----
  HutatsuExtASite(
    id: 'animechina',
    name: 'AnimeChina',
    baseUrls: ['https://animechina.ws'],
    category: HutatsuExtACategory.donghua,
    languages: ['id'],
    mechanisms: [
      HutatsuExtAMechanism.directMp4,
      HutatsuExtAMechanism.iframeEmbed,
    ],
    subtitleMode: HutatsuExtASubtitleMode.hardsub,
    validation: HutatsuExtAValidation.proven,
    difficulty: HutatsuExtADifficulty.medium,
  ),
  HutatsuExtASite(
    id: 'lmanime',
    name: 'LMANIME / Donghuaria',
    baseUrls: ['https://lmanime.com', 'https://donghuaria.com'],
    category: HutatsuExtACategory.donghua,
    languages: ['en', 'pt'],
    mechanisms: [
      HutatsuExtAMechanism.iframeEmbed,
      HutatsuExtAMechanism.serverPageOption,
    ],
    subtitleMode: HutatsuExtASubtitleMode.multiSubClaim,
    validation: HutatsuExtAValidation.proven,
    difficulty: HutatsuExtADifficulty.medium,
    mirrorGroup: 'lmanime-donghuaria',
  ),
  HutatsuExtASite(
    id: 'anichin-help',
    name: 'Anichin Help',
    baseUrls: ['https://anichin.help'],
    category: HutatsuExtACategory.donghua,
    languages: ['id', 'en'],
    mechanisms: [HutatsuExtAMechanism.iframeEmbed],
    subtitleMode: HutatsuExtASubtitleMode.multiSubClaim,
    validation: HutatsuExtAValidation.proven,
    difficulty: HutatsuExtADifficulty.easy,
  ),
  HutatsuExtASite(
    id: 'anichin-space',
    name: 'Baru Anichin',
    baseUrls: ['https://v1.anichin.space'],
    category: HutatsuExtACategory.donghua,
    languages: ['id'],
    mechanisms: [HutatsuExtAMechanism.ssrEmbeddedVideos],
    subtitleMode: HutatsuExtASubtitleMode.hardsub,
    validation: HutatsuExtAValidation.proven,
    difficulty: HutatsuExtADifficulty.medium,
    searchSupported: false,
  ),
  HutatsuExtASite(
    id: 'animekhor',
    name: 'AnimeKhor',
    baseUrls: ['https://animekhor.org'],
    category: HutatsuExtACategory.donghua,
    languages: ['en', 'id'],
    mechanisms: [
      HutatsuExtAMechanism.iframeEmbed,
      HutatsuExtAMechanism.base64ServerOption,
    ],
    subtitleMode: HutatsuExtASubtitleMode.multiSubClaim,
    validation: HutatsuExtAValidation.proven,
    difficulty: HutatsuExtADifficulty.medium,
    searchUnstable: true,
  ),
  HutatsuExtASite(
    id: 'misterdonghua',
    name: 'Mister Donghua',
    baseUrls: ['https://misterdonghua.com'],
    category: HutatsuExtACategory.donghua,
    languages: ['id', 'en'],
    mechanisms: [
      HutatsuExtAMechanism.metaEmbedUrl,
      HutatsuExtAMechanism.serverPageOption,
    ],
    subtitleMode: HutatsuExtASubtitleMode.multiSubClaim,
    validation: HutatsuExtAValidation.proven,
    difficulty: HutatsuExtADifficulty.medium,
  ),
];

HutatsuExtASite? hutatsuExtAById(String id) {
  for (final site in hutatsuExtACatalog) {
    if (site.id == id) return site;
  }
  return null;
}

/// Integritas katalog: id unik berbentuk slug, nama/bahasa
/// sah, baseURL HTTPS kanonik persis (tanpa trailing dot/
/// port 443/user-info), host tidak blacklist/privat, host
/// kanonik tidak dipakai dua entri.
List<String> hutatsuExtAValidateCatalog(
  List<HutatsuExtASite> catalog,
) {
  final problems = <String>[];
  final ids = <String>{};
  final hosts = <String>{};
  final idPattern = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');
  final langPattern = RegExp(r'^[a-z]{2}$');
  for (final site in catalog) {
    if (!ids.add(site.id)) problems.add('id duplikat: ${site.id}');
    if (!idPattern.hasMatch(site.id)) {
      problems.add('id bukan slug: ${site.id}');
    }
    if (site.name.trim().isEmpty || site.name != site.name.trim()) {
      problems.add('nama rusak: ${site.id}');
    }
    if (site.languages.isEmpty ||
        site.languages.any((l) => !langPattern.hasMatch(l)) ||
        site.languages.toSet().length != site.languages.length) {
      problems.add('bahasa rusak: ${site.id}');
    }
    if (site.baseUrls.isEmpty) {
      problems.add('tanpa baseURL: ${site.id}');
    }
    for (final raw in site.baseUrls) {
      final canonical = hutatsuExtACanonicalHttpsUrl(raw);
      if (canonical == null) {
        problems.add('baseURL bukan https bersih: $raw');
        continue;
      }
      if (canonical != raw && canonical != '$raw/') {
        problems.add('baseURL tidak kanonik: $raw');
      }
      final host = Uri.parse(canonical).host;
      if (hutatsuExtAIsBlacklistedHost(host)) {
        problems.add('baseURL blacklist: $raw');
      }
      if (!hosts.add(host)) {
        problems.add('host dipakai dua entri: $host');
      }
    }
  }
  return problems;
}
