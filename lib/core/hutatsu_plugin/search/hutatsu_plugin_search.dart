/// Lapisan plugin pencarian di atas fondasi plugin
/// Hutatsu: preset filter/sortir dan transform query
/// yang murni deklaratif.
///
/// Dart murni: dokumen preset ketat, registry, dan
/// penerapan preset oleh host. Ini BUKAN eksekusi kode
/// pihak ketiga: preset adalah data (enum tertutup,
/// daftar genre allowlist, operasi transform tertutup,
/// peta sinonim terbatas) yang ditafsirkan host di
/// sini; tidak ada callback, hook, atau kode plugin
/// yang dijalankan, dan tidak ada kredensial di tipe
/// mana pun. Seam eksekusi deklaratif entrySha256
/// (ronde box7, belum merge ke branch ini) wajib
/// memverifikasi byte entry preset terhadap manifest
/// sebelum dokumen ini di-parse saat merge; modul ini
/// tidak mengklaim verifikasi itu sudah terhubung.
///
/// Kosakata filter/sortir mencerminkan permukaan
/// pencarian aplikasi yang sudah ada (MetaFilters/
/// MetaSort di core/zmode): sort, genre, tahun,
/// musim, format, status, skor minimum, dewasa.
/// Host seam UI nanti memetakan
/// [HutatsuSearchPluginFilter] ke MetaFilters; modul
/// ini sengaja tidak mengimpor zmode supaya lapisan
/// plugin tetap Dart murni tanpa UI/provider.
///
/// Privasi query: query pengguna hanya disentuh
/// sesudah konteks runtime lolos (identitas termuat,
/// bukan Kids, bukan incognito) dan plugin+preset
/// terbukti aktif; query tidak pernah dicatat,
/// dimasukkan ke diagnostik, atau diekspor lewat
/// toString. Kemampuan searchProvide sensitif:
/// preset memengaruhi query yang dikirim ke provider,
/// jadi persetujuan eksplisit per kemampuan terikat
/// manifest persis wajib di gate fondasi.
library;

import 'dart:convert';

import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';

/// Batas registry, dokumen preset, dan query. Semua
/// ditegakkan fail-closed.
const int hutatsuSearchPluginMaxPlugins = 32;
const int hutatsuSearchPluginMaxPresetsPerPlugin = 16;
const int hutatsuSearchPluginMinPriority = -100;
const int hutatsuSearchPluginMaxPriority = 100;
const int hutatsuSearchPluginPresetMaxBytes = 64 * 1024;
const int hutatsuSearchPluginPresetSchemaVersion = 1;
const int hutatsuSearchPluginMaxNameLength = 80;
const int hutatsuSearchPluginMaxGenres = 8;
const int hutatsuSearchPluginMinYear = 1800;
const int hutatsuSearchPluginMaxYear = 2100;
const int hutatsuSearchPluginMaxSynonyms = 16;
const int hutatsuSearchPluginMaxSynonymTermLength = 40;
const int hutatsuSearchPluginMaxQueryLength = 200;

/// Genre dewasa aplikasi (kAdultGenre di zmode):
/// hanya boleh di preset dewasa, yang hanya boleh
/// didaftarkan plugin NSFW dan hanya aktif saat
/// toggle 18+ menyala.
const String hutatsuSearchPluginAdultGenre = 'Hentai';

/// Allowlist genre preset: gabungan daftar genre
/// anime/manga/novel dan film/TV aplikasi. Genre di
/// luar daftar ini ditolak, bukan diteruskan ke
/// provider sebagai string bebas.
const Set<String> hutatsuSearchPluginKnownGenres = {
  'Action',
  'Adventure',
  'Animation',
  'Comedy',
  'Crime',
  'Documentary',
  'Drama',
  'Ecchi',
  'Family',
  'Fantasy',
  'History',
  'Horror',
  'Mahou Shoujo',
  'Mecha',
  'Music',
  'Mystery',
  'Psychological',
  'Romance',
  'Sci-Fi',
  'Science Fiction',
  'Slice of Life',
  'Sports',
  'Supernatural',
  'Thriller',
  'War',
  'Western',
  hutatsuSearchPluginAdultGenre,
};

/// Sortir preset; nama wire sama dengan MetaSort
/// aplikasi.
enum HutatsuSearchPluginSort {
  popularity,
  score,
  trending,
  newest,
  title,
}

/// Format preset; nama wire sama dengan MetaFormat.
enum HutatsuSearchPluginFormat {
  tv,
  movie,
  ova,
  special,
  manga,
  novel,
  oneShot,
}

/// Status preset; nama wire sama dengan MetaStatus.
enum HutatsuSearchPluginStatus {
  releasing,
  finished,
  notYetReleased,
  cancelled,
}

/// Musim preset; nama wire sama dengan MetaSeason.
enum HutatsuSearchPluginSeason { winter, spring, summer, fall }

/// Operasi transform query tertutup. Tidak ada
/// operasi menyisipkan istilah bebas: preset tidak
/// bisa menambahkan kata ke query pengguna di luar
/// peta sinonim terbatas yang terlihat di dokumen.
enum HutatsuSearchPluginQueryOp {
  trim,
  collapseWhitespace,
  lowercase,
}

/// Alasan dokumen preset ditolak parser.
enum HutatsuSearchPresetReject {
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
  badGenres,
  unknownGenre,
  adultGenreNeedsAdultPreset,
  genreOverlap,
  badYearRange,
  badSeason,
  badFormat,
  badStatus,
  badSort,
  badMinScore,
  badAdult,
  badTransform,
  emptyPreset,
}

/// Alasan pendaftaran ditolak (fail-closed).
enum HutatsuSearchRegisterReject {
  gateDenied,
  notExtensionKind,
  installActionNotActivation,
  missingSearchCapability,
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

/// Alasan preset tidak diterapkan. Tidak pernah
/// memuat query pengguna.
enum HutatsuSearchApplyBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  presetNotFound,
  presetInactive,
  invalidQuery,
  transformedQueryTooLong,
}

/// Transform query deklaratif satu preset: operasi
/// tertutup + peta sinonim kata-utuh terbatas.
class HutatsuSearchPluginQueryTransform {
  HutatsuSearchPluginQueryTransform({
    List<HutatsuSearchPluginQueryOp> ops = const [],
    Map<String, String> synonyms = const {},
  })  : ops = List.unmodifiable(ops),
        synonyms = Map.unmodifiable(synonyms);

  final List<HutatsuSearchPluginQueryOp> ops;

  /// Kunci wajib bentuk ternormalisasi (huruf kecil,
  /// spasi tunggal, tanpa spasi tepi) supaya
  /// pencocokan kata-utuh deterministik.
  final Map<String, String> synonyms;

  bool get isEmpty => ops.isEmpty && synonyms.isEmpty;
}

/// Satu preset pencarian deklaratif terikat identitas
/// plugin (id + versi manifest persis).
class HutatsuSearchPluginPreset {
  HutatsuSearchPluginPreset({
    required this.pluginId,
    required this.pluginVersion,
    required this.presetId,
    required this.name,
    List<String> genres = const [],
    List<String> excludeGenres = const [],
    this.yearFrom,
    this.yearTo,
    this.season,
    this.format,
    this.status,
    this.sort = HutatsuSearchPluginSort.popularity,
    this.minScore,
    this.adult = false,
    HutatsuSearchPluginQueryTransform? transform,
  })  : genres = List.unmodifiable(genres),
        excludeGenres = List.unmodifiable(excludeGenres),
        transform = transform ?? HutatsuSearchPluginQueryTransform();

  final String pluginId;
  final String pluginVersion;
  final String presetId;
  final String name;
  final List<String> genres;
  final List<String> excludeGenres;
  final int? yearFrom;
  final int? yearTo;
  final HutatsuSearchPluginSeason? season;
  final HutatsuSearchPluginFormat? format;
  final HutatsuSearchPluginStatus? status;
  final HutatsuSearchPluginSort sort;

  /// Skor minimum skala 0..100, sama dengan
  /// MetaFilters.minScore aplikasi.
  final int? minScore;

  /// Preset dewasa: hanya sah pada plugin NSFW dan
  /// hanya aktif saat toggle 18+ menyala.
  final bool adult;
  final HutatsuSearchPluginQueryTransform transform;
}

class HutatsuSearchPresetResult {
  const HutatsuSearchPresetResult.ok(this.preset) : reject = null;
  const HutatsuSearchPresetResult.rejected(this.reject)
      : preset = null;

  final HutatsuSearchPluginPreset? preset;
  final HutatsuSearchPresetReject? reject;
  bool get isOk => preset != null;
}

const Set<String> _presetFields = {
  'schemaVersion',
  'pluginId',
  'pluginVersion',
  'presetId',
  'name',
  'genres',
  'excludeGenres',
  'yearFrom',
  'yearTo',
  'season',
  'format',
  'status',
  'sort',
  'minScore',
  'adult',
  'transform',
};

const Set<String> _presetRequiredFields = {
  'schemaVersion',
  'pluginId',
  'pluginVersion',
  'presetId',
  'name',
};

const Set<String> _transformFields = {'ops', 'synonyms'};

final RegExp _presetIdPattern =
    RegExp(r'^[a-z][a-z0-9]*(-[a-z0-9]+)*$');

/// Parse dokumen preset ketat dari byte entry.
/// Field tak dikenal, kunci duplikat (termasuk
/// bersarang), field kredensial, dan tipe longgar
/// (double/bool untuk int) ditolak fail-closed.
HutatsuSearchPresetResult hutatsuSearchPluginParsePreset(
  List<int> bytes,
) {
  HutatsuSearchPresetResult reject(
    HutatsuSearchPresetReject reason,
  ) =>
      HutatsuSearchPresetResult.rejected(reason);

  if (bytes.length > hutatsuSearchPluginPresetMaxBytes) {
    return reject(HutatsuSearchPresetReject.tooLarge);
  }
  for (final byte in bytes) {
    if (byte < 0 || byte > 255) {
      return reject(HutatsuSearchPresetReject.invalidBytes);
    }
  }
  final String raw;
  try {
    raw = utf8.decode(bytes);
  } on FormatException {
    return reject(HutatsuSearchPresetReject.invalidBytes);
  }
  final scan = hutatsuPluginScanJsonKeys(raw);
  if (scan == HutatsuPluginJsonKeyScan.duplicate) {
    return reject(HutatsuSearchPresetReject.duplicateKey);
  }
  if (scan != HutatsuPluginJsonKeyScan.ok) {
    return reject(HutatsuSearchPresetReject.notJsonObject);
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return reject(HutatsuSearchPresetReject.notJsonObject);
  }
  if (decoded is! Map<String, dynamic>) {
    return reject(HutatsuSearchPresetReject.notJsonObject);
  }
  if (hutatsuPluginHasCredentialField(decoded)) {
    return reject(HutatsuSearchPresetReject.credentialField);
  }
  for (final key in decoded.keys) {
    if (!_presetFields.contains(key)) {
      return reject(HutatsuSearchPresetReject.unknownField);
    }
  }
  for (final field in _presetRequiredFields) {
    if (!decoded.containsKey(field)) {
      return reject(HutatsuSearchPresetReject.missingField);
    }
  }
  final schemaVersion = decoded['schemaVersion'];
  if (schemaVersion is! int ||
      schemaVersion != hutatsuSearchPluginPresetSchemaVersion) {
    return reject(HutatsuSearchPresetReject.badSchemaVersion);
  }
  final pluginId = decoded['pluginId'];
  if (pluginId is! String || !hutatsuPluginIsValidId(pluginId)) {
    return reject(HutatsuSearchPresetReject.badPluginId);
  }
  final pluginVersion = decoded['pluginVersion'];
  if (pluginVersion is! String ||
      !hutatsuPluginIsSemver(pluginVersion)) {
    return reject(HutatsuSearchPresetReject.badPluginVersion);
  }
  final presetId = decoded['presetId'];
  if (presetId is! String || !_validPresetId(presetId)) {
    return reject(HutatsuSearchPresetReject.badPresetId);
  }
  final name = decoded['name'];
  if (name is! String ||
      !hutatsuPluginIsValidText(
        name,
        hutatsuSearchPluginMaxNameLength,
      )) {
    return reject(HutatsuSearchPresetReject.badName);
  }
  final adultRaw = decoded['adult'];
  if (adultRaw != null && adultRaw is! bool) {
    return reject(HutatsuSearchPresetReject.badAdult);
  }
  final adult = adultRaw == true;

  final genres = _parseGenres(decoded['genres'], adult: adult);
  if (genres.reject != null) return reject(genres.reject!);
  final excludeGenres =
      _parseGenres(decoded['excludeGenres'], adult: adult);
  if (excludeGenres.reject != null) {
    return reject(excludeGenres.reject!);
  }

  final yearFrom = decoded['yearFrom'];
  final yearTo = decoded['yearTo'];
  if ((yearFrom != null && yearFrom is! int) ||
      (yearTo != null && yearTo is! int)) {
    return reject(HutatsuSearchPresetReject.badYearRange);
  }
  final season = _parseEnum(
    decoded['season'],
    HutatsuSearchPluginSeason.values,
  );
  if (season.invalid) {
    return reject(HutatsuSearchPresetReject.badSeason);
  }
  final format = _parseEnum(
    decoded['format'],
    HutatsuSearchPluginFormat.values,
  );
  if (format.invalid) {
    return reject(HutatsuSearchPresetReject.badFormat);
  }
  final status = _parseEnum(
    decoded['status'],
    HutatsuSearchPluginStatus.values,
  );
  if (status.invalid) {
    return reject(HutatsuSearchPresetReject.badStatus);
  }
  final sort = _parseEnum(
    decoded['sort'],
    HutatsuSearchPluginSort.values,
  );
  if (sort.invalid) {
    return reject(HutatsuSearchPresetReject.badSort);
  }
  final minScore = decoded['minScore'];
  if (minScore != null && minScore is! int) {
    return reject(HutatsuSearchPresetReject.badMinScore);
  }
  final transform = _parseTransform(decoded['transform']);
  if (transform == null) {
    return reject(HutatsuSearchPresetReject.badTransform);
  }

  final preset = HutatsuSearchPluginPreset(
    pluginId: pluginId,
    pluginVersion: pluginVersion,
    presetId: presetId,
    name: name,
    genres: genres.values,
    excludeGenres: excludeGenres.values,
    yearFrom: yearFrom as int?,
    yearTo: yearTo as int?,
    season: season.value,
    format: format.value,
    status: status.value,
    sort: sort.value ?? HutatsuSearchPluginSort.popularity,
    minScore: minScore as int?,
    adult: adult,
    transform: transform,
  );
  final invalid = _validatePreset(preset);
  if (invalid != null) return reject(invalid);
  return HutatsuSearchPresetResult.ok(preset);
}

bool _validPresetId(String presetId) =>
    presetId.length >= 3 &&
    presetId.length <= 64 &&
    _presetIdPattern.hasMatch(presetId);

class _GenresParse {
  const _GenresParse(this.values, this.reject);
  final List<String> values;
  final HutatsuSearchPresetReject? reject;
}

_GenresParse _parseGenres(Object? raw, {required bool adult}) {
  if (raw == null) return const _GenresParse([], null);
  if (raw is! List) {
    return const _GenresParse(
      [],
      HutatsuSearchPresetReject.badGenres,
    );
  }
  final values = <String>[];
  for (final entry in raw) {
    if (entry is! String) {
      return const _GenresParse(
        [],
        HutatsuSearchPresetReject.badGenres,
      );
    }
    if (!hutatsuSearchPluginKnownGenres.contains(entry)) {
      return const _GenresParse(
        [],
        HutatsuSearchPresetReject.unknownGenre,
      );
    }
    if (entry == hutatsuSearchPluginAdultGenre && !adult) {
      return const _GenresParse(
        [],
        HutatsuSearchPresetReject.adultGenreNeedsAdultPreset,
      );
    }
    values.add(entry);
  }
  return _GenresParse(values, null);
}

class _EnumParse<T extends Enum> {
  const _EnumParse(this.value, this.invalid);
  final T? value;
  final bool invalid;
}

_EnumParse<T> _parseEnum<T extends Enum>(Object? raw, List<T> values) {
  if (raw == null) return _EnumParse<T>(null, false);
  if (raw is! String) return _EnumParse<T>(null, true);
  for (final value in values) {
    if (value.name == raw) return _EnumParse<T>(value, false);
  }
  return _EnumParse<T>(null, true);
}

HutatsuSearchPluginQueryTransform? _parseTransform(Object? raw) {
  if (raw == null) return HutatsuSearchPluginQueryTransform();
  if (raw is! Map<String, dynamic>) return null;
  for (final key in raw.keys) {
    if (!_transformFields.contains(key)) return null;
  }
  final ops = <HutatsuSearchPluginQueryOp>[];
  final opsRaw = raw['ops'];
  if (opsRaw != null) {
    if (opsRaw is! List) return null;
    for (final entry in opsRaw) {
      final parsed = _parseEnum(
        entry,
        HutatsuSearchPluginQueryOp.values,
      );
      if (parsed.invalid || parsed.value == null) return null;
      ops.add(parsed.value!);
    }
  }
  final synonyms = <String, String>{};
  final synonymsRaw = raw['synonyms'];
  if (synonymsRaw != null) {
    if (synonymsRaw is! Map<String, dynamic>) return null;
    for (final entry in synonymsRaw.entries) {
      final value = entry.value;
      if (value is! String) return null;
      synonyms[entry.key] = value;
    }
  }
  return HutatsuSearchPluginQueryTransform(
    ops: ops,
    synonyms: synonyms,
  );
}

/// Validasi nilai preset utuh; dipakai parser dan
/// registry supaya preset yang dibangun manual
/// melewati parser tetap diperiksa sama ketatnya.
HutatsuSearchPresetReject? _validatePreset(
  HutatsuSearchPluginPreset preset,
) {
  if (!hutatsuPluginIsValidId(preset.pluginId)) {
    return HutatsuSearchPresetReject.badPluginId;
  }
  if (!hutatsuPluginIsSemver(preset.pluginVersion)) {
    return HutatsuSearchPresetReject.badPluginVersion;
  }
  if (!_validPresetId(preset.presetId)) {
    return HutatsuSearchPresetReject.badPresetId;
  }
  if (!hutatsuPluginIsValidText(
    preset.name,
    hutatsuSearchPluginMaxNameLength,
  )) {
    return HutatsuSearchPresetReject.badName;
  }
  for (final list in [preset.genres, preset.excludeGenres]) {
    if (list.length > hutatsuSearchPluginMaxGenres) {
      return HutatsuSearchPresetReject.badGenres;
    }
    if (list.toSet().length != list.length) {
      return HutatsuSearchPresetReject.badGenres;
    }
    for (final genre in list) {
      if (!hutatsuSearchPluginKnownGenres.contains(genre)) {
        return HutatsuSearchPresetReject.unknownGenre;
      }
      if (genre == hutatsuSearchPluginAdultGenre && !preset.adult) {
        return HutatsuSearchPresetReject
            .adultGenreNeedsAdultPreset;
      }
    }
  }
  if (preset.genres
      .toSet()
      .intersection(preset.excludeGenres.toSet())
      .isNotEmpty) {
    return HutatsuSearchPresetReject.genreOverlap;
  }
  for (final year in [preset.yearFrom, preset.yearTo]) {
    if (year != null &&
        (year < hutatsuSearchPluginMinYear ||
            year > hutatsuSearchPluginMaxYear)) {
      return HutatsuSearchPresetReject.badYearRange;
    }
  }
  if (preset.yearFrom != null &&
      preset.yearTo != null &&
      preset.yearFrom! > preset.yearTo!) {
    return HutatsuSearchPresetReject.badYearRange;
  }
  final minScore = preset.minScore;
  if (minScore != null && (minScore < 0 || minScore > 100)) {
    return HutatsuSearchPresetReject.badMinScore;
  }
  final transform = preset.transform;
  if (transform.ops.length >
          HutatsuSearchPluginQueryOp.values.length ||
      transform.ops.toSet().length != transform.ops.length) {
    return HutatsuSearchPresetReject.badTransform;
  }
  if (transform.synonyms.length > hutatsuSearchPluginMaxSynonyms) {
    return HutatsuSearchPresetReject.badTransform;
  }
  for (final entry in transform.synonyms.entries) {
    if (!_validSynonymKey(entry.key) ||
        !_validSynonymValue(entry.value) ||
        entry.key == entry.value.toLowerCase()) {
      return HutatsuSearchPresetReject.badTransform;
    }
    // Istilah genre dewasa tidak boleh disuntikkan
    // sinonim ke query preset non-dewasa.
    if (!preset.adult &&
        (entry.key ==
                hutatsuSearchPluginAdultGenre.toLowerCase() ||
            entry.value.toLowerCase() ==
                hutatsuSearchPluginAdultGenre.toLowerCase())) {
      return HutatsuSearchPresetReject.badTransform;
    }
  }
  final meaningful = preset.genres.isNotEmpty ||
      preset.excludeGenres.isNotEmpty ||
      preset.yearFrom != null ||
      preset.yearTo != null ||
      preset.season != null ||
      preset.format != null ||
      preset.status != null ||
      preset.sort != HutatsuSearchPluginSort.popularity ||
      preset.minScore != null ||
      preset.adult ||
      !transform.isEmpty;
  if (!meaningful) return HutatsuSearchPresetReject.emptyPreset;
  return null;
}

bool _validSynonymKey(String key) =>
    key.isNotEmpty &&
    key.length <= hutatsuSearchPluginMaxSynonymTermLength &&
    key == key.toLowerCase() &&
    key.trim() == key &&
    !key.contains(RegExp(r'\s')) &&
    _cleanQueryText(key);

bool _validSynonymValue(String value) =>
    value.isNotEmpty &&
    value.length <= hutatsuSearchPluginMaxSynonymTermLength &&
    value.trim() == value &&
    !value.contains('  ') &&
    !value.contains('\t') &&
    _cleanQueryText(value);

/// Teks query/istilah bersih: tanpa kontrol, bidi,
/// invisible/format, dan lone surrogate. Spasi biasa
/// sah; spasi tepi ditangani transform/host.
bool _cleanQueryText(String text) {
  for (final rune in text.runes) {
    if (rune >= 0xe0000 && rune <= 0xe007f) return false;
    if (rune >= 0xd800 && rune <= 0xdfff) return false;
  }
  for (final unit in text.codeUnits) {
    if ((unit < 0x20 && unit != 0x09) || unit == 0x7f) {
      return false;
    }
    if (unit >= 0x202a && unit <= 0x202e) return false;
    if (unit >= 0x2066 && unit <= 0x2069) return false;
    if (unit == 0x200b ||
        unit == 0x200e ||
        unit == 0x200f ||
        unit == 0x061c ||
        unit == 0xfeff ||
        unit == 0x00ad ||
        unit == 0x180e ||
        unit == 0x2060 ||
        unit == 0xfff9 ||
        unit == 0xfffa ||
        unit == 0xfffb) {
      return false;
    }
  }
  return true;
}

/// Filter hasil penerapan preset, siap dipetakan
/// host ke MetaFilters aplikasi. [adult] hanya true
/// bila preset dewasa diterapkan pada konteks
/// toggle 18+ menyala.
class HutatsuSearchPluginFilter {
  HutatsuSearchPluginFilter({
    required List<String> genres,
    required List<String> excludeGenres,
    required this.yearFrom,
    required this.yearTo,
    required this.season,
    required this.format,
    required this.status,
    required this.sort,
    required this.minScore,
    required this.adult,
  })  : genres = List.unmodifiable(genres),
        excludeGenres = List.unmodifiable(excludeGenres);

  final List<String> genres;
  final List<String> excludeGenres;
  final int? yearFrom;
  final int? yearTo;
  final HutatsuSearchPluginSeason? season;
  final HutatsuSearchPluginFormat? format;
  final HutatsuSearchPluginStatus? status;
  final HutatsuSearchPluginSort sort;
  final int? minScore;
  final bool adult;
}

/// Hasil penerapan preset. [query] adalah query
/// pengguna sesudah transform deklaratif; pemanggil
/// wajib tidak mencatatnya. Kelas ini sengaja tidak
/// menimpa toString.
class HutatsuSearchApplyResult {
  const HutatsuSearchApplyResult.applied({
    required this.pluginId,
    required this.presetId,
    required this.query,
    required this.filter,
  }) : block = null;

  const HutatsuSearchApplyResult.blocked(this.block)
      : pluginId = null,
        presetId = null,
        query = null,
        filter = null;

  final HutatsuSearchApplyBlock? block;
  final String? pluginId;
  final String? presetId;
  final String? query;
  final HutatsuSearchPluginFilter? filter;
  bool get isApplied => block == null;
}

/// Ringkasan preset yang boleh ditampilkan pemilih
/// preset. Preset dewasa tidak pernah masuk daftar
/// saat toggle 18+ mati.
class HutatsuSearchPresetSummary {
  const HutatsuSearchPresetSummary({
    required this.pluginId,
    required this.presetId,
    required this.name,
    required this.adult,
  });

  final String pluginId;
  final String presetId;
  final String name;
  final bool adult;
}

class HutatsuSearchPresetListResult {
  HutatsuSearchPresetListResult({
    required this.block,
    required List<HutatsuSearchPresetSummary> presets,
  }) : presets = List.unmodifiable(presets);

  final HutatsuSearchApplyBlock? block;
  final List<HutatsuSearchPresetSummary> presets;
  bool get isBlocked => block != null;
}

class HutatsuSearchRegisterResult {
  const HutatsuSearchRegisterResult.ok()
      : reject = null,
        gateDecision = null,
        presetReject = null;
  const HutatsuSearchRegisterResult.rejected(
    this.reject, {
    this.gateDecision,
    this.presetReject,
  });

  final HutatsuSearchRegisterReject? reject;

  /// Keputusan gate fondasi bila [reject] adalah
  /// [HutatsuSearchRegisterReject.gateDenied].
  final HutatsuPluginGateDecision? gateDecision;

  /// Rincian preset rusak bila [reject] adalah
  /// [HutatsuSearchRegisterReject.invalidPreset].
  final HutatsuSearchPresetReject? presetReject;
  bool get isOk => reject == null;
}

class _Registration {
  const _Registration({
    required this.manifest,
    required this.presets,
    required this.priority,
  });

  final HutatsuPluginManifest manifest;
  final List<HutatsuSearchPluginPreset> presets;
  final int priority;
}

/// Registry plugin pencarian deklaratif. Urutan
/// deterministik: prioritas menaik, seri dipecah id
/// plugin lalu id preset leksikografis.
class HutatsuSearchPluginRegistry {
  final Map<String, _Registration> _byId = {};

  int get length => _byId.length;

  List<String> get pluginIds {
    final ordered = _ordered();
    return List.unmodifiable(
      ordered.map((r) => r.manifest.id),
    );
  }

  bool unregister(String pluginId) => _byId.remove(pluginId) != null;

  void clear() => _byId.clear();

  /// Daftarkan plugin pencarian sesudah gate fondasi
  /// mengizinkan. Hanya manifest kind=extension
  /// berkemampuan searchProvide (sensitif: wajib
  /// persetujuan eksplisit terikat manifest persis di
  /// gate); aksi install ditolak karena terpasang
  /// bukan berarti aktif. Gate dipanggil di sini dari
  /// [context] dan [gateRequest] yang sama, jadi
  /// hasil gate tidak bisa dipalsukan pemanggil.
  HutatsuSearchRegisterResult register({
    required HutatsuPluginGateContext context,
    required HutatsuPluginGateRequest gateRequest,
    required List<HutatsuSearchPluginPreset> presets,
    int priority = 0,
  }) {
    HutatsuSearchRegisterResult reject(
      HutatsuSearchRegisterReject reason, {
      HutatsuPluginGateDecision? gateDecision,
      HutatsuSearchPresetReject? presetReject,
    }) =>
        HutatsuSearchRegisterResult.rejected(
          reason,
          gateDecision: gateDecision,
          presetReject: presetReject,
        );

    final manifest = gateRequest.manifest;
    if (manifest.kind != HutatsuPluginKind.extension) {
      return reject(HutatsuSearchRegisterReject.notExtensionKind);
    }
    if (gateRequest.action == HutatsuPluginGateAction.install) {
      return reject(
        HutatsuSearchRegisterReject.installActionNotActivation,
      );
    }
    if (!manifest.capabilities
        .contains(HutatsuPluginCapability.searchProvide)) {
      return reject(
        HutatsuSearchRegisterReject.missingSearchCapability,
      );
    }
    if (presets.isEmpty) {
      return reject(HutatsuSearchRegisterReject.noPresets);
    }
    if (presets.length > hutatsuSearchPluginMaxPresetsPerPlugin) {
      return reject(HutatsuSearchRegisterReject.tooManyPresets);
    }
    if (priority < hutatsuSearchPluginMinPriority ||
        priority > hutatsuSearchPluginMaxPriority) {
      return reject(HutatsuSearchRegisterReject.badPriority);
    }
    final presetIds = <String>{};
    for (final preset in presets) {
      final invalid = _validatePreset(preset);
      if (invalid != null) {
        return reject(
          HutatsuSearchRegisterReject.invalidPreset,
          presetReject: invalid,
        );
      }
      if (preset.pluginId != manifest.id ||
          preset.pluginVersion != manifest.version) {
        return reject(
          HutatsuSearchRegisterReject.presetIdentityMismatch,
        );
      }
      if (preset.adult && !manifest.nsfw) {
        return reject(
          HutatsuSearchRegisterReject.adultPresetNeedsNsfwPlugin,
        );
      }
      if (!presetIds.add(preset.presetId)) {
        return reject(HutatsuSearchRegisterReject.duplicatePresetId);
      }
    }
    if (_byId.containsKey(manifest.id)) {
      return reject(HutatsuSearchRegisterReject.duplicatePluginId);
    }
    if (_byId.length >= hutatsuSearchPluginMaxPlugins) {
      return reject(HutatsuSearchRegisterReject.registryFull);
    }
    final gate = hutatsuPluginGate(context, gateRequest);
    if (!gate.isAllowed) {
      return reject(
        HutatsuSearchRegisterReject.gateDenied,
        gateDecision: gate.decision,
      );
    }
    _byId[manifest.id] = _Registration(
      manifest: manifest,
      presets: List.unmodifiable(presets),
      priority: priority,
    );
    return const HutatsuSearchRegisterResult.ok();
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

  HutatsuSearchApplyBlock? _runtimeBlock(
    HutatsuPluginGateContext context,
  ) {
    if (!context.identityLoaded) {
      return HutatsuSearchApplyBlock.identityNotLoaded;
    }
    if (context.isKids) {
      return HutatsuSearchApplyBlock.kidsProfile;
    }
    if (context.isIncognito) {
      return HutatsuSearchApplyBlock.incognito;
    }
    return null;
  }

  /// Plugin yang boleh jalan pada konteks runtime
  /// ini: konteks dicek ulang tiap pemakaian sehingga
  /// pindah ke Kids/incognito, identitas lepas,
  /// toggle 18+ mati, atau persetujuan sensitif
  /// dicabut langsung mematikan plugin terkait.
  bool _activeInContext(
    _Registration registration,
    HutatsuPluginGateContext context,
  ) {
    if (!identical(_byId[registration.manifest.id], registration)) {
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
  HutatsuSearchPresetListResult listPresets(
    HutatsuPluginGateContext context,
  ) {
    final block = _runtimeBlock(context);
    if (block != null) {
      return HutatsuSearchPresetListResult(
        block: block,
        presets: const [],
      );
    }
    final summaries = <HutatsuSearchPresetSummary>[];
    for (final registration in _ordered()) {
      if (!_activeInContext(registration, context)) continue;
      final presets = [...registration.presets]
        ..sort((a, b) => a.presetId.compareTo(b.presetId));
      for (final preset in presets) {
        if (preset.adult && !context.adultToggle18) continue;
        summaries.add(
          HutatsuSearchPresetSummary(
            pluginId: preset.pluginId,
            presetId: preset.presetId,
            name: preset.name,
            adult: preset.adult,
          ),
        );
      }
    }
    return HutatsuSearchPresetListResult(
      block: null,
      presets: summaries,
    );
  }

  /// Terapkan satu preset ke query pengguna.
  ///
  /// Urutan fail-closed: konteks runtime (identitas/
  /// Kids/incognito) diperiksa sebelum query disentuh
  /// sama sekali; plugin/preset tak dikenal atau
  /// tidak aktif ditolak tanpa membaca query; baru
  /// sesudah itu query divalidasi dan ditransformasi
  /// deklaratif oleh host. Query tidak dicatat di
  /// mana pun.
  HutatsuSearchApplyResult applyPreset(
    HutatsuPluginGateContext context, {
    required String pluginId,
    required String presetId,
    required String userQuery,
  }) {
    final block = _runtimeBlock(context);
    if (block != null) {
      return HutatsuSearchApplyResult.blocked(block);
    }
    final registration = _byId[pluginId];
    if (registration == null) {
      return const HutatsuSearchApplyResult.blocked(
        HutatsuSearchApplyBlock.presetNotFound,
      );
    }
    HutatsuSearchPluginPreset? preset;
    for (final candidate in registration.presets) {
      if (candidate.presetId == presetId) preset = candidate;
    }
    if (preset == null) {
      return const HutatsuSearchApplyResult.blocked(
        HutatsuSearchApplyBlock.presetNotFound,
      );
    }
    if (!_activeInContext(registration, context) ||
        (preset.adult && !context.adultToggle18)) {
      return const HutatsuSearchApplyResult.blocked(
        HutatsuSearchApplyBlock.presetInactive,
      );
    }
    if (userQuery.length > hutatsuSearchPluginMaxQueryLength ||
        !_cleanQueryText(userQuery) ||
        userQuery.trim().isEmpty) {
      return const HutatsuSearchApplyResult.blocked(
        HutatsuSearchApplyBlock.invalidQuery,
      );
    }
    final query = _applyTransform(preset.transform, userQuery);
    if (query.isEmpty) {
      return const HutatsuSearchApplyResult.blocked(
        HutatsuSearchApplyBlock.invalidQuery,
      );
    }
    if (query.length > hutatsuSearchPluginMaxQueryLength) {
      return const HutatsuSearchApplyResult.blocked(
        HutatsuSearchApplyBlock.transformedQueryTooLong,
      );
    }
    return HutatsuSearchApplyResult.applied(
      pluginId: preset.pluginId,
      presetId: preset.presetId,
      query: query,
      filter: HutatsuSearchPluginFilter(
        genres: preset.genres,
        excludeGenres: preset.excludeGenres,
        yearFrom: preset.yearFrom,
        yearTo: preset.yearTo,
        season: preset.season,
        format: preset.format,
        status: preset.status,
        sort: preset.sort,
        minScore: preset.minScore,
        adult: preset.adult && context.adultToggle18,
      ),
    );
  }
}

/// Transform deklaratif deterministik: sinonim
/// kata-utuh satu lintasan (hasil penggantian tidak
/// dipindai ulang, jadi sinonim tidak bisa berantai
/// atau berputar), lalu operasi tertutup. Host
/// selalu memangkas spasi tepi; collapse/lowercase
/// hanya bila preset memintanya.
String _applyTransform(
  HutatsuSearchPluginQueryTransform transform,
  String userQuery,
) {
  var query = userQuery.trim();
  if (transform.synonyms.isNotEmpty) {
    final tokens = query.split(RegExp(r'\s+'));
    final replaced = <String>[
      for (final token in tokens)
        transform.synonyms[token.toLowerCase()] ?? token,
    ];
    query = replaced.join(' ');
  }
  if (transform.ops
      .contains(HutatsuSearchPluginQueryOp.collapseWhitespace)) {
    query = query.replaceAll(RegExp(r'\s+'), ' ');
  }
  if (transform.ops.contains(HutatsuSearchPluginQueryOp.lowercase)) {
    query = query.toLowerCase();
  }
  return query.trim();
}
