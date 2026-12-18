/// Plugin reader Hutatsu di atas fondasi plugin:
/// manifest `kind=reader` dengan izin per kemampuan
/// untuk TTS, kamus, dan mode baca; kontrak data
/// minimal; dan gate pemanggilan fail-closed.
///
/// Data yang boleh menyeberang ke plugin HANYA teks
/// chapter/halaman yang disetujui eksplisit untuk satu
/// operasi ([HutatsuPluginReaderRequest.textApproved]).
/// Tidak ada field riwayat baca, profil, akun, library,
/// bookmark, progres, perangkat, atau lokasi di kontrak
/// ini: field semacam itu ditolak parser (bukan
/// diabaikan), sama seperti field tak dikenal dan field
/// kredensial tersembunyi di kedalaman mana pun. Plugin
/// tanpa kredensial/token/profil mentah — enum kemampuan
/// fondasi tidak punya akses itu, dan ketiga kemampuan
/// reader di sini sensitif sehingga wajib persetujuan
/// eksplisit per kemampuan yang terikat manifest persis
/// lewat [HutatsuPluginConsentBinding].
///
/// CAVEAT SEAM: ini kontrak + gate murni, belum ada seam
/// UI/eksekusi/fetch. Gate pemanggilan tidak memeriksa
/// ulang byte/hash artefak: seam wajib hanya memanggil
/// plugin yang sudah lolos gate pasang/aktifkan fondasi
/// dengan binding yang sama, dan memverifikasi ulang
/// bila artefak berubah.
///
/// RESPONS BELUM BOLEH TAMPIL/DIAMBIL hanya karena
/// terparse atau lolos validasi sintaksis
/// ([hutatsuPluginReaderValidateResponse] /
/// FromMap/Parse): itu tidak mengikat host URL ke
/// manifest dan tidak memeriksa konteks saat ini.
/// Sebelum menampilkan teks/definisi, memutar/mengambil
/// audio, atau membuka tautan sumber, seam WAJIB
/// memanggil [hutatsuPluginReaderValidateResponseForRequest]
/// dengan konteks + manifest + binding TERKINI —
/// fungsi itu menjalankan ulang gate pemanggilan
/// (Kids/incognito/persetujuan bisa berubah sesudah
/// request dikirim) dan hanya mengizinkan egress URL
/// ke host entry/artifact manifest yang disetujui bila
/// kemampuan networkFetch dinyatakan DAN disetujui.
/// Fetcher seam tetap wajib cek resolusi DNS/IP dan
/// membatasi port 443 sebelum mengambilnya (host
/// privat via DNS belum tertutup di lapisan tanpa
/// network ini), menolak redirect ke host/port lain
/// (redirect adalah egress baru: validasi ulang penuh
/// atau tolak), membatasi byte audio yang diunduh
/// maksimum [hutatsuPluginReaderMaxAudioBytes] secara
/// streaming (abort bila lewat, jangan percaya
/// Content-Length/durasi metadata), dan memverifikasi
/// Content-Type cocok dengan audioMimeType yang
/// dinyatakan.
///
/// TEKS RESPONS ADALAH PLAIN TEXT SAJA: segmen TTS,
/// definisi/contoh kamus, dan teks mode baca wajib
/// dirender sebagai teks polos. DILARANG menafsirkannya
/// sebagai HTML/markdown/SSML, meng-auto-link atau
/// mengambil URL/gambar/sumber daya yang tertulis di
/// dalam teks, atau membiarkan mesin TTS menafsirkan
/// markup SSML dari segmen (escape/nonaktifkan SSML).
/// URL di dalam teks bukan URL yang disetujui; hanya
/// audioUrl/sourceUrl yang lolos validasi per-request
/// di atas yang boleh diambil/dibuka, dan sourceUrl
/// hanya atas ketukan eksplisit pengguna.
library;

import 'dart:convert';

import 'hutatsu_plugin_artifact.dart';
import 'hutatsu_plugin_gate.dart';
import 'hutatsu_plugin_manifest.dart';
import 'hutatsu_plugin_strict_json.dart';
import 'hutatsu_plugin_url.dart';

/// Operasi reader yang boleh diminta host ke plugin.
/// Tiap operasi terikat tepat satu kemampuan sensitif.
enum HutatsuPluginReaderOperation { tts, dictionary, readingMode }

extension HutatsuPluginReaderOperationInfo
    on HutatsuPluginReaderOperation {
  String get wireName => name;

  /// Kemampuan manifest yang wajib dinyatakan plugin
  /// dan disetujui eksplisit untuk operasi ini.
  HutatsuPluginCapability get capability => switch (this) {
        HutatsuPluginReaderOperation.tts =>
          HutatsuPluginCapability.ttsProvide,
        HutatsuPluginReaderOperation.dictionary =>
          HutatsuPluginCapability.dictionaryProvide,
        HutatsuPluginReaderOperation.readingMode =>
          HutatsuPluginCapability.readingModeProvide,
      };

  String get labelId => switch (this) {
        HutatsuPluginReaderOperation.tts => 'Baca keras (TTS)',
        HutatsuPluginReaderOperation.dictionary => 'Kamus',
        HutatsuPluginReaderOperation.readingMode => 'Mode baca',
      };

  /// Batas panjang teks yang disetujui per operasi
  /// (satuan code unit Dart): istilah kamus pendek,
  /// potongan TTS sedang, teks mode baca satu
  /// chapter/halaman utuh terbatas.
  int get maxTextLength => switch (this) {
        HutatsuPluginReaderOperation.tts => 4000,
        HutatsuPluginReaderOperation.dictionary => 128,
        HutatsuPluginReaderOperation.readingMode => 20000,
      };
}

HutatsuPluginReaderOperation? hutatsuPluginReaderOperationFromWire(
  String wire,
) {
  for (final operation in HutatsuPluginReaderOperation.values) {
    if (operation.wireName == wire) return operation;
  }
  return null;
}

/// Kemampuan yang membuat manifest reader masuk
/// kontrak ini; minimal satu wajib dinyatakan.
const Set<HutatsuPluginCapability> hutatsuPluginReaderCapabilities = {
  HutatsuPluginCapability.ttsProvide,
  HutatsuPluginCapability.dictionaryProvide,
  HutatsuPluginCapability.readingModeProvide,
};

/// Asal teks yang disetujui. Sengaja hanya jenisnya:
/// tanpa id/judul chapter, tanpa posisi/progres, tanpa
/// apa pun yang bisa menyusun riwayat baca.
enum HutatsuPluginReaderSourceKind { chapter, page }

HutatsuPluginReaderSourceKind? hutatsuPluginReaderSourceKindFromWire(
  String wire,
) {
  for (final kind in HutatsuPluginReaderSourceKind.values) {
    if (kind.name == wire) return kind;
  }
  return null;
}

const int hutatsuPluginReaderSchemaVersion = 1;
const int hutatsuPluginReaderRequestMaxBytes = 128 * 1024;
const int hutatsuPluginReaderResponseMaxBytes = 128 * 1024;
const int hutatsuPluginReaderMaxSegments = 64;
const int hutatsuPluginReaderMaxSegmentLength = 1000;
const int hutatsuPluginReaderMaxSegmentsTotalLength = 8000;
const int hutatsuPluginReaderMaxDefinitions = 8;
const int hutatsuPluginReaderMaxDefinitionLength = 1000;
const int hutatsuPluginReaderMaxExampleLength = 500;
const int hutatsuPluginReaderMaxTermLength = 128;
const int hutatsuPluginReaderMaxTransformedLength = 20000;

/// Durasi audio absolut maksimum. Request TTS maksimum
/// 4000 karakter (±13 menit bicara wajar); 20 menit
/// memberi kelonggaran jeda tanpa membuka audio
/// berjam-jam untuk teks pendek. Validasi per-request
/// juga mengikat durasi relatif ke panjang segmen.
const int hutatsuPluginReaderMaxAudioDurationMs = 20 * 60 * 1000;

/// Cap byte unduhan audio untuk seam fetcher (streaming,
/// abort bila lewat): 20 menit suara 128 kbps ±19 MiB,
/// jadi 32 MiB cukup untuk audio sah dan menutup
/// unduhan tak terbatas dari URL yang disetujui.
const int hutatsuPluginReaderMaxAudioBytes = 32 * 1024 * 1024;

/// Cap panjang URL respons (audio/sumber), jauh di
/// bawah 4096: path/query adalah kanal egress yang
/// bisa mengkodekan teks yang disetujui, jadi total,
/// path, dan query masing-masing dibatasi ketat.
/// Audio tetap tanpa query sama sekali (peran
/// entryOrArtifact); query sumber kamus hanya untuk
/// parameter jinak pendek seperti `?kata=fajar`.
const int hutatsuPluginReaderMaxUrlLength = 512;
const int hutatsuPluginReaderMaxUrlPathLength = 256;
const int hutatsuPluginReaderMaxUrlQueryLength = 128;
const double hutatsuPluginReaderMinSpeechRate = 0.5;
const double hutatsuPluginReaderMaxSpeechRate = 2.0;

/// MIME audio TTS yang diterima; enum tertutup.
const Set<String> hutatsuPluginReaderAudioMimeTypes = {
  'audio/mpeg',
  'audio/ogg',
  'audio/wav',
};

/// Kelas kata definisi kamus; enum tertutup.
const Set<String> hutatsuPluginReaderPartsOfSpeech = {
  'noun',
  'verb',
  'adjective',
  'adverb',
  'pronoun',
  'preposition',
  'conjunction',
  'interjection',
  'other',
};

// ---------------------------------------------------------------------------
// Manifest reader
// ---------------------------------------------------------------------------

enum HutatsuPluginReaderManifestReject {
  /// Ditolak fondasi (parser/struktur); rincian di
  /// [HutatsuPluginReaderManifestResult.foundationReject].
  foundation,
  notReaderKind,
  noReaderCapability,
}

class HutatsuPluginReaderManifestResult {
  const HutatsuPluginReaderManifestResult.ok(this.manifest)
      : reject = null,
        foundationReject = null;
  const HutatsuPluginReaderManifestResult.rejected(
    this.reject, {
    this.foundationReject,
  }) : manifest = null;

  final HutatsuPluginManifest? manifest;
  final HutatsuPluginReaderManifestReject? reject;
  final HutatsuPluginManifestReject? foundationReject;
  bool get isOk => manifest != null;
}

HutatsuPluginReaderManifestResult _readerManifestCheck(
  HutatsuPluginManifest manifest,
) {
  if (manifest.kind != HutatsuPluginKind.reader) {
    return const HutatsuPluginReaderManifestResult.rejected(
      HutatsuPluginReaderManifestReject.notReaderKind,
    );
  }
  final hasReaderCapability = manifest.capabilities.any(
    hutatsuPluginReaderCapabilities.contains,
  );
  if (!hasReaderCapability) {
    return const HutatsuPluginReaderManifestResult.rejected(
      HutatsuPluginReaderManifestReject.noReaderCapability,
    );
  }
  return HutatsuPluginReaderManifestResult.ok(manifest);
}

/// Parser manifest plugin reader dari teks mentah:
/// seluruh validasi ketat fondasi (field tak dikenal,
/// kredensial tersembunyi, URL privat/blacklist,
/// duplikat kunci, batas ukuran) berlaku dulu, lalu
/// kind wajib `reader` dan minimal satu kemampuan
/// TTS/kamus/mode baca wajib dinyatakan.
HutatsuPluginReaderManifestResult hutatsuPluginParseReaderManifest(
  String raw,
) {
  final parsed = hutatsuPluginParseManifest(raw);
  final manifest = parsed.manifest;
  if (manifest == null) {
    return HutatsuPluginReaderManifestResult.rejected(
      HutatsuPluginReaderManifestReject.foundation,
      foundationReject: parsed.reject,
    );
  }
  return _readerManifestCheck(manifest);
}

/// Validasi manifest reader yang dibangun manual
/// (melewati parser): struktur fondasi diperiksa ulang,
/// lalu kind + kemampuan reader. URL/hash diperiksa
/// gate pada tahapnya sendiri.
HutatsuPluginReaderManifestResult hutatsuPluginValidateReaderManifest(
  HutatsuPluginManifest manifest,
) {
  final structureReject =
      hutatsuPluginValidateManifestStructure(manifest);
  if (structureReject != null) {
    return HutatsuPluginReaderManifestResult.rejected(
      HutatsuPluginReaderManifestReject.foundation,
      foundationReject: structureReject,
    );
  }
  return _readerManifestCheck(manifest);
}

String hutatsuPluginReaderManifestRejectMessage(
  HutatsuPluginReaderManifestResult result,
) {
  return switch (result.reject) {
    null => 'Manifest plugin reader sah.',
    HutatsuPluginReaderManifestReject.foundation =>
      result.foundationReject == null
          ? 'Manifest plugin reader tidak sah, ditolak.'
          : hutatsuPluginManifestRejectMessage(
              result.foundationReject!,
            ),
    HutatsuPluginReaderManifestReject.notReaderKind =>
      'Plugin ini bukan plugin reader, ditolak.',
    HutatsuPluginReaderManifestReject.noReaderCapability =>
      'Plugin reader wajib menyatakan kemampuan TTS, '
          'kamus, atau mode baca, ditolak.',
  };
}

// ---------------------------------------------------------------------------
// Pemeriksaan bersama: field terlarang + teks
// ---------------------------------------------------------------------------

/// Nama field data pribadi/riwayat yang tidak pernah
/// boleh menyeberang ke plugin reader, di kedalaman
/// mana pun. Dicek per token (pemisah + camelCase) dan
/// bentuk gabungan ternormalisasi, pola yang sama
/// dengan pemeriksaan kredensial fondasi; field sah
/// kontrak ini tidak mengandung unsur-unsur ini.
const Set<String> _forbiddenDataTokens = {
  'history',
  'profile',
  'account',
  'email',
  'library',
  'bookmark',
  'bookmarks',
  'progress',
  'device',
  'location',
  'contact',
  'contacts',
  'phone',
  'user',
  'username',
  'userid',
  'birthdate',
  'dob',
  'histories',
  'profiles',
  'accounts',
  'libraries',
  'devices',
  'locations',
  'emails',
  'users',
};

const List<String> _forbiddenDataNeedles = [
  'history',
  'profile',
  'account',
  'bookmark',
  'library',
  'birthdate',
  'username',
  'userid',
];

bool _isForbiddenDataName(String name) {
  final tokens = name
      .replaceAllMapped(
        RegExp(r'([a-z0-9])([A-Z])'),
        (match) => '${match.group(1)} ${match.group(2)}',
      )
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((token) => token.isNotEmpty);
  if (tokens.any(_forbiddenDataTokens.contains)) return true;
  final normalized =
      name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  return _forbiddenDataNeedles.any(normalized.contains);
}

/// Batas struktur map publik FromMap: kontrak sah
/// paling dalam 3 tingkat (objek > list > objek
/// segmen/definisi) dan di bawah 200 node. Batas ini
/// jauh di atas kontrak sah, tetapi menutup map/list
/// siklik atau bersarang sangat dalam yang membuat
/// pemindaian rekursif crash stack overflow, dan
/// struktur raksasa yang dipindai tanpa henti.
const int _maxMapDepth = 16;
const int _maxMapNodes = 1024;

enum _MapScanReject { credentialField, forbiddenDataField, cyclicOrTooDeep }

/// Pindai kunci kredensial + data terlarang di seluruh
/// struktur secara ITERATIF dengan stack eksplisit,
/// himpunan identitas container leluhur di jalur saat
/// ini (siklus tertangkap; sub-struktur yang dipakai
/// bersama di cabang lain/DAG tetap sah), dan cap
/// kedalaman + jumlah node yang dihitung per kunjungan
/// (DAG berlipat pun berhenti di cap). Null berarti
/// bersih. Urutan hasil sama seperti sebelumnya:
/// kredensial didahulukan atas data terlarang bila
/// keduanya ada; struktur siklik/terlalu
/// dalam/raksasa ditolak fail-closed walau belum tentu
/// memuat keduanya.
_MapScanReject? _scanMapFields(Map<String, dynamic> root) {
  var foundCredential = false;
  var foundForbidden = false;
  var nodes = 0;
  final ancestors = Set<Object>.identity();
  // (nilai, kedalaman, penanda keluar container)
  final stack = <(Object?, int, bool)>[(root, 0, false)];
  while (stack.isNotEmpty) {
    final (value, depth, isExit) = stack.removeLast();
    if (isExit) {
      ancestors.remove(value);
      continue;
    }
    if (value is Map) {
      if (depth > _maxMapDepth || !ancestors.add(value)) {
        return _MapScanReject.cyclicOrTooDeep;
      }
      nodes += value.length;
      if (nodes > _maxMapNodes) {
        return _MapScanReject.cyclicOrTooDeep;
      }
      stack.add((value, depth, true));
      for (final entry in value.entries) {
        final key = entry.key;
        if (key is String) {
          if (hutatsuPluginIsCredentialName(key)) {
            foundCredential = true;
          }
          if (_isForbiddenDataName(key)) foundForbidden = true;
        }
        stack.add((entry.value, depth + 1, false));
      }
    } else if (value is List) {
      if (depth > _maxMapDepth || !ancestors.add(value)) {
        return _MapScanReject.cyclicOrTooDeep;
      }
      nodes += value.length;
      if (nodes > _maxMapNodes) {
        return _MapScanReject.cyclicOrTooDeep;
      }
      stack.add((value, depth, true));
      for (final entry in value) {
        stack.add((entry, depth + 1, false));
      }
    }
  }
  if (foundCredential) return _MapScanReject.credentialField;
  if (foundForbidden) return _MapScanReject.forbiddenDataField;
  return null;
}

/// Teks konten (chapter/halaman/respons plugin):
/// wajib non-kosong sesudah trim dan di bawah batas,
/// tanpa kontrol selain tab/baris baru, dan tanpa
/// karakter format/kontrol tak terlihat yang bisa
/// menyamarkan tampilan atau menyembunyikan teks
/// (kanal steganografi): SELURUH kategori Cf Unicode
/// ditolak kecuali tiga yang sah di bawah — termasuk
/// LRM/RLM (U+200E/U+200F), Mongolian vowel separator
/// (U+180E), bidi override/embedding/isolate, Arabic
/// format sign, shorthand/musical/Egyptian format
/// control, dan karakter tag — ditambah blank/filler
/// tak terlihat (braille blank U+2800, Hangul filler),
/// variation selector selain VS15/VS16 (termasuk
/// VS-supplement U+E0100..U+E01EF dan Mongolian FVS),
/// combining grapheme joiner, Khmer inherent vowel
/// tak terlihat, object replacement, noncharacter, dan
/// surrogate tunggal. Yang TETAP boleh karena sah di
/// teks chapter nyata: ZWJ/ZWNJ/ZWSP (emoji gabungan,
/// skrip Arab/Indic, pemisah kata), VS15/VS16
/// (presentasi teks/emoji), dan soft hyphen.
bool _isValidReaderText(
  String value,
  int maxLength, {
  bool singleLine = false,
  bool exactTrim = false,
}) {
  if (value.isEmpty || value.length > maxLength) return false;
  if (value.trim().isEmpty) return false;
  if (exactTrim && value.trim() != value) return false;
  for (final rune in value.runes) {
    if (singleLine && (rune == 0x0a || rune == 0x0d || rune == 0x09)) {
      return false;
    }
    if (rune < 0x20 && rune != 0x09 && rune != 0x0a && rune != 0x0d) {
      return false;
    }
    if ((rune >= 0x7f && rune <= 0x9f) ||
        rune == 0x034f ||
        // Kategori Cf selain soft hyphen (U+00AD) dan
        // ZWSP/ZWNJ/ZWJ (U+200B..U+200D) yang sah:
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
        // Blank/filler tak terlihat bukan Cf:
        rune == 0x115f ||
        rune == 0x1160 ||
        (rune >= 0x17b4 && rune <= 0x17b5) ||
        rune == 0x2028 ||
        rune == 0x2029 ||
        rune == 0x2800 ||
        rune == 0x3164 ||
        // Variation selector selain VS15/VS16 sah:
        (rune >= 0xfe00 && rune <= 0xfe0d) ||
        rune == 0xffa0 ||
        rune == 0xfffc ||
        (rune >= 0xe0100 && rune <= 0xe01ef) ||
        // Noncharacter (termasuk akhir tiap plane):
        (rune >= 0xfdd0 && rune <= 0xfdef) ||
        (rune & 0xfffe) == 0xfffe ||
        (rune >= 0xd800 && rune <= 0xdfff)) {
      return false;
    }
  }
  return true;
}

/// Locale BCP 47 sederhana dan ketat: bahasa 2-3 huruf
/// kecil, skrip opsional Titlecase, wilayah opsional
/// 2 huruf besar/3 digit. Tanpa ekstensi/private-use
/// yang bisa menyelundupkan data.
final RegExp _localePattern = RegExp(
  r'^[a-z]{2,3}(-[A-Z][a-z]{3})?(-([A-Z]{2}|[0-9]{3}))?$',
);

bool _isValidLocale(String locale) =>
    locale.length <= 35 && _localePattern.hasMatch(locale);

/// Dekode JSON objek ketat pola fondasi: batas byte,
/// kunci duplikat dari teks mentah (termasuk ejaan
/// escape), lalu jsonDecode. Null + reject diisi
/// pemanggil lewat [onReject] tidak dipakai; fungsi
/// ini mengembalikan (map, scanReject) sederhana.
(Map<String, dynamic>?, _JsonObjectReject?) _decodeStrictObject(
  String raw,
  int maxBytes,
) {
  if (raw.length > maxBytes || utf8.encode(raw).length > maxBytes) {
    return (null, _JsonObjectReject.tooLarge);
  }
  final keyScan = hutatsuPluginScanJsonKeys(raw);
  if (keyScan == HutatsuPluginJsonKeyScan.duplicate) {
    return (null, _JsonObjectReject.duplicateKey);
  }
  if (keyScan == HutatsuPluginJsonKeyScan.malformed) {
    return (null, _JsonObjectReject.notJsonObject);
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return (null, _JsonObjectReject.notJsonObject);
  }
  if (decoded is! Map<String, dynamic>) {
    return (null, _JsonObjectReject.notJsonObject);
  }
  return (decoded, null);
}

enum _JsonObjectReject { tooLarge, duplicateKey, notJsonObject }

// ---------------------------------------------------------------------------
// Request: host -> plugin, hanya teks yang disetujui
// ---------------------------------------------------------------------------

enum HutatsuPluginReaderRequestReject {
  tooLarge,
  notJsonObject,
  duplicateKey,
  cyclicOrTooDeep,
  credentialField,
  forbiddenDataField,
  unknownField,
  missingField,
  badSchemaVersion,
  badOperation,
  fieldNotForOperation,
  textNotApproved,
  badText,
  badLocale,
  badSourceKind,
  badSpeechRate,
}

/// Satu permintaan ke plugin reader. Kontrak minimal:
/// operasi, teks chapter/halaman yang disetujui
/// eksplisit untuk operasi ini, locale, dan jenis asal
/// teks. Tidak ada riwayat/profil/akun/id chapter/
/// progres di sini, dan parser menolak field semacam
/// itu bila diselundupkan.
class HutatsuPluginReaderRequest {
  const HutatsuPluginReaderRequest({
    required this.schemaVersion,
    required this.operation,
    required this.text,
    required this.locale,
    required this.sourceKind,
    required this.textApproved,
    this.speechRate,
  });

  final int schemaVersion;
  final HutatsuPluginReaderOperation operation;

  /// Teks chapter/halaman yang disetujui saja.
  final String text;
  final String locale;
  final HutatsuPluginReaderSourceKind sourceKind;

  /// Persetujuan eksplisit pengguna atas teks ini untuk
  /// operasi ini; wajib true, ketiadaan/false ditolak.
  final bool textApproved;

  /// Hanya operasi TTS; 0.5..2.0.
  final double? speechRate;
}

class HutatsuPluginReaderRequestResult {
  const HutatsuPluginReaderRequestResult.ok(this.request)
      : reject = null;
  const HutatsuPluginReaderRequestResult.rejected(this.reject)
      : request = null;

  final HutatsuPluginReaderRequest? request;
  final HutatsuPluginReaderRequestReject? reject;
  bool get isOk => request != null;
}

const Set<String> _requestFields = {
  'schemaVersion',
  'operation',
  'text',
  'locale',
  'sourceKind',
  'textApproved',
  'speechRate',
};

const Set<String> _requestRequiredFields = {
  'schemaVersion',
  'operation',
  'text',
  'locale',
  'sourceKind',
  'textApproved',
};

/// Validasi request yang dibangun manual; null lolos.
/// Persetujuan teks diperiksa sebelum isi teks, supaya
/// teks yang belum disetujui tidak diproses sama sekali.
HutatsuPluginReaderRequestReject? hutatsuPluginReaderValidateRequest(
  HutatsuPluginReaderRequest request,
) {
  if (request.schemaVersion != hutatsuPluginReaderSchemaVersion) {
    return HutatsuPluginReaderRequestReject.badSchemaVersion;
  }
  if (!request.textApproved) {
    return HutatsuPluginReaderRequestReject.textNotApproved;
  }
  final operation = request.operation;
  if (request.speechRate != null &&
      operation != HutatsuPluginReaderOperation.tts) {
    return HutatsuPluginReaderRequestReject.fieldNotForOperation;
  }
  final rate = request.speechRate;
  if (rate != null &&
      (!rate.isFinite ||
          rate < hutatsuPluginReaderMinSpeechRate ||
          rate > hutatsuPluginReaderMaxSpeechRate)) {
    return HutatsuPluginReaderRequestReject.badSpeechRate;
  }
  if (!_isValidReaderText(
    request.text,
    operation.maxTextLength,
    singleLine: operation == HutatsuPluginReaderOperation.dictionary,
    exactTrim: operation == HutatsuPluginReaderOperation.dictionary,
  )) {
    return HutatsuPluginReaderRequestReject.badText;
  }
  if (!_isValidLocale(request.locale)) {
    return HutatsuPluginReaderRequestReject.badLocale;
  }
  return null;
}

HutatsuPluginReaderRequestResult hutatsuPluginReaderRequestFromMap(
  Map<String, dynamic> map,
) {
  HutatsuPluginReaderRequestResult rejected(
    HutatsuPluginReaderRequestReject reject,
  ) =>
      HutatsuPluginReaderRequestResult.rejected(reject);

  final scanReject = _scanMapFields(map);
  if (scanReject != null) {
    return rejected(switch (scanReject) {
      _MapScanReject.cyclicOrTooDeep =>
        HutatsuPluginReaderRequestReject.cyclicOrTooDeep,
      _MapScanReject.credentialField =>
        HutatsuPluginReaderRequestReject.credentialField,
      _MapScanReject.forbiddenDataField =>
        HutatsuPluginReaderRequestReject.forbiddenDataField,
    });
  }
  for (final key in map.keys) {
    if (!_requestFields.contains(key)) {
      return rejected(HutatsuPluginReaderRequestReject.unknownField);
    }
  }
  for (final key in _requestRequiredFields) {
    if (!map.containsKey(key)) {
      return rejected(HutatsuPluginReaderRequestReject.missingField);
    }
  }
  final schemaVersion = map['schemaVersion'];
  if (schemaVersion is! int ||
      schemaVersion != hutatsuPluginReaderSchemaVersion) {
    return rejected(
      HutatsuPluginReaderRequestReject.badSchemaVersion,
    );
  }
  final operationRaw = map['operation'];
  final operation = operationRaw is String
      ? hutatsuPluginReaderOperationFromWire(operationRaw)
      : null;
  if (operation == null) {
    return rejected(HutatsuPluginReaderRequestReject.badOperation);
  }
  if (map.containsKey('speechRate') &&
      operation != HutatsuPluginReaderOperation.tts) {
    return rejected(
      HutatsuPluginReaderRequestReject.fieldNotForOperation,
    );
  }
  // Persetujuan sebelum isi: teks belum disetujui
  // ditolak tanpa memeriksa isinya.
  if (map['textApproved'] != true) {
    return rejected(HutatsuPluginReaderRequestReject.textNotApproved);
  }
  final text = map['text'];
  if (text is! String ||
      !_isValidReaderText(
        text,
        operation.maxTextLength,
        singleLine:
            operation == HutatsuPluginReaderOperation.dictionary,
        exactTrim:
            operation == HutatsuPluginReaderOperation.dictionary,
      )) {
    return rejected(HutatsuPluginReaderRequestReject.badText);
  }
  final locale = map['locale'];
  if (locale is! String || !_isValidLocale(locale)) {
    return rejected(HutatsuPluginReaderRequestReject.badLocale);
  }
  final sourceKindRaw = map['sourceKind'];
  final sourceKind = sourceKindRaw is String
      ? hutatsuPluginReaderSourceKindFromWire(sourceKindRaw)
      : null;
  if (sourceKind == null) {
    return rejected(HutatsuPluginReaderRequestReject.badSourceKind);
  }
  double? speechRate;
  if (map.containsKey('speechRate')) {
    final rateRaw = map['speechRate'];
    if (rateRaw is! num || !rateRaw.isFinite) {
      return rejected(HutatsuPluginReaderRequestReject.badSpeechRate);
    }
    speechRate = rateRaw.toDouble();
    if (speechRate < hutatsuPluginReaderMinSpeechRate ||
        speechRate > hutatsuPluginReaderMaxSpeechRate) {
      return rejected(HutatsuPluginReaderRequestReject.badSpeechRate);
    }
  }
  return HutatsuPluginReaderRequestResult.ok(
    HutatsuPluginReaderRequest(
      schemaVersion: schemaVersion,
      operation: operation,
      text: text,
      locale: locale,
      sourceKind: sourceKind,
      textApproved: true,
      speechRate: speechRate,
    ),
  );
}

HutatsuPluginReaderRequestResult hutatsuPluginParseReaderRequest(
  String raw,
) {
  final (map, reject) = _decodeStrictObject(
    raw,
    hutatsuPluginReaderRequestMaxBytes,
  );
  if (map == null) {
    return HutatsuPluginReaderRequestResult.rejected(switch (reject!) {
      _JsonObjectReject.tooLarge =>
        HutatsuPluginReaderRequestReject.tooLarge,
      _JsonObjectReject.duplicateKey =>
        HutatsuPluginReaderRequestReject.duplicateKey,
      _JsonObjectReject.notJsonObject =>
        HutatsuPluginReaderRequestReject.notJsonObject,
    });
  }
  return hutatsuPluginReaderRequestFromMap(map);
}

String hutatsuPluginReaderRequestRejectMessage(
  HutatsuPluginReaderRequestReject reject,
) {
  return switch (reject) {
    HutatsuPluginReaderRequestReject.tooLarge =>
      'Permintaan plugin reader terlalu besar, ditolak.',
    HutatsuPluginReaderRequestReject.notJsonObject =>
      'Permintaan plugin reader bukan objek JSON yang sah, ditolak.',
    HutatsuPluginReaderRequestReject.duplicateKey =>
      'Permintaan plugin reader memuat kunci duplikat, ditolak.',
    HutatsuPluginReaderRequestReject.cyclicOrTooDeep =>
      'Struktur permintaan plugin reader siklik, terlalu '
          'dalam, atau terlalu besar, ditolak.',
    HutatsuPluginReaderRequestReject.credentialField =>
      'Plugin reader tidak boleh membawa field kredensial, ditolak.',
    HutatsuPluginReaderRequestReject.forbiddenDataField =>
      'Plugin reader tidak boleh menerima riwayat, profil, '
          'atau data pribadi, ditolak.',
    HutatsuPluginReaderRequestReject.unknownField =>
      'Permintaan plugin reader memuat field tak dikenal, ditolak.',
    HutatsuPluginReaderRequestReject.missingField =>
      'Permintaan plugin reader kekurangan field wajib, ditolak.',
    HutatsuPluginReaderRequestReject.badSchemaVersion =>
      'Versi skema permintaan plugin reader tidak didukung, ditolak.',
    HutatsuPluginReaderRequestReject.badOperation =>
      'Operasi plugin reader tidak dikenal, ditolak.',
    HutatsuPluginReaderRequestReject.fieldNotForOperation =>
      'Field permintaan tidak cocok dengan operasinya, ditolak.',
    HutatsuPluginReaderRequestReject.textNotApproved =>
      'Teks belum disetujui untuk plugin reader, ditolak.',
    HutatsuPluginReaderRequestReject.badText =>
      'Teks untuk plugin reader tidak sah, ditolak.',
    HutatsuPluginReaderRequestReject.badLocale =>
      'Locale plugin reader tidak sah, ditolak.',
    HutatsuPluginReaderRequestReject.badSourceKind =>
      'Asal teks plugin reader tidak dikenal, ditolak.',
    HutatsuPluginReaderRequestReject.badSpeechRate =>
      'Kecepatan bicara TTS di luar rentang, ditolak.',
  };
}

// ---------------------------------------------------------------------------
// Response: plugin -> host, ketat per operasi
// ---------------------------------------------------------------------------

enum HutatsuPluginReaderResponseReject {
  tooLarge,
  notJsonObject,
  duplicateKey,
  cyclicOrTooDeep,
  credentialField,
  forbiddenDataField,
  unknownField,
  missingField,
  badSchemaVersion,
  badOperation,
  fieldNotForOperation,
  badSegments,
  badAudioUrl,
  privateHost,
  blacklistedHost,
  inconsistentAudioField,
  badAudioMimeType,
  badAudioDuration,
  badTerm,
  badDefinitions,
  badSourceUrl,
  badTransformedText,
  invalidRequest,
  operationMismatch,
  termMismatch,

  /// Gate pemanggilan ulang (konteks/manifest/binding
  /// terkini) tidak mengizinkan; rincian di hasil
  /// validasi per-request.
  gateNotAllowed,

  /// Host audioUrl/sourceUrl bukan host entry/artifact
  /// manifest yang disetujui persis.
  egressHostNotApproved,

  /// URL respons ada tetapi kemampuan networkFetch
  /// tidak dinyatakan manifest dan/atau tidak
  /// disetujui eksplisit.
  networkFetchNotApproved,
}

class HutatsuPluginReaderSegment {
  const HutatsuPluginReaderSegment({required this.text});
  final String text;
}

class HutatsuPluginReaderDefinition {
  const HutatsuPluginReaderDefinition({
    required this.definition,
    this.partOfSpeech,
    this.example,
  });
  final String definition;
  final String? partOfSpeech;
  final String? example;
}

/// Respons plugin reader, tepat satu bentuk per
/// operasi: TTS = segmen teks (+ audio HTTPS opsional),
/// kamus = istilah + definisi (+ sumber HTTPS
/// opsional), mode baca = teks hasil. Field operasi
/// lain ditolak, bukan diabaikan.
class HutatsuPluginReaderResponse {
  HutatsuPluginReaderResponse({
    required this.schemaVersion,
    required this.operation,
    List<HutatsuPluginReaderSegment> segments = const [],
    this.audioUrl,
    this.audioMimeType,
    this.audioDurationMs,
    this.term,
    List<HutatsuPluginReaderDefinition> definitions = const [],
    this.sourceUrl,
    this.transformedText,
  })  : segments = List.unmodifiable(segments),
        definitions = List.unmodifiable(definitions);

  final int schemaVersion;
  final HutatsuPluginReaderOperation operation;
  final List<HutatsuPluginReaderSegment> segments;

  /// URL audio TTS: HTTPS kanonik publik, tanpa query,
  /// bukan privat/blacklist (peran entry fondasi),
  /// port 443 saja, panjang total/path dibatasi ketat.
  /// BELUM izin mengambil: host wajib terikat ke
  /// entry/artifact manifest + networkFetch disetujui
  /// di validasi per-request.
  final String? audioUrl;
  final String? audioMimeType;
  final int? audioDurationMs;
  final String? term;
  final List<HutatsuPluginReaderDefinition> definitions;

  /// URL sumber kamus: HTTPS kanonik publik, query
  /// non-kredensial pendek boleh (peran homepage
  /// fondasi), port 443 saja, panjang total/path/query
  /// dibatasi ketat. BELUM izin membuka: host wajib
  /// terikat ke entry/artifact manifest + networkFetch
  /// disetujui di validasi per-request.
  final String? sourceUrl;
  final String? transformedText;
}

class HutatsuPluginReaderResponseResult {
  const HutatsuPluginReaderResponseResult.ok(this.response)
      : reject = null;
  const HutatsuPluginReaderResponseResult.rejected(this.reject)
      : response = null;

  final HutatsuPluginReaderResponse? response;
  final HutatsuPluginReaderResponseReject? reject;
  bool get isOk => response != null;
}

const Set<String> _responseFields = {
  'schemaVersion',
  'operation',
  'segments',
  'audioUrl',
  'audioMimeType',
  'audioDurationMs',
  'term',
  'definitions',
  'sourceUrl',
  'transformedText',
};

Set<String> _responseFieldsFor(
  HutatsuPluginReaderOperation operation,
) =>
    switch (operation) {
      HutatsuPluginReaderOperation.tts => const {
          'schemaVersion',
          'operation',
          'segments',
          'audioUrl',
          'audioMimeType',
          'audioDurationMs',
        },
      HutatsuPluginReaderOperation.dictionary => const {
          'schemaVersion',
          'operation',
          'term',
          'definitions',
          'sourceUrl',
        },
      HutatsuPluginReaderOperation.readingMode => const {
          'schemaVersion',
          'operation',
          'transformedText',
        },
    };

HutatsuPluginReaderResponseReject? _urlResponseReject(
  String raw, {
  required HutatsuPluginUrlRole role,
  required HutatsuPluginReaderResponseReject badUrl,
  required bool requireCanonical,
}) {
  // Path/query URL adalah kanal egress pengkode teks:
  // batasi jauh di bawah 4096 sebelum klasifikasi lain,
  // dan port selain 443 tidak pernah sah untuk URL
  // respons (bentuk kanonik membuang :443, jadi port
  // eksplisit apa pun yang tersisa adalah port lain).
  if (raw.length > hutatsuPluginReaderMaxUrlLength) return badUrl;
  final parsed = Uri.tryParse(raw.trim());
  if (parsed != null &&
      (parsed.path.length > hutatsuPluginReaderMaxUrlPathLength ||
          parsed.query.length >
              hutatsuPluginReaderMaxUrlQueryLength ||
          (parsed.hasPort && parsed.port != 443))) {
    return badUrl;
  }
  final urlClass = hutatsuPluginClassifyUrl(raw, role: role);
  switch (urlClass) {
    case HutatsuPluginUrlClass.ok:
      break;
    case HutatsuPluginUrlClass.nonHttpsOrUserinfo:
      return badUrl;
    case HutatsuPluginUrlClass.privateOrInvalidHost:
      return HutatsuPluginReaderResponseReject.privateHost;
    case HutatsuPluginUrlClass.blacklistedHost:
      return HutatsuPluginReaderResponseReject.blacklistedHost;
  }
  // Respons manual wajib URL kanonik persis seperti
  // hasil parser, pola gate fondasi.
  if (requireCanonical &&
      hutatsuPluginCanonicalHttpsUrl(raw, role: role) != raw) {
    return badUrl;
  }
  return null;
}

/// Validasi SINTAKSIS respons yang dibangun manual;
/// null lolos. Ini BUKAN izin tampil/ambil/buka:
/// host URL belum terikat manifest, networkFetch
/// belum diperiksa, konteks belum di-gate ulang.
/// Seam wajib memakai
/// [hutatsuPluginReaderValidateResponseForRequest].
HutatsuPluginReaderResponseReject? hutatsuPluginReaderValidateResponse(
  HutatsuPluginReaderResponse response,
) {
  if (response.schemaVersion != hutatsuPluginReaderSchemaVersion) {
    return HutatsuPluginReaderResponseReject.badSchemaVersion;
  }
  switch (response.operation) {
    case HutatsuPluginReaderOperation.tts:
      if (response.term != null ||
          response.definitions.isNotEmpty ||
          response.sourceUrl != null ||
          response.transformedText != null) {
        return HutatsuPluginReaderResponseReject.fieldNotForOperation;
      }
      final segmentReject = _validateSegments(response.segments);
      if (segmentReject != null) return segmentReject;
      if (response.audioUrl == null &&
          (response.audioMimeType != null ||
              response.audioDurationMs != null)) {
        return HutatsuPluginReaderResponseReject.inconsistentAudioField;
      }
      if (response.audioUrl != null) {
        final urlReject = _urlResponseReject(
          response.audioUrl!,
          role: HutatsuPluginUrlRole.entryOrArtifact,
          badUrl: HutatsuPluginReaderResponseReject.badAudioUrl,
          requireCanonical: true,
        );
        if (urlReject != null) return urlReject;
        if (response.audioMimeType == null) {
          return HutatsuPluginReaderResponseReject
              .inconsistentAudioField;
        }
        if (!hutatsuPluginReaderAudioMimeTypes
            .contains(response.audioMimeType)) {
          return HutatsuPluginReaderResponseReject.badAudioMimeType;
        }
        final duration = response.audioDurationMs;
        if (duration != null &&
            (duration < 1 ||
                duration > hutatsuPluginReaderMaxAudioDurationMs)) {
          return HutatsuPluginReaderResponseReject.badAudioDuration;
        }
      }
      return null;
    case HutatsuPluginReaderOperation.dictionary:
      if (response.segments.isNotEmpty ||
          response.audioUrl != null ||
          response.audioMimeType != null ||
          response.audioDurationMs != null ||
          response.transformedText != null) {
        return HutatsuPluginReaderResponseReject.fieldNotForOperation;
      }
      final term = response.term;
      if (term == null ||
          !_isValidReaderText(
            term,
            hutatsuPluginReaderMaxTermLength,
            singleLine: true,
            exactTrim: true,
          )) {
        return HutatsuPluginReaderResponseReject.badTerm;
      }
      final definitionReject =
          _validateDefinitions(response.definitions);
      if (definitionReject != null) return definitionReject;
      if (response.sourceUrl != null) {
        return _urlResponseReject(
          response.sourceUrl!,
          role: HutatsuPluginUrlRole.homepage,
          badUrl: HutatsuPluginReaderResponseReject.badSourceUrl,
          requireCanonical: true,
        );
      }
      return null;
    case HutatsuPluginReaderOperation.readingMode:
      if (response.segments.isNotEmpty ||
          response.audioUrl != null ||
          response.audioMimeType != null ||
          response.audioDurationMs != null ||
          response.term != null ||
          response.definitions.isNotEmpty ||
          response.sourceUrl != null) {
        return HutatsuPluginReaderResponseReject.fieldNotForOperation;
      }
      final transformed = response.transformedText;
      if (transformed == null ||
          !_isValidReaderText(
            transformed,
            hutatsuPluginReaderMaxTransformedLength,
          )) {
        return HutatsuPluginReaderResponseReject.badTransformedText;
      }
      return null;
  }
}

HutatsuPluginReaderResponseReject? _validateSegments(
  List<HutatsuPluginReaderSegment> segments,
) {
  if (segments.isEmpty ||
      segments.length > hutatsuPluginReaderMaxSegments) {
    return HutatsuPluginReaderResponseReject.badSegments;
  }
  var total = 0;
  for (final segment in segments) {
    if (!_isValidReaderText(
      segment.text,
      hutatsuPluginReaderMaxSegmentLength,
    )) {
      return HutatsuPluginReaderResponseReject.badSegments;
    }
    total += segment.text.length;
    if (total > hutatsuPluginReaderMaxSegmentsTotalLength) {
      return HutatsuPluginReaderResponseReject.badSegments;
    }
  }
  return null;
}

HutatsuPluginReaderResponseReject? _validateDefinitions(
  List<HutatsuPluginReaderDefinition> definitions,
) {
  if (definitions.isEmpty ||
      definitions.length > hutatsuPluginReaderMaxDefinitions) {
    return HutatsuPluginReaderResponseReject.badDefinitions;
  }
  for (final entry in definitions) {
    if (!_isValidReaderText(
      entry.definition,
      hutatsuPluginReaderMaxDefinitionLength,
      singleLine: true,
    )) {
      return HutatsuPluginReaderResponseReject.badDefinitions;
    }
    final partOfSpeech = entry.partOfSpeech;
    if (partOfSpeech != null &&
        !hutatsuPluginReaderPartsOfSpeech.contains(partOfSpeech)) {
      return HutatsuPluginReaderResponseReject.badDefinitions;
    }
    final example = entry.example;
    if (example != null &&
        !_isValidReaderText(
          example,
          hutatsuPluginReaderMaxExampleLength,
          singleLine: true,
        )) {
      return HutatsuPluginReaderResponseReject.badDefinitions;
    }
  }
  return null;
}

HutatsuPluginReaderResponseResult hutatsuPluginReaderResponseFromMap(
  Map<String, dynamic> map,
) {
  HutatsuPluginReaderResponseResult rejected(
    HutatsuPluginReaderResponseReject reject,
  ) =>
      HutatsuPluginReaderResponseResult.rejected(reject);

  final scanReject = _scanMapFields(map);
  if (scanReject != null) {
    return rejected(switch (scanReject) {
      _MapScanReject.cyclicOrTooDeep =>
        HutatsuPluginReaderResponseReject.cyclicOrTooDeep,
      _MapScanReject.credentialField =>
        HutatsuPluginReaderResponseReject.credentialField,
      _MapScanReject.forbiddenDataField =>
        HutatsuPluginReaderResponseReject.forbiddenDataField,
    });
  }
  for (final key in map.keys) {
    if (!_responseFields.contains(key)) {
      return rejected(HutatsuPluginReaderResponseReject.unknownField);
    }
  }
  if (!map.containsKey('schemaVersion') ||
      !map.containsKey('operation')) {
    return rejected(HutatsuPluginReaderResponseReject.missingField);
  }
  final schemaVersion = map['schemaVersion'];
  if (schemaVersion is! int ||
      schemaVersion != hutatsuPluginReaderSchemaVersion) {
    return rejected(
      HutatsuPluginReaderResponseReject.badSchemaVersion,
    );
  }
  final operationRaw = map['operation'];
  final operation = operationRaw is String
      ? hutatsuPluginReaderOperationFromWire(operationRaw)
      : null;
  if (operation == null) {
    return rejected(HutatsuPluginReaderResponseReject.badOperation);
  }
  final allowedFields = _responseFieldsFor(operation);
  for (final key in map.keys) {
    if (!allowedFields.contains(key)) {
      return rejected(
        HutatsuPluginReaderResponseReject.fieldNotForOperation,
      );
    }
  }

  switch (operation) {
    case HutatsuPluginReaderOperation.tts:
      if (!map.containsKey('segments')) {
        return rejected(
          HutatsuPluginReaderResponseReject.missingField,
        );
      }
      final segmentsRaw = map['segments'];
      if (segmentsRaw is! List) {
        return rejected(
          HutatsuPluginReaderResponseReject.badSegments,
        );
      }
      // Batas jumlah/total diperiksa SEBELUM membangun
      // list hasil: list raksasa ditolak dari panjangnya
      // saja, tanpa iterasi/membangun salinan raksasa.
      if (segmentsRaw.isEmpty ||
          segmentsRaw.length > hutatsuPluginReaderMaxSegments) {
        return rejected(
          HutatsuPluginReaderResponseReject.badSegments,
        );
      }
      final segments = <HutatsuPluginReaderSegment>[];
      var segmentsTotalLength = 0;
      for (final entry in segmentsRaw) {
        if (entry is! Map<String, dynamic>) {
          return rejected(
            HutatsuPluginReaderResponseReject.badSegments,
          );
        }
        for (final key in entry.keys) {
          if (key != 'text') {
            return rejected(
              HutatsuPluginReaderResponseReject.unknownField,
            );
          }
        }
        final text = entry['text'];
        if (text is! String ||
            text.length > hutatsuPluginReaderMaxSegmentLength) {
          return rejected(
            HutatsuPluginReaderResponseReject.badSegments,
          );
        }
        segmentsTotalLength += text.length;
        if (segmentsTotalLength >
            hutatsuPluginReaderMaxSegmentsTotalLength) {
          return rejected(
            HutatsuPluginReaderResponseReject.badSegments,
          );
        }
        segments.add(HutatsuPluginReaderSegment(text: text));
      }
      String? audioUrl;
      if (map.containsKey('audioUrl')) {
        final audioRaw = map['audioUrl'];
        if (audioRaw is! String) {
          return rejected(
            HutatsuPluginReaderResponseReject.badAudioUrl,
          );
        }
        final urlReject = _urlResponseReject(
          audioRaw,
          role: HutatsuPluginUrlRole.entryOrArtifact,
          badUrl: HutatsuPluginReaderResponseReject.badAudioUrl,
          requireCanonical: false,
        );
        if (urlReject != null) return rejected(urlReject);
        audioUrl = hutatsuPluginCanonicalHttpsUrl(audioRaw);
      }
      final mimeRaw = map['audioMimeType'];
      if (map.containsKey('audioMimeType') && mimeRaw is! String) {
        return rejected(
          HutatsuPluginReaderResponseReject.badAudioMimeType,
        );
      }
      final durationRaw = map['audioDurationMs'];
      if (map.containsKey('audioDurationMs') &&
          durationRaw is! int) {
        return rejected(
          HutatsuPluginReaderResponseReject.badAudioDuration,
        );
      }
      final response = HutatsuPluginReaderResponse(
        schemaVersion: schemaVersion,
        operation: operation,
        segments: segments,
        audioUrl: audioUrl,
        audioMimeType: mimeRaw as String?,
        audioDurationMs: durationRaw as int?,
      );
      final validateReject =
          hutatsuPluginReaderValidateResponse(response);
      return validateReject == null
          ? HutatsuPluginReaderResponseResult.ok(response)
          : rejected(validateReject);
    case HutatsuPluginReaderOperation.dictionary:
      if (!map.containsKey('term') ||
          !map.containsKey('definitions')) {
        return rejected(
          HutatsuPluginReaderResponseReject.missingField,
        );
      }
      final termRaw = map['term'];
      if (termRaw is! String) {
        return rejected(HutatsuPluginReaderResponseReject.badTerm);
      }
      final definitionsRaw = map['definitions'];
      if (definitionsRaw is! List) {
        return rejected(
          HutatsuPluginReaderResponseReject.badDefinitions,
        );
      }
      // Sama seperti segmen: batas jumlah sebelum
      // membangun list hasil apa pun.
      if (definitionsRaw.isEmpty ||
          definitionsRaw.length >
              hutatsuPluginReaderMaxDefinitions) {
        return rejected(
          HutatsuPluginReaderResponseReject.badDefinitions,
        );
      }
      final definitions = <HutatsuPluginReaderDefinition>[];
      for (final entry in definitionsRaw) {
        if (entry is! Map<String, dynamic>) {
          return rejected(
            HutatsuPluginReaderResponseReject.badDefinitions,
          );
        }
        for (final key in entry.keys) {
          if (key != 'definition' &&
              key != 'partOfSpeech' &&
              key != 'example') {
            return rejected(
              HutatsuPluginReaderResponseReject.unknownField,
            );
          }
        }
        final definition = entry['definition'];
        final partOfSpeech = entry['partOfSpeech'];
        final example = entry['example'];
        if (definition is! String ||
            definition.length >
                hutatsuPluginReaderMaxDefinitionLength ||
            (entry.containsKey('partOfSpeech') &&
                partOfSpeech is! String) ||
            (entry.containsKey('example') &&
                (example is! String ||
                    example.length >
                        hutatsuPluginReaderMaxExampleLength))) {
          return rejected(
            HutatsuPluginReaderResponseReject.badDefinitions,
          );
        }
        definitions.add(
          HutatsuPluginReaderDefinition(
            definition: definition,
            partOfSpeech: partOfSpeech as String?,
            example: example as String?,
          ),
        );
      }
      String? sourceUrl;
      if (map.containsKey('sourceUrl')) {
        final sourceRaw = map['sourceUrl'];
        if (sourceRaw is! String) {
          return rejected(
            HutatsuPluginReaderResponseReject.badSourceUrl,
          );
        }
        final urlReject = _urlResponseReject(
          sourceRaw,
          role: HutatsuPluginUrlRole.homepage,
          badUrl: HutatsuPluginReaderResponseReject.badSourceUrl,
          requireCanonical: false,
        );
        if (urlReject != null) return rejected(urlReject);
        sourceUrl = hutatsuPluginCanonicalHttpsUrl(
          sourceRaw,
          role: HutatsuPluginUrlRole.homepage,
        );
      }
      final response = HutatsuPluginReaderResponse(
        schemaVersion: schemaVersion,
        operation: operation,
        term: termRaw,
        definitions: definitions,
        sourceUrl: sourceUrl,
      );
      final validateReject =
          hutatsuPluginReaderValidateResponse(response);
      return validateReject == null
          ? HutatsuPluginReaderResponseResult.ok(response)
          : rejected(validateReject);
    case HutatsuPluginReaderOperation.readingMode:
      if (!map.containsKey('transformedText')) {
        return rejected(
          HutatsuPluginReaderResponseReject.missingField,
        );
      }
      final transformedRaw = map['transformedText'];
      if (transformedRaw is! String) {
        return rejected(
          HutatsuPluginReaderResponseReject.badTransformedText,
        );
      }
      final response = HutatsuPluginReaderResponse(
        schemaVersion: schemaVersion,
        operation: operation,
        transformedText: transformedRaw,
      );
      final validateReject =
          hutatsuPluginReaderValidateResponse(response);
      return validateReject == null
          ? HutatsuPluginReaderResponseResult.ok(response)
          : rejected(validateReject);
  }
}

HutatsuPluginReaderResponseResult hutatsuPluginParseReaderResponse(
  String raw,
) {
  final (map, reject) = _decodeStrictObject(
    raw,
    hutatsuPluginReaderResponseMaxBytes,
  );
  if (map == null) {
    return HutatsuPluginReaderResponseResult.rejected(
      switch (reject!) {
        _JsonObjectReject.tooLarge =>
          HutatsuPluginReaderResponseReject.tooLarge,
        _JsonObjectReject.duplicateKey =>
          HutatsuPluginReaderResponseReject.duplicateKey,
        _JsonObjectReject.notJsonObject =>
          HutatsuPluginReaderResponseReject.notJsonObject,
      },
    );
  }
  return hutatsuPluginReaderResponseFromMap(map);
}

/// Hasil validasi respons terhadap request + konteks
/// terkini. [isAllowed] hanya true bila gate ulang,
/// kecocokan request, cap bengkak, dan aturan egress
/// URL semuanya lolos; [gateResult] terisi bila gate
/// ulang yang menolak, supaya seam bisa menampilkan
/// pesan gate yang persis.
class HutatsuPluginReaderResponseForRequestResult {
  const HutatsuPluginReaderResponseForRequestResult.ok()
      : reject = null,
        gateResult = null;
  const HutatsuPluginReaderResponseForRequestResult.rejected(
    this.reject, {
    this.gateResult,
  });

  final HutatsuPluginReaderResponseReject? reject;
  final HutatsuPluginReaderGateResult? gateResult;
  bool get isAllowed => reject == null;
}

/// Satu-satunya pintu izin tampil/ambil/buka respons
/// reader. Seam WAJIB memanggil ini dengan konteks +
/// manifest + binding TERKINI sebelum menampilkan
/// teks/definisi, mengambil/memutar audio, atau
/// membuka tautan sumber — validasi sintaksis/parse
/// saja tidak pernah cukup.
///
/// Urutan fail-closed: gate pemanggilan dijalankan
/// ULANG lebih dulu (identitas/Kids/incognito/
/// persetujuan bisa berubah sesudah request dikirim;
/// manifest yang diganti sesudah persetujuan tertangkap
/// binding), lalu respons wajib sah sintaksis, operasi
/// sama, istilah kamus persis yang diminta, dan konten
/// tidak membengkak jauh melampaui teks yang disetujui
/// (TTS/mode baca 2x + 512; kamus total definisi+contoh
/// maksimum 1024 + 128 per karakter istilah, di bawah
/// cap absolutnya).
///
/// EGRESS URL (desain fail-closed terkuat, dua lapis
/// sekaligus): audioUrl/sourceUrl hanya boleh ada bila
/// (1) host-nya PERSIS host entryUrl atau artifactUrl
/// manifest yang disetujui — subdomain/host lain/host
/// homepage tidak cukup, karena homepage hanya tautan
/// tampil yang tidak pernah disetujui sebagai tujuan
/// egress — dan (2) kemampuan networkFetch dinyatakan
/// manifest DAN disetujui eksplisit. Plugin tanpa
/// networkFetch tetap boleh menjawab teks/definisi
/// tanpa URL. Panjang total/path/query URL dan port
/// 443 sudah dibatasi validasi sintaksis, dan durasi
/// audio diikat relatif ke panjang segmen (maksimum
/// 30 detik + 250 ms per karakter segmen; bicara wajar
/// ±70 ms per karakter) di bawah cap absolutnya.
HutatsuPluginReaderResponseForRequestResult
    hutatsuPluginReaderValidateResponseForRequest({
  required HutatsuPluginGateContext context,
  required HutatsuPluginManifest manifest,
  required HutatsuPluginConsentBinding? consentBinding,
  required HutatsuPluginReaderRequest request,
  required HutatsuPluginReaderResponse response,
}) {
  HutatsuPluginReaderResponseForRequestResult rejected(
    HutatsuPluginReaderResponseReject reject, {
    HutatsuPluginReaderGateResult? gateResult,
  }) =>
      HutatsuPluginReaderResponseForRequestResult.rejected(
        reject,
        gateResult: gateResult,
      );

  final gateResult = hutatsuPluginReaderGate(
    context: context,
    manifest: manifest,
    operation: request.operation,
    request: request,
    consentBinding: consentBinding,
  );
  if (!gateResult.isAllowed) {
    // Request rusak juga tertahan di sini sebagai
    // requestInvalid gate; invalidRequest dipertahankan
    // untuk pemanggil yang membedakan sebabnya.
    if (gateResult.decision ==
        HutatsuPluginReaderGateDecision.requestInvalid) {
      return rejected(
        HutatsuPluginReaderResponseReject.invalidRequest,
        gateResult: gateResult,
      );
    }
    return rejected(
      HutatsuPluginReaderResponseReject.gateNotAllowed,
      gateResult: gateResult,
    );
  }
  final responseReject = hutatsuPluginReaderValidateResponse(response);
  if (responseReject != null) return rejected(responseReject);
  if (response.operation != request.operation) {
    return rejected(
      HutatsuPluginReaderResponseReject.operationMismatch,
    );
  }
  if (request.operation == HutatsuPluginReaderOperation.dictionary &&
      response.term != request.text) {
    return rejected(HutatsuPluginReaderResponseReject.termMismatch);
  }

  // Egress URL: host terikat entry/artifact manifest
  // yang disetujui + networkFetch dinyatakan dan
  // disetujui. Gate di atas sudah menolak networkFetch
  // yang dinyatakan tetapi belum disetujui; pemeriksaan
  // di sini menutup URL dari plugin yang tidak
  // menyatakan networkFetch sama sekali.
  final egressUrl = response.audioUrl ?? response.sourceUrl;
  if (egressUrl != null) {
    if (!manifest.capabilities
            .contains(HutatsuPluginCapability.networkFetch) ||
        !context.approvedCapabilities
            .contains(HutatsuPluginCapability.networkFetch)) {
      return rejected(
        HutatsuPluginReaderResponseReject.networkFetchNotApproved,
      );
    }
    final approvedHosts = <String>{
      Uri.parse(manifest.entryUrl).host,
      Uri.parse(manifest.artifactUrl).host,
    };
    if (!approvedHosts.contains(Uri.parse(egressUrl).host)) {
      return rejected(
        HutatsuPluginReaderResponseReject.egressHostNotApproved,
      );
    }
  }

  // Respons tidak boleh membengkak jauh melampaui teks
  // yang disetujui: plugin tidak bisa menyuntikkan
  // konten panjang yang tidak diminta ke TTS/mode baca/
  // kamus. Kelonggaran menampung normalisasi wajar
  // (angka jadi kata, pemformatan ulang, definisi
  // beberapa arti untuk istilah pendek).
  final maxResponseLength = request.text.length * 2 + 512;
  if (request.operation == HutatsuPluginReaderOperation.tts) {
    final total = response.segments.fold<int>(
      0,
      (sum, segment) => sum + segment.text.length,
    );
    if (total > maxResponseLength) {
      return rejected(HutatsuPluginReaderResponseReject.badSegments);
    }
    final duration = response.audioDurationMs;
    if (duration != null && duration > 30000 + total * 250) {
      return rejected(
        HutatsuPluginReaderResponseReject.badAudioDuration,
      );
    }
  }
  if (request.operation == HutatsuPluginReaderOperation.dictionary) {
    final total = response.definitions.fold<int>(
      0,
      (sum, entry) =>
          sum + entry.definition.length + (entry.example?.length ?? 0),
    );
    if (total > 1024 + request.text.length * 128) {
      return rejected(
        HutatsuPluginReaderResponseReject.badDefinitions,
      );
    }
  }
  if (request.operation == HutatsuPluginReaderOperation.readingMode &&
      (response.transformedText?.length ?? 0) > maxResponseLength) {
    return rejected(
      HutatsuPluginReaderResponseReject.badTransformedText,
    );
  }
  return const HutatsuPluginReaderResponseForRequestResult.ok();
}

String hutatsuPluginReaderResponseRejectMessage(
  HutatsuPluginReaderResponseReject reject,
) {
  return switch (reject) {
    HutatsuPluginReaderResponseReject.tooLarge =>
      'Respons plugin reader terlalu besar, ditolak.',
    HutatsuPluginReaderResponseReject.notJsonObject =>
      'Respons plugin reader bukan objek JSON yang sah, ditolak.',
    HutatsuPluginReaderResponseReject.duplicateKey =>
      'Respons plugin reader memuat kunci duplikat, ditolak.',
    HutatsuPluginReaderResponseReject.cyclicOrTooDeep =>
      'Struktur respons plugin reader siklik, terlalu '
          'dalam, atau terlalu besar, ditolak.',
    HutatsuPluginReaderResponseReject.credentialField =>
      'Plugin reader tidak boleh membawa field kredensial, ditolak.',
    HutatsuPluginReaderResponseReject.forbiddenDataField =>
      'Plugin reader tidak boleh membawa riwayat, profil, '
          'atau data pribadi, ditolak.',
    HutatsuPluginReaderResponseReject.unknownField =>
      'Respons plugin reader memuat field tak dikenal, ditolak.',
    HutatsuPluginReaderResponseReject.missingField =>
      'Respons plugin reader kekurangan field wajib, ditolak.',
    HutatsuPluginReaderResponseReject.badSchemaVersion =>
      'Versi skema respons plugin reader tidak didukung, ditolak.',
    HutatsuPluginReaderResponseReject.badOperation =>
      'Operasi respons plugin reader tidak dikenal, ditolak.',
    HutatsuPluginReaderResponseReject.fieldNotForOperation =>
      'Field respons tidak cocok dengan operasinya, ditolak.',
    HutatsuPluginReaderResponseReject.badSegments =>
      'Segmen TTS plugin reader tidak sah, ditolak.',
    HutatsuPluginReaderResponseReject.badAudioUrl =>
      'URL audio TTS wajib HTTPS absolut yang bersih, ditolak.',
    HutatsuPluginReaderResponseReject.privateHost =>
      'Domain respons plugin reader menunjuk alamat privat, ditolak.',
    HutatsuPluginReaderResponseReject.blacklistedHost =>
      'Domain respons plugin reader ini diblokir, ditolak.',
    HutatsuPluginReaderResponseReject.inconsistentAudioField =>
      'Field audio TTS tidak konsisten, ditolak.',
    HutatsuPluginReaderResponseReject.badAudioMimeType =>
      'Jenis audio TTS tidak dikenal, ditolak.',
    HutatsuPluginReaderResponseReject.badAudioDuration =>
      'Durasi audio TTS di luar rentang, ditolak.',
    HutatsuPluginReaderResponseReject.badTerm =>
      'Istilah kamus plugin reader tidak sah, ditolak.',
    HutatsuPluginReaderResponseReject.badDefinitions =>
      'Definisi kamus plugin reader tidak sah, ditolak.',
    HutatsuPluginReaderResponseReject.badSourceUrl =>
      'URL sumber kamus wajib HTTPS absolut yang bersih, ditolak.',
    HutatsuPluginReaderResponseReject.badTransformedText =>
      'Teks mode baca plugin reader tidak sah, ditolak.',
    HutatsuPluginReaderResponseReject.invalidRequest =>
      'Permintaan plugin reader tidak sah, respons ditolak.',
    HutatsuPluginReaderResponseReject.operationMismatch =>
      'Operasi respons tidak sama dengan permintaan, ditolak.',
    HutatsuPluginReaderResponseReject.termMismatch =>
      'Istilah kamus yang dikembalikan tidak sama dengan '
          'yang diminta, ditolak.',
    HutatsuPluginReaderResponseReject.gateNotAllowed =>
      'Konteks saat ini tidak mengizinkan plugin reader, '
          'respons ditahan.',
    HutatsuPluginReaderResponseReject.egressHostNotApproved =>
      'Domain URL respons bukan domain sumber plugin yang '
          'disetujui, ditolak.',
    HutatsuPluginReaderResponseReject.networkFetchNotApproved =>
      'Plugin reader belum disetujui mengambil data dari '
          'jaringan, URL respons ditolak.',
  };
}

// ---------------------------------------------------------------------------
// Gate pemanggilan fail-closed
// ---------------------------------------------------------------------------

enum HutatsuPluginReaderGateDecision {
  allowed,
  identityNotLoaded,
  kidsProfile,
  incognito,
  manifestInvalid,
  appVersionTooOld,
  nonHttpsUrl,
  privateHost,
  blacklistedHost,
  nonCanonicalUrl,
  nsfwNeedsAdultToggle,
  capabilityNotDeclared,
  consentBindingMissing,
  consentBindingMismatch,
  sensitiveCapabilityNotApproved,
  requestInvalid,
}

class HutatsuPluginReaderGateResult {
  HutatsuPluginReaderGateResult(
    this.decision, {
    Set<HutatsuPluginCapability> missingCapabilities = const {},
    this.manifestReject,
    this.readerManifestReject,
    this.requestReject,
  }) : missingCapabilities = Set.unmodifiable(missingCapabilities);

  final HutatsuPluginReaderGateDecision decision;

  /// Kemampuan sensitif yang belum disetujui eksplisit,
  /// terisi pada sensitiveCapabilityNotApproved.
  final Set<HutatsuPluginCapability> missingCapabilities;

  /// Rincian kerusakan manifest fondasi, bila ada.
  final HutatsuPluginManifestReject? manifestReject;

  /// Rincian penolakan manifest reader, bila ada.
  final HutatsuPluginReaderManifestReject? readerManifestReject;

  /// Rincian kerusakan request, bila ada.
  final HutatsuPluginReaderRequestReject? requestReject;

  bool get isAllowed =>
      decision == HutatsuPluginReaderGateDecision.allowed;

  String get message => hutatsuPluginReaderGateMessage(decision);
}

/// Gate satu pemanggilan operasi reader, fail-closed
/// berurutan: identitas belum termuat → Kids →
/// incognito → manifest reader rusak → versi aplikasi
/// terlalu lama → URL manifest non-https/privat →
/// blacklist → URL non-kanonik → NSFW tanpa toggle 18+
/// → kemampuan operasi tidak dinyatakan → persetujuan
/// tidak terikat manifest persis ini → kemampuan
/// sensitif (termasuk kemampuan operasi, kemampuan
/// sensitif lain yang dinyatakan mis. networkFetch,
/// ownStorage yang bisa menyimpan teks disetujui, dan
/// chapterProvide/pageProvide/subtitleProvide yang
/// menyediakan isi bacaan) belum disetujui eksplisit
/// satu per satu → request
/// tidak sah/operasi tidak sama. Binding wajib selalu:
/// ketiga operasi reader sensitif.
HutatsuPluginReaderGateResult hutatsuPluginReaderGate({
  required HutatsuPluginGateContext context,
  required HutatsuPluginManifest manifest,
  required HutatsuPluginReaderOperation operation,
  required HutatsuPluginReaderRequest request,
  HutatsuPluginConsentBinding? consentBinding,
}) {
  HutatsuPluginReaderGateResult decide(
    HutatsuPluginReaderGateDecision decision,
  ) =>
      HutatsuPluginReaderGateResult(decision);

  if (!context.identityLoaded) {
    return decide(
      HutatsuPluginReaderGateDecision.identityNotLoaded,
    );
  }
  if (context.isKids) {
    return decide(HutatsuPluginReaderGateDecision.kidsProfile);
  }
  if (context.isIncognito) {
    return decide(HutatsuPluginReaderGateDecision.incognito);
  }
  final manifestCheck = hutatsuPluginValidateReaderManifest(manifest);
  if (!manifestCheck.isOk) {
    return HutatsuPluginReaderGateResult(
      HutatsuPluginReaderGateDecision.manifestInvalid,
      manifestReject: manifestCheck.foundationReject,
      readerManifestReject: manifestCheck.reject,
    );
  }
  if (!hutatsuPluginIsSha256(manifest.sha256)) {
    return HutatsuPluginReaderGateResult(
      HutatsuPluginReaderGateDecision.manifestInvalid,
      manifestReject: HutatsuPluginManifestReject.badSha256,
      readerManifestReject:
          HutatsuPluginReaderManifestReject.foundation,
    );
  }
  final versionCompare = hutatsuPluginCompareSemver(
    context.currentAppVersion,
    manifest.minAppVersion,
  );
  if (versionCompare == null) {
    return HutatsuPluginReaderGateResult(
      HutatsuPluginReaderGateDecision.manifestInvalid,
      manifestReject: HutatsuPluginManifestReject.badMinAppVersion,
      readerManifestReject:
          HutatsuPluginReaderManifestReject.foundation,
    );
  }
  if (versionCompare < 0) {
    return decide(HutatsuPluginReaderGateDecision.appVersionTooOld);
  }
  final urls = <(String, HutatsuPluginUrlRole)>[
    (manifest.entryUrl, HutatsuPluginUrlRole.entryOrArtifact),
    (manifest.artifactUrl, HutatsuPluginUrlRole.entryOrArtifact),
    if (manifest.homepageUrl != null)
      (manifest.homepageUrl!, HutatsuPluginUrlRole.homepage),
  ];
  final classes = urls
      .map((url) => hutatsuPluginClassifyUrl(url.$1, role: url.$2))
      .toList();
  for (final urlClass in classes) {
    if (urlClass == HutatsuPluginUrlClass.nonHttpsOrUserinfo) {
      return decide(HutatsuPluginReaderGateDecision.nonHttpsUrl);
    }
    if (urlClass == HutatsuPluginUrlClass.privateOrInvalidHost) {
      return decide(HutatsuPluginReaderGateDecision.privateHost);
    }
  }
  if (classes.contains(HutatsuPluginUrlClass.blacklistedHost)) {
    return decide(HutatsuPluginReaderGateDecision.blacklistedHost);
  }
  for (final url in urls) {
    if (hutatsuPluginCanonicalHttpsUrl(url.$1, role: url.$2) !=
        url.$1) {
      return decide(
        HutatsuPluginReaderGateDecision.nonCanonicalUrl,
      );
    }
  }
  if (manifest.nsfw && !context.adultToggle18) {
    return decide(
      HutatsuPluginReaderGateDecision.nsfwNeedsAdultToggle,
    );
  }
  if (!manifest.capabilities.contains(operation.capability)) {
    return decide(
      HutatsuPluginReaderGateDecision.capabilityNotDeclared,
    );
  }
  if (consentBinding == null) {
    return decide(
      HutatsuPluginReaderGateDecision.consentBindingMissing,
    );
  }
  if (!consentBinding.matches(manifest)) {
    return decide(
      HutatsuPluginReaderGateDecision.consentBindingMismatch,
    );
  }
  // ownStorage dan chapter/page/subtitleProvide ikut
  // wajib disetujui eksplisit di gate reader walau
  // fondasi tidak menggolongkannya sensitif (golongan
  // fondasi tidak diubah: subtitleProvide juga milik
  // kind player): penyimpanan sendiri bisa menyimpan
  // teks yang disetujui melampaui satu operasi ini,
  // dan penyedia chapter/halaman/subtitle menentukan
  // isi bacaan yang dilihat pengguna, jadi ketiganya
  // tidak boleh ikut terpasang senyap bersama operasi
  // TTS/kamus/mode baca yang disetujui.
  final requiredApprovals = <HutatsuPluginCapability>{
    ...manifest.sensitiveCapabilities,
    for (final capability in const [
      HutatsuPluginCapability.ownStorage,
      HutatsuPluginCapability.chapterProvide,
      HutatsuPluginCapability.pageProvide,
      HutatsuPluginCapability.subtitleProvide,
    ])
      if (manifest.capabilities.contains(capability)) capability,
  };
  final missing =
      requiredApprovals.difference(context.approvedCapabilities);
  if (missing.isNotEmpty) {
    return HutatsuPluginReaderGateResult(
      HutatsuPluginReaderGateDecision.sensitiveCapabilityNotApproved,
      missingCapabilities: missing,
    );
  }
  if (request.operation != operation) {
    return HutatsuPluginReaderGateResult(
      HutatsuPluginReaderGateDecision.requestInvalid,
      requestReject: HutatsuPluginReaderRequestReject.badOperation,
    );
  }
  final requestReject = hutatsuPluginReaderValidateRequest(request);
  if (requestReject != null) {
    return HutatsuPluginReaderGateResult(
      HutatsuPluginReaderGateDecision.requestInvalid,
      requestReject: requestReject,
    );
  }
  return decide(HutatsuPluginReaderGateDecision.allowed);
}

String hutatsuPluginReaderGateMessage(
  HutatsuPluginReaderGateDecision decision,
) {
  return switch (decision) {
    HutatsuPluginReaderGateDecision.allowed =>
      'Plugin reader boleh dipanggil.',
    HutatsuPluginReaderGateDecision.identityNotLoaded =>
      'Profil belum termuat, plugin reader belum bisa dipanggil.',
    HutatsuPluginReaderGateDecision.kidsProfile =>
      'Plugin reader tidak tersedia untuk profil Anak.',
    HutatsuPluginReaderGateDecision.incognito =>
      'Plugin reader tidak bisa dipanggil dalam mode samaran.',
    HutatsuPluginReaderGateDecision.manifestInvalid =>
      'Manifest plugin reader tidak sah, pemanggilan ditahan.',
    HutatsuPluginReaderGateDecision.appVersionTooOld =>
      'Plugin reader butuh versi aplikasi yang lebih baru, '
          'pemanggilan ditahan.',
    HutatsuPluginReaderGateDecision.nonHttpsUrl =>
      'URL sumber plugin reader wajib HTTPS absolut tanpa '
          'user-info, pemanggilan ditahan.',
    HutatsuPluginReaderGateDecision.privateHost =>
      'Domain plugin reader menunjuk alamat privat, '
          'pemanggilan ditahan.',
    HutatsuPluginReaderGateDecision.blacklistedHost =>
      'Domain plugin reader ini diblokir, pemanggilan ditahan.',
    HutatsuPluginReaderGateDecision.nonCanonicalUrl =>
      'URL sumber plugin reader wajib bentuk kanonik persis, '
          'pemanggilan ditahan.',
    HutatsuPluginReaderGateDecision.nsfwNeedsAdultToggle =>
      'Plugin reader khusus dewasa: aktifkan toggle 18+ pada '
          'profil dewasa dulu.',
    HutatsuPluginReaderGateDecision.capabilityNotDeclared =>
      'Plugin reader tidak menyatakan kemampuan operasi ini, '
          'pemanggilan ditahan.',
    HutatsuPluginReaderGateDecision.consentBindingMissing =>
      'Persetujuan plugin reader belum terikat ke manifest '
          'persis, pemanggilan ditahan.',
    HutatsuPluginReaderGateDecision.consentBindingMismatch =>
      'Persetujuan plugin reader untuk manifest lain, '
          'pemanggilan ditahan.',
    HutatsuPluginReaderGateDecision.sensitiveCapabilityNotApproved =>
      'Kemampuan sensitif plugin reader belum disetujui satu '
          'per satu, pemanggilan ditahan.',
    HutatsuPluginReaderGateDecision.requestInvalid =>
      'Permintaan plugin reader tidak sah, pemanggilan ditahan.',
  };
}
