/// Katalog ekstensi resmi Hutatsu klaster B (film + drakor).
///
/// Sumber: inspeksi 15 Des 2026 (INSPEKSI-KLASTER-FILM),
/// probe GET read-only: 8/8 situs hidup HTTPS 200 tanpa
/// bot-check, rantai daftar/cari → detail → episode/server
/// terbukti di kedelapannya. URL sumber terlihat tanpa
/// POST/JS hanya 4/8 (drakorid HLS langsung; bioskopkeren
/// embed putarin; idlix.casa embed listeamed; kitanonton2
/// embed Abyss). Empat MuviPro-ajax (lk21layarkacafilm,
/// klikxxi.app, klikxxi.cc, indoxxidlix) sumbernya belum
/// terbukti — penanda ajax terbaca, POST admin-ajax belum
/// diuji live — sehingga gate menahan aktivasinya.
///
/// Mirror/keluarga (bukti inspeksi, bukan dugaan):
/// lk21layarkacafilm ≈ indoxxidlix mirror kuat (GA + katalog
/// sama); klikxxi.cc se-feed idmuvi dengan mereka;
/// klikxxi.app keluarga/feed upstream sama dengan klikxxi.cc
/// tetapi database & konfigurasi terpisah — katalog tidak
/// disatukan, cukup extractor MuviPro-nya. idlix.casa varian
/// MuviPro embed-langsung. BioskopKeren/KitaNonton/Drakor.id
/// stack sendiri-sendiri.
///
/// Subtitle: nol file terpisah terkonfirmasi di situs mana
/// pun. Branding sub-indo/hardsub diduga, kitanonton punya
/// UI softsub (href file kosong di HTML statis, diisi JS),
/// bioskopkeren field eksplisit "Subtitle: Indonesia" —
/// semuanya [HutatsuExtBSite.subtitleConfirmed] false
/// sampai terbukti di perangkat.
///
/// NSFW belum dinilai per situs. Jangan asal bersih: setiap
/// entri eksplisit [HutatsuExtBNsfw.unassessed] dan gate
/// memperlakukannya konservatif (butuh toggle 18+ profil
/// dewasa, Kids selalu ditolak) sampai ada penilaian nyata.
///
/// animeindo.cloud (blacklist Cloudflare) dan myanimeku.com
/// (registry mati/DEMO palsu) di luar katalog, termasuk
/// subdomainnya.
library;

import 'hutatsu_ext_b_url.dart';

enum HutatsuExtBCategory { film, drakor }

/// Mekanisme sumber yang teramati saat inspeksi.
enum HutatsuExtBMechanism {
  /// MuviPro: kontainer `#muvipro_player_content_id[data-id]`
  /// + tab Server 1..N; sumber via POST admin-ajax.php
  /// `action=muvipro_player_content` (belum diuji live).
  muviProAjax,

  /// MuviPro varian embed-langsung: iframe sumber langsung
  /// di HTML episode (idlix.casa → listeamed), tanpa ajax.
  muviProDirectEmbed,

  /// Embed di atribut `data-embed` (bioskopkeren → putarin,
  /// payload embed terobfuskasi, HLS langsung belum terbukti).
  dataEmbed,

  /// `data-iframe` base64 berisi URL embed (kitanonton2 →
  /// Abyss; server kedua IP mentah, ditolak parser).
  base64DataIframe,

  /// Iframe `player/bunny.php?v=base64(HLS)` (drakorid):
  /// HLS langsung bertoken+expiry, ambil segar per episode.
  base64HlsIframe,
}

enum HutatsuExtBSubtitleMode {
  /// Diduga hardsub menyatu di video (drakorid), belum
  /// terkonfirmasi visual/file terpisah.
  hardsub,

  /// UI softsub ada (kitanonton2: tombol SUB, tabel
  /// Subtitles, `#pilsub`) tetapi URL file belum terbukti.
  softsubUi,

  /// Branding/field subtitle Indonesia ada, hardsub vs
  /// softsub di dalam embed belum terbukti.
  unknown,
}

enum HutatsuExtBValidation {
  /// Rantai GET sampai URL sumber terlihat; untuk drakorid
  /// sampai HLS langsung (manifest tidak diunduh saat probe,
  /// kebutuhan Referer HLS belum diuji).
  proven,

  /// URL embed terlihat dan menjawab probe, isi embed
  /// terobfuskasi/redirect iklan: HLS langsung belum
  /// terbukti (bioskopkeren, kitanonton2, idlix.casa).
  embedProvenStreamUnproven,

  /// Situs hidup, URL sumber belum terbukti bisa diambil
  /// (4 MuviPro-ajax, POST belum diuji). Gate menahan
  /// aktivasi entri ini.
  sourceUnproven,
}

enum HutatsuExtBDifficulty { easy, easyMedium, medium, hard }

/// Penilaian NSFW per entri. Belum ada yang dinilai; nilai
/// ini eksplisit, bukan false bawaan.
enum HutatsuExtBNsfw { unassessed, assessedClean, assessedNsfw }

class HutatsuExtBSite {
  const HutatsuExtBSite({
    required this.id,
    required this.name,
    required this.baseUrls,
    required this.category,
    required this.languages,
    required this.mechanisms,
    required this.subtitleMode,
    required this.validation,
    required this.difficulty,
    required this.nsfw,
    this.mirrorGroup,
    this.searchSupported = true,

    /// Embed diduga butuh Referer persis halaman episode
    /// (idlix.casa: GET embed ber-Referer root redirect ke
    /// iklan) — dugaan, belum terbukti.
    this.requiresReferer = false,
  });

  final String id;
  final String name;

  /// Satu entri bisa menaungi dua domain mirror terbukti;
  /// gate memeriksa setiap baseURL, bukan hanya yang pertama.
  /// Klaster B saat ini satu domain per entri: mirror
  /// lk21≈indoxxidlix tetap dua entri karena tampilan/katalog
  /// subsetnya beda (lk21 subset TV), extractor-nya sama.
  final List<String> baseUrls;
  final HutatsuExtBCategory category;
  final List<String> languages;
  final List<HutatsuExtBMechanism> mechanisms;
  final HutatsuExtBSubtitleMode subtitleMode;

  /// Selalu false saat ini: nol file subtitle terpisah
  /// terkonfirmasi, klaim hardsub/softsub belum
  /// terverifikasi visual di perangkat.
  final bool subtitleConfirmed = false;
  final HutatsuExtBValidation validation;
  final HutatsuExtBDifficulty difficulty;
  final String? mirrorGroup;
  final bool searchSupported;
  final bool requiresReferer;
  final HutatsuExtBNsfw nsfw;

  bool get activationHeld =>
      validation == HutatsuExtBValidation.sourceUnproven;

  /// HLS langsung terbukti terlihat hanya drakorid.
  bool get directStreamProven =>
      validation == HutatsuExtBValidation.proven;
}

/// Domain yang tidak boleh masuk katalog/index/gate, termasuk
/// subdomainnya. animeindo.cloud: 403 Cloudflare (blacklist
/// aturan owner). myanimeku.com: registry mati/DEMO palsu,
/// dicatat terpisah dari blacklist Cloudflare.
const Set<String> hutatsuExtBBlacklistHosts = {
  'animeindo.cloud',
  'myanimeku.com',
};

/// Perbandingan blacklist pada host KANONIK: trailing dot,
/// titik Unicode, dan huruf besar dilipat dulu, jadi
/// `animeindo.cloud.`, `ANIMEINDO。CLOUD`, dan
/// `x.animeindo.cloud.` semuanya tertangkap. Host yang
/// tidak ternormalisasi (persen, non-ASCII, IP) bukan
/// "bersih" — pemanggil wajib menolaknya lewat
/// [hutatsuExtBNormalizeHost]/URL kanonik; fungsi ini hanya
/// menjawab blacklist, dan untuk host rusak mengembalikan
/// true agar tidak ada jalur yang menganggapnya lolos.
bool hutatsuExtBIsBlacklistedHost(String host) {
  final h = hutatsuExtBNormalizeHost(host);
  if (h == null) return true;
  return hutatsuExtBBlacklistHosts.any((b) => h == b || h.endsWith('.$b'));
}

const List<HutatsuExtBSite> hutatsuExtBCatalog = [
  // ---- MuviPro-ajax (sumber belum terbukti, gate menahan) ----
  HutatsuExtBSite(
    id: 'lk21-layarkaca',
    name: 'LK21 Layarkaca21',
    baseUrls: ['https://lk21layarkacafilm.net'],
    category: HutatsuExtBCategory.film,
    languages: ['id'],
    mechanisms: [HutatsuExtBMechanism.muviProAjax],
    subtitleMode: HutatsuExtBSubtitleMode.unknown,
    validation: HutatsuExtBValidation.sourceUnproven,
    difficulty: HutatsuExtBDifficulty.medium,
    mirrorGroup: 'mirror-lk21-indoxxidlix',
    nsfw: HutatsuExtBNsfw.unassessed,
  ),
  HutatsuExtBSite(
    id: 'klikxxi-app',
    name: 'KlikXXI',
    baseUrls: ['https://klikxxi.app'],
    category: HutatsuExtBCategory.film,
    languages: ['id'],
    mechanisms: [HutatsuExtBMechanism.muviProAjax],
    subtitleMode: HutatsuExtBSubtitleMode.unknown,
    validation: HutatsuExtBValidation.sourceUnproven,
    difficulty: HutatsuExtBDifficulty.medium,
    // Keluarga/feed sama dengan klikxxi.cc, database beda:
    // katalog sendiri, jangan disatukan dengan .cc.
    mirrorGroup: 'klikxxi-family',
    nsfw: HutatsuExtBNsfw.unassessed,
  ),
  HutatsuExtBSite(
    id: 'klikxxi-cc',
    name: 'KlikXXI CC',
    baseUrls: ['https://klikxxi.cc'],
    category: HutatsuExtBCategory.film,
    languages: ['id'],
    mechanisms: [HutatsuExtBMechanism.muviProAjax],
    subtitleMode: HutatsuExtBSubtitleMode.unknown,
    validation: HutatsuExtBValidation.sourceUnproven,
    difficulty: HutatsuExtBDifficulty.medium,
    // Se-feed idmuvi dengan lk21/indoxxidlix; keluarga
    // klikxxi dengan .app tetapi database terpisah.
    mirrorGroup: 'klikxxi-family',
    nsfw: HutatsuExtBNsfw.unassessed,
  ),
  HutatsuExtBSite(
    id: 'indoxxidlix',
    name: 'IndoXXI Dlix',
    baseUrls: ['https://indoxxidlix.tech'],
    category: HutatsuExtBCategory.film,
    languages: ['id'],
    mechanisms: [HutatsuExtBMechanism.muviProAjax],
    subtitleMode: HutatsuExtBSubtitleMode.unknown,
    validation: HutatsuExtBValidation.sourceUnproven,
    difficulty: HutatsuExtBDifficulty.medium,
    mirrorGroup: 'mirror-lk21-indoxxidlix',
    nsfw: HutatsuExtBNsfw.unassessed,
  ),
  // ---- Embed terbukti, HLS langsung belum ----
  HutatsuExtBSite(
    id: 'bioskopkeren',
    name: 'BioskopKeren',
    baseUrls: ['https://bioskopkeren.top'],
    category: HutatsuExtBCategory.film,
    languages: ['id'],
    mechanisms: [HutatsuExtBMechanism.dataEmbed],
    subtitleMode: HutatsuExtBSubtitleMode.unknown,
    validation: HutatsuExtBValidation.embedProvenStreamUnproven,
    // Sedang untuk embed-URL; sulit bila wajib HLS langsung
    // (payload putarin terenkripsi + gerbang iklan).
    difficulty: HutatsuExtBDifficulty.medium,
    nsfw: HutatsuExtBNsfw.unassessed,
  ),
  HutatsuExtBSite(
    id: 'kitanonton',
    name: 'KitaNonton',
    baseUrls: ['https://kitanonton2.living'],
    category: HutatsuExtBCategory.film,
    languages: ['id'],
    mechanisms: [HutatsuExtBMechanism.base64DataIframe],
    subtitleMode: HutatsuExtBSubtitleMode.softsubUi,
    validation: HutatsuExtBValidation.embedProvenStreamUnproven,
    difficulty: HutatsuExtBDifficulty.medium,
    nsfw: HutatsuExtBNsfw.unassessed,
  ),
  HutatsuExtBSite(
    id: 'idlix',
    name: 'Idlix',
    baseUrls: ['https://idlix.casa'],
    category: HutatsuExtBCategory.film,
    languages: ['id'],
    mechanisms: [HutatsuExtBMechanism.muviProDirectEmbed],
    subtitleMode: HutatsuExtBSubtitleMode.unknown,
    validation: HutatsuExtBValidation.embedProvenStreamUnproven,
    difficulty: HutatsuExtBDifficulty.easyMedium,
    requiresReferer: true,
    nsfw: HutatsuExtBNsfw.unassessed,
  ),
  // ---- Drakor: HLS langsung terbukti ----
  HutatsuExtBSite(
    id: 'drakorid',
    name: 'Drakor.id',
    baseUrls: ['https://drakorid.to'],
    category: HutatsuExtBCategory.drakor,
    languages: ['id'],
    mechanisms: [HutatsuExtBMechanism.base64HlsIframe],
    subtitleMode: HutatsuExtBSubtitleMode.hardsub,
    validation: HutatsuExtBValidation.proven,
    difficulty: HutatsuExtBDifficulty.easy,
    nsfw: HutatsuExtBNsfw.unassessed,
  ),
];

HutatsuExtBSite? hutatsuExtBById(String id) {
  for (final site in hutatsuExtBCatalog) {
    if (site.id == id) return site;
  }
  return null;
}

/// Integritas katalog: id unik berbentuk slug, nama/bahasa
/// sah, mekanisme tidak kosong, baseURL HTTPS kanonik persis
/// (tanpa trailing dot/port 443/user-info), host tidak
/// blacklist/privat, host kanonik tidak dipakai dua entri.
List<String> hutatsuExtBValidateCatalog(
  List<HutatsuExtBSite> catalog,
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
    if (site.mechanisms.isEmpty) {
      problems.add('tanpa mekanisme: ${site.id}');
    }
    if (site.baseUrls.isEmpty) {
      problems.add('tanpa baseURL: ${site.id}');
    }
    for (final raw in site.baseUrls) {
      final canonical = hutatsuExtBCanonicalHttpsUrl(raw);
      if (canonical == null) {
        problems.add('baseURL bukan https bersih: $raw');
        continue;
      }
      if (canonical != raw && canonical != '$raw/') {
        problems.add('baseURL tidak kanonik: $raw');
      }
      final host = Uri.parse(canonical).host;
      if (hutatsuExtBIsBlacklistedHost(host)) {
        problems.add('baseURL blacklist: $raw');
      }
      if (!hosts.add(host)) {
        problems.add('host dipakai dua entri: $host');
      }
    }
  }
  return problems;
}
