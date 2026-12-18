/// Plugin mode baca reader Hutatsu: preset tema +
/// tipografi deklaratif terpin hash + perencana gaya
/// host untuk teks novel (chapter) dan halaman manga
/// (page), tanpa teks bacaan menyeberang ke plugin.
///
/// Lapisan fondasi Dart murni, pola sama TTS/kamus
/// reader: install manager + seam UI dan seam
/// eksekusi deklaratif `entrySha256` wajib di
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
/// mengatur pemanggilan plugin operasi `readingMode`
/// yang menerima teks yang disetujui dan
/// mengembalikan teks hasil transformasi. Modul ini
/// jalur deklaratifnya: plugin menyatakan preset
/// gaya berupa data tertutup di entry terpin, host
/// yang menerapkan gaya itu ke teksnya sendiri.
/// Perencana TIDAK menerima teks chapter/halaman,
/// id/judul, posisi, progres, atau riwayat sama
/// sekali — hanya jenis sumber, flag konten dewasa,
/// dan id preset pilihan pengguna.
///
/// Model keamanan:
/// - Tanpa kode pihak ketiga dan tanpa kredensial:
///   field kredensial di kedalaman mana pun, field
///   tak dikenal, URL/path/font eksternal/animasi di
///   entry, dan runtime selain `declarative` ditolak.
///   Keluarga font adalah enum tertutup yang
///   dipetakan host ke font lokalnya; plugin tidak
///   bisa menyebut nama font bebas atau memuat font
///   dari mana pun. Kemampuan `networkFetch`,
///   `ownStorage`, `downloadWrite`,
///   `notificationShow`, `chapterProvide`,
///   `pageProvide`, dan `subtitleProvide` ditolak
///   untuk jalur ini (preset gaya murni lokal);
///   kemampuan reader lain boleh dinyatakan plugin
///   gabungan, tetapi hooks entry wajib persis
///   `readingModeProvide`.
/// - Warna hanya `#RRGGBB` buram persis (tanpa alfa:
///   teks transparan/setengah transparan bisa
///   menyembunyikan isi atau menipu tampilan).
///   Kontras teks terhadap latar wajib minimal
///   4,5:1 (WCAG AA teks normal) dan aksen terhadap
///   latar juga minimal 4,5:1 (aksen bisa menjadi
///   teks tautan kecil), dihitung host dari nilai
///   sRGB; preset di bawah itu ditolak fail-closed,
///   bukan diperbaiki diam-diam.
/// - Label/deskripsi preset adalah plain text satu
///   baris dengan validasi sama ketatnya dengan
///   teks kamus reader (kontrol, bidi, format tak
///   terlihat, tag, noncharacter, surrogate tunggal
///   ditolak). Host wajib merendernya sebagai teks
///   polos di samping identitas plugin dari manifest,
///   bukan sebagai nama resmi aplikasi.
/// - Opt-in per profil: fase load prepare mewajibkan
///   `enabledForProfile` dan perencana mewajibkan
///   `optedInForProfile` (default false,
///   fail-closed). Kids/incognito/identitas belum
///   termuat fail-closed di prepare dan perencana,
///   diperiksa sebelum entry di-parse. Hash entry
///   terhadap pin diperiksa sebelum entry
///   ditafsirkan. Konten dewasa hanya direncanakan
///   bila toggle 18+ menyala; manifest NSFW juga
///   hanya lolos gate bila toggle 18+ menyala.
/// - Batas pengguna menang atas preset: ukuran font
///   efektif dijepit ke rentang pengguna, tinggi
///   baris tidak pernah di bawah lantai pengguna,
///   dan preset yang kontrasnya di bawah minimum
///   pengguna diblokir jujur. Setiap penyesuaian
///   dilaporkan di hasil, tidak disembunyikan. Host
///   tetap wajib menerapkan skala teks sistem di
///   atas ukuran efektif dan tidak pernah
///   menurunkannya di bawah lantai aksesibilitas.
library;

import 'dart:convert';
import 'dart:math' as math;

import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_reader.dart';
import '../hutatsu_plugin_strict_json.dart';

const int hutatsuReaderModeSchemaVersion = 1;

/// Batas dokumen entry preset: jauh di bawah batas
/// entry seam eksekusi (1 MiB); preset gaya kecil.
const int hutatsuReaderModeEntryMaxBytes = 64 * 1024;

const int hutatsuReaderModeMaxPresets = 8;
const int hutatsuReaderModeMaxLabelLength = 48;
const int hutatsuReaderModeMaxDescriptionLength = 160;

/// Kontras minimum teks/latar (permille rasio):
/// 4500 = 4,5:1 WCAG AA teks normal.
const int hutatsuReaderModeMinContrastPermille = 4500;

/// Kontras minimum aksen/latar: 4500 = 4,5:1,
/// sama dengan teks karena aksen bisa menjadi teks
/// tautan kecil.
const int hutatsuReaderModeMinAccentContrastPermille = 4500;

/// Id preset cadangan host; plugin tidak boleh
/// menaungi preset bawaan/sistem aplikasi.
const Set<String> hutatsuReaderModeReservedPresetIds = {
  'default',
  'system',
  'hutatsu',
  'official',
};

const int hutatsuReaderModeMinFontSizeSp = 12;
const int hutatsuReaderModeMaxFontSizeSp = 32;
const int hutatsuReaderModeMinLineHeightPermille = 1100;
const int hutatsuReaderModeMaxLineHeightPermille = 2500;

/// Keluarga font enum tertutup; host memetakan ke
/// font lokal. Plugin tidak menyebut nama font.
enum HutatsuReaderModeFontFamily {
  system,
  serif,
  sansSerif,
  monospace,
  dyslexiaFriendly,
}

HutatsuReaderModeFontFamily?
    hutatsuReaderModeFontFamilyFromWire(String wire) {
  for (final value in HutatsuReaderModeFontFamily.values) {
    if (value.name == wire) return value;
  }
  return null;
}

enum HutatsuReaderModeTextAlign { start, center, justify, end }

HutatsuReaderModeTextAlign? hutatsuReaderModeTextAlignFromWire(
  String wire,
) {
  for (final value in HutatsuReaderModeTextAlign.values) {
    if (value.name == wire) return value;
  }
  return null;
}

enum HutatsuReaderModePageMode { scroll, paged }

HutatsuReaderModePageMode? hutatsuReaderModePageModeFromWire(
  String wire,
) {
  for (final value in HutatsuReaderModePageMode.values) {
    if (value.name == wire) return value;
  }
  return null;
}

/// Tema warna preset. Semua `#RRGGBB` buram,
/// ternormalisasi huruf besar.
class HutatsuReaderModeTheme {
  const HutatsuReaderModeTheme({
    required this.background,
    required this.foreground,
    this.accent,
  });

  final String background;
  final String foreground;

  /// Warna aksen opsional (tautan/penanda host).
  final String? accent;
}

/// Tipografi preset. Semua angka int persis di
/// entry; double (termasuk 16.0) ditolak parser.
class HutatsuReaderModeTypography {
  const HutatsuReaderModeTypography({
    required this.fontFamily,
    required this.fontSizeSp,
    required this.fontWeight,
    required this.lineHeightPermille,
    required this.letterSpacingPermille,
    required this.paragraphSpacingSp,
    required this.textAlign,
    required this.hyphenation,
  });

  final HutatsuReaderModeFontFamily fontFamily;

  /// Ukuran font dasar, 12..32 sp.
  final int fontSizeSp;

  /// Bobot font: 300/400/500/600/700.
  final int fontWeight;

  /// Tinggi baris permille ukuran font, 1100..2500.
  final int lineHeightPermille;

  /// Jarak huruf perseribu em, -20..300.
  final int letterSpacingPermille;

  /// Jarak antarparagraf, 0..32 sp.
  final int paragraphSpacingSp;
  final HutatsuReaderModeTextAlign textAlign;

  /// Pemenggalan kata oleh host; plugin hanya
  /// menyatakan preferensi, host yang memenggal.
  final bool hyphenation;
}

/// Tata letak halaman preset.
class HutatsuReaderModeLayout {
  const HutatsuReaderModeLayout({
    required this.marginDp,
    required this.maxLineWidthChars,
    required this.pageMode,
    required this.columnCount,
  });

  /// Margin tepi, 8..64 dp.
  final int marginDp;

  /// Lebar baris maksimum dalam karakter, 24..110.
  final int maxLineWidthChars;
  final HutatsuReaderModePageMode pageMode;

  /// Kolom teks: 1 atau 2 (tablet/TV).
  final int columnCount;
}

/// Satu preset mode baca deklaratif.
class HutatsuReaderModePreset {
  HutatsuReaderModePreset({
    required this.id,
    required this.label,
    this.description,
    required this.theme,
    required this.typography,
    required this.layout,
    required List<HutatsuPluginReaderSourceKind> appliesTo,
  }) : appliesTo =
            List<HutatsuPluginReaderSourceKind>.unmodifiable(
              appliesTo,
            );

  /// Slug preset: `[a-z0-9][a-z0-9-]{0,31}`.
  final String id;

  /// Label plain text satu baris, maks 48.
  final String label;

  /// Deskripsi plain text opsional, maks 160.
  final String? description;
  final HutatsuReaderModeTheme theme;
  final HutatsuReaderModeTypography typography;
  final HutatsuReaderModeLayout layout;

  /// Jenis sumber yang preset ini berlaku untuknya:
  /// subset tak kosong tanpa duplikat dari
  /// chapter/page.
  final List<HutatsuPluginReaderSourceKind> appliesTo;
}

/// Paket preset mode baca terverifikasi. Immutable.
class HutatsuReaderModePack {
  HutatsuReaderModePack({
    required List<HutatsuReaderModePreset> presets,
  }) : presets =
            List<HutatsuReaderModePreset>.unmodifiable(presets);

  /// Preset 1..8, id unik.
  final List<HutatsuReaderModePreset> presets;
}

enum HutatsuReaderModeReject {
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
  badPack,
  outOfRange,
  incoherent,
  contrastTooLow,
}

class HutatsuReaderModeResult {
  const HutatsuReaderModeResult.ok(this.pack) : reject = null;
  const HutatsuReaderModeResult.rejected(this.reject)
      : pack = null;

  final HutatsuReaderModePack? pack;
  final HutatsuReaderModeReject? reject;
  bool get isOk => pack != null;
}

const Set<String> _entryFields = {
  'schemaVersion',
  'id',
  'version',
  'kind',
  'runtime',
  'hooks',
  'readingMode',
};

const Set<String> _readingModeFields = {'presets'};

const Set<String> _presetFields = {
  'id',
  'label',
  'description',
  'theme',
  'typography',
  'layout',
  'appliesTo',
};

const Set<String> _themeFields = {
  'background',
  'foreground',
  'accent',
};

const Set<String> _typographyFields = {
  'fontFamily',
  'fontSizeSp',
  'fontWeight',
  'lineHeightPermille',
  'letterSpacingPermille',
  'paragraphSpacingSp',
  'textAlign',
  'hyphenation',
};

const Set<String> _layoutFields = {
  'marginDp',
  'maxLineWidthChars',
  'pageMode',
  'columnCount',
};

final RegExp _presetIdPattern =
    RegExp(r'^[a-z0-9][a-z0-9-]{0,31}$');
final RegExp _colorPattern = RegExp(r'^#[0-9A-Fa-f]{6}$');

/// Teks label/deskripsi: satu baris, trim persis,
/// tanpa kontrol dan karakter format tak terlihat
/// yang menyamarkan tampilan — daftar sama dengan
/// validasi teks kontrak reader/kamus.
bool _isValidModeText(String value, int maxLength) {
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

bool _isValidColor(String value) => _colorPattern.hasMatch(value);

String _normalizeColor(String value) => value.toUpperCase();

double _relativeLuminance(String color) {
  double channel(int start) {
    final component =
        int.parse(color.substring(start, start + 2), radix: 16) /
            255.0;
    return component <= 0.03928
        ? component / 12.92
        : math.pow((component + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel(1) +
      0.7152 * channel(3) +
      0.0722 * channel(5);
}

/// Rasio kontras WCAG dua warna `#RRGGBB` dalam
/// permille (1000 = 1,0:1, 21000 = 21,0:1), dibulatkan
/// ke bawah agar tidak pernah melebihkan kontras.
/// Warna tidak sah menghasilkan 0 (fail-closed).
int hutatsuReaderModeContrastPermille(String a, String b) {
  if (!_isValidColor(a) || !_isValidColor(b)) return 0;
  final luminanceA = _relativeLuminance(a);
  final luminanceB = _relativeLuminance(b);
  final lighter = math.max(luminanceA, luminanceB);
  final darker = math.min(luminanceA, luminanceB);
  final ratio = (lighter + 0.05) / (darker + 0.05);
  return (ratio * 1000).floor();
}

/// Validasi paket preset yang dibangun manual
/// (melewati parser) maupun hasil parse: struktur,
/// rentang, keunikan id, dan kontras diperiksa
/// ulang. Null berarti sah.
HutatsuReaderModeReject? hutatsuReaderModePackValidate(
  HutatsuReaderModePack pack,
) {
  final presets = pack.presets;
  if (presets.isEmpty ||
      presets.length > hutatsuReaderModeMaxPresets) {
    return HutatsuReaderModeReject.badPack;
  }
  final seenIds = <String>{};
  for (final preset in presets) {
    if (!_presetIdPattern.hasMatch(preset.id) ||
        hutatsuReaderModeReservedPresetIds.contains(preset.id) ||
        !seenIds.add(preset.id)) {
      return HutatsuReaderModeReject.incoherent;
    }
    // Label/deskripsi tidak boleh meniru identitas
    // aplikasi; identitas plugin dari manifest yang
    // host tampilkan di samping label.
    if (preset.label.toLowerCase().contains('hutatsu') ||
        (preset.description?.toLowerCase().contains('hutatsu') ??
            false)) {
      return HutatsuReaderModeReject.incoherent;
    }
    if (!_isValidModeText(
      preset.label,
      hutatsuReaderModeMaxLabelLength,
    )) {
      return HutatsuReaderModeReject.badPack;
    }
    final description = preset.description;
    if (description != null &&
        !_isValidModeText(
          description,
          hutatsuReaderModeMaxDescriptionLength,
        )) {
      return HutatsuReaderModeReject.badPack;
    }
    final theme = preset.theme;
    if (!_isValidColor(theme.background) ||
        !_isValidColor(theme.foreground) ||
        (theme.accent != null &&
            !_isValidColor(theme.accent!))) {
      return HutatsuReaderModeReject.badPack;
    }
    if (hutatsuReaderModeContrastPermille(
          theme.foreground,
          theme.background,
        ) <
        hutatsuReaderModeMinContrastPermille) {
      return HutatsuReaderModeReject.contrastTooLow;
    }
    final accent = theme.accent;
    if (accent != null &&
        hutatsuReaderModeContrastPermille(
              accent,
              theme.background,
            ) <
            hutatsuReaderModeMinAccentContrastPermille) {
      return HutatsuReaderModeReject.contrastTooLow;
    }
    final typography = preset.typography;
    if (typography.fontSizeSp <
            hutatsuReaderModeMinFontSizeSp ||
        typography.fontSizeSp >
            hutatsuReaderModeMaxFontSizeSp ||
        typography.lineHeightPermille <
            hutatsuReaderModeMinLineHeightPermille ||
        typography.lineHeightPermille >
            hutatsuReaderModeMaxLineHeightPermille ||
        typography.letterSpacingPermille < -20 ||
        typography.letterSpacingPermille > 300 ||
        typography.paragraphSpacingSp < 0 ||
        typography.paragraphSpacingSp > 32) {
      return HutatsuReaderModeReject.outOfRange;
    }
    if (!const {300, 400, 500, 600, 700}
        .contains(typography.fontWeight)) {
      return HutatsuReaderModeReject.outOfRange;
    }
    final layout = preset.layout;
    if (layout.marginDp < 8 ||
        layout.marginDp > 64 ||
        layout.maxLineWidthChars < 24 ||
        layout.maxLineWidthChars > 110 ||
        layout.columnCount < 1 ||
        layout.columnCount > 2) {
      return HutatsuReaderModeReject.outOfRange;
    }
    if (preset.appliesTo.isEmpty ||
        preset.appliesTo.toSet().length !=
            preset.appliesTo.length) {
      return HutatsuReaderModeReject.incoherent;
    }
  }
  return null;
}

HutatsuReaderModeReject? _checkClosedFields(
  Map<String, dynamic> map,
  Set<String> fields, {
  Set<String> optional = const {},
}) {
  for (final key in map.keys) {
    if (!fields.contains(key)) {
      return HutatsuReaderModeReject.unknownField;
    }
  }
  for (final key in fields) {
    if (!optional.contains(key) && !map.containsKey(key)) {
      return HutatsuReaderModeReject.missingField;
    }
  }
  return null;
}

/// Parse ketat entry deklaratif preset mode baca.
/// Identitas entry (id/versi/kind) wajib sama persis
/// manifest, runtime wajib persis `declarative`,
/// hooks wajib persis `readingModeProvide`. Field
/// tertutup di semua tingkat, kunci ganda (termasuk
/// bersarang), dan field kredensial di kedalaman
/// mana pun ditolak. Pemanggil wajib memverifikasi
/// hash entry terhadap pin sebelum memanggil ini
/// (prepare melakukannya); fungsi ini sendiri tidak
/// mengklaim provenance byte.
HutatsuReaderModeResult hutatsuPluginParseReaderModeEntry(
  List<int> entryBytes,
  HutatsuPluginManifest manifest,
) {
  HutatsuReaderModeResult rejected(
    HutatsuReaderModeReject reject,
  ) =>
      HutatsuReaderModeResult.rejected(reject);

  if (entryBytes.length > hutatsuReaderModeEntryMaxBytes) {
    return rejected(HutatsuReaderModeReject.tooLarge);
  }
  if (!hutatsuPluginHasValidByteValues(entryBytes)) {
    return rejected(HutatsuReaderModeReject.invalidBytes);
  }
  // BOM UTF-8 ditolak: entry kanonik tanpa BOM,
  // byte terpin tidak ditafsirkan longgar.
  if (entryBytes.length >= 3 &&
      entryBytes[0] == 0xef &&
      entryBytes[1] == 0xbb &&
      entryBytes[2] == 0xbf) {
    return rejected(HutatsuReaderModeReject.invalidBytes);
  }
  String raw;
  try {
    raw = utf8.decode(entryBytes);
  } on FormatException {
    return rejected(HutatsuReaderModeReject.invalidBytes);
  }
  final keyScan = hutatsuPluginScanJsonKeys(raw);
  if (keyScan == HutatsuPluginJsonKeyScan.duplicate) {
    return rejected(HutatsuReaderModeReject.duplicateKey);
  }
  if (keyScan == HutatsuPluginJsonKeyScan.malformed) {
    return rejected(HutatsuReaderModeReject.notJsonObject);
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return rejected(HutatsuReaderModeReject.notJsonObject);
  }
  if (decoded is! Map<String, dynamic>) {
    return rejected(HutatsuReaderModeReject.notJsonObject);
  }
  if (hutatsuPluginHasCredentialField(decoded)) {
    return rejected(HutatsuReaderModeReject.credentialField);
  }
  final entryFieldReject = _checkClosedFields(
    decoded,
    _entryFields,
  );
  if (entryFieldReject != null) return rejected(entryFieldReject);
  final schemaVersion = decoded['schemaVersion'];
  if (schemaVersion is! int ||
      schemaVersion != hutatsuReaderModeSchemaVersion) {
    return rejected(HutatsuReaderModeReject.badSchemaVersion);
  }
  if (decoded['id'] != manifest.id ||
      decoded['version'] != manifest.version ||
      decoded['kind'] != HutatsuPluginKind.reader.name ||
      manifest.kind != HutatsuPluginKind.reader) {
    return rejected(HutatsuReaderModeReject.identityMismatch);
  }
  if (decoded['runtime'] != 'declarative') {
    return rejected(HutatsuReaderModeReject.badRuntime);
  }
  final hooks = decoded['hooks'];
  if (hooks is! List ||
      hooks.length != 1 ||
      hooks.single !=
          HutatsuPluginCapability.readingModeProvide.wireName ||
      !manifest.capabilities.contains(
        HutatsuPluginCapability.readingModeProvide,
      )) {
    return rejected(HutatsuReaderModeReject.badHooks);
  }
  final readingModeRaw = decoded['readingMode'];
  if (readingModeRaw is! Map<String, dynamic>) {
    return rejected(HutatsuReaderModeReject.badPack);
  }
  final readingModeFieldReject = _checkClosedFields(
    readingModeRaw,
    _readingModeFields,
  );
  if (readingModeFieldReject != null) {
    return rejected(readingModeFieldReject);
  }
  final presetsRaw = readingModeRaw['presets'];
  if (presetsRaw is! List ||
      presetsRaw.isEmpty ||
      presetsRaw.length > hutatsuReaderModeMaxPresets) {
    return rejected(HutatsuReaderModeReject.badPack);
  }
  final presets = <HutatsuReaderModePreset>[];
  for (final presetRaw in presetsRaw) {
    if (presetRaw is! Map<String, dynamic>) {
      return rejected(HutatsuReaderModeReject.badPack);
    }
    final presetFieldReject = _checkClosedFields(
      presetRaw,
      _presetFields,
      optional: const {'description'},
    );
    if (presetFieldReject != null) {
      return rejected(presetFieldReject);
    }
    final id = presetRaw['id'];
    final label = presetRaw['label'];
    final description = presetRaw['description'];
    if (id is! String ||
        label is! String ||
        (description != null && description is! String)) {
      return rejected(HutatsuReaderModeReject.badPack);
    }
    final themeRaw = presetRaw['theme'];
    final typographyRaw = presetRaw['typography'];
    final layoutRaw = presetRaw['layout'];
    if (themeRaw is! Map<String, dynamic> ||
        typographyRaw is! Map<String, dynamic> ||
        layoutRaw is! Map<String, dynamic>) {
      return rejected(HutatsuReaderModeReject.badPack);
    }
    final themeFieldReject = _checkClosedFields(
      themeRaw,
      _themeFields,
      optional: const {'accent'},
    );
    if (themeFieldReject != null) {
      return rejected(themeFieldReject);
    }
    final typographyFieldReject = _checkClosedFields(
      typographyRaw,
      _typographyFields,
    );
    if (typographyFieldReject != null) {
      return rejected(typographyFieldReject);
    }
    final layoutFieldReject = _checkClosedFields(
      layoutRaw,
      _layoutFields,
    );
    if (layoutFieldReject != null) {
      return rejected(layoutFieldReject);
    }
    final background = themeRaw['background'];
    final foreground = themeRaw['foreground'];
    final accent = themeRaw['accent'];
    if (background is! String ||
        foreground is! String ||
        (accent != null && accent is! String)) {
      return rejected(HutatsuReaderModeReject.badPack);
    }
    final fontFamilyRaw = typographyRaw['fontFamily'];
    final fontFamily = fontFamilyRaw is String
        ? hutatsuReaderModeFontFamilyFromWire(fontFamilyRaw)
        : null;
    final textAlignRaw = typographyRaw['textAlign'];
    final textAlign = textAlignRaw is String
        ? hutatsuReaderModeTextAlignFromWire(textAlignRaw)
        : null;
    final fontSizeSp = typographyRaw['fontSizeSp'];
    final fontWeight = typographyRaw['fontWeight'];
    final lineHeightPermille =
        typographyRaw['lineHeightPermille'];
    final letterSpacingPermille =
        typographyRaw['letterSpacingPermille'];
    final paragraphSpacingSp =
        typographyRaw['paragraphSpacingSp'];
    final hyphenation = typographyRaw['hyphenation'];
    // Tipe persis: double (termasuk 16.0) dan string
    // angka bukan int di JSON Dart, keduanya ditolak.
    if (fontFamily == null ||
        textAlign == null ||
        fontSizeSp is! int ||
        fontWeight is! int ||
        lineHeightPermille is! int ||
        letterSpacingPermille is! int ||
        paragraphSpacingSp is! int ||
        hyphenation is! bool) {
      return rejected(HutatsuReaderModeReject.badPack);
    }
    final pageModeRaw = layoutRaw['pageMode'];
    final pageMode = pageModeRaw is String
        ? hutatsuReaderModePageModeFromWire(pageModeRaw)
        : null;
    final marginDp = layoutRaw['marginDp'];
    final maxLineWidthChars = layoutRaw['maxLineWidthChars'];
    final columnCount = layoutRaw['columnCount'];
    if (pageMode == null ||
        marginDp is! int ||
        maxLineWidthChars is! int ||
        columnCount is! int) {
      return rejected(HutatsuReaderModeReject.badPack);
    }
    final appliesToRaw = presetRaw['appliesTo'];
    if (appliesToRaw is! List || appliesToRaw.isEmpty) {
      return rejected(HutatsuReaderModeReject.badPack);
    }
    final appliesTo = <HutatsuPluginReaderSourceKind>[];
    for (final sourceRaw in appliesToRaw) {
      final source = sourceRaw is String
          ? hutatsuPluginReaderSourceKindFromWire(sourceRaw)
          : null;
      if (source == null) {
        return rejected(HutatsuReaderModeReject.badPack);
      }
      appliesTo.add(source);
    }
    presets.add(
      HutatsuReaderModePreset(
        id: id,
        label: label,
        description: description as String?,
        theme: HutatsuReaderModeTheme(
          background: _normalizeColor(background),
          foreground: _normalizeColor(foreground),
          accent: accent == null
              ? null
              : _normalizeColor(accent as String),
        ),
        typography: HutatsuReaderModeTypography(
          fontFamily: fontFamily,
          fontSizeSp: fontSizeSp,
          fontWeight: fontWeight,
          lineHeightPermille: lineHeightPermille,
          letterSpacingPermille: letterSpacingPermille,
          paragraphSpacingSp: paragraphSpacingSp,
          textAlign: textAlign,
          hyphenation: hyphenation,
        ),
        layout: HutatsuReaderModeLayout(
          marginDp: marginDp,
          maxLineWidthChars: maxLineWidthChars,
          pageMode: pageMode,
          columnCount: columnCount,
        ),
        appliesTo: appliesTo,
      ),
    );
  }
  final pack = HutatsuReaderModePack(presets: presets);
  final invalid = hutatsuReaderModePackValidate(pack);
  if (invalid != null) return rejected(invalid);
  return HutatsuReaderModeResult.ok(pack);
}

enum HutatsuReaderModePhase { install, load }

enum HutatsuReaderModePrepareReject {
  identityNotLoaded,
  kidsProfile,
  incognito,
  notReaderKind,
  capabilityMissing,
  forbiddenCapability,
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
/// untuk jalur mode baca deklaratif: preset gaya
/// murni lokal, tanpa network, storage, unduhan,
/// notifikasi, atau konten chapter/halaman/subtitle
/// lain.
const Set<HutatsuPluginCapability>
    hutatsuReaderModeForbiddenCapabilities = {
  HutatsuPluginCapability.networkFetch,
  HutatsuPluginCapability.ownStorage,
  HutatsuPluginCapability.downloadWrite,
  HutatsuPluginCapability.notificationShow,
  HutatsuPluginCapability.chapterProvide,
  HutatsuPluginCapability.pageProvide,
  HutatsuPluginCapability.subtitleProvide,
};

/// Rencana paket preset terverifikasi yang
/// ditafsirkan host. Hanya ini yang keluar dari
/// prepare.
class HutatsuReaderModePlan {
  const HutatsuReaderModePlan({
    required this.pluginId,
    required this.version,
    required this.entrySha256,
    required this.pack,
  });

  final String pluginId;
  final String version;
  final String entrySha256;
  final HutatsuReaderModePack pack;
}

class HutatsuReaderModePrepareResult {
  const HutatsuReaderModePrepareResult.ok(this.plan)
      : reject = null,
        gateDecision = null,
        entryReject = null;
  const HutatsuReaderModePrepareResult.rejected(
    this.reject, {
    this.gateDecision,
    this.entryReject,
  }) : plan = null;

  final HutatsuReaderModePlan? plan;
  final HutatsuReaderModePrepareReject? reject;
  final HutatsuPluginGateDecision? gateDecision;
  final HutatsuReaderModeReject? entryReject;
  bool get isOk => plan != null;
}

/// Siapkan paket preset mode baca plugin untuk fase
/// install atau load. [entrySha256] adalah pin hash
/// entry yang terikat persetujuan (dari index/
/// manifest terverifikasi, bukan dihitung dari byte
/// yang baru diunduh). [consentBinding] wajib ada
/// dan cocok manifest persis. Fase load mewajibkan
/// [enabledForProfile] true (opt-in per profil,
/// default false, fail-closed) dan mengulang
/// seluruh pemeriksaan dari byte tersimpan, termasuk
/// gate sideload penuh. Manifest NSFW hanya lolos
/// gate bila toggle 18+ konteks menyala.
HutatsuReaderModePrepareResult
    hutatsuPluginPrepareReaderMode(
  HutatsuPluginGateContext context,
  HutatsuPluginManifest manifest, {
  required HutatsuReaderModePhase phase,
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
  HutatsuReaderModePrepareResult rejected(
    HutatsuReaderModePrepareReject reject, {
    HutatsuPluginGateDecision? gateDecision,
    HutatsuReaderModeReject? entryReject,
  }) =>
      HutatsuReaderModePrepareResult.rejected(
        reject,
        gateDecision: gateDecision,
        entryReject: entryReject,
      );

  // Konteks sebelum byte entry disentuh: profil
  // Kids/incognito/belum termuat tidak mendapat
  // bocoran isi preset.
  if (!context.identityLoaded) {
    return rejected(
      HutatsuReaderModePrepareReject.identityNotLoaded,
    );
  }
  if (context.isKids) {
    return rejected(HutatsuReaderModePrepareReject.kidsProfile);
  }
  if (context.isIncognito) {
    return rejected(HutatsuReaderModePrepareReject.incognito);
  }
  if (manifest.kind != HutatsuPluginKind.reader) {
    return rejected(
      HutatsuReaderModePrepareReject.notReaderKind,
    );
  }
  if (!manifest.capabilities.contains(
    HutatsuPluginCapability.readingModeProvide,
  )) {
    return rejected(
      HutatsuReaderModePrepareReject.capabilityMissing,
    );
  }
  if (manifest.capabilities.any(
    hutatsuReaderModeForbiddenCapabilities.contains,
  )) {
    return rejected(
      HutatsuReaderModePrepareReject.forbiddenCapability,
    );
  }
  if (consentBinding == null) {
    return rejected(
      HutatsuReaderModePrepareReject.consentBindingMissing,
    );
  }
  if (!consentBinding.matches(manifest)) {
    return rejected(
      HutatsuReaderModePrepareReject.consentBindingMismatch,
    );
  }
  if (!hutatsuPluginIsSha256(entrySha256)) {
    return rejected(
      HutatsuReaderModePrepareReject.entryPinMalformed,
    );
  }
  if (entryBytes.isEmpty) {
    return rejected(HutatsuReaderModePrepareReject.entryEmpty);
  }
  if (entryBytes.length > hutatsuReaderModeEntryMaxBytes) {
    return rejected(
      HutatsuReaderModePrepareReject.entryTooLarge,
    );
  }
  if (!hutatsuPluginHasValidByteValues(entryBytes)) {
    return rejected(
      HutatsuReaderModePrepareReject.entryInvalidBytes,
    );
  }
  // Hash entry terhadap pin SEBELUM entry ditafsirkan.
  if (hutatsuPluginVerifyArtifact(
        bytes: entryBytes,
        expectedSha256: entrySha256,
      ) !=
      HutatsuPluginHashVerdict.match) {
    return rejected(
      HutatsuReaderModePrepareReject.entryPinMismatch,
    );
  }
  final parsed = hutatsuPluginParseReaderModeEntry(
    entryBytes,
    manifest,
  );
  if (!parsed.isOk) {
    return rejected(
      HutatsuReaderModePrepareReject.entryInvalid,
      entryReject: parsed.reject,
    );
  }
  if (phase == HutatsuReaderModePhase.load &&
      !enabledForProfile) {
    return rejected(
      HutatsuReaderModePrepareReject.notEnabledForProfile,
    );
  }
  final isSideload = source == HutatsuPluginSource.manualSideload;
  final gate = hutatsuPluginGate(
    context,
    HutatsuPluginGateRequest(
      manifest: manifest,
      action: isSideload
          ? HutatsuPluginGateAction.sideload
          : phase == HutatsuReaderModePhase.install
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
      HutatsuReaderModePrepareReject.gateRejected,
      gateDecision: gate.decision,
    );
  }
  return HutatsuReaderModePrepareResult.ok(
    HutatsuReaderModePlan(
      pluginId: manifest.id,
      version: manifest.version,
      entrySha256: entrySha256,
      pack: parsed.pack!,
    ),
  );
}

/// Batas pengguna dari pengaturan aplikasi. Preset
/// plugin tidak pernah melampaui batas ini.
class HutatsuReaderModeUserLimits {
  const HutatsuReaderModeUserLimits({
    required this.minFontSizeSp,
    required this.maxFontSizeSp,
    required this.minLineHeightPermille,
    required this.minContrastPermille,
  });

  /// Ukuran font minimum pengguna, 12..32.
  final int minFontSizeSp;

  /// Ukuran font maksimum pengguna, min..32.
  final int maxFontSizeSp;

  /// Lantai tinggi baris pengguna, 1100..2500.
  final int minLineHeightPermille;

  /// Kontras minimum pengguna (permille), 4500..
  /// 21000; preset di bawahnya diblokir, bukan
  /// diwarnai ulang diam-diam.
  final int minContrastPermille;
}

enum HutatsuReaderModePlanBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  notOptedInForProfile,
  adultNeedsToggle,
  invalidPack,
  invalidUserLimits,
  presetNotFound,
  sourceNotApplicable,
  contrastBelowUserMinimum,
}

/// Penyesuaian jujur yang perencana terapkan karena
/// batas pengguna menang atas preset.
enum HutatsuReaderModeAdjustment {
  fontSizeRaisedToUserMinimum,
  fontSizeLoweredToUserMaximum,
  lineHeightRaisedToUserMinimum,
}

/// Gaya efektif yang host terapkan. Immutable;
/// tidak membawa teks bacaan apa pun.
class HutatsuReaderModeEffectiveStyle {
  HutatsuReaderModeEffectiveStyle({
    required this.presetId,
    required this.theme,
    required this.fontFamily,
    required this.fontSizeSp,
    required this.fontWeight,
    required this.lineHeightPermille,
    required this.letterSpacingPermille,
    required this.paragraphSpacingSp,
    required this.textAlign,
    required this.hyphenation,
    required this.layout,
    required this.contrastPermille,
    required List<HutatsuReaderModeAdjustment> adjustments,
  }) : adjustments =
            List<HutatsuReaderModeAdjustment>.unmodifiable(
              adjustments,
            );

  final String presetId;
  final HutatsuReaderModeTheme theme;
  final HutatsuReaderModeFontFamily fontFamily;

  /// Ukuran font efektif sesudah jepitan batas
  /// pengguna; host menerapkan skala teks sistem di
  /// atasnya.
  final int fontSizeSp;
  final int fontWeight;

  /// Tinggi baris efektif, tidak di bawah lantai
  /// pengguna.
  final int lineHeightPermille;
  final int letterSpacingPermille;
  final int paragraphSpacingSp;
  final HutatsuReaderModeTextAlign textAlign;
  final bool hyphenation;
  final HutatsuReaderModeLayout layout;

  /// Kontras teks/latar preset (permille), untuk
  /// ditampilkan jujur di pengaturan.
  final int contrastPermille;
  final List<HutatsuReaderModeAdjustment> adjustments;
}

class HutatsuReaderModeStyleResult {
  const HutatsuReaderModeStyleResult.ok(this.style)
      : block = null;
  const HutatsuReaderModeStyleResult.blocked(this.block)
      : style = null;

  final HutatsuReaderModeEffectiveStyle? style;
  final HutatsuReaderModePlanBlock? block;
  bool get isOk => style != null;
}

/// Rencanakan gaya efektif satu preset untuk jenis
/// sumber ini. Tanpa teks bacaan: hanya jenis
/// sumber, flag dewasa, dan id preset pilihan
/// pengguna yang masuk. Gate identitas/Kids/
/// incognito/opt-in fail-closed sebelum preset
/// dicari; paket manual divalidasi ulang; konten
/// dewasa tanpa toggle 18+ diblokir; batas pengguna
/// menang dan penyesuaiannya dilaporkan.
HutatsuReaderModeStyleResult hutatsuPluginPlanReaderMode(
  HutatsuPluginGateContext context,
  HutatsuReaderModePack pack, {
  required bool optedInForProfile,
  required bool isAdultContent,
  required String presetId,
  required HutatsuPluginReaderSourceKind sourceKind,
  required HutatsuReaderModeUserLimits userLimits,
}) {
  HutatsuReaderModeStyleResult blocked(
    HutatsuReaderModePlanBlock block,
  ) =>
      HutatsuReaderModeStyleResult.blocked(block);

  if (!context.identityLoaded) {
    return blocked(HutatsuReaderModePlanBlock.identityNotLoaded);
  }
  if (context.isKids) {
    return blocked(HutatsuReaderModePlanBlock.kidsProfile);
  }
  if (context.isIncognito) {
    return blocked(HutatsuReaderModePlanBlock.incognito);
  }
  if (!optedInForProfile) {
    return blocked(
      HutatsuReaderModePlanBlock.notOptedInForProfile,
    );
  }
  if (isAdultContent && !context.adultToggle18) {
    return blocked(HutatsuReaderModePlanBlock.adultNeedsToggle);
  }
  if (hutatsuReaderModePackValidate(pack) != null) {
    return blocked(HutatsuReaderModePlanBlock.invalidPack);
  }
  if (userLimits.minFontSizeSp <
          hutatsuReaderModeMinFontSizeSp ||
      userLimits.maxFontSizeSp >
          hutatsuReaderModeMaxFontSizeSp ||
      userLimits.minFontSizeSp > userLimits.maxFontSizeSp ||
      userLimits.minLineHeightPermille <
          hutatsuReaderModeMinLineHeightPermille ||
      userLimits.minLineHeightPermille >
          hutatsuReaderModeMaxLineHeightPermille ||
      userLimits.minContrastPermille <
          hutatsuReaderModeMinContrastPermille ||
      userLimits.minContrastPermille > 21000) {
    return blocked(HutatsuReaderModePlanBlock.invalidUserLimits);
  }
  HutatsuReaderModePreset? preset;
  for (final candidate in pack.presets) {
    if (candidate.id == presetId) {
      preset = candidate;
      break;
    }
  }
  if (preset == null) {
    return blocked(HutatsuReaderModePlanBlock.presetNotFound);
  }
  if (!preset.appliesTo.contains(sourceKind)) {
    return blocked(
      HutatsuReaderModePlanBlock.sourceNotApplicable,
    );
  }
  final contrast = hutatsuReaderModeContrastPermille(
    preset.theme.foreground,
    preset.theme.background,
  );
  if (contrast < userLimits.minContrastPermille) {
    return blocked(
      HutatsuReaderModePlanBlock.contrastBelowUserMinimum,
    );
  }
  final adjustments = <HutatsuReaderModeAdjustment>[];
  var fontSizeSp = preset.typography.fontSizeSp;
  if (fontSizeSp < userLimits.minFontSizeSp) {
    fontSizeSp = userLimits.minFontSizeSp;
    adjustments.add(
      HutatsuReaderModeAdjustment.fontSizeRaisedToUserMinimum,
    );
  } else if (fontSizeSp > userLimits.maxFontSizeSp) {
    fontSizeSp = userLimits.maxFontSizeSp;
    adjustments.add(
      HutatsuReaderModeAdjustment.fontSizeLoweredToUserMaximum,
    );
  }
  var lineHeightPermille = preset.typography.lineHeightPermille;
  if (lineHeightPermille < userLimits.minLineHeightPermille) {
    lineHeightPermille = userLimits.minLineHeightPermille;
    adjustments.add(
      HutatsuReaderModeAdjustment.lineHeightRaisedToUserMinimum,
    );
  }
  return HutatsuReaderModeStyleResult.ok(
    HutatsuReaderModeEffectiveStyle(
      presetId: preset.id,
      theme: preset.theme,
      fontFamily: preset.typography.fontFamily,
      fontSizeSp: fontSizeSp,
      fontWeight: preset.typography.fontWeight,
      lineHeightPermille: lineHeightPermille,
      letterSpacingPermille:
          preset.typography.letterSpacingPermille,
      paragraphSpacingSp: preset.typography.paragraphSpacingSp,
      textAlign: preset.typography.textAlign,
      hyphenation: preset.typography.hyphenation,
      layout: preset.layout,
      contrastPermille: contrast,
      adjustments: adjustments,
    ),
  );
}
