/// Manifest plugin ekstensi situs Hutatsu — ketat, fail-closed.
///
/// Plugin ekstensi mendeklarasikan SATU situs (baseUrls + host embed
/// yang diizinkan), kemampuan hook-nya, dan artefaknya. Manifest
/// adalah permukaan kepercayaan: field tak dikenal, kunci JSON
/// duplikat, field kredensial, klaim resmi, teks bidi/invisible,
/// URL non-kanonik/privat/blacklist — semua ditolak. Parser tidak
/// pernah crash: pelanggaran apa pun menjadi
/// [HutatsuExtPluginManifestException] terstruktur.
///
/// Modul ini mandiri (fondasi plugin umum belum merge ke branch ini);
/// adapter ke fondasi itu urusan merge nanti, bukan alasan
/// melonggarkan validasi di sini.
library;

import 'dart:convert';

import 'extension_validation.dart';

/// Satu-satunya versi skema manifest yang dipahami.
const int hutatsuExtPluginSchemaVersion = 1;

/// Batas ukuran manifest JSON (byte UTF-8).
const int hutatsuExtPluginManifestMaxBytes = 64 * 1024;

/// Jenis plugin; modul ini hanya menerima [extension].
enum HutatsuExtPluginKind { extension }

/// Kemampuan hook ekstensi. SEMUA sensitif: hook menerima query
/// pencarian / URL konten pengguna dan mengembalikan URL sumber,
/// jadi semuanya wajib persetujuan eksplisit terikat manifest.
enum HutatsuExtPluginCapability {
  catalog,
  search,
  detail,
  episodes,
  sources,
  subtitles,
}

/// Kategori konten situs (terbatas, selaras katalog hutatsu_ext
/// ditambah anime/manga).
enum HutatsuExtPluginCategory { film, drakor, anime, manga }

/// Mekanisme pengambilan sumber (selaras katalog hutatsu_ext
/// ditambah HTML/API generik).
enum HutatsuExtPluginMechanism {
  muviProAjax,
  embed,
  directHls,
  genericHtml,
  jsonApi,
}

/// Mode subtitle yang dinyatakan situs.
enum HutatsuExtPluginSubtitleMode { hardsub, softsubUi, none }

/// Deklarasi situs yang dilayani plugin.
class HutatsuExtPluginSite {
  const HutatsuExtPluginSite({
    required this.siteId,
    required this.baseUrls,
    required this.embedHosts,
    required this.language,
    required this.category,
    required this.mechanism,
    required this.subtitleMode,
  });

  /// Id situs stabil, mis. `contoh-film`.
  final String siteId;

  /// Base URL https kanonik situs (1-4); pertama utama.
  final List<Uri> baseUrls;

  /// Host embed/sumber pihak ketiga yang dideklarasikan (0-8).
  /// Hook tidak boleh mengembalikan URL sumber di luar host situs
  /// dan daftar ini.
  final List<String> embedHosts;

  /// Bahasa konten BCP-47 sederhana, mis. `id`.
  final String language;

  final HutatsuExtPluginCategory category;
  final HutatsuExtPluginMechanism mechanism;
  final HutatsuExtPluginSubtitleMode subtitleMode;

  /// Host semua baseUrl.
  Set<String> get baseHosts => baseUrls.map((u) => u.host).toSet();

  /// True bila [host] adalah host situs persis (bukan subdomain
  /// liar, bukan domain mirip).
  bool isSiteHost(String host) => baseHosts.contains(host.toLowerCase());

  /// True bila [host] host situs atau host embed terdeklarasi.
  bool isAllowedSourceHost(String host) {
    final normalized = host.toLowerCase();
    return baseHosts.contains(normalized) || embedHosts.contains(normalized);
  }
}

/// Manifest plugin ekstensi yang sudah (atau akan) divalidasi.
///
/// Konstruktor publik sengaja tidak memvalidasi: pemanggil tepercaya
/// boleh menyusunnya di kode, tetapi gate/registry SELALU
/// memvalidasi ulang lewat [hutatsuExtPluginManifestProblems]
/// sebelum percaya.
class HutatsuExtPluginManifest {
  const HutatsuExtPluginManifest({
    required this.schemaVersion,
    required this.kind,
    required this.id,
    required this.name,
    required this.author,
    required this.version,
    required this.minAppVersion,
    required this.site,
    required this.capabilities,
    required this.entryUrl,
    required this.artifactUrl,
    required this.sha256,
    required this.nsfw,
  });

  final int schemaVersion;
  final HutatsuExtPluginKind kind;
  final String id;
  final String name;
  final String author;

  /// Semver ketat versi plugin.
  final String version;

  /// Semver ketat versi aplikasi minimum.
  final String minAppVersion;

  final HutatsuExtPluginSite site;

  /// Kemampuan terdeklarasi; tidak kosong, tanpa duplikat.
  final List<HutatsuExtPluginCapability> capabilities;

  /// URL entry https kanonik.
  final Uri entryUrl;

  /// URL artefak https kanonik.
  final Uri artifactUrl;

  /// SHA-256 artefak, 64 hex huruf kecil.
  final String sha256;

  /// Eksplisit; tidak ada default.
  final bool nsfw;

  bool hasCapability(HutatsuExtPluginCapability capability) =>
      capabilities.contains(capability);

  /// Sidik jari kanonik manifest untuk ikatan persetujuan: semua
  /// field kepercayaan ikut (termasuk name/author yang dilihat
  /// pengguna saat menyetujui). Urutan baseUrls TIDAK
  /// dinormalisasi — yang pertama adalah primary, urutan berbeda
  /// berarti kepercayaan berbeda. Capability/embedHost adalah
  /// himpunan, urutannya dinormalisasi.
  String get fingerprint {
    String lp(String value) => '${value.length}:$value';
    // Tiap elemen list di-panjang-prefiks sendiri + jumlah elemen:
    // satu URL berisi koma tidak bisa bertabrakan dengan dua URL
    // terpisah (join(',') lama tabrakan).
    String lpList(List<String> values) =>
        '${values.length}[${values.map(lp).join(',')}]';
    final caps = capabilities.map((c) => c.name).toList()..sort();
    final embeds = List<String>.of(site.embedHosts)..sort();
    final parts = <String>[
      'v$schemaVersion',
      kind.name,
      id,
      name,
      author,
      version,
      minAppVersion,
      site.siteId,
      lpList(site.baseUrls.map((u) => u.toString()).toList()),
      lpList(embeds),
      site.language,
      site.category.name,
      site.mechanism.name,
      site.subtitleMode.name,
      lpList(caps),
      entryUrl.toString(),
      artifactUrl.toString(),
      sha256,
      nsfw ? 'nsfw' : 'sfw',
    ];
    // Panjang-prefiks agar pemisah di dalam nilai tidak bisa
    // menggeser batas field (tabrakan sidik jari).
    return parts.map(lp).join('|');
  }
}

/// Alasan penolakan manifest.
enum HutatsuExtPluginManifestReject {
  malformedJson,
  duplicateKey,
  notAnObject,
  unknownField,
  credentialField,
  missingField,
  wrongType,
  tooLarge,
  unsupportedSchemaVersion,
  unsupportedKind,
  badId,
  badName,
  badAuthor,
  officialClaim,
  badVersion,
  badSite,
  badCapability,
  badUrl,
  privateHost,
  blacklistedHost,
  badSha256,
}

/// Penolakan manifest terstruktur.
class HutatsuExtPluginManifestException implements Exception {
  const HutatsuExtPluginManifestException(this.reason, this.detail);

  final HutatsuExtPluginManifestReject reason;
  final String detail;

  @override
  String toString() =>
      'HutatsuExtPluginManifestException(${reason.name}: $detail)';
}

Never _reject(HutatsuExtPluginManifestReject reason, String detail) =>
    throw HutatsuExtPluginManifestException(reason, detail);

final RegExp _idPattern = RegExp(r'^[a-z0-9][a-z0-9._-]{1,79}$');
final RegExp _languagePattern = RegExp(r'^[a-z]{2,3}(-[A-Z]{2})?$');
final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

/// Normalisasi confusable untuk deteksi klaim resmi, gaya NFKD:
/// huruf matematis (bold/italic/script/fraktur/double-struck/
/// sans/monospace, termasuk 𝐎𝐟𝐟𝐢𝐜𝐢𝐚𝐥), enclosed (circled
/// ⒪ⓕⓕⓘⓒⓘⓐⓛ, parenthesized, squared, regional indicator),
/// small caps (ᴏꜰꜰɪᴄɪᴀʟ), fullwidth, ligatur (ﬃ -> ffi),
/// letterlike, Kiril/Yunani mirip Latin, leet digit, dan Latin
/// berdiakritik (Ófficial, Offïcial, Rèsmi) dilipat ke Latin
/// polos; combining mark (O + U+0301) dan karakter invisible/
/// noncharacter (Off\u180bicial, Off\uFFFEicial) dibuang agar
/// tidak memecah kata klaim. Kapitalisasi dipertahankan agar
/// batas camelCase senyawa (OfficialPlugin) masih terlihat.
String _normalizeConfusables(String text) {
  final buffer = StringBuffer();
  for (final rune in text.runes) {
    if (_invisibleRune(rune)) continue;
    if (_combiningMark(rune)) continue;
    buffer.write(_foldConfusableRune(rune) ?? String.fromCharCode(rune));
  }
  return buffer.toString();
}

/// Invisible/format yang dibuang agar tidak memecah kata klaim:
/// soft hyphen, CGJ, arabic letter mark, hangul filler, ogham
/// space, khmer inherent, mongolian FVS, zero-width/bidi,
/// word joiner + format usang, braille blank, variation
/// selector, BOM, annotation anchor, object replacement,
/// noncharacter semua plane, blok Specials, hieroglyph format
/// controls, tag/variation selector suplemen, shorthand dan
/// penanda musik tak terlihat, serta private-use.
bool _invisibleRune(int rune) =>
    rune == 0x00ad ||
    rune == 0x034f ||
    rune == 0x061c ||
    rune == 0x115f ||
    rune == 0x1160 ||
    rune == 0x1680 ||
    rune == 0x17b4 ||
    rune == 0x17b5 ||
    (rune >= 0x180b && rune <= 0x180f) ||
    (rune >= 0x200b && rune <= 0x200f) ||
    (rune >= 0x202a && rune <= 0x202e) ||
    (rune >= 0x2060 && rune <= 0x206f) ||
    rune == 0x2800 ||
    rune == 0x3164 ||
    (rune >= 0xe000 && rune <= 0xf8ff) ||
    (rune >= 0xfdd0 && rune <= 0xfdef) ||
    (rune >= 0xfe00 && rune <= 0xfe0f) ||
    rune == 0xfeff ||
    rune == 0xffa0 ||
    (rune >= 0xfff0 && rune <= 0xfffc) ||
    rune == 0xfffe ||
    rune == 0xffff ||
    (rune >= 0x10000 && (rune & 0xffff) >= 0xfffe) ||
    (rune >= 0x13430 && rune <= 0x13438) ||
    (rune >= 0x1bca0 && rune <= 0x1bca3) ||
    (rune >= 0x1d173 && rune <= 0x1d17a) ||
    (rune >= 0xe0000 && rune <= 0xe01ef) ||
    (rune >= 0xf0000 && rune <= 0xffffd) ||
    (rune >= 0x100000 && rune <= 0x10fffd);

/// Combining mark diakritik Latin dan kawan: dibuang sesudah
/// huruf dasarnya dilipat (bentuk terurai Ó = O + U+0301 sama
/// seperti bentuk precomposed Ó).
bool _combiningMark(int rune) =>
    (rune >= 0x0300 && rune <= 0x036f) ||
    (rune >= 0x0483 && rune <= 0x0489) ||
    (rune >= 0x1ab0 && rune <= 0x1aff) ||
    (rune >= 0x1dc0 && rune <= 0x1dff) ||
    (rune >= 0x20d0 && rune <= 0x20ff) ||
    (rune >= 0xfe20 && rune <= 0xfe2f);

/// Lipat satu code point confusable ke Latin polos; null bila
/// bukan confusable yang dikenal (karakter diteruskan apa
/// adanya dan menjadi pemisah token).
String? _foldConfusableRune(int rune) {
  const map = <int, String>{
    // Kiril mirip Latin.
    0x0430: 'a', 0x0435: 'e', 0x043e: 'o', 0x0440: 'p',
    0x0441: 'c', 0x0445: 'x', 0x0443: 'y', 0x0456: 'i',
    0x0458: 'j', 0x0455: 's', 0x04bb: 'h', 0x043a: 'k',
    0x043c: 'm', 0x0442: 't', 0x043d: 'h', 0x0432: 'b',
    0x0454: 'e', 0x0457: 'i', 0x0491: 'r', 0x0493: 'f',
    0x04d5: 'ae', 0x04d9: 'e', 0x04e9: 'o',
    0x0410: 'A', 0x0412: 'B', 0x0415: 'E', 0x041a: 'K',
    0x041c: 'M', 0x041d: 'H', 0x041e: 'O', 0x0420: 'P',
    0x0421: 'C', 0x0422: 'T', 0x0425: 'X', 0x0404: 'E',
    0x0406: 'I', 0x0407: 'I', 0x0408: 'J', 0x0405: 'S',
    0x04ba: 'H', 0x0492: 'F', 0x04d4: 'AE', 0x04d8: 'E',
    0x04e8: 'O',
    // Yunani mirip Latin, termasuk bentuk ber-tonos.
    0x03b1: 'a', 0x03b5: 'e', 0x03bf: 'o', 0x03c1: 'p',
    0x03c4: 't', 0x03c5: 'u', 0x03c7: 'x', 0x03bc: 'm',
    0x03b9: 'i', 0x03ba: 'k', 0x03bd: 'v', 0x03c3: 'o',
    0x03c2: 'c', 0x03c9: 'w', 0x03b7: 'n', 0x03c0: 'n',
    0x03ac: 'a', 0x03ad: 'e', 0x03ae: 'n', 0x03af: 'i',
    0x03cc: 'o', 0x03cd: 'u', 0x03ce: 'w', 0x03ca: 'i',
    0x03cb: 'u', 0x0390: 'i', 0x03b0: 'u',
    0x0391: 'A', 0x0392: 'B', 0x0395: 'E', 0x0397: 'H',
    0x0399: 'I', 0x039a: 'K', 0x039c: 'M', 0x039d: 'N',
    0x039f: 'O', 0x03a1: 'P', 0x03a4: 'T', 0x03a5: 'U',
    0x03a7: 'X', 0x0396: 'Z', 0x0386: 'A', 0x0388: 'E',
    0x0389: 'H', 0x038a: 'I', 0x038c: 'O', 0x038e: 'U',
    // Leet digit.
    0x30: 'o', 0x31: 'i', 0x33: 'e', 0x34: 'a',
    0x35: 's', 0x37: 't',
    // Letterlike symbols (termasuk lubang alfabet matematis
    // script/fraktur/double-struck/italic).
    0x2102: 'C', 0x210d: 'H', 0x2115: 'N', 0x2119: 'P',
    0x211a: 'Q', 0x211d: 'R', 0x2124: 'Z', 0x212c: 'B',
    0x2130: 'E', 0x2131: 'F', 0x210b: 'H', 0x2110: 'I',
    0x2112: 'L', 0x2133: 'M', 0x211b: 'R', 0x212f: 'e',
    0x210a: 'g', 0x2134: 'o', 0x210e: 'h', 0x212d: 'C',
    0x210c: 'H', 0x2111: 'I', 0x211c: 'R', 0x2128: 'Z',
    0x212a: 'K', 0x212b: 'A', 0x211e: 'R', 0x2122: 'TM',
    0x2116: 'No',
    // Ligatur Latin.
    0xfb00: 'ff', 0xfb01: 'fi', 0xfb02: 'fl', 0xfb03: 'ffi',
    0xfb04: 'ffl', 0xfb05: 'st', 0xfb06: 'st',
    // Latin yang tidak terurai NFKD (stroke/ligatur/digraph).
    0x00c6: 'AE', 0x00d0: 'D', 0x00d8: 'O', 0x00de: 'TH',
    0x00df: 'ss', 0x00e6: 'ae', 0x00f0: 'd', 0x00f8: 'o',
    0x00fe: 'th', 0x00aa: 'a', 0x00ba: 'o', 0x00b5: 'u',
    0x0110: 'D', 0x0111: 'd', 0x0126: 'H', 0x0127: 'h',
    0x0131: 'i', 0x0132: 'IJ', 0x0133: 'ij', 0x0138: 'k',
    0x013f: 'L', 0x0140: 'l', 0x0141: 'L', 0x0142: 'l',
    0x0149: 'n', 0x014a: 'N', 0x014b: 'n', 0x0152: 'OE',
    0x0153: 'oe', 0x0166: 'T', 0x0167: 't',
    0x0186: 'O', 0x018e: 'E', 0x018f: 'e', 0x0190: 'E',
    0x0191: 'F', 0x0192: 'f', 0x0196: 'I', 0x0197: 'I',
    0x019a: 'l', 0x019f: 'O', 0x01a8: 's', 0x01a9: 'S',
    0x01ae: 'T', 0x01b1: 'U', 0x01b2: 'V', 0x01b5: 'Z',
    0x01b6: 'z', 0x01dd: 'e', 0x01e2: 'AE', 0x01e3: 'ae',
    0x01fc: 'AE', 0x01fd: 'ae', 0x01fe: 'O', 0x01ff: 'o',
    0x01c4: 'DZ', 0x01c5: 'Dz', 0x01c6: 'dz', 0x01c7: 'LJ',
    0x01c8: 'Lj', 0x01c9: 'lj', 0x01ca: 'NJ', 0x01cb: 'Nj',
    0x01cc: 'nj', 0x01f1: 'DZ', 0x01f2: 'Dz', 0x01f3: 'dz',
    0x023a: 'A', 0x023b: 'C', 0x023c: 'c', 0x023d: 'L',
    0x023e: 'T', 0x023f: 's', 0x0240: 'z', 0x0243: 'B',
    0x0244: 'U', 0x0245: 'v', 0x0246: 'E', 0x0247: 'e',
    0x0248: 'J', 0x0249: 'j', 0x024a: 'Q', 0x024b: 'q',
    0x024c: 'R', 0x024d: 'r', 0x024e: 'Y', 0x024f: 'y',
    0x1e9a: 'a', 0x1e9c: 's', 0x1e9d: 's', 0x1e9e: 'SS',
    0x1e9f: 'e', 0x1efa: 'LL', 0x1efb: 'll', 0x1efc: 'V',
    0x1efd: 'v', 0x1efe: 'Y', 0x1eff: 'y',
    // Small caps (phonetic extensions): ᴏꜰꜰɪᴄɪᴀʟ -> OFFICIAL.
    0x1d00: 'A', 0x0299: 'B', 0x1d04: 'C', 0x1d05: 'D',
    0x1d07: 'E', 0xa730: 'F', 0x0262: 'G', 0x029c: 'H',
    0x026a: 'I', 0x1d0a: 'J', 0x1d0b: 'K', 0x029f: 'L',
    0x1d0d: 'M', 0x0274: 'N', 0x1d0f: 'O', 0x1d18: 'P',
    0xa7af: 'Q', 0x0280: 'R', 0xa731: 'S', 0x1d1b: 'T',
    0x1d1c: 'U', 0x1d20: 'V', 0x1d21: 'W', 0x028f: 'Y',
    0x1d22: 'Z', 0x1d01: 'AE', 0x1d06: 'D', 0x1d08: 'E',
    0x1d09: 'I', 0x1d10: 'O', 0x1d11: 'O', 0x1d19: 'R',
    0x1d1a: 'R', 0x1d1d: 'U', 0x1d1e: 'M', 0x1d1f: 'M',
    // IPA mirip Latin.
    0x0251: 'a', 0x0252: 'a', 0x0254: 'o', 0x0259: 'e',
    0x025b: 'e', 0x025c: 'e', 0x025e: 'e', 0x0261: 'g',
    0x0266: 'h', 0x0268: 'i', 0x0269: 'i', 0x026b: 'l',
    0x0271: 'm', 0x0275: 'o', 0x0279: 'r', 0x027a: 'r',
    0x027b: 'r', 0x027c: 'r', 0x027d: 'r', 0x027e: 'r',
    0x0282: 's', 0x0288: 't', 0x0289: 'u', 0x028a: 'U',
    0x028b: 'v', 0x028c: 'v', 0x0290: 'z',
    // Modifier/superscript/subscript.
    0x1d2c: 'A', 0x1d2e: 'B', 0x1d30: 'D', 0x1d31: 'E',
    0x1d33: 'G', 0x1d34: 'H', 0x1d35: 'I', 0x1d36: 'J',
    0x1d37: 'K', 0x1d38: 'L', 0x1d39: 'M', 0x1d3a: 'N',
    0x1d3c: 'O', 0x1d3e: 'P', 0x1d3f: 'R', 0x1d40: 'T',
    0x1d41: 'U', 0x2c7d: 'V', 0x1d42: 'W',
    0x1d43: 'a', 0x1d47: 'b', 0x1d48: 'd', 0x1d49: 'e',
    0x1d4d: 'g', 0x1d4f: 'k', 0x1d50: 'm', 0x1d52: 'o',
    0x1d56: 'p', 0x1d57: 't', 0x1d58: 'u', 0x1d5b: 'v',
    0x1d62: 'i', 0x1d63: 'r', 0x1d64: 'u', 0x1d65: 'v',
    0x02b0: 'h', 0x02b2: 'j', 0x02b3: 'r', 0x02b7: 'w',
    0x02b8: 'y', 0x02e1: 'l', 0x02e2: 's', 0x02e3: 'x',
    0x2071: 'i', 0x207f: 'n', 0x2090: 'a', 0x2091: 'e',
    0x2092: 'o', 0x2093: 'x', 0x2095: 'h', 0x2096: 'k',
    0x2097: 'l', 0x2098: 'm', 0x2099: 'n', 0x209a: 'p',
    0x209b: 's', 0x209c: 't',
  };
  final mapped = map[rune];
  if (mapped != null) return mapped;
  // Fullwidth ASCII (Ｈｕｔａｔｓｕ) -> ASCII; digit fullwidth
  // ikut leet di atas. Spasi ideografik -> spasi.
  if (rune >= 0xff01 && rune <= 0xff5e) {
    final ascii = rune - 0xfee0;
    return map[ascii] ?? String.fromCharCode(ascii);
  }
  if (rune == 0x3000) return ' ';
  // Alfabet matematis + enclosed: tiap rentang 26 huruf
  // berurutan [awal, 1 = kapital / 0 = kecil]. Lubang tak
  // ter-assign di script/fraktur/double-struck tetap dipetakan
  // menurut posisinya (fail-closed, huruf letterlike aslinya
  // ada di map di atas).
  const alphabetRanges = <List<int>>[
    // Matematis: bold, italic, bold italic, script,
    // bold script, fraktur, double-struck, bold fraktur,
    // sans, sans bold, sans italic, sans bold italic,
    // monospace.
    [0x1d400, 1], [0x1d41a, 0], [0x1d434, 1], [0x1d44e, 0],
    [0x1d468, 1], [0x1d482, 0], [0x1d49c, 1], [0x1d4b6, 0],
    [0x1d4d0, 1], [0x1d4ea, 0], [0x1d504, 1], [0x1d51e, 0],
    [0x1d538, 1], [0x1d552, 0], [0x1d56c, 1], [0x1d586, 0],
    [0x1d5a0, 1], [0x1d5ba, 0], [0x1d5d4, 1], [0x1d5ee, 0],
    [0x1d608, 1], [0x1d622, 0], [0x1d63c, 1], [0x1d656, 0],
    [0x1d670, 1], [0x1d68a, 0],
    // Enclosed: circled kapital/kecil, parenthesized kecil,
    // parenthesized/squared/negative-squared/negative-circled
    // kapital, regional indicator.
    [0x24b6, 1], [0x24d0, 0], [0x249c, 0],
    [0x1f110, 1], [0x1f130, 1], [0x1f150, 1], [0x1f170, 1],
    [0x1f1e6, 1],
  ];
  for (final range in alphabetRanges) {
    final start = range[0];
    if (rune >= start && rune < start + 26) {
      final base = range[1] == 1 ? 0x41 : 0x61;
      return String.fromCharCode(base + rune - start);
    }
  }
  // Digit matematis (bold/double/sans/monospace) -> digit,
  // lalu leet seperti digit ASCII.
  if (rune >= 0x1d7ce && rune <= 0x1d7ff) {
    final digit = 0x30 + (rune - 0x1d7ce) % 10;
    return map[digit] ?? String.fromCharCode(digit);
  }
  return _latinDiacriticFold(rune);
}

/// Tabel huruf dasar Latin berdiakritik (hasil urai NFKD lalu
/// combining mark dibuang): satu karakter per code point,
/// '.' berarti tidak dilipat di sini. Rentang: Latin-1
/// (00C0-00FF), Latin Extended-A (0100-017F), Extended-B
/// (0180-024F), Latin Extended Additional (1E00-1EFF).
/// Ó -> O, ï -> i, è -> e, ṙ -> r, ṣ -> s, ṁ -> m.
String? _latinDiacriticFold(int rune) {
  const tables = <List<Object>>[
    [0x00c0, 'AAAAAA.CEEEEIIII.NOOOOO..UUUUY..aaaaaa.ceeeeiiii.nooooo..uuuuy.y'],
    [0x0100, 'AaAaAaCcCcCcCcDd..EeEeEeEeEeGgGgGgGgHh..IiIiIiIiI...JjKk.LlLlLl.'
      '...NnNnNn...OoOoOo..RrRrRrSsSsSsSsTtTt..UuUuUuUuUuUuWwYyYZzZzZzs'],
    [0x0180, '................................Oo.............Uu...............'
      '.............AaIiOoUuUuUuUuUu.AaAa....GgKkOoOo..j...Gg..NnAa....'
      'AaAaEeEeIiIiOoOoRrRrUuUuSsTt..Hh......AaEeOoOoOoOoYy............'
      '................'],
    [0x1e00, 'AaBbBbBbCcDdDdDdDdDdEeEeEeEeEeFfGgHhHhHhHhHhIiIiKkKkKkLlLlLlLlMm'
      'MmMmNnNnNnNnOoOoOoOoPpPpRrRrRrRrSsSsSsSsSsTtTtTtTtUuUuUuUuUuVvVv'
      'WwWwWwWwWwXxXxYyZzZzZzhtwy.s....AaAaAaAaAaAaAaAaAaAaAaAaEeEeEeEe'
      'EeEeEeEeIiIiOoOoOoOoOoOoOoOoOoOoOoOoUuUuUuUuUuUuUuYyYyYyYy......'],
  ];
  for (final entry in tables) {
    final start = entry[0] as int;
    final table = entry[1] as String;
    if (rune >= start && rune < start + table.length) {
      final folded = table[rune - start];
      return folded == '.' ? null : folded;
    }
  }
  return null;
}


/// Token kata sesudah normalisasi: pisah non-huruf dan batas
/// camelCase (`OfficialPlugin` -> [official, plugin],
/// `PluginResmi` -> [plugin, resmi]).
List<String> _claimTokens(String normalized) {
  final tokens = <String>[];
  final buffer = StringBuffer();
  void flush() {
    if (buffer.isNotEmpty) {
      tokens.add(buffer.toString().toLowerCase());
      buffer.clear();
    }
  }

  final units = normalized.codeUnits;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    final isUpper = unit >= 0x41 && unit <= 0x5a;
    final isLower = unit >= 0x61 && unit <= 0x7a;
    if (!isUpper && !isLower) {
      flush();
      continue;
    }
    if (buffer.isNotEmpty && isUpper) {
      final prev = buffer.toString().codeUnits.last;
      final prevLower = prev >= 0x61 && prev <= 0x7a;
      final prevUpper = prev >= 0x41 && prev <= 0x5a;
      final nextIsLower =
          i + 1 < units.length && units[i + 1] >= 0x61 && units[i + 1] <= 0x7a;
      if (prevLower || (prevUpper && nextIsLower)) flush();
    }
    buffer.writeCharCode(unit);
  }
  flush();
  return tokens;
}

bool _claimsOfficial(String text) {
  final normalized = _normalizeConfusables(text);
  // Token kata utuh (termasuk senyawa camelCase): `Official`,
  // `Resmi`, `Hutatsu`, `OfficialPlugin`, `PluginResmi` klaim;
  // `Resmiyati` dan `Unofficial` BUKAN klaim.
  for (final token in _claimTokens(normalized)) {
    if (token == 'official' || token == 'resmi' || token == 'hutatsu') {
      return true;
    }
  }
  // Senyawa tanpa pemisah/kapital pun tidak boleh menyusup
  // (`officialplugin`, `pluginresmi`, `HutatsuFilm`,
  // `h.u.t.a.t.s.u`, bentuk terlipat matematis/circled/small
  // caps/diakritik sesudah normalisasi). Kata jinak yang memuat
  // substring klaim dibuang dulu agar tidak false-positive:
  // unofficial, peresmian/keresmian, dan nama orang Resmi*
  // (Resmiati, Resmiyanti, Resmiana, Resmiyati) — nama orang
  // itu bukan klaim resmi, tetapi `Resmi`/`PluginResmi`/
  // `pluginresmi` tetap klaim karena pengecualian hanya nama
  // utuh di daftar ini.
  var squashed =
      normalized.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  for (final benign in const <String>[
    'unofficial',
    'resmiati',
    'resmiyanti',
    'resmiana',
    'resmiyati',
    'peresmian',
    'keresmian',
  ]) {
    squashed = squashed.replaceAll(benign, '');
  }
  return squashed.contains('official') ||
      squashed.contains('resmi') ||
      squashed.contains('hutatsu');
}

bool _idClaimsOfficial(String id) => _claimsOfficial(id);

/// Masalah validasi manifest yang disusun di kode (bukan dari JSON).
/// Daftar kosong berarti layak dipercaya gate/registry. Urutan:
/// struktural dulu, lalu URL, lalu blacklist — gate memakai urutan
/// ini untuk alasan penolakannya.
List<HutatsuExtPluginManifestReject> hutatsuExtPluginManifestProblems(
  HutatsuExtPluginManifest manifest,
) {
  final problems = <HutatsuExtPluginManifestReject>[];
  void add(HutatsuExtPluginManifestReject reason) {
    if (!problems.contains(reason)) problems.add(reason);
  }

  if (manifest.schemaVersion != hutatsuExtPluginSchemaVersion) {
    add(HutatsuExtPluginManifestReject.unsupportedSchemaVersion);
  }
  if (!_idPattern.hasMatch(manifest.id)) {
    add(HutatsuExtPluginManifestReject.badId);
  }
  if (_idClaimsOfficial(manifest.id) ||
      _idClaimsOfficial(manifest.site.siteId)) {
    add(HutatsuExtPluginManifestReject.officialClaim);
  }
  // Klaim resmi dicek sebelum kebersihan teks: nama menyamar
  // dengan invisible (Off\u180bicial) dilaporkan officialClaim,
  // bukan sekadar badName.
  if (_claimsOfficial(manifest.name) || _claimsOfficial(manifest.author)) {
    add(HutatsuExtPluginManifestReject.officialClaim);
  }
  if (!hutatsuExtPluginTextClean(manifest.name, maxLength: 120)) {
    add(HutatsuExtPluginManifestReject.badName);
  }
  if (!hutatsuExtPluginTextClean(manifest.author, maxLength: 120)) {
    add(HutatsuExtPluginManifestReject.badAuthor);
  }
  if (!hutatsuExtPluginIsSemver(manifest.version) ||
      !hutatsuExtPluginIsSemver(manifest.minAppVersion)) {
    add(HutatsuExtPluginManifestReject.badVersion);
  }
  final site = manifest.site;
  if (!_idPattern.hasMatch(site.siteId) ||
      site.baseUrls.isEmpty ||
      site.baseUrls.length > 4 ||
      site.embedHosts.length > 8 ||
      !_languagePattern.hasMatch(site.language)) {
    add(HutatsuExtPluginManifestReject.badSite);
  }
  final baseUrlStrings = site.baseUrls.map((u) => u.toString()).toList();
  if (baseUrlStrings.toSet().length != baseUrlStrings.length) {
    add(HutatsuExtPluginManifestReject.badSite);
  }
  if (site.embedHosts.toSet().length != site.embedHosts.length) {
    add(HutatsuExtPluginManifestReject.badSite);
  }
  if (manifest.capabilities.isEmpty ||
      manifest.capabilities.toSet().length != manifest.capabilities.length) {
    add(HutatsuExtPluginManifestReject.badCapability);
  }
  if (!_sha256Pattern.hasMatch(manifest.sha256)) {
    add(HutatsuExtPluginManifestReject.badSha256);
  }

  // URL: kanonik + privat, blacklist terakhir agar gate bisa
  // melaporkan urutan yang dijanjikan.
  var sawBlacklist = false;
  void checkUrl(Uri url, {required bool allowQuery}) {
    final problem = hutatsuExtPluginUrlProblem(url, allowQuery: allowQuery);
    if (problem == null) return;
    if (problem == HutatsuExtPluginUrlProblem.blacklistedHost) {
      sawBlacklist = true;
    } else if (problem == HutatsuExtPluginUrlProblem.privateHost) {
      add(HutatsuExtPluginManifestReject.privateHost);
    } else {
      add(HutatsuExtPluginManifestReject.badUrl);
    }
  }

  for (final baseUrl in site.baseUrls) {
    checkUrl(baseUrl, allowQuery: false);
  }
  for (final host in site.embedHosts) {
    if (hutatsuExtPluginHostBlacklisted(host)) {
      sawBlacklist = true;
    } else if (hutatsuExtPluginHostIsPrivate(host)) {
      add(HutatsuExtPluginManifestReject.privateHost);
    } else if (!hutatsuExtPluginHostCanonical(host)) {
      add(HutatsuExtPluginManifestReject.badSite);
    }
  }
  checkUrl(manifest.entryUrl, allowQuery: true);
  checkUrl(manifest.artifactUrl, allowQuery: true);
  if (sawBlacklist) {
    add(HutatsuExtPluginManifestReject.blacklistedHost);
  }
  return problems;
}

const Set<String> _manifestFields = <String>{
  'schemaVersion',
  'kind',
  'id',
  'name',
  'author',
  'version',
  'minAppVersion',
  'site',
  'capabilities',
  'entryUrl',
  'artifactUrl',
  'sha256',
  'nsfw',
};

const Set<String> _siteFields = <String>{
  'siteId',
  'baseUrls',
  'embedHosts',
  'language',
  'category',
  'mechanism',
  'subtitleMode',
};

/// True bila teks JSON mengandung kunci duplikat di objek mana pun.
///
/// Pemindai struktural sederhana: melacak tumpukan objek/array dan
/// set kunci per objek; string di-decode agar `"\u0069d"` dan `"id"`
/// terdeteksi sama. JSON rusak mengembalikan false — penolakannya
/// urusan jsonDecode sesudahnya.
bool hutatsuExtPluginJsonHasDuplicateKeys(String jsonText) {
  final stack = <Set<String>?>[];
  var i = 0;
  final length = jsonText.length;

  String? readString() {
    if (i >= length || jsonText[i] != '"') return null;
    final start = i;
    i++;
    while (i < length) {
      final char = jsonText[i];
      if (char == '\\') {
        i += 2;
        continue;
      }
      if (char == '"') {
        i++;
        try {
          final decoded = jsonDecode(jsonText.substring(start, i));
          return decoded is String ? decoded : null;
        } on FormatException {
          return null;
        }
      }
      i++;
    }
    return null;
  }

  void skipWhitespaceAndColon() {
    while (i < length &&
        (jsonText[i] == ' ' ||
            jsonText[i] == '\t' ||
            jsonText[i] == '\n' ||
            jsonText[i] == '\r' ||
            jsonText[i] == ':')) {
      i++;
    }
  }

  while (i < length) {
    final char = jsonText[i];
    if (char == '{') {
      stack.add(<String>{});
      i++;
    } else if (char == '[') {
      stack.add(null);
      i++;
    } else if (char == '}' || char == ']') {
      if (stack.isNotEmpty) stack.removeLast();
      i++;
    } else if (char == '"') {
      final value = readString();
      if (value == null) return false;
      final saved = i;
      skipWhitespaceAndColon();
      final isKey = saved < length &&
          i > saved &&
          jsonText.substring(saved, i).contains(':');
      if (isKey && stack.isNotEmpty && stack.last != null) {
        if (!stack.last!.add(value)) return true;
      }
    } else {
      i++;
    }
  }
  return false;
}

Map<String, Object?> _asObject(Object? value, String where) {
  if (value is! Map) {
    _reject(HutatsuExtPluginManifestReject.notAnObject,
        '$where: bukan objek JSON');
  }
  final result = <String, Object?>{};
  for (final entry in value.entries) {
    final key = entry.key;
    if (key is! String) {
      _reject(HutatsuExtPluginManifestReject.wrongType,
          '$where: kunci bukan string');
    }
    result[key] = entry.value;
  }
  return result;
}

void _checkFields(
  Map<String, Object?> object,
  Set<String> allowed,
  String where,
) {
  for (final key in object.keys) {
    if (hutatsuExtPluginFieldIsCredential(key)) {
      _reject(HutatsuExtPluginManifestReject.credentialField,
          '$where: field kredensial "$key" dilarang di manifest');
    }
    if (!allowed.contains(key)) {
      _reject(HutatsuExtPluginManifestReject.unknownField,
          '$where: field tak dikenal "$key" (fail-closed)');
    }
  }
  for (final field in allowed) {
    if (!object.containsKey(field)) {
      _reject(HutatsuExtPluginManifestReject.missingField,
          '$where: field wajib "$field" hilang');
    }
  }
}

String _asString(Map<String, Object?> object, String field, String where) {
  final value = object[field];
  if (value is! String) {
    _reject(HutatsuExtPluginManifestReject.wrongType,
        '$where: "$field" harus string');
  }
  return value;
}

T _asEnum<T extends Enum>(
  Map<String, Object?> object,
  String field,
  List<T> values,
  String where,
  HutatsuExtPluginManifestReject reason,
) {
  final raw = _asString(object, field, where);
  for (final value in values) {
    if (value.name == raw) return value;
  }
  _reject(reason, '$where: "$field" nilai tak dikenal "$raw"');
}

Uri _asUrl(
  Map<String, Object?> object,
  String field,
  String where, {
  required bool allowQuery,
}) {
  final raw = _asString(object, field, where);
  final uri = hutatsuExtPluginParseCanonicalUrl(raw, allowQuery: allowQuery);
  if (uri == null) {
    final parsed = Uri.tryParse(raw.trim());
    if (parsed != null && hutatsuExtPluginHostBlacklisted(parsed.host)) {
      _reject(HutatsuExtPluginManifestReject.blacklistedHost,
          '$where: "$field" domain blacklist: ${parsed.host}');
    }
    if (parsed != null && hutatsuExtPluginHostIsPrivate(parsed.host)) {
      _reject(HutatsuExtPluginManifestReject.privateHost,
          '$where: "$field" host privat: ${parsed.host}');
    }
    _reject(HutatsuExtPluginManifestReject.badUrl,
        '$where: "$field" wajib https kanonik: "$raw"');
  }
  return uri;
}

/// Parse + validasi manifest dari objek JSON yang sudah ter-decode
/// (dipakai index). [where] untuk pesan, mis. `entries[2]`.
HutatsuExtPluginManifest hutatsuExtPluginManifestFromJson(
  Object? decoded, {
  String where = 'manifest',
}) {
  final root = _asObject(decoded, where);
  _checkFields(root, _manifestFields, where);

  final schemaVersion = root['schemaVersion'];
  if (schemaVersion is! int) {
    _reject(HutatsuExtPluginManifestReject.wrongType,
        '$where: "schemaVersion" harus int');
  }
  if (schemaVersion != hutatsuExtPluginSchemaVersion) {
    _reject(
        HutatsuExtPluginManifestReject.unsupportedSchemaVersion,
        '$where: schemaVersion $schemaVersion tidak didukung '
        '(hanya $hutatsuExtPluginSchemaVersion)');
  }
  final kindRaw = _asString(root, 'kind', where);
  if (kindRaw != HutatsuExtPluginKind.extension.name) {
    _reject(HutatsuExtPluginManifestReject.unsupportedKind,
        '$where: kind "$kindRaw" bukan extension');
  }

  final siteObject = _asObject(root['site'], '$where.site');
  _checkFields(siteObject, _siteFields, '$where.site');

  final rawBaseUrls = siteObject['baseUrls'];
  if (rawBaseUrls is! List || rawBaseUrls.isEmpty || rawBaseUrls.length > 4) {
    _reject(HutatsuExtPluginManifestReject.badSite,
        '$where.site: "baseUrls" wajib array 1-4 URL');
  }
  final baseUrls = <Uri>[];
  for (final raw in rawBaseUrls) {
    if (raw is! String) {
      _reject(HutatsuExtPluginManifestReject.wrongType,
          '$where.site: baseUrls harus string');
    }
    final uri = hutatsuExtPluginParseCanonicalUrl(raw, allowQuery: false);
    if (uri == null) {
      final parsed = Uri.tryParse(raw.trim());
      if (parsed != null && hutatsuExtPluginHostBlacklisted(parsed.host)) {
        _reject(HutatsuExtPluginManifestReject.blacklistedHost,
            '$where.site: baseUrl domain blacklist: ${parsed.host}');
      }
      if (parsed != null && hutatsuExtPluginHostIsPrivate(parsed.host)) {
        _reject(HutatsuExtPluginManifestReject.privateHost,
            '$where.site: baseUrl host privat: ${parsed.host}');
      }
      _reject(HutatsuExtPluginManifestReject.badUrl,
          '$where.site: baseUrl wajib https kanonik tanpa query: "$raw"');
    }
    baseUrls.add(uri);
  }

  final rawEmbedHosts = siteObject['embedHosts'];
  if (rawEmbedHosts is! List || rawEmbedHosts.length > 8) {
    _reject(HutatsuExtPluginManifestReject.badSite,
        '$where.site: "embedHosts" wajib array 0-8 host');
  }
  final embedHosts = <String>[];
  for (final raw in rawEmbedHosts) {
    if (raw is! String) {
      _reject(HutatsuExtPluginManifestReject.wrongType,
          '$where.site: embedHosts harus string');
    }
    if (hutatsuExtPluginHostBlacklisted(raw)) {
      _reject(HutatsuExtPluginManifestReject.blacklistedHost,
          '$where.site: embedHost blacklist: $raw');
    }
    if (hutatsuExtPluginHostIsPrivate(raw)) {
      _reject(HutatsuExtPluginManifestReject.privateHost,
          '$where.site: embedHost privat: $raw');
    }
    if (!hutatsuExtPluginHostCanonical(raw)) {
      _reject(HutatsuExtPluginManifestReject.badSite,
          '$where.site: embedHost tidak kanonik: "$raw"');
    }
    embedHosts.add(raw);
  }

  final site = HutatsuExtPluginSite(
    siteId: _asString(siteObject, 'siteId', '$where.site'),
    baseUrls: List<Uri>.unmodifiable(baseUrls),
    embedHosts: List<String>.unmodifiable(embedHosts),
    language: _asString(siteObject, 'language', '$where.site'),
    category: _asEnum(siteObject, 'category',
        HutatsuExtPluginCategory.values, '$where.site',
        HutatsuExtPluginManifestReject.badSite),
    mechanism: _asEnum(siteObject, 'mechanism',
        HutatsuExtPluginMechanism.values, '$where.site',
        HutatsuExtPluginManifestReject.badSite),
    subtitleMode: _asEnum(siteObject, 'subtitleMode',
        HutatsuExtPluginSubtitleMode.values, '$where.site',
        HutatsuExtPluginManifestReject.badSite),
  );

  final rawCapabilities = root['capabilities'];
  if (rawCapabilities is! List ||
      rawCapabilities.isEmpty ||
      rawCapabilities.length > HutatsuExtPluginCapability.values.length) {
    _reject(HutatsuExtPluginManifestReject.badCapability,
        '$where: "capabilities" wajib array tidak kosong');
  }
  final capabilities = <HutatsuExtPluginCapability>[];
  for (final raw in rawCapabilities) {
    if (raw is! String) {
      _reject(HutatsuExtPluginManifestReject.wrongType,
          '$where: capabilities harus string');
    }
    HutatsuExtPluginCapability? capability;
    for (final value in HutatsuExtPluginCapability.values) {
      if (value.name == raw) capability = value;
    }
    if (capability == null) {
      _reject(HutatsuExtPluginManifestReject.badCapability,
          '$where: capability tak dikenal "$raw"');
    }
    if (capabilities.contains(capability)) {
      _reject(HutatsuExtPluginManifestReject.badCapability,
          '$where: capability duplikat "$raw"');
    }
    capabilities.add(capability);
  }

  final nsfw = root['nsfw'];
  if (nsfw is! bool) {
    _reject(HutatsuExtPluginManifestReject.wrongType,
        '$where: "nsfw" harus bool eksplisit');
  }

  final manifest = HutatsuExtPluginManifest(
    schemaVersion: schemaVersion,
    kind: HutatsuExtPluginKind.extension,
    id: _asString(root, 'id', where),
    name: _asString(root, 'name', where),
    author: _asString(root, 'author', where),
    version: _asString(root, 'version', where),
    minAppVersion: _asString(root, 'minAppVersion', where),
    site: site,
    capabilities: List<HutatsuExtPluginCapability>.unmodifiable(capabilities),
    entryUrl: _asUrl(root, 'entryUrl', where, allowQuery: true),
    artifactUrl: _asUrl(root, 'artifactUrl', where, allowQuery: true),
    sha256: _asString(root, 'sha256', where),
    nsfw: nsfw,
  );

  final problems = hutatsuExtPluginManifestProblems(manifest);
  if (problems.isNotEmpty) {
    _reject(problems.first, '$where: manifest tidak valid '
        '(${problems.map((p) => p.name).join(', ')})');
  }
  return manifest;
}

/// Parse manifest JSON. Tidak pernah crash: semua pelanggaran
/// menjadi [HutatsuExtPluginManifestException].
HutatsuExtPluginManifest parseHutatsuExtPluginManifest(String jsonText) {
  try {
    if (utf8.encode(jsonText).length > hutatsuExtPluginManifestMaxBytes) {
      _reject(HutatsuExtPluginManifestReject.tooLarge,
          'manifest melebihi $hutatsuExtPluginManifestMaxBytes byte');
    }
    if (hutatsuExtPluginJsonHasDuplicateKeys(jsonText)) {
      _reject(HutatsuExtPluginManifestReject.duplicateKey,
          'kunci JSON duplikat ditolak (fail-closed)');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(jsonText);
    } on FormatException catch (e) {
      _reject(HutatsuExtPluginManifestReject.malformedJson, e.message);
    }
    return hutatsuExtPluginManifestFromJson(decoded);
  } on HutatsuExtPluginManifestException {
    rethrow;
  } catch (e) {
    throw HutatsuExtPluginManifestException(
        HutatsuExtPluginManifestReject.malformedJson, 'tidak terbaca: $e');
  }
}

/// Versi tidak-melempar dari [parseHutatsuExtPluginManifest].
HutatsuExtPluginManifest? tryParseHutatsuExtPluginManifest(String jsonText) {
  try {
    return parseHutatsuExtPluginManifest(jsonText);
  } on HutatsuExtPluginManifestException {
    return null;
  }
}

