/// Lapisan plugin subtitle deklaratif di atas fondasi
/// plugin Hutatsu dan hook player yang sudah ada:
/// preset gaya, offset waktu, dan preferensi sumber
/// subtitle yang ditafsirkan host.
///
/// Dart murni: dokumen preset ketat, registry, dan
/// pembangun rencana subtitle immutable. Ini BUKAN
/// eksekusi kode pihak ketiga dan BUKAN penyedia
/// subtitle: tidak ada callback, hook, network, URL,
/// path file, atau kode plugin yang dijalankan di
/// sini. Hook cue callback tetap milik
/// hutatsu_plugin_player.dart; modul ini hanya data
/// deklaratif yang dipilih pengguna. Seam eksekusi
/// deklaratif entrySha256 (ronde box7, belum merge ke
/// branch ini) wajib memverifikasi byte entry preset
/// terhadap manifest sebelum dokumen ini di-parse
/// saat merge; modul ini tidak mengklaim verifikasi
/// itu sudah terhubung.
///
/// Rentang gaya mencerminkan permukaan subtitle
/// aplikasi nyata (PlaybackPrefs + pemilih gaya):
/// skala teks, posisi vertikal 0..100 (bawaan 95),
/// warna #RRGGBBAA, opasitas teks 0.1..1, opasitas
/// latar 0..1, lebar outline 0..8, enam preset
/// outline yang sama, font hanya dari daftar font
/// bawaan aplikasi (enum tertutup, bukan nama/path/
/// URL font bebas), dan offset dibatasi ±60 detik
/// sama seperti clamp delay subtitle aplikasi.
/// Sumber adalah enum tertutup: trek tertanam, file
/// eksternal pilihan pengguna, atau layanan online
/// resmi aplikasi. Plugin tidak bisa menunjuk
/// endpoint, query, judul, atau kredensial apa pun;
/// kunci API layanan online (mis. OpenSubtitles)
/// tetap milik pengguna di aplikasi dan tidak pernah
/// menyeberang ke plugin. Preset yang menyebut
/// sumber online resmi wajib kemampuan networkFetch
/// sensitif di manifest (persetujuan eksplisit
/// terikat manifest persis di gate fondasi), opt-in
/// pengguna per pemakaian, dan klaim host bahwa
/// sumber online diizinkan pengguna di aplikasi.
library;

import 'dart:convert';

import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';

/// Batas registry dan dokumen preset. Semua
/// ditegakkan fail-closed.
const int hutatsuSubtitlePluginMaxPlugins = 32;
const int hutatsuSubtitlePluginMaxPresetsPerPlugin = 8;
const int hutatsuSubtitlePluginMinPriority = -100;
const int hutatsuSubtitlePluginMaxPriority = 100;
const int hutatsuSubtitlePluginPresetMaxBytes = 64 * 1024;
const int hutatsuSubtitlePluginPresetSchemaVersion = 1;
const int hutatsuSubtitlePluginMaxNameLength = 80;
const int hutatsuSubtitlePluginMaxLanguages = 8;

/// Offset waktu subtitle, positif = cue tampil lebih
/// lambat. Batas ±60 detik sama seperti clamp delay
/// subtitle aplikasi; di luar itu ditolak, bukan
/// di-clamp diam-diam.
const int hutatsuSubtitlePluginMaxOffsetMs = 60 * 1000;
const double hutatsuSubtitlePluginMinScale = 0.5;
const double hutatsuSubtitlePluginMaxScale = 2.0;
const double hutatsuSubtitlePluginMaxOutlineWidth = 8.0;
const double hutatsuSubtitlePluginMinTextOpacity = 0.1;

/// Preset outline yang sama dengan pemilih gaya
/// aplikasi (kSubtitleOutlineTypes).
enum HutatsuSubtitlePluginOutline {
  none,
  soft,
  outline,
  bold,
  shadow,
  glow,
}

/// Sumber subtitle deklaratif. Enum tertutup: tidak
/// ada URL, host, atau endpoint bebas. officialOnline
/// adalah layanan online resmi aplikasi yang
/// dipegang host dengan kunci pengguna sendiri.
enum HutatsuSubtitlePluginSource {
  embeddedTrack,
  externalFile,
  officialOnline,
}

/// Format file subtitle yang diterima host
/// (penggeser waktu aplikasi menangani ketiganya).
enum HutatsuSubtitlePluginFormat {
  srt,
  webVtt,
  ass,
}

/// Font subtitle: hanya font bawaan aplikasi
/// (kBundledSubtitleFonts). Enum tertutup supaya
/// plugin tidak bisa menunjuk file/URL font atau
/// memicu unduhan font atas nama pengguna.
enum HutatsuSubtitlePluginFont {
  appDefault,
  inter,
  poppins,
  roboto,
  openSans,
  lato,
  montserrat,
  nunito,
  rubik,
  notoSans,
  sourceSans3,
}

/// Nama keluarga font aplikasi per enum di atas;
/// appDefault adalah string kosong (default mpv),
/// sama seperti daftar bawaan aplikasi.
const Map<HutatsuSubtitlePluginFont, String>
    hutatsuSubtitlePluginFontFamilies = {
  HutatsuSubtitlePluginFont.appDefault: '',
  HutatsuSubtitlePluginFont.inter: 'Inter',
  HutatsuSubtitlePluginFont.poppins: 'Poppins',
  HutatsuSubtitlePluginFont.roboto: 'Roboto',
  HutatsuSubtitlePluginFont.openSans: 'Open Sans',
  HutatsuSubtitlePluginFont.lato: 'Lato',
  HutatsuSubtitlePluginFont.montserrat: 'Montserrat',
  HutatsuSubtitlePluginFont.nunito: 'Nunito',
  HutatsuSubtitlePluginFont.rubik: 'Rubik',
  HutatsuSubtitlePluginFont.notoSans: 'Noto Sans',
  HutatsuSubtitlePluginFont.sourceSans3: 'Source Sans 3',
};

/// Alasan dokumen preset ditolak parser.
enum HutatsuSubtitlePresetReject {
  tooLarge,
  invalidBytes,
  notJsonObject,
  duplicateKey,
  credentialField,
  unknownField,
  missingField,
  badSchemaVersion,
  badPluginId,
  badPluginVersion,
  badPresetId,
  badName,
  badLanguages,
  badSources,
  badFormats,
  badOffset,
  badScale,
  badPosition,
  badFont,
  badTextColor,
  badOutlineColor,
  badOutline,
  badOutlineWidth,
  badTextOpacity,
  badBackgroundOpacity,
  badHearingImpaired,
  badForcedOnly,
  badAdult,
}

/// Alasan pendaftaran ditolak (fail-closed).
enum HutatsuSubtitleRegisterReject {
  gateDenied,
  notPlayerKind,
  installActionNotActivation,
  missingSubtitleCapability,
  missingNetworkCapability,
  noPresets,
  tooManyPresets,
  invalidPreset,
  presetIdentityMismatch,
  adultPresetNeedsNsfwPlugin,
  duplicatePresetId,
  duplicatePluginId,
  registryFull,
  badPriority,
}

/// Alasan rencana subtitle tidak dibuat. Tidak
/// pernah memuat judul, URL, atau isi media.
enum HutatsuSubtitlePlanBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  presetNotFound,
  presetInactive,
  notOptedIn,
  badRequestedLanguage,
  languageNotInPreset,
  onlineSourceNotAllowed,
  adultNeedsToggle,
  adultNotInPreset,
}

/// Satu preset subtitle deklaratif terikat identitas
/// plugin (id + versi manifest persis). Semua nilai
/// gaya sudah ter-cap; host menafsirkannya ke
/// permukaan gaya subtitle aplikasi yang ada.
class HutatsuSubtitlePluginPreset {
  HutatsuSubtitlePluginPreset({
    required this.pluginId,
    required this.pluginVersion,
    required this.presetId,
    required this.name,
    required List<String> languages,
    required List<HutatsuSubtitlePluginSource> sources,
    required List<HutatsuSubtitlePluginFormat> formats,
    this.offsetMs = 0,
    this.scale = 1.0,
    this.positionPercent = 95,
    this.font = HutatsuSubtitlePluginFont.appDefault,
    this.textColorHex = '#FFFFFFFF',
    this.outlineColorHex = '#000000FF',
    this.outline = HutatsuSubtitlePluginOutline.soft,
    this.outlineWidth = 2.0,
    this.textOpacity = 1.0,
    this.backgroundOpacity = 0.0,
    this.hearingImpaired = false,
    this.forcedOnly = false,
    this.adult = false,
  })  : languages = List.unmodifiable(languages),
        sources = List.unmodifiable(sources),
        formats = List.unmodifiable(formats);

  final String pluginId;
  final String pluginVersion;
  final String presetId;
  final String name;

  /// Tag bahasa gaya BCP 47 yang ditawarkan preset,
  /// mis. `id`, `en`, `zh-Hant`. Urutan adalah urutan
  /// preferensi deklaratif plugin.
  final List<String> languages;

  /// Sumber yang boleh dipakai, urutan preferensi.
  final List<HutatsuSubtitlePluginSource> sources;
  final List<HutatsuSubtitlePluginFormat> formats;

  /// Offset waktu ms, positif = cue lebih lambat.
  final int offsetMs;

  /// Pengali ukuran teks subtitle.
  final double scale;

  /// Posisi vertikal 0 (atas) .. 100 (bawah).
  final int positionPercent;
  final HutatsuSubtitlePluginFont font;

  /// Warna teks #RRGGBBAA, alpha minimum 0x1A
  /// (subtitle nyaris tak terlihat ditolak).
  final String textColorHex;
  final String outlineColorHex;
  final HutatsuSubtitlePluginOutline outline;
  final double outlineWidth;
  final double textOpacity;
  final double backgroundOpacity;

  /// Utamakan trek SDH/hearing-impaired bila ada.
  final bool hearingImpaired;

  /// Hanya trek forced (terjemahan paksa) yang boleh.
  final bool forcedOnly;

  /// Preset dewasa: hanya sah pada plugin NSFW dan
  /// hanya aktif saat toggle 18+ menyala.
  final bool adult;

  bool get usesOnlineSource =>
      sources.contains(HutatsuSubtitlePluginSource.officialOnline);
}

class HutatsuSubtitlePresetResult {
  const HutatsuSubtitlePresetResult.ok(this.preset)
      : reject = null;
  const HutatsuSubtitlePresetResult.rejected(this.reject)
      : preset = null;

  final HutatsuSubtitlePluginPreset? preset;
  final HutatsuSubtitlePresetReject? reject;
  bool get isOk => preset != null;
}

const Set<String> _presetFields = {
  'schemaVersion',
  'pluginId',
  'pluginVersion',
  'presetId',
  'name',
  'languages',
  'sources',
  'formats',
  'offsetMs',
  'scale',
  'positionPercent',
  'font',
  'textColorHex',
  'outlineColorHex',
  'outline',
  'outlineWidth',
  'textOpacity',
  'backgroundOpacity',
  'hearingImpaired',
  'forcedOnly',
  'adult',
};

const Set<String> _presetRequiredFields = {
  'schemaVersion',
  'pluginId',
  'pluginVersion',
  'presetId',
  'name',
  'languages',
  'sources',
  'formats',
};

final RegExp _presetIdPattern =
    RegExp(r'^[a-z][a-z0-9]*(-[a-z0-9]+)*$');
final RegExp _languageTagPattern =
    RegExp(r'^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})*$');
final RegExp _colorHexPattern =
    RegExp(r'^#[0-9A-Fa-f]{8}$');

/// Parse dokumen preset ketat dari byte entry.
/// Field tak dikenal, kunci duplikat (termasuk
/// bersarang), field kredensial, dan tipe longgar
/// (double/bool untuk int, string untuk angka)
/// ditolak fail-closed.
HutatsuSubtitlePresetResult hutatsuSubtitlePluginParsePreset(
  List<int> bytes,
) {
  HutatsuSubtitlePresetResult reject(
    HutatsuSubtitlePresetReject reason,
  ) =>
      HutatsuSubtitlePresetResult.rejected(reason);

  if (bytes.length > hutatsuSubtitlePluginPresetMaxBytes) {
    return reject(HutatsuSubtitlePresetReject.tooLarge);
  }
  for (final byte in bytes) {
    if (byte < 0 || byte > 255) {
      return reject(HutatsuSubtitlePresetReject.invalidBytes);
    }
  }
  final String raw;
  try {
    raw = utf8.decode(bytes);
  } on FormatException {
    return reject(HutatsuSubtitlePresetReject.invalidBytes);
  }
  final scan = hutatsuPluginScanJsonKeys(raw);
  if (scan == HutatsuPluginJsonKeyScan.duplicate) {
    return reject(HutatsuSubtitlePresetReject.duplicateKey);
  }
  if (scan != HutatsuPluginJsonKeyScan.ok) {
    return reject(HutatsuSubtitlePresetReject.notJsonObject);
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return reject(HutatsuSubtitlePresetReject.notJsonObject);
  }
  if (decoded is! Map<String, dynamic>) {
    return reject(HutatsuSubtitlePresetReject.notJsonObject);
  }
  if (hutatsuPluginHasCredentialField(decoded)) {
    return reject(HutatsuSubtitlePresetReject.credentialField);
  }
  for (final key in decoded.keys) {
    if (!_presetFields.contains(key)) {
      return reject(HutatsuSubtitlePresetReject.unknownField);
    }
  }
  for (final field in _presetRequiredFields) {
    if (!decoded.containsKey(field)) {
      return reject(HutatsuSubtitlePresetReject.missingField);
    }
  }
  final schemaVersion = decoded['schemaVersion'];
  if (schemaVersion is! int ||
      schemaVersion !=
          hutatsuSubtitlePluginPresetSchemaVersion) {
    return reject(
      HutatsuSubtitlePresetReject.badSchemaVersion,
    );
  }
  final pluginId = decoded['pluginId'];
  if (pluginId is! String ||
      !hutatsuPluginIsValidId(pluginId)) {
    return reject(HutatsuSubtitlePresetReject.badPluginId);
  }
  final pluginVersion = decoded['pluginVersion'];
  if (pluginVersion is! String ||
      !hutatsuPluginIsSemver(pluginVersion)) {
    return reject(
      HutatsuSubtitlePresetReject.badPluginVersion,
    );
  }
  final presetId = decoded['presetId'];
  if (presetId is! String || !_validPresetId(presetId)) {
    return reject(HutatsuSubtitlePresetReject.badPresetId);
  }
  final name = decoded['name'];
  if (name is! String ||
      !hutatsuPluginIsValidText(
        name,
        hutatsuSubtitlePluginMaxNameLength,
      )) {
    return reject(HutatsuSubtitlePresetReject.badName);
  }
  final languages = _parseLanguages(decoded['languages']);
  if (languages == null) {
    return reject(HutatsuSubtitlePresetReject.badLanguages);
  }
  final sources = _parseEnumList(
    decoded['sources'],
    HutatsuSubtitlePluginSource.values,
  );
  if (sources == null) {
    return reject(HutatsuSubtitlePresetReject.badSources);
  }
  final formats = _parseEnumList(
    decoded['formats'],
    HutatsuSubtitlePluginFormat.values,
  );
  if (formats == null) {
    return reject(HutatsuSubtitlePresetReject.badFormats);
  }
  final offsetRaw = decoded['offsetMs'];
  if (offsetRaw != null && offsetRaw is! int) {
    return reject(HutatsuSubtitlePresetReject.badOffset);
  }
  final scale = _parseNumber(decoded['scale']);
  if (scale.invalid) {
    return reject(HutatsuSubtitlePresetReject.badScale);
  }
  final positionRaw = decoded['positionPercent'];
  if (positionRaw != null && positionRaw is! int) {
    return reject(HutatsuSubtitlePresetReject.badPosition);
  }
  final font = _parseEnum(
    decoded['font'],
    HutatsuSubtitlePluginFont.values,
  );
  if (font.invalid) {
    return reject(HutatsuSubtitlePresetReject.badFont);
  }
  final textColor = decoded['textColorHex'];
  if (textColor != null && textColor is! String) {
    return reject(HutatsuSubtitlePresetReject.badTextColor);
  }
  final outlineColor = decoded['outlineColorHex'];
  if (outlineColor != null && outlineColor is! String) {
    return reject(
      HutatsuSubtitlePresetReject.badOutlineColor,
    );
  }
  final outline = _parseEnum(
    decoded['outline'],
    HutatsuSubtitlePluginOutline.values,
  );
  if (outline.invalid) {
    return reject(HutatsuSubtitlePresetReject.badOutline);
  }
  final outlineWidth = _parseNumber(decoded['outlineWidth']);
  if (outlineWidth.invalid) {
    return reject(
      HutatsuSubtitlePresetReject.badOutlineWidth,
    );
  }
  final textOpacity = _parseNumber(decoded['textOpacity']);
  if (textOpacity.invalid) {
    return reject(
      HutatsuSubtitlePresetReject.badTextOpacity,
    );
  }
  final backgroundOpacity =
      _parseNumber(decoded['backgroundOpacity']);
  if (backgroundOpacity.invalid) {
    return reject(
      HutatsuSubtitlePresetReject.badBackgroundOpacity,
    );
  }
  final hearingRaw = decoded['hearingImpaired'];
  if (hearingRaw != null && hearingRaw is! bool) {
    return reject(
      HutatsuSubtitlePresetReject.badHearingImpaired,
    );
  }
  final forcedRaw = decoded['forcedOnly'];
  if (forcedRaw != null && forcedRaw is! bool) {
    return reject(HutatsuSubtitlePresetReject.badForcedOnly);
  }
  final adultRaw = decoded['adult'];
  if (adultRaw != null && adultRaw is! bool) {
    return reject(HutatsuSubtitlePresetReject.badAdult);
  }

  final preset = HutatsuSubtitlePluginPreset(
    pluginId: pluginId,
    pluginVersion: pluginVersion,
    presetId: presetId,
    name: name,
    languages: languages,
    sources: sources,
    formats: formats,
    offsetMs: offsetRaw as int? ?? 0,
    scale: scale.value ?? 1.0,
    positionPercent: positionRaw as int? ?? 95,
    font: font.value ?? HutatsuSubtitlePluginFont.appDefault,
    textColorHex:
        (textColor as String? ?? '#FFFFFFFF').toUpperCase(),
    outlineColorHex:
        (outlineColor as String? ?? '#000000FF').toUpperCase(),
    outline:
        outline.value ?? HutatsuSubtitlePluginOutline.soft,
    outlineWidth: outlineWidth.value ?? 2.0,
    textOpacity: textOpacity.value ?? 1.0,
    backgroundOpacity: backgroundOpacity.value ?? 0.0,
    hearingImpaired: hearingRaw == true,
    forcedOnly: forcedRaw == true,
    adult: adultRaw == true,
  );
  final invalid = _validatePreset(preset);
  if (invalid != null) return reject(invalid);
  return HutatsuSubtitlePresetResult.ok(preset);
}

bool _validPresetId(String presetId) =>
    presetId.length >= 3 &&
    presetId.length <= 64 &&
    _presetIdPattern.hasMatch(presetId);

bool _validLanguageTag(String tag) =>
    tag.length <= 35 && _languageTagPattern.hasMatch(tag);

List<String>? _parseLanguages(Object? raw) {
  if (raw is! List) return null;
  final parsed = <String>[];
  for (final entry in raw) {
    if (entry is! String) return null;
    parsed.add(entry);
  }
  return parsed;
}

class _EnumParse<T extends Enum> {
  const _EnumParse(this.value, this.invalid);
  final T? value;
  final bool invalid;
}

_EnumParse<T> _parseEnum<T extends Enum>(
  Object? raw,
  List<T> values,
) {
  if (raw == null) return _EnumParse<T>(null, false);
  if (raw is! String) return _EnumParse<T>(null, true);
  for (final value in values) {
    if (value.name == raw) return _EnumParse<T>(value, false);
  }
  return _EnumParse<T>(null, true);
}

List<T>? _parseEnumList<T extends Enum>(
  Object? raw,
  List<T> values,
) {
  if (raw is! List) return null;
  final parsed = <T>[];
  for (final entry in raw) {
    final value = _parseEnum(entry, values);
    if (value.invalid || value.value == null) return null;
    parsed.add(value.value!);
  }
  return parsed;
}

class _NumberParse {
  const _NumberParse(this.value, this.invalid);
  final double? value;
  final bool invalid;
}

/// Angka JSON gaya: int dan double sama-sama angka
/// sah; bool/string ditolak, bukan dilonggarkan.
_NumberParse _parseNumber(Object? raw) {
  if (raw == null) return const _NumberParse(null, false);
  if (raw is int) return _NumberParse(raw.toDouble(), false);
  if (raw is double) return _NumberParse(raw, false);
  return const _NumberParse(null, true);
}

/// Alpha minimum warna yang benar-benar digambar:
/// sejalan opasitas teks minimum aplikasi (0.1),
/// supaya kombinasi alpha warna rendah + opasitas
/// rendah tidak menghasilkan subtitle nyaris tak
/// terlihat yang lolos cap masing-masing.
const int _minDrawnAlpha = 26;

bool _validColorHex(String hex, {required bool drawn}) {
  if (!_colorHexPattern.hasMatch(hex)) return false;
  if (!drawn) return true;
  final alpha = int.parse(hex.substring(7), radix: 16);
  return alpha >= _minDrawnAlpha;
}

/// Validasi nilai preset utuh; dipakai parser dan
/// registry supaya preset yang dibangun manual
/// melewati parser tetap diperiksa sama ketatnya.
HutatsuSubtitlePresetReject? _validatePreset(
  HutatsuSubtitlePluginPreset preset,
) {
  if (!hutatsuPluginIsValidId(preset.pluginId)) {
    return HutatsuSubtitlePresetReject.badPluginId;
  }
  if (!hutatsuPluginIsSemver(preset.pluginVersion)) {
    return HutatsuSubtitlePresetReject.badPluginVersion;
  }
  if (!_validPresetId(preset.presetId)) {
    return HutatsuSubtitlePresetReject.badPresetId;
  }
  if (!hutatsuPluginIsValidText(
        preset.name,
        hutatsuSubtitlePluginMaxNameLength,
      ) ||
      hutatsuPluginClaimsHutatsuOfficial(preset.name)) {
    return HutatsuSubtitlePresetReject.badName;
  }
  if (preset.languages.isEmpty ||
      preset.languages.length >
          hutatsuSubtitlePluginMaxLanguages) {
    return HutatsuSubtitlePresetReject.badLanguages;
  }
  final seenLanguages = <String>{};
  for (final tag in preset.languages) {
    if (!_validLanguageTag(tag) ||
        !seenLanguages.add(tag.toLowerCase())) {
      return HutatsuSubtitlePresetReject.badLanguages;
    }
  }
  if (preset.sources.isEmpty ||
      preset.sources.length >
          HutatsuSubtitlePluginSource.values.length ||
      preset.sources.toSet().length != preset.sources.length) {
    return HutatsuSubtitlePresetReject.badSources;
  }
  if (preset.formats.isEmpty ||
      preset.formats.length >
          HutatsuSubtitlePluginFormat.values.length ||
      preset.formats.toSet().length != preset.formats.length) {
    return HutatsuSubtitlePresetReject.badFormats;
  }
  if (preset.offsetMs < -hutatsuSubtitlePluginMaxOffsetMs ||
      preset.offsetMs > hutatsuSubtitlePluginMaxOffsetMs) {
    return HutatsuSubtitlePresetReject.badOffset;
  }
  if (!preset.scale.isFinite ||
      preset.scale < hutatsuSubtitlePluginMinScale ||
      preset.scale > hutatsuSubtitlePluginMaxScale) {
    return HutatsuSubtitlePresetReject.badScale;
  }
  if (preset.positionPercent < 0 ||
      preset.positionPercent > 100) {
    return HutatsuSubtitlePresetReject.badPosition;
  }
  if (!_validColorHex(preset.textColorHex, drawn: true)) {
    return HutatsuSubtitlePresetReject.badTextColor;
  }
  // Warna outline hanya wajib terlihat bila gaya
  // outline benar-benar menggambarnya; outline none
  // boleh membawa warna apa pun yang sah formatnya.
  if (!_validColorHex(
    preset.outlineColorHex,
    drawn: preset.outline != HutatsuSubtitlePluginOutline.none,
  )) {
    return HutatsuSubtitlePresetReject.badOutlineColor;
  }
  if (!preset.outlineWidth.isFinite ||
      preset.outlineWidth < 0 ||
      preset.outlineWidth >
          hutatsuSubtitlePluginMaxOutlineWidth) {
    return HutatsuSubtitlePresetReject.badOutlineWidth;
  }
  // Gaya outline dan lebarnya wajib konsisten supaya
  // dua renderer host tidak menafsirkan preset yang
  // sama secara berbeda: none berarti lebar 0, gaya
  // lain berarti lebar nyata.
  if (preset.outline == HutatsuSubtitlePluginOutline.none &&
      preset.outlineWidth != 0) {
    return HutatsuSubtitlePresetReject.badOutlineWidth;
  }
  if (preset.outline != HutatsuSubtitlePluginOutline.none &&
      preset.outlineWidth == 0) {
    return HutatsuSubtitlePresetReject.badOutlineWidth;
  }
  if (!preset.textOpacity.isFinite ||
      preset.textOpacity <
          hutatsuSubtitlePluginMinTextOpacity ||
      preset.textOpacity > 1.0) {
    return HutatsuSubtitlePresetReject.badTextOpacity;
  }
  if (!preset.backgroundOpacity.isFinite ||
      preset.backgroundOpacity < 0 ||
      preset.backgroundOpacity > 1.0) {
    return HutatsuSubtitlePresetReject.badBackgroundOpacity;
  }
  return null;
}

/// Rencana subtitle immutable untuk host player.
/// Host menerapkannya lewat permukaan yang sudah ada
/// (gaya PlaybackPrefs/pemilih gaya, penggeser waktu
/// subtitle, pemilih trek/file, layanan online resmi
/// dengan kunci pengguna sendiri); rencana ini tidak
/// membawa judul, URL, path, query, atau kredensial,
/// dan toString-nya hanya id + sumber.
class HutatsuSubtitlePluginPlan {
  HutatsuSubtitlePluginPlan({
    required this.pluginId,
    required this.presetId,
    required List<String> languages,
    required List<HutatsuSubtitlePluginSource> sources,
    required List<HutatsuSubtitlePluginFormat> formats,
    required this.offsetMs,
    required this.scale,
    required this.positionPercent,
    required this.font,
    required this.textColorHex,
    required this.outlineColorHex,
    required this.outline,
    required this.outlineWidth,
    required this.textOpacity,
    required this.backgroundOpacity,
    required this.hearingImpaired,
    required this.forcedOnly,
    required this.adult,
  })  : languages = List.unmodifiable(languages),
        sources = List.unmodifiable(sources),
        formats = List.unmodifiable(formats);

  final String pluginId;
  final String presetId;
  final List<String> languages;
  final List<HutatsuSubtitlePluginSource> sources;
  final List<HutatsuSubtitlePluginFormat> formats;
  final int offsetMs;
  final double scale;
  final int positionPercent;
  final HutatsuSubtitlePluginFont font;
  final String textColorHex;
  final String outlineColorHex;
  final HutatsuSubtitlePluginOutline outline;
  final double outlineWidth;
  final double textOpacity;
  final double backgroundOpacity;
  final bool hearingImpaired;
  final bool forcedOnly;

  /// Hanya true bila item dewasa direncanakan pada
  /// preset dewasa saat toggle 18+ menyala.
  final bool adult;

  bool get usesOnlineSource =>
      sources.contains(HutatsuSubtitlePluginSource.officialOnline);

  @override
  String toString() =>
      'HutatsuSubtitlePluginPlan($pluginId/$presetId, '
      'sources: ${sources.map((s) => s.name).join(',')}, '
      'offsetMs: $offsetMs)';
}

class HutatsuSubtitlePlanResult {
  const HutatsuSubtitlePlanResult.planned(this.plan)
      : block = null;
  const HutatsuSubtitlePlanResult.blocked(this.block)
      : plan = null;

  final HutatsuSubtitlePluginPlan? plan;
  final HutatsuSubtitlePlanBlock? block;
  bool get isPlanned => plan != null;
}

/// Ringkasan preset yang boleh ditampilkan pemilih
/// preset. Preset dewasa tidak pernah masuk daftar
/// saat toggle 18+ mati.
class HutatsuSubtitlePresetSummary {
  const HutatsuSubtitlePresetSummary({
    required this.pluginId,
    required this.presetId,
    required this.name,
    required this.languages,
    required this.usesOnlineSource,
    required this.adult,
  });

  final String pluginId;
  final String presetId;
  final String name;
  final List<String> languages;
  final bool usesOnlineSource;
  final bool adult;
}

class HutatsuSubtitlePresetListResult {
  HutatsuSubtitlePresetListResult({
    required this.block,
    required List<HutatsuSubtitlePresetSummary> presets,
  }) : presets = List.unmodifiable(presets);

  final HutatsuSubtitlePlanBlock? block;
  final List<HutatsuSubtitlePresetSummary> presets;
  bool get isBlocked => block != null;
}

class HutatsuSubtitleRegisterResult {
  const HutatsuSubtitleRegisterResult.ok()
      : reject = null,
        gateDecision = null,
        presetReject = null;
  const HutatsuSubtitleRegisterResult.rejected(
    this.reject, {
    this.gateDecision,
    this.presetReject,
  });

  final HutatsuSubtitleRegisterReject? reject;

  /// Keputusan gate fondasi bila [reject] adalah
  /// [HutatsuSubtitleRegisterReject.gateDenied].
  final HutatsuPluginGateDecision? gateDecision;

  /// Rincian preset rusak bila [reject] adalah
  /// [HutatsuSubtitleRegisterReject.invalidPreset].
  final HutatsuSubtitlePresetReject? presetReject;
  bool get isOk => reject == null;
}

class _Registration {
  const _Registration({
    required this.manifest,
    required this.presets,
    required this.priority,
  });

  final HutatsuPluginManifest manifest;
  final List<HutatsuSubtitlePluginPreset> presets;
  final int priority;
}

/// Registry plugin subtitle deklaratif. Urutan
/// deterministik: prioritas menaik, seri dipecah id
/// plugin lalu id preset leksikografis.
class HutatsuSubtitlePluginRegistry {
  final Map<String, _Registration> _byId = {};

  int get length => _byId.length;

  List<String> get pluginIds {
    final ordered = _ordered();
    return List.unmodifiable(
      ordered.map((r) => r.manifest.id),
    );
  }

  bool unregister(String pluginId) =>
      _byId.remove(pluginId) != null;

  void clear() => _byId.clear();

  /// Daftarkan plugin subtitle sesudah gate fondasi
  /// mengizinkan. Hanya manifest kind=player
  /// berkemampuan subtitleProvide; preset yang
  /// menyebut sumber online resmi mewajibkan
  /// networkFetch sensitif di manifest yang sama.
  /// Aksi install ditolak karena terpasang bukan
  /// berarti aktif. Gate dipanggil di sini dari
  /// [context] dan [gateRequest] yang sama, jadi
  /// hasil gate tidak bisa dipalsukan pemanggil.
  HutatsuSubtitleRegisterResult register({
    required HutatsuPluginGateContext context,
    required HutatsuPluginGateRequest gateRequest,
    required List<HutatsuSubtitlePluginPreset> presets,
    int priority = 0,
  }) {
    HutatsuSubtitleRegisterResult reject(
      HutatsuSubtitleRegisterReject reason, {
      HutatsuPluginGateDecision? gateDecision,
      HutatsuSubtitlePresetReject? presetReject,
    }) =>
        HutatsuSubtitleRegisterResult.rejected(
          reason,
          gateDecision: gateDecision,
          presetReject: presetReject,
        );

    final manifest = gateRequest.manifest;
    if (manifest.kind != HutatsuPluginKind.player) {
      return reject(
        HutatsuSubtitleRegisterReject.notPlayerKind,
      );
    }
    if (gateRequest.action == HutatsuPluginGateAction.install) {
      return reject(
        HutatsuSubtitleRegisterReject
            .installActionNotActivation,
      );
    }
    if (!manifest.capabilities
        .contains(HutatsuPluginCapability.subtitleProvide)) {
      return reject(
        HutatsuSubtitleRegisterReject
            .missingSubtitleCapability,
      );
    }
    if (presets.isEmpty) {
      return reject(HutatsuSubtitleRegisterReject.noPresets);
    }
    if (presets.length >
        hutatsuSubtitlePluginMaxPresetsPerPlugin) {
      return reject(
        HutatsuSubtitleRegisterReject.tooManyPresets,
      );
    }
    if (priority < hutatsuSubtitlePluginMinPriority ||
        priority > hutatsuSubtitlePluginMaxPriority) {
      return reject(HutatsuSubtitleRegisterReject.badPriority);
    }
    final presetIds = <String>{};
    for (final preset in presets) {
      final invalid = _validatePreset(preset);
      if (invalid != null) {
        return reject(
          HutatsuSubtitleRegisterReject.invalidPreset,
          presetReject: invalid,
        );
      }
      if (preset.pluginId != manifest.id ||
          preset.pluginVersion != manifest.version) {
        return reject(
          HutatsuSubtitleRegisterReject.presetIdentityMismatch,
        );
      }
      if (preset.adult && !manifest.nsfw) {
        return reject(
          HutatsuSubtitleRegisterReject
              .adultPresetNeedsNsfwPlugin,
        );
      }
      if (!presetIds.add(preset.presetId)) {
        return reject(
          HutatsuSubtitleRegisterReject.duplicatePresetId,
        );
      }
    }
    // Sumber online resmi menyentuh jaringan atas nama
    // pengguna: tanpa networkFetch sensitif yang
    // disetujui eksplisit di gate, preset online tidak
    // boleh terdaftar sama sekali.
    if (presets.any((preset) => preset.usesOnlineSource) &&
        !manifest.capabilities
            .contains(HutatsuPluginCapability.networkFetch)) {
      return reject(
        HutatsuSubtitleRegisterReject.missingNetworkCapability,
      );
    }
    if (_byId.containsKey(manifest.id)) {
      return reject(
        HutatsuSubtitleRegisterReject.duplicatePluginId,
      );
    }
    if (_byId.length >= hutatsuSubtitlePluginMaxPlugins) {
      return reject(HutatsuSubtitleRegisterReject.registryFull);
    }
    final gate = hutatsuPluginGate(context, gateRequest);
    if (!gate.isAllowed) {
      return reject(
        HutatsuSubtitleRegisterReject.gateDenied,
        gateDecision: gate.decision,
      );
    }
    _byId[manifest.id] = _Registration(
      manifest: manifest,
      presets: List.unmodifiable(presets),
      priority: priority,
    );
    return const HutatsuSubtitleRegisterResult.ok();
  }

  List<_Registration> _ordered() {
    final list = _byId.values.toList()
      ..sort((a, b) {
        final byPriority = a.priority.compareTo(b.priority);
        if (byPriority != 0) return byPriority;
        return a.manifest.id.compareTo(b.manifest.id);
      });
    return list;
  }

  HutatsuSubtitlePlanBlock? _runtimeBlock(
    HutatsuPluginGateContext context,
  ) {
    if (!context.identityLoaded) {
      return HutatsuSubtitlePlanBlock.identityNotLoaded;
    }
    if (context.isKids) {
      return HutatsuSubtitlePlanBlock.kidsProfile;
    }
    if (context.isIncognito) {
      return HutatsuSubtitlePlanBlock.incognito;
    }
    return null;
  }

  /// Plugin yang boleh jalan pada konteks runtime
  /// ini: konteks dicek ulang tiap pemakaian
  /// sehingga pindah ke Kids/incognito, identitas
  /// lepas, toggle 18+ mati, versi aplikasi turun,
  /// atau persetujuan sensitif (networkFetch)
  /// dicabut langsung mematikan plugin.
  bool _activeInContext(
    _Registration registration,
    HutatsuPluginGateContext context,
  ) {
    if (!identical(_byId[registration.manifest.id],
        registration)) {
      return false;
    }
    final manifest = registration.manifest;
    final versionCompare = hutatsuPluginCompareSemver(
      context.currentAppVersion,
      manifest.minAppVersion,
    );
    if (versionCompare == null || versionCompare < 0) {
      return false;
    }
    if (manifest.nsfw && !context.adultToggle18) return false;
    return manifest.sensitiveCapabilities
        .every(context.approvedCapabilities.contains);
  }

  /// Daftar preset yang boleh ditawarkan pada
  /// konteks ini. Konteks terblokir menghasilkan
  /// daftar kosong; preset dewasa tersembunyi saat
  /// toggle 18+ mati.
  HutatsuSubtitlePresetListResult listPresets(
    HutatsuPluginGateContext context,
  ) {
    final block = _runtimeBlock(context);
    if (block != null) {
      return HutatsuSubtitlePresetListResult(
        block: block,
        presets: const [],
      );
    }
    final summaries = <HutatsuSubtitlePresetSummary>[];
    for (final registration in _ordered()) {
      if (!_activeInContext(registration, context)) continue;
      final presets = [...registration.presets]
        ..sort((a, b) => a.presetId.compareTo(b.presetId));
      for (final preset in presets) {
        if (preset.adult && !context.adultToggle18) continue;
        summaries.add(
          HutatsuSubtitlePresetSummary(
            pluginId: preset.pluginId,
            presetId: preset.presetId,
            name: preset.name,
            languages: preset.languages,
            usesOnlineSource: preset.usesOnlineSource,
            adult: preset.adult,
          ),
        );
      }
    }
    return HutatsuSubtitlePresetListResult(
      block: null,
      presets: summaries,
    );
  }

  /// Buat rencana subtitle immutable dari satu preset
  /// pilihan pengguna.
  ///
  /// Urutan fail-closed: konteks runtime (identitas/
  /// Kids/incognito) diperiksa pertama; preset tak
  /// dikenal atau tidak aktif ditolak; opt-in
  /// eksplisit pengguna wajib; bahasa yang diminta
  /// (bila ada) wajib sah dan cocok dengan bahasa
  /// preset; item dewasa hanya pada preset dewasa
  /// saat toggle 18+ menyala; preset bersumber
  /// online resmi hanya bila host menyatakan sumber
  /// online diizinkan pengguna di aplikasi
  /// ([onlineSourceAllowed] adalah klaim boolean
  /// host — mis. unduh subtitle otomatis menyala dan
  /// kunci API pengguna terisi — bukan kredensial,
  /// dan seam wajib mengisinya dari keadaan nyata).
  HutatsuSubtitlePlanResult planSubtitle(
    HutatsuPluginGateContext context, {
    required String pluginId,
    required String presetId,
    required bool optIn,
    bool onlineSourceAllowed = false,
    String? requestedLanguage,
    bool adultItem = false,
  }) {
    HutatsuSubtitlePlanResult blocked(
      HutatsuSubtitlePlanBlock block,
    ) =>
        HutatsuSubtitlePlanResult.blocked(block);

    final block = _runtimeBlock(context);
    if (block != null) return blocked(block);
    final registration = _byId[pluginId];
    if (registration == null) {
      return blocked(HutatsuSubtitlePlanBlock.presetNotFound);
    }
    HutatsuSubtitlePluginPreset? preset;
    for (final candidate in registration.presets) {
      if (candidate.presetId == presetId) preset = candidate;
    }
    if (preset == null) {
      return blocked(HutatsuSubtitlePlanBlock.presetNotFound);
    }
    if (!_activeInContext(registration, context) ||
        (preset.adult && !context.adultToggle18)) {
      return blocked(HutatsuSubtitlePlanBlock.presetInactive);
    }
    if (!optIn) {
      return blocked(HutatsuSubtitlePlanBlock.notOptedIn);
    }
    if (requestedLanguage != null) {
      if (!_validLanguageTag(requestedLanguage)) {
        return blocked(
          HutatsuSubtitlePlanBlock.badRequestedLanguage,
        );
      }
      final wanted = requestedLanguage.toLowerCase();
      final matches = preset.languages.any((tag) {
        final offered = tag.toLowerCase();
        return wanted == offered ||
            wanted.startsWith('$offered-');
      });
      if (!matches) {
        return blocked(
          HutatsuSubtitlePlanBlock.languageNotInPreset,
        );
      }
    }
    if (adultItem && !context.adultToggle18) {
      return blocked(HutatsuSubtitlePlanBlock.adultNeedsToggle);
    }
    if (adultItem && !preset.adult) {
      return blocked(HutatsuSubtitlePlanBlock.adultNotInPreset);
    }
    if (preset.usesOnlineSource && !onlineSourceAllowed) {
      return blocked(
        HutatsuSubtitlePlanBlock.onlineSourceNotAllowed,
      );
    }
    return HutatsuSubtitlePlanResult.planned(
      HutatsuSubtitlePluginPlan(
        pluginId: preset.pluginId,
        presetId: preset.presetId,
        languages: preset.languages,
        sources: preset.sources,
        formats: preset.formats,
        offsetMs: preset.offsetMs,
        scale: preset.scale,
        positionPercent: preset.positionPercent,
        font: preset.font,
        textColorHex: preset.textColorHex,
        outlineColorHex: preset.outlineColorHex,
        outline: preset.outline,
        outlineWidth: preset.outlineWidth,
        textOpacity: preset.textOpacity,
        backgroundOpacity: preset.backgroundOpacity,
        hearingImpaired: preset.hearingImpaired,
        forcedOnly: preset.forcedOnly,
        adult: adultItem && context.adultToggle18,
      ),
    );
  }
}
