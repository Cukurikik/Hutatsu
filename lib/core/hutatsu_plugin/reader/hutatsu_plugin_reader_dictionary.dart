/// Plugin kamus reader Hutatsu: leksikon deklaratif
/// offline terpin hash + perencana lookup host untuk
/// kata/frasa terpilih dari teks novel (chapter) atau
/// manga (page), dengan mode online yang jujur.
///
/// Lapisan fondasi Dart murni, pola sama TTS reader/
/// notifikasi/unduhan: install manager + seam UI dan
/// seam eksekusi deklaratif `entrySha256` wajib di
/// manifest belum merge ke branch ini, jadi modul ini
/// dibangun di atas gate fondasi dan kontrak reader
/// yang sudah ada dan mewajibkan pin `entrySha256`
/// eksplisit sebagai parameter terikat persetujuan.
/// Saat merge, pin wajib dicocokkan dengan
/// `entrySha256` manifest dan hasil prepare wajib
/// melewati seam eksekusi fase install+load sebelum
/// aktivasi; modul ini tidak menjalankan kode apa pun
/// dan tidak mengklaimnya.
///
/// Beda dengan kontrak reader yang sudah ada
/// (`hutatsu_plugin_reader.dart`): kontrak itu
/// mengatur pemanggilan plugin yang menerima istilah
/// yang disetujui dan mengembalikan definisi. Modul
/// ini jalur deklaratifnya: plugin menyatakan
/// leksikon berupa data tertutup di entry terpin
/// (istilah + definisi plain text), host yang
/// mencocokkan pilihan pengguna secara lokal.
///
/// Mode jujur, tanpa network diam-diam:
/// - `offline`: leksikon wajib ada di entry dan
///   manifest yang menyatakan `networkFetch` ditolak
///   untuk jalur ini; lookup tidak pernah keluar
///   perangkat.
/// - `online`: entry tidak membawa leksikon,
///   `networkFetch` wajib dinyatakan manifest dan
///   disetujui eksplisit (kemampuan sensitif gate
///   fondasi). Perencana TIDAK mengambil apa pun:
///   ia hanya menghasilkan rencana permintaan
///   (istilah + locale) dan hanya bila pengguna
///   mengizinkan lookup online untuk lookup ini
///   (`allowOnlineLookup`). Host/fetcher yang
///   menjalankan permintaan wajib mengikat host ke
///   entry/artifact manifest yang disetujui, cek
///   DNS/IP + port 443, menolak redirect ke host
///   lain, dan memvalidasi respons lewat kontrak
///   reader per-request sebelum ditampilkan.
/// - `offlineFirst`: leksikon offline dicoba dulu;
///   hanya bila tidak ketemu DAN pengguna
///   mengizinkan online untuk lookup ini, rencana
///   online dihasilkan. Tanpa izin itu hasil
///   `notFound` jujur, bukan fetch diam-diam.
///
/// Model keamanan lain:
/// - Tanpa kode pihak ketiga dan tanpa kredensial:
///   field kredensial di kedalaman mana pun, field
///   tak dikenal, URL/path di entry, dan runtime
///   selain `declarative` ditolak. Kemampuan
///   `ownStorage`/`downloadWrite`/`notificationShow`/
///   `chapterProvide`/`pageProvide`/
///   `subtitleProvide` ditolak untuk jalur ini;
///   kemampuan reader lain boleh dinyatakan plugin
///   gabungan, tetapi hooks entry wajib persis
///   `dictionaryProvide`.
/// - Definisi/contoh adalah plain text satu baris
///   dengan validasi teks sama ketatnya dengan
///   respons kamus kontrak reader (kontrol, bidi,
///   format tak terlihat, tag, noncharacter, dan
///   surrogate tunggal ditolak). Host wajib
///   merendernya sebagai teks polos, bukan
///   HTML/markdown, dan tidak meng-auto-link/
///   mengambil URL yang tertulis di dalamnya.
/// - Opt-in per profil: fase load prepare mewajibkan
///   `enabledForProfile` dan perencana mewajibkan
///   `optedInForProfile` (default false,
///   fail-closed). Kids/incognito/identitas belum
///   termuat fail-closed di prepare dan perencana,
///   diperiksa sebelum entry di-parse / teks
///   diproses. Hash entry terhadap pin diperiksa
///   sebelum entry ditafsirkan.
/// - Teks pilihan hanya yang disetujui eksplisit
///   (`textApproved` wajib true, diperiksa sebelum
///   isi teks disentuh), dibatasi 128 code unit
///   selaras istilah kamus kontrak reader, tanpa
///   id/judul chapter, posisi, progres, atau
///   riwayat. Konten dewasa hanya dilookup bila
///   toggle 18+ menyala; manifest NSFW juga hanya
///   lolos gate bila toggle 18+ menyala.
/// - Plugin hanya bisa MEMPERKETAT batas pengguna:
///   definisi yang ditampilkan adalah minimum cap
///   leksikon dan batas pengguna, dan sisa definisi
///   dihitung jujur (`hiddenDefinitionCount`), tidak
///   dibuang diam-diam. Jenis kecocokan dilaporkan
///   jujur: persis, beda huruf besar/kecil, atau
///   lipatan diakritik.
library;

import 'dart:convert';

import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_reader.dart';
import '../hutatsu_plugin_strict_json.dart';

const int hutatsuReaderDictionarySchemaVersion = 1;

/// Batas dokumen entry leksikon: di bawah batas entry
/// seam eksekusi (1 MiB), cukup untuk leksikon
/// deklaratif terbatas di bawah.
const int hutatsuReaderDictionaryEntryMaxBytes = 512 * 1024;

const int hutatsuReaderDictionaryMaxEntries = 512;
const int hutatsuReaderDictionaryMaxDefinitionsTotal = 2048;

/// Total karakter istilah+definisi+contoh leksikon.
const int hutatsuReaderDictionaryMaxTotalChars = 256 * 1024;

/// Cap istilah/frasa dan teks pilihan: selaras
/// istilah kamus kontrak reader (128 code unit).
const int hutatsuReaderDictionaryMaxTermLength = 128;

/// Mode sumber definisi yang dinyatakan entry.
enum HutatsuReaderDictionaryMode {
  offline,
  online,
  offlineFirst,
}

HutatsuReaderDictionaryMode? hutatsuReaderDictionaryModeFromWire(
  String wire,
) {
  for (final value in HutatsuReaderDictionaryMode.values) {
    if (value.name == wire) return value;
  }
  return null;
}

extension HutatsuReaderDictionaryModeInfo
    on HutatsuReaderDictionaryMode {
  /// Mode ini mungkin menghasilkan rencana online
  /// (tetap hanya atas izin eksplisit per lookup).
  bool get mayUseOnline =>
      this != HutatsuReaderDictionaryMode.offline;

  /// Mode ini membawa leksikon offline di entry.
  bool get hasOfflineLexicon =>
      this != HutatsuReaderDictionaryMode.online;
}

/// Satu definisi leksikon. Plain text satu baris;
/// kelas kata enum tertutup kontrak reader.
class HutatsuReaderDictionaryDefinition {
  const HutatsuReaderDictionaryDefinition({
    required this.definition,
    this.partOfSpeech,
    this.example,
  });

  final String definition;
  final String? partOfSpeech;
  final String? example;
}

/// Satu entri leksikon: istilah/frasa + definisi.
class HutatsuReaderDictionaryEntry {
  HutatsuReaderDictionaryEntry({
    required this.term,
    required List<HutatsuReaderDictionaryDefinition> definitions,
  }) : definitions = List.unmodifiable(definitions);

  final String term;
  final List<HutatsuReaderDictionaryDefinition> definitions;
}

/// Leksikon kamus deklaratif terverifikasi.
/// Immutable; semua field wajib eksplisit di entry.
class HutatsuReaderDictionaryLexicon {
  HutatsuReaderDictionaryLexicon({
    required this.sourceLocale,
    required this.targetLocale,
    required this.mode,
    required this.maxDefinitionsPerLookup,
    required List<HutatsuReaderDictionaryEntry> entries,
  }) : entries = List.unmodifiable(entries);

  /// Locale istilah yang dilookup (teks bacaan).
  final String sourceLocale;

  /// Locale definisi (boleh sama: kamus monolingual).
  final String targetLocale;
  final HutatsuReaderDictionaryMode mode;

  /// Cap definisi per lookup dari plugin, 1..8
  /// selaras definisi kamus kontrak reader. Hanya
  /// bisa memperketat batas pengguna.
  final int maxDefinitionsPerLookup;

  /// Entri leksikon offline; kosong persis untuk
  /// mode `online`.
  final List<HutatsuReaderDictionaryEntry> entries;
}

enum HutatsuReaderDictionaryReject {
  tooLarge,
  invalidBytes,
  notJsonObject,
  duplicateKey,
  credentialField,
  unknownField,
  missingField,
  badSchemaVersion,
  identityMismatch,
  badRuntime,
  badHooks,
  badLexicon,
  outOfRange,
  incoherent,
}

class HutatsuReaderDictionaryResult {
  const HutatsuReaderDictionaryResult.ok(this.lexicon)
      : reject = null;
  const HutatsuReaderDictionaryResult.rejected(this.reject)
      : lexicon = null;

  final HutatsuReaderDictionaryLexicon? lexicon;
  final HutatsuReaderDictionaryReject? reject;
  bool get isOk => lexicon != null;
}

const Set<String> _entryFields = {
  'schemaVersion',
  'id',
  'version',
  'kind',
  'runtime',
  'hooks',
  'dictionary',
};

const Set<String> _dictionaryFields = {
  'sourceLocale',
  'targetLocale',
  'mode',
  'maxDefinitionsPerLookup',
  'entries',
};

const Set<String> _lexiconEntryFields = {
  'term',
  'definitions',
};

const Set<String> _definitionFields = {
  'definition',
  'partOfSpeech',
  'example',
};

/// Locale BCP 47 sederhana dan ketat, pola sama
/// kontrak reader: bahasa 2-3 huruf kecil, skrip
/// opsional Titlecase, wilayah opsional 2 huruf
/// besar/3 digit. Tanpa ekstensi/private-use.
final RegExp _localePattern = RegExp(
  r'^[a-z]{2,3}(-[A-Z][a-z]{3})?(-([A-Z]{2}|[0-9]{3}))?$',
);

bool _isValidLocale(String locale) =>
    locale.length <= 35 && _localePattern.hasMatch(locale);

/// Teks leksikon/pilihan: satu baris, trim persis,
/// tanpa kontrol dan tanpa karakter format tak
/// terlihat yang menyamarkan tampilan — daftar sama
/// dengan validasi teks kontrak reader, karena
/// definisi plugin dirender host sebagai plain text
/// dan istilah pilihan berasal dari teks bacaan.
bool _isValidDictionaryText(String value, int maxLength) {
  if (value.isEmpty || value.length > maxLength) return false;
  if (value.trim() != value) return false;
  for (final rune in value.runes) {
    if (rune < 0x20 || (rune >= 0x7f && rune <= 0x9f)) {
      return false;
    }
    if (rune == 0x034f ||
        (rune >= 0x0600 && rune <= 0x0605) ||
        rune == 0x061c ||
        rune == 0x06dd ||
        rune == 0x070f ||
        (rune >= 0x0890 && rune <= 0x0891) ||
        rune == 0x08e2 ||
        (rune >= 0x180b && rune <= 0x180f) ||
        (rune >= 0x200e && rune <= 0x200f) ||
        (rune >= 0x202a && rune <= 0x202e) ||
        (rune >= 0x2060 && rune <= 0x206f) ||
        rune == 0xfeff ||
        (rune >= 0xfff9 && rune <= 0xfffb) ||
        rune == 0x110bd ||
        rune == 0x110cd ||
        (rune >= 0x13430 && rune <= 0x1343f) ||
        (rune >= 0x1bca0 && rune <= 0x1bca3) ||
        (rune >= 0x1d173 && rune <= 0x1d17a) ||
        rune == 0xe0001 ||
        (rune >= 0xe0020 && rune <= 0xe007f) ||
        rune == 0x115f ||
        rune == 0x1160 ||
        (rune >= 0x17b4 && rune <= 0x17b5) ||
        rune == 0x2028 ||
        rune == 0x2029 ||
        rune == 0x2800 ||
        rune == 0x3164 ||
        (rune >= 0xfe00 && rune <= 0xfe0d) ||
        rune == 0xffa0 ||
        rune == 0xfffc ||
        (rune >= 0xe0100 && rune <= 0xe01ef) ||
        (rune >= 0xfdd0 && rune <= 0xfdef) ||
        (rune & 0xfffe) == 0xfffe ||
        (rune >= 0xd800 && rune <= 0xdfff)) {
      return false;
    }
  }
  return true;
}

/// Lipatan diakritik Latin untuk kecocokan jujur
/// tingkat ketiga: huruf berdiakritik umum dilipat
/// ke huruf dasarnya dan tanda gabungan
/// (U+0300..U+036F) dibuang. Bukan transliterasi
/// umum: skrip non-Latin tidak diubah selain huruf
/// kecil dan spasi.
const Map<int, String> _diacriticFold = {
  0xe0: 'a', 0xe1: 'a', 0xe2: 'a', 0xe3: 'a', 0xe4: 'a',
  0xe5: 'a', 0x101: 'a', 0x103: 'a', 0x105: 'a', 0xe6: 'ae',
  0xe7: 'c', 0x107: 'c', 0x109: 'c', 0x10b: 'c', 0x10d: 'c',
  0x10f: 'd', 0x111: 'd', 0xf0: 'd',
  0xe8: 'e', 0xe9: 'e', 0xea: 'e', 0xeb: 'e', 0x113: 'e',
  0x115: 'e', 0x117: 'e', 0x119: 'e', 0x11b: 'e',
  0x11d: 'g', 0x11f: 'g', 0x121: 'g', 0x123: 'g',
  0x125: 'h', 0x127: 'h',
  0xec: 'i', 0xed: 'i', 0xee: 'i', 0xef: 'i', 0x129: 'i',
  0x12b: 'i', 0x12d: 'i', 0x12f: 'i', 0x131: 'i',
  0x135: 'j', 0x137: 'k',
  0x13a: 'l', 0x13c: 'l', 0x13e: 'l', 0x140: 'l', 0x142: 'l',
  0xf1: 'n', 0x144: 'n', 0x146: 'n', 0x148: 'n',
  0xf2: 'o', 0xf3: 'o', 0xf4: 'o', 0xf5: 'o', 0xf6: 'o',
  0xf8: 'o', 0x14d: 'o', 0x14f: 'o', 0x151: 'o', 0x153: 'oe',
  0x155: 'r', 0x157: 'r', 0x159: 'r',
  0x15b: 's', 0x15d: 's', 0x15f: 's', 0x161: 's', 0x219: 's',
  0xdf: 'ss',
  0x163: 't', 0x165: 't', 0x167: 't', 0x21b: 't',
  0xfe: 'th',
  0xf9: 'u', 0xfa: 'u', 0xfb: 'u', 0xfc: 'u', 0x169: 'u',
  0x16b: 'u', 0x16d: 'u', 0x16f: 'u', 0x171: 'u', 0x173: 'u',
  0xfd: 'y', 0xff: 'y', 0x177: 'y',
  0x17a: 'z', 0x17c: 'z', 0x17e: 'z',
};

/// Kunci normalisasi istilah: spasi dalam dilipat
/// satu, apostrof melengkung menjadi lurus, tanda
/// hubung varian menjadi `-`, huruf kecil. Dengan
/// [foldDiacritics] diakritik Latin ikut dilipat.
String _termKey(String term, {bool foldDiacritics = false}) {
  final buffer = StringBuffer();
  var lastWasSpace = true;
  for (final rune in term.toLowerCase().runes) {
    if (rune == 0x20 || rune == 0x09) {
      if (!lastWasSpace) buffer.write(' ');
      lastWasSpace = true;
      continue;
    }
    lastWasSpace = false;
    if (foldDiacritics && rune >= 0x300 && rune <= 0x36f) {
      continue;
    }
    if (rune == 0x2018 || rune == 0x2019) {
      buffer.write("'");
    } else if (rune >= 0x2010 && rune <= 0x2014) {
      buffer.write('-');
    } else if (foldDiacritics && _diacriticFold.containsKey(rune)) {
      buffer.write(_diacriticFold[rune]);
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString().trim();
}

/// Rentang + koherensi leksikon. Dipakai parser
/// entry dan perencana (leksikon yang dibangun
/// manual melewati parser tetap divalidasi ulang).
HutatsuReaderDictionaryReject?
    hutatsuReaderDictionaryLexiconValidate(
  HutatsuReaderDictionaryLexicon lexicon,
) {
  if (!_isValidLocale(lexicon.sourceLocale) ||
      !_isValidLocale(lexicon.targetLocale)) {
    return HutatsuReaderDictionaryReject.incoherent;
  }
  if (lexicon.maxDefinitionsPerLookup < 1 ||
      lexicon.maxDefinitionsPerLookup >
          hutatsuPluginReaderMaxDefinitions) {
    return HutatsuReaderDictionaryReject.outOfRange;
  }
  // Mode online tidak membawa leksikon; mode offline
  // dan offlineFirst wajib membawa leksikon nyata.
  if (lexicon.mode == HutatsuReaderDictionaryMode.online) {
    if (lexicon.entries.isNotEmpty) {
      return HutatsuReaderDictionaryReject.incoherent;
    }
    return null;
  }
  if (lexicon.entries.isEmpty ||
      lexicon.entries.length >
          hutatsuReaderDictionaryMaxEntries) {
    return HutatsuReaderDictionaryReject.outOfRange;
  }
  var definitionsTotal = 0;
  var charsTotal = 0;
  final seenKeys = <String>{};
  final seenFoldedKeys = <String>{};
  for (final entry in lexicon.entries) {
    if (!_isValidDictionaryText(
      entry.term,
      hutatsuReaderDictionaryMaxTermLength,
    )) {
      return HutatsuReaderDictionaryReject.badLexicon;
    }
    // Istilah ganda — termasuk yang hanya beda huruf
    // besar/kecil atau diakritik — ambigu untuk
    // lookup, jadi leksikon ditolak fail-closed.
    if (!seenKeys.add(_termKey(entry.term)) ||
        !seenFoldedKeys.add(
          _termKey(entry.term, foldDiacritics: true),
        )) {
      return HutatsuReaderDictionaryReject.incoherent;
    }
    if (entry.definitions.isEmpty ||
        entry.definitions.length >
            hutatsuPluginReaderMaxDefinitions) {
      return HutatsuReaderDictionaryReject.outOfRange;
    }
    definitionsTotal += entry.definitions.length;
    if (definitionsTotal >
        hutatsuReaderDictionaryMaxDefinitionsTotal) {
      return HutatsuReaderDictionaryReject.outOfRange;
    }
    charsTotal += entry.term.length;
    final seenDefinitions = <String>{};
    for (final definition in entry.definitions) {
      if (!_isValidDictionaryText(
        definition.definition,
        hutatsuPluginReaderMaxDefinitionLength,
      )) {
        return HutatsuReaderDictionaryReject.badLexicon;
      }
      if (!seenDefinitions.add(definition.definition)) {
        return HutatsuReaderDictionaryReject.incoherent;
      }
      final partOfSpeech = definition.partOfSpeech;
      if (partOfSpeech != null &&
          !hutatsuPluginReaderPartsOfSpeech
              .contains(partOfSpeech)) {
        return HutatsuReaderDictionaryReject.badLexicon;
      }
      final example = definition.example;
      if (example != null &&
          !_isValidDictionaryText(
            example,
            hutatsuPluginReaderMaxExampleLength,
          )) {
        return HutatsuReaderDictionaryReject.badLexicon;
      }
      charsTotal += definition.definition.length +
          (example?.length ?? 0);
      if (charsTotal > hutatsuReaderDictionaryMaxTotalChars) {
        return HutatsuReaderDictionaryReject.outOfRange;
      }
    }
  }
  return null;
}

/// Parse ketat entry deklaratif leksikon kamus.
/// Identitas entry (id/versi/kind) wajib sama persis
/// manifest, runtime wajib persis `declarative`,
/// hooks wajib persis `dictionaryProvide`. Field
/// tertutup di semua tingkat, kunci ganda (termasuk
/// bersarang), dan field kredensial di kedalaman
/// mana pun ditolak. Pemanggil wajib memverifikasi
/// hash entry terhadap pin sebelum memanggil ini
/// (prepare melakukannya); fungsi ini sendiri tidak
/// mengklaim provenance byte.
HutatsuReaderDictionaryResult
    hutatsuPluginParseReaderDictionaryEntry(
  List<int> entryBytes,
  HutatsuPluginManifest manifest,
) {
  HutatsuReaderDictionaryResult rejected(
    HutatsuReaderDictionaryReject reject,
  ) =>
      HutatsuReaderDictionaryResult.rejected(reject);

  if (entryBytes.length >
      hutatsuReaderDictionaryEntryMaxBytes) {
    return rejected(HutatsuReaderDictionaryReject.tooLarge);
  }
  if (!hutatsuPluginHasValidByteValues(entryBytes)) {
    return rejected(HutatsuReaderDictionaryReject.invalidBytes);
  }
  // BOM UTF-8 ditolak: entry kanonik tanpa BOM,
  // byte terpin tidak ditafsirkan longgar.
  if (entryBytes.length >= 3 &&
      entryBytes[0] == 0xef &&
      entryBytes[1] == 0xbb &&
      entryBytes[2] == 0xbf) {
    return rejected(HutatsuReaderDictionaryReject.invalidBytes);
  }
  String raw;
  try {
    raw = utf8.decode(entryBytes);
  } on FormatException {
    return rejected(HutatsuReaderDictionaryReject.invalidBytes);
  }
  final keyScan = hutatsuPluginScanJsonKeys(raw);
  if (keyScan == HutatsuPluginJsonKeyScan.duplicate) {
    return rejected(HutatsuReaderDictionaryReject.duplicateKey);
  }
  if (keyScan == HutatsuPluginJsonKeyScan.malformed) {
    return rejected(HutatsuReaderDictionaryReject.notJsonObject);
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return rejected(HutatsuReaderDictionaryReject.notJsonObject);
  }
  if (decoded is! Map<String, dynamic>) {
    return rejected(HutatsuReaderDictionaryReject.notJsonObject);
  }
  if (hutatsuPluginHasCredentialField(decoded)) {
    return rejected(
      HutatsuReaderDictionaryReject.credentialField,
    );
  }
  for (final key in decoded.keys) {
    if (!_entryFields.contains(key)) {
      return rejected(HutatsuReaderDictionaryReject.unknownField);
    }
  }
  for (final key in _entryFields) {
    if (!decoded.containsKey(key)) {
      return rejected(HutatsuReaderDictionaryReject.missingField);
    }
  }
  final schemaVersion = decoded['schemaVersion'];
  if (schemaVersion is! int ||
      schemaVersion != hutatsuReaderDictionarySchemaVersion) {
    return rejected(
      HutatsuReaderDictionaryReject.badSchemaVersion,
    );
  }
  if (decoded['id'] != manifest.id ||
      decoded['version'] != manifest.version ||
      decoded['kind'] != HutatsuPluginKind.reader.name ||
      manifest.kind != HutatsuPluginKind.reader) {
    return rejected(
      HutatsuReaderDictionaryReject.identityMismatch,
    );
  }
  if (decoded['runtime'] != 'declarative') {
    return rejected(HutatsuReaderDictionaryReject.badRuntime);
  }
  final hooks = decoded['hooks'];
  if (hooks is! List ||
      hooks.length != 1 ||
      hooks.single !=
          HutatsuPluginCapability.dictionaryProvide.wireName ||
      !manifest.capabilities.contains(
        HutatsuPluginCapability.dictionaryProvide,
      )) {
    return rejected(HutatsuReaderDictionaryReject.badHooks);
  }
  final dictionaryRaw = decoded['dictionary'];
  if (dictionaryRaw is! Map<String, dynamic>) {
    return rejected(HutatsuReaderDictionaryReject.badLexicon);
  }
  for (final key in dictionaryRaw.keys) {
    if (!_dictionaryFields.contains(key)) {
      return rejected(HutatsuReaderDictionaryReject.unknownField);
    }
  }
  for (final key in _dictionaryFields) {
    if (!dictionaryRaw.containsKey(key)) {
      return rejected(HutatsuReaderDictionaryReject.missingField);
    }
  }
  final sourceLocale = dictionaryRaw['sourceLocale'];
  final targetLocale = dictionaryRaw['targetLocale'];
  final modeRaw = dictionaryRaw['mode'];
  final mode = modeRaw is String
      ? hutatsuReaderDictionaryModeFromWire(modeRaw)
      : null;
  // Tipe persis: double (termasuk 4.0) dan bool bukan
  // int di JSON Dart, keduanya ditolak.
  final maxDefinitions = dictionaryRaw['maxDefinitionsPerLookup'];
  if (sourceLocale is! String ||
      targetLocale is! String ||
      mode == null ||
      maxDefinitions is! int) {
    return rejected(HutatsuReaderDictionaryReject.badLexicon);
  }
  final entriesRaw = dictionaryRaw['entries'];
  if (entriesRaw is! List ||
      entriesRaw.length > hutatsuReaderDictionaryMaxEntries) {
    return rejected(HutatsuReaderDictionaryReject.badLexicon);
  }
  final entries = <HutatsuReaderDictionaryEntry>[];
  for (final entryRaw in entriesRaw) {
    if (entryRaw is! Map<String, dynamic>) {
      return rejected(HutatsuReaderDictionaryReject.badLexicon);
    }
    for (final key in entryRaw.keys) {
      if (!_lexiconEntryFields.contains(key)) {
        return rejected(
          HutatsuReaderDictionaryReject.unknownField,
        );
      }
    }
    for (final key in _lexiconEntryFields) {
      if (!entryRaw.containsKey(key)) {
        return rejected(
          HutatsuReaderDictionaryReject.missingField,
        );
      }
    }
    final term = entryRaw['term'];
    final definitionsRaw = entryRaw['definitions'];
    if (term is! String ||
        definitionsRaw is! List ||
        definitionsRaw.isEmpty ||
        definitionsRaw.length >
            hutatsuPluginReaderMaxDefinitions) {
      return rejected(HutatsuReaderDictionaryReject.badLexicon);
    }
    final definitions = <HutatsuReaderDictionaryDefinition>[];
    for (final definitionRaw in definitionsRaw) {
      if (definitionRaw is! Map<String, dynamic>) {
        return rejected(HutatsuReaderDictionaryReject.badLexicon);
      }
      for (final key in definitionRaw.keys) {
        if (!_definitionFields.contains(key)) {
          return rejected(
            HutatsuReaderDictionaryReject.unknownField,
          );
        }
      }
      if (!definitionRaw.containsKey('definition')) {
        return rejected(
          HutatsuReaderDictionaryReject.missingField,
        );
      }
      final definition = definitionRaw['definition'];
      final partOfSpeech = definitionRaw['partOfSpeech'];
      final example = definitionRaw['example'];
      if (definition is! String ||
          (partOfSpeech != null && partOfSpeech is! String) ||
          (example != null && example is! String)) {
        return rejected(HutatsuReaderDictionaryReject.badLexicon);
      }
      definitions.add(
        HutatsuReaderDictionaryDefinition(
          definition: definition,
          partOfSpeech: partOfSpeech as String?,
          example: example as String?,
        ),
      );
    }
    entries.add(
      HutatsuReaderDictionaryEntry(
        term: term,
        definitions: definitions,
      ),
    );
  }
  final lexicon = HutatsuReaderDictionaryLexicon(
    sourceLocale: sourceLocale,
    targetLocale: targetLocale,
    mode: mode,
    maxDefinitionsPerLookup: maxDefinitions,
    entries: entries,
  );
  final invalid = hutatsuReaderDictionaryLexiconValidate(lexicon);
  if (invalid != null) return rejected(invalid);
  return HutatsuReaderDictionaryResult.ok(lexicon);
}

enum HutatsuReaderDictionaryPhase { install, load }

enum HutatsuReaderDictionaryPrepareReject {
  identityNotLoaded,
  kidsProfile,
  incognito,
  notReaderKind,
  capabilityMissing,
  forbiddenCapability,
  onlineCapabilityMissing,
  entryPinMalformed,
  entryEmpty,
  entryTooLarge,
  entryInvalidBytes,
  entryPinMismatch,
  entryInvalid,
  consentBindingMissing,
  consentBindingMismatch,
  notEnabledForProfile,
  gateRejected,
}

/// Kemampuan yang tidak boleh dinyatakan manifest
/// untuk jalur kamus deklaratif: leksikon/rencana
/// online tidak butuh storage, unduhan, notifikasi,
/// atau konten chapter/halaman/subtitle lain.
/// `networkFetch` diatur terpisah per mode: wajib
/// untuk online/offlineFirst, terlarang untuk
/// offline murni.
const Set<HutatsuPluginCapability>
    hutatsuReaderDictionaryForbiddenCapabilities = {
  HutatsuPluginCapability.ownStorage,
  HutatsuPluginCapability.downloadWrite,
  HutatsuPluginCapability.notificationShow,
  HutatsuPluginCapability.chapterProvide,
  HutatsuPluginCapability.pageProvide,
  HutatsuPluginCapability.subtitleProvide,
};

/// Rencana leksikon terverifikasi yang ditafsirkan
/// host. Hanya ini yang keluar dari prepare.
class HutatsuReaderDictionaryPlan {
  const HutatsuReaderDictionaryPlan({
    required this.pluginId,
    required this.version,
    required this.entrySha256,
    required this.lexicon,
  });

  final String pluginId;
  final String version;
  final String entrySha256;
  final HutatsuReaderDictionaryLexicon lexicon;
}

class HutatsuReaderDictionaryPrepareResult {
  const HutatsuReaderDictionaryPrepareResult.ok(this.plan)
      : reject = null,
        gateDecision = null,
        entryReject = null;
  const HutatsuReaderDictionaryPrepareResult.rejected(
    this.reject, {
    this.gateDecision,
    this.entryReject,
  }) : plan = null;

  final HutatsuReaderDictionaryPlan? plan;
  final HutatsuReaderDictionaryPrepareReject? reject;
  final HutatsuPluginGateDecision? gateDecision;
  final HutatsuReaderDictionaryReject? entryReject;
  bool get isOk => plan != null;
}

/// Siapkan leksikon kamus plugin untuk fase install
/// atau load. [entrySha256] adalah pin hash entry
/// yang terikat persetujuan (dari index/manifest
/// terverifikasi, bukan dihitung dari byte yang baru
/// diunduh). [consentBinding] wajib ada dan cocok
/// manifest persis. Fase load mewajibkan
/// [enabledForProfile] true (opt-in per profil,
/// default false, fail-closed) dan mengulang seluruh
/// pemeriksaan dari byte tersimpan, termasuk gate
/// sideload penuh. Mode online/offlineFirst mewajibkan
/// `networkFetch` dinyatakan manifest (persetujuan
/// eksplisitnya ditegakkan gate fondasi); mode
/// offline menolak manifest ber-`networkFetch` agar
/// klaim offline jujur. Manifest NSFW hanya lolos
/// gate bila toggle 18+ konteks menyala.
HutatsuReaderDictionaryPrepareResult
    hutatsuPluginPrepareReaderDictionary(
  HutatsuPluginGateContext context,
  HutatsuPluginManifest manifest, {
  required HutatsuReaderDictionaryPhase phase,
  required List<int> artifactBytes,
  required List<int> entryBytes,
  required String entrySha256,
  required HutatsuPluginConsentBinding? consentBinding,
  HutatsuPluginSource source = HutatsuPluginSource.officialIndex,
  bool enabledForProfile = false,
  bool sideloadWarningAcknowledged = false,
  bool sideloadExplicitConsent = false,
  String? sideloadExpectedSha256,
}) {
  HutatsuReaderDictionaryPrepareResult rejected(
    HutatsuReaderDictionaryPrepareReject reject, {
    HutatsuPluginGateDecision? gateDecision,
    HutatsuReaderDictionaryReject? entryReject,
  }) =>
      HutatsuReaderDictionaryPrepareResult.rejected(
        reject,
        gateDecision: gateDecision,
        entryReject: entryReject,
      );

  // Konteks sebelum byte entry disentuh: profil
  // Kids/incognito/belum termuat tidak mendapat
  // bocoran isi leksikon.
  if (!context.identityLoaded) {
    return rejected(
      HutatsuReaderDictionaryPrepareReject.identityNotLoaded,
    );
  }
  if (context.isKids) {
    return rejected(
      HutatsuReaderDictionaryPrepareReject.kidsProfile,
    );
  }
  if (context.isIncognito) {
    return rejected(
      HutatsuReaderDictionaryPrepareReject.incognito,
    );
  }
  if (manifest.kind != HutatsuPluginKind.reader) {
    return rejected(
      HutatsuReaderDictionaryPrepareReject.notReaderKind,
    );
  }
  if (!manifest.capabilities.contains(
    HutatsuPluginCapability.dictionaryProvide,
  )) {
    return rejected(
      HutatsuReaderDictionaryPrepareReject.capabilityMissing,
    );
  }
  if (manifest.capabilities.any(
    hutatsuReaderDictionaryForbiddenCapabilities.contains,
  )) {
    return rejected(
      HutatsuReaderDictionaryPrepareReject.forbiddenCapability,
    );
  }
  if (consentBinding == null) {
    return rejected(
      HutatsuReaderDictionaryPrepareReject.consentBindingMissing,
    );
  }
  if (!consentBinding.matches(manifest)) {
    return rejected(
      HutatsuReaderDictionaryPrepareReject.consentBindingMismatch,
    );
  }
  if (!hutatsuPluginIsSha256(entrySha256)) {
    return rejected(
      HutatsuReaderDictionaryPrepareReject.entryPinMalformed,
    );
  }
  if (entryBytes.isEmpty) {
    return rejected(
      HutatsuReaderDictionaryPrepareReject.entryEmpty,
    );
  }
  if (entryBytes.length >
      hutatsuReaderDictionaryEntryMaxBytes) {
    return rejected(
      HutatsuReaderDictionaryPrepareReject.entryTooLarge,
    );
  }
  if (!hutatsuPluginHasValidByteValues(entryBytes)) {
    return rejected(
      HutatsuReaderDictionaryPrepareReject.entryInvalidBytes,
    );
  }
  // Hash entry terhadap pin SEBELUM entry ditafsirkan.
  if (hutatsuPluginVerifyArtifact(
        bytes: entryBytes,
        expectedSha256: entrySha256,
      ) !=
      HutatsuPluginHashVerdict.match) {
    return rejected(
      HutatsuReaderDictionaryPrepareReject.entryPinMismatch,
    );
  }
  final parsed = hutatsuPluginParseReaderDictionaryEntry(
    entryBytes,
    manifest,
  );
  if (!parsed.isOk) {
    return rejected(
      HutatsuReaderDictionaryPrepareReject.entryInvalid,
      entryReject: parsed.reject,
    );
  }
  final lexicon = parsed.lexicon!;
  final declaresNetwork = manifest.capabilities.contains(
    HutatsuPluginCapability.networkFetch,
  );
  if (lexicon.mode.mayUseOnline && !declaresNetwork) {
    return rejected(
      HutatsuReaderDictionaryPrepareReject.onlineCapabilityMissing,
    );
  }
  if (!lexicon.mode.mayUseOnline && declaresNetwork) {
    return rejected(
      HutatsuReaderDictionaryPrepareReject.forbiddenCapability,
    );
  }
  if (phase == HutatsuReaderDictionaryPhase.load &&
      !enabledForProfile) {
    return rejected(
      HutatsuReaderDictionaryPrepareReject.notEnabledForProfile,
    );
  }
  final isSideload = source == HutatsuPluginSource.manualSideload;
  final gate = hutatsuPluginGate(
    context,
    HutatsuPluginGateRequest(
      manifest: manifest,
      action: isSideload
          ? HutatsuPluginGateAction.sideload
          : phase == HutatsuReaderDictionaryPhase.install
              ? HutatsuPluginGateAction.install
              : HutatsuPluginGateAction.activate,
      source: source,
      artifactBytes: artifactBytes,
      consentBinding: consentBinding,
      sideloadWarningAcknowledged: sideloadWarningAcknowledged,
      sideloadExplicitConsent: sideloadExplicitConsent,
      sideloadExpectedSha256: sideloadExpectedSha256,
    ),
  );
  if (!gate.isAllowed) {
    return rejected(
      HutatsuReaderDictionaryPrepareReject.gateRejected,
      gateDecision: gate.decision,
    );
  }
  return HutatsuReaderDictionaryPrepareResult.ok(
    HutatsuReaderDictionaryPlan(
      pluginId: manifest.id,
      version: manifest.version,
      entrySha256: entrySha256,
      lexicon: lexicon,
    ),
  );
}

/// Batas pengguna dari pengaturan aplikasi. Plugin
/// hanya bisa memperketat nilai ini.
class HutatsuReaderDictionaryUserLimits {
  const HutatsuReaderDictionaryUserLimits({
    required this.maxDefinitionsPerLookup,
  });

  /// Definisi maksimum per lookup yang pengguna
  /// izinkan, 1..8.
  final int maxDefinitionsPerLookup;
}

enum HutatsuReaderDictionaryLookupBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  notOptedIn,
  invalidLexicon,
  textNotApproved,
  adultNotAllowed,
  invalidLocale,
  localeNotSupported,
  invalidUserLimits,
  invalidText,
  onlineNotAllowed,
  onlineNotApproved,
}

/// Status hasil lookup yang jujur: ketemu offline,
/// tidak ketemu, atau rencana online yang belum
/// diambil (definisi kosong, host yang memutuskan
/// menjalankan fetch terikat manifest).
enum HutatsuReaderDictionaryLookupStatus {
  found,
  notFound,
  onlinePlanned,
}

/// Jenis kecocokan istilah leksikon.
enum HutatsuReaderDictionaryMatchKind {
  exact,
  caseInsensitive,
  diacriticFolded,
}

/// Hasil lookup host di bawah leksikon plugin
/// terverifikasi. Immutable; hasil terblokir tidak
/// membawa istilah/definisi apa pun.
class HutatsuReaderDictionaryLookup {
  HutatsuReaderDictionaryLookup({
    required this.block,
    required this.status,
    required this.queryTerm,
    required this.matchedTerm,
    required this.matchKind,
    required List<HutatsuReaderDictionaryDefinition> definitions,
    required this.hiddenDefinitionCount,
    required this.sourceLocale,
    required this.targetLocale,
    required this.mode,
    required this.sourceKind,
  }) : definitions = List.unmodifiable(definitions);

  final HutatsuReaderDictionaryLookupBlock? block;
  final HutatsuReaderDictionaryLookupStatus? status;

  /// Istilah bersih dari pilihan pengguna (tanda
  /// baca tepi dibuang, spasi dilipat). Kosong bila
  /// terblokir sebelum teks diproses.
  final String queryTerm;

  /// Istilah leksikon yang cocok; null bila tidak
  /// ketemu/rencana online/terblokir.
  final String? matchedTerm;
  final HutatsuReaderDictionaryMatchKind? matchKind;
  final List<HutatsuReaderDictionaryDefinition> definitions;

  /// Definisi entri yang tidak ditampilkan karena
  /// cap efektif; dihitung jujur.
  final int hiddenDefinitionCount;
  final String sourceLocale;
  final String targetLocale;
  final HutatsuReaderDictionaryMode mode;

  /// Asal pilihan: chapter novel atau page manga,
  /// tanpa id/judul/posisi.
  final HutatsuPluginReaderSourceKind sourceKind;

  bool get isBlocked => block != null;

  /// Rencana ini membutuhkan fetch host; hanya true
  /// untuk status `onlinePlanned`.
  bool get requiresNetwork =>
      status == HutatsuReaderDictionaryLookupStatus.onlinePlanned;
}

/// Tanda baca tepi pilihan yang dibuang sebelum
/// lookup (pilihan dari teks bacaan sering membawa
/// tanda baca kalimat). Tanda baca di tengah istilah
/// (apostrof, tanda hubung) dipertahankan.
const Set<int> _edgePunctuation = {
  0x2e, 0x2c, 0x21, 0x3f, 0x3b, 0x3a, // . , ! ? ; :
  0x22, 0x27, 0x2018, 0x2019, 0x201c, 0x201d, // kutip
  0x28, 0x29, 0x5b, 0x5d, 0x7b, 0x7d, // kurung
  0x3c, 0x3e, 0xab, 0xbb, 0x2026, // < > « » …
  0x3002, 0xff0c, 0x3001, 0xff01, 0xff1f, // 。 ， 、 ！ ？
  0x300c, 0x300d, 0x300e, 0x300f, // 「 」 『 』
};

String _cleanSelection(String selectedText) {
  var start = 0;
  var end = selectedText.length;
  while (start < end &&
      _edgePunctuation.contains(selectedText.codeUnitAt(start))) {
    start++;
  }
  while (end > start &&
      _edgePunctuation.contains(selectedText.codeUnitAt(end - 1))) {
    end--;
  }
  return selectedText
      .substring(start, end)
      .replaceAll(RegExp(r'[ \t]+'), ' ');
}

/// Lookup kata/frasa pilihan pengguna di bawah
/// leksikon plugin terverifikasi. Deterministik,
/// tanpa network: mode online/offlineFirst yang
/// membutuhkan jaringan hanya menghasilkan rencana
/// `onlinePlanned`, tidak pernah mengambil.
///
/// [optedInForProfile] opt-in eksplisit profil aktif
/// (wajib diisi pemanggil). [textApproved] wajib
/// true, diperiksa sebelum isi teks disentuh.
/// [allowOnlineLookup] izin pengguna untuk lookup
/// online INI (default false): tanpa itu mode
/// online terblokir dan offlineFirst yang tidak
/// ketemu berstatus `notFound`. Rencana online juga
/// mewajibkan persetujuan `networkFetch` dan
/// `dictionaryProvide` masih ada di konteks terkini
/// (dicabut sesudah install = terblokir).
/// Leksikon wajib berasal dari prepare terverifikasi
/// (atau setara); perencana memvalidasi ulang
/// strukturnya tetapi tidak mengklaim provenance.
/// [locale] wajib sama persis `sourceLocale`
/// leksikon; tidak ada fallback diam. [isAdultContent]
/// hanya dilookup bila toggle 18+ menyala.
HutatsuReaderDictionaryLookup hutatsuPluginLookupReaderDictionary(
  HutatsuPluginGateContext context,
  HutatsuReaderDictionaryLexicon lexicon, {
  required bool optedInForProfile,
  required bool textApproved,
  required bool isAdultContent,
  required String locale,
  required String selectedText,
  required HutatsuPluginReaderSourceKind sourceKind,
  required HutatsuReaderDictionaryUserLimits userLimits,
  bool allowOnlineLookup = false,
}) {
  HutatsuReaderDictionaryLookup blocked(
    HutatsuReaderDictionaryLookupBlock block,
  ) =>
      HutatsuReaderDictionaryLookup(
        block: block,
        status: null,
        queryTerm: '',
        matchedTerm: null,
        matchKind: null,
        definitions: const [],
        hiddenDefinitionCount: 0,
        sourceLocale: lexicon.sourceLocale,
        targetLocale: lexicon.targetLocale,
        mode: lexicon.mode,
        sourceKind: sourceKind,
      );

  // Gate identitas/profil/opt-in sebelum teks apa pun
  // diproses: hasil blokir tidak membawa istilah.
  if (!context.identityLoaded) {
    return blocked(
      HutatsuReaderDictionaryLookupBlock.identityNotLoaded,
    );
  }
  if (context.isKids) {
    return blocked(HutatsuReaderDictionaryLookupBlock.kidsProfile);
  }
  if (context.isIncognito) {
    return blocked(HutatsuReaderDictionaryLookupBlock.incognito);
  }
  if (!optedInForProfile) {
    return blocked(HutatsuReaderDictionaryLookupBlock.notOptedIn);
  }
  if (hutatsuReaderDictionaryLexiconValidate(lexicon) != null) {
    return blocked(
      HutatsuReaderDictionaryLookupBlock.invalidLexicon,
    );
  }
  if (!textApproved) {
    return blocked(
      HutatsuReaderDictionaryLookupBlock.textNotApproved,
    );
  }
  if (isAdultContent && !context.adultToggle18) {
    return blocked(
      HutatsuReaderDictionaryLookupBlock.adultNotAllowed,
    );
  }
  if (!_isValidLocale(locale)) {
    return blocked(
      HutatsuReaderDictionaryLookupBlock.invalidLocale,
    );
  }
  if (locale != lexicon.sourceLocale) {
    return blocked(
      HutatsuReaderDictionaryLookupBlock.localeNotSupported,
    );
  }
  if (userLimits.maxDefinitionsPerLookup < 1 ||
      userLimits.maxDefinitionsPerLookup >
          hutatsuPluginReaderMaxDefinitions) {
    return blocked(
      HutatsuReaderDictionaryLookupBlock.invalidUserLimits,
    );
  }
  // Spasi/tab tepi pilihan (umum saat memilih teks
  // bacaan) dibuang dan tab dalam dilipat spasi,
  // lalu teks divalidasi ketat: pilihan
  // multi-baris/kontrol tetap ditolak, bukan dilipat
  // diam-diam. Cap dihitung dari teks mentah.
  if (selectedText.length >
      hutatsuReaderDictionaryMaxTermLength) {
    return blocked(HutatsuReaderDictionaryLookupBlock.invalidText);
  }
  final selection = selectedText
      .replaceAll('\t', ' ')
      .replaceAll(RegExp(r'^ +| +$'), '');
  if (!_isValidDictionaryText(
    selection,
    hutatsuReaderDictionaryMaxTermLength,
  )) {
    return blocked(HutatsuReaderDictionaryLookupBlock.invalidText);
  }
  final queryTerm = _cleanSelection(selection);
  if (queryTerm.isEmpty ||
      !_isValidDictionaryText(
        queryTerm,
        hutatsuReaderDictionaryMaxTermLength,
      )) {
    return blocked(HutatsuReaderDictionaryLookupBlock.invalidText);
  }

  HutatsuReaderDictionaryLookup result(
    HutatsuReaderDictionaryLookupStatus status, {
    String? matchedTerm,
    HutatsuReaderDictionaryMatchKind? matchKind,
    List<HutatsuReaderDictionaryDefinition> definitions = const [],
    int hiddenDefinitionCount = 0,
  }) =>
      HutatsuReaderDictionaryLookup(
        block: null,
        status: status,
        queryTerm: queryTerm,
        matchedTerm: matchedTerm,
        matchKind: matchKind,
        definitions: definitions,
        hiddenDefinitionCount: hiddenDefinitionCount,
        sourceLocale: lexicon.sourceLocale,
        targetLocale: lexicon.targetLocale,
        mode: lexicon.mode,
        sourceKind: sourceKind,
      );

  // Cocokkan bertingkat jujur: persis, lalu
  // normalisasi huruf besar/kecil + apostrof/hubung
  // varian, lalu lipatan diakritik.
  // Keunikan kunci di validasi leksikon menjamin
  // tiap tingkat paling banyak satu entri.
  HutatsuReaderDictionaryEntry? matched;
  HutatsuReaderDictionaryMatchKind? matchKind;
  if (lexicon.mode.hasOfflineLexicon) {
    for (final entry in lexicon.entries) {
      if (entry.term == queryTerm) {
        matched = entry;
        matchKind = HutatsuReaderDictionaryMatchKind.exact;
        break;
      }
    }
    if (matched == null) {
      final queryKey = _termKey(queryTerm);
      for (final entry in lexicon.entries) {
        if (_termKey(entry.term) == queryKey) {
          matched = entry;
          matchKind =
              HutatsuReaderDictionaryMatchKind.caseInsensitive;
          break;
        }
      }
    }
    if (matched == null) {
      final queryFolded = _termKey(queryTerm, foldDiacritics: true);
      for (final entry in lexicon.entries) {
        if (_termKey(entry.term, foldDiacritics: true) ==
            queryFolded) {
          matched = entry;
          matchKind =
              HutatsuReaderDictionaryMatchKind.diacriticFolded;
          break;
        }
      }
    }
  }
  if (matched != null) {
    // Plugin hanya memperketat batas pengguna.
    final effectiveMax =
        lexicon.maxDefinitionsPerLookup <
                userLimits.maxDefinitionsPerLookup
            ? lexicon.maxDefinitionsPerLookup
            : userLimits.maxDefinitionsPerLookup;
    final shown = matched.definitions.take(effectiveMax).toList();
    return result(
      HutatsuReaderDictionaryLookupStatus.found,
      matchedTerm: matched.term,
      matchKind: matchKind,
      definitions: shown,
      hiddenDefinitionCount:
          matched.definitions.length - shown.length,
    );
  }
  if (!lexicon.mode.mayUseOnline) {
    return result(HutatsuReaderDictionaryLookupStatus.notFound);
  }
  // Butuh online: izin per lookup + persetujuan
  // kemampuan terkini wajib, selain itu jujur
  // terblokir (online murni) atau tidak ketemu
  // offline (offlineFirst tanpa izin online).
  if (!allowOnlineLookup) {
    if (lexicon.mode == HutatsuReaderDictionaryMode.online) {
      return blocked(
        HutatsuReaderDictionaryLookupBlock.onlineNotAllowed,
      );
    }
    return result(HutatsuReaderDictionaryLookupStatus.notFound);
  }
  if (!context.approvedCapabilities.contains(
        HutatsuPluginCapability.networkFetch,
      ) ||
      !context.approvedCapabilities.contains(
        HutatsuPluginCapability.dictionaryProvide,
      )) {
    return blocked(
      HutatsuReaderDictionaryLookupBlock.onlineNotApproved,
    );
  }
  return result(HutatsuReaderDictionaryLookupStatus.onlinePlanned);
}
