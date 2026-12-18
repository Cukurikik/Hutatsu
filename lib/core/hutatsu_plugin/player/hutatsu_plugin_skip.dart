/// Lapisan plugin skip intro/outro deklaratif di
/// atas fondasi plugin Hutatsu dan hook player yang
/// sudah ada: preset kebijakan penanda segmen
/// intro/recap/credits (outro) yang ditafsirkan
/// host, bukan deteksi oleh plugin.
///
/// Dart murni: dokumen preset ketat, registry, dan
/// pembangun rencana skip immutable. Ini BUKAN
/// eksekusi kode pihak ketiga dan BUKAN penyedia
/// penanda: tidak ada callback, hook, network, URL,
/// judul, atau kode plugin yang dijalankan di sini.
/// Kandidat segmen datang dari host (layanan skip
/// resmi aplikasi AniSkip/IntroDB, chapter media,
/// atau penanda manual host) tanpa judul/identitas
/// media menyeberang ke plugin; hook segmen
/// callback tetap milik hutatsu_plugin_player.dart.
/// Seam eksekusi deklaratif entrySha256 (ronde
/// box7, belum merge ke branch ini) wajib
/// memverifikasi byte entry preset terhadap
/// manifest sebelum dokumen ini di-parse saat
/// merge; modul ini tidak mengklaim verifikasi itu
/// sudah terhubung.
///
/// Kebijakan mencerminkan permukaan skip aplikasi
/// nyata (skip_service + PlaybackPrefs): tiga jenis
/// segmen (opening/intro, recap, ending/credits),
/// tombol skip manual dan auto-skip adalah toggle
/// pengguna yang terpisah, auto-skip bawaan mati
/// (opt-in), tiap segmen auto-skip hanya menyala
/// sekali per episode, dan detik terakhir segmen
/// tidak di-auto-skip. Plugin hanya boleh
/// MEMPERKETAT: auto-skip efektif wajib preset
/// meminta jenis itu DAN toggle auto-skip pengguna
/// untuk jenis itu menyala DAN opt-in per pemakaian
/// diberikan; plugin tidak bisa menyalakan
/// auto-skip melewati pengguna. Preset yang
/// menyebut layanan skip resmi wajib kemampuan
/// networkFetch sensitif di manifest
/// (persetujuan eksplisit terikat manifest persis
/// di gate fondasi), sama seperti sumber online
/// pada plugin subtitle.
library;

import 'dart:convert';

import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';

/// Batas registry, dokumen preset, dan rencana.
/// Semua ditegakkan fail-closed.
const int hutatsuSkipPluginMaxPlugins = 32;
const int hutatsuSkipPluginMaxPresetsPerPlugin = 8;
const int hutatsuSkipPluginMinPriority = -100;
const int hutatsuSkipPluginMaxPriority = 100;
const int hutatsuSkipPluginPresetMaxBytes = 64 * 1024;
const int hutatsuSkipPluginPresetSchemaVersion = 1;
const int hutatsuSkipPluginMaxNameLength = 80;

/// Kandidat segmen per rencana; sama dengan batas
/// segmen hook player yang sudah ada.
const int hutatsuSkipPluginMaxCandidates = 8;

/// Segmen terpanjang yang diterima (10 menit);
/// sama dengan batas hook player. Segmen lebih
/// panjang dianggap penanda rusak/serakah dan
/// dibuang dari rencana, tidak pernah di-seek.
const int hutatsuSkipPluginMaxSegmentMs = 10 * 60 * 1000;
const int hutatsuSkipPluginMinSegmentFloorMs = 1000;
const int hutatsuSkipPluginMaxMinSegmentMs = 60 * 1000;
const int hutatsuSkipPluginMinMaxSegmentMs = 5000;

/// Pemangkasan tepi segmen oleh preset (mis.
/// penanda yang mulai sedikit terlalu awal).
/// Dibatasi supaya preset tidak bisa menggeser
/// penanda menjadi segmen lain sama sekali.
const int hutatsuSkipPluginMaxTrimMs = 5000;

/// Detik terakhir segmen tidak di-auto-skip, sama
/// seperti autoSkipAt aplikasi: melompat di sana
/// tidak menghemat apa pun dan berisiko seek
/// melewati akhir segmennya sendiri.
const int hutatsuSkipPluginLastSecondGuardMs = 1000;

/// Durasi media terpanjang yang direncanakan
/// (12 jam); di luar itu input host dianggap rusak.
const int hutatsuSkipPluginMaxDurationMs = 12 * 60 * 60 * 1000;

/// Jenis segmen skip. credits adalah outro/ending
/// aplikasi (tipe `ed` AniSkip/IntroDB).
enum HutatsuSkipPluginKind { intro, recap, credits }

/// Sumber kandidat segmen deklaratif. Enum
/// tertutup: tidak ada URL, host, atau endpoint
/// bebas. officialSkipService adalah layanan skip
/// resmi aplikasi (AniSkip/IntroDB) yang dipegang
/// host; plugin tidak pernah melihat judul,
/// id media, atau query-nya.
enum HutatsuSkipPluginSource {
  officialSkipService,
  mediaChapters,
  hostManual,
}

/// Aksi rencana per segmen pada posisi saat ini.
enum HutatsuSkipPluginAction { none, button, autoSkip }

/// Label tombol yang diturunkan dari jenis segmen;
/// host melokalkannya (12 bahasa) dan menjadikannya
/// satu perhentian fokus D-pad di TV tanpa mencuri
/// fokus saat tombol muncul. Teks label bebas dari
/// plugin tidak ada, supaya tombol tidak bisa
/// menyamar sebagai aksi lain.
enum HutatsuSkipPluginButtonLabel {
  skipIntro,
  skipRecap,
  skipCredits,
}

/// Petakan tipe segmen aplikasi (skip_service)
/// ke jenis plugin. Kecocokan persis saja:
/// `mixed-op` intro, `mixed-ed` credits, sisanya
/// null (fail-closed, bukan ditebak dari substring
/// — `mixed` sendiri mengandung `ed`).
HutatsuSkipPluginKind? hutatsuSkipPluginKindFromAppType(
  String type,
) {
  return switch (type) {
    'op' || 'mixed-op' || 'intro' =>
      HutatsuSkipPluginKind.intro,
    'recap' => HutatsuSkipPluginKind.recap,
    'ed' || 'mixed-ed' || 'outro' || 'credits' =>
      HutatsuSkipPluginKind.credits,
    _ => null,
  };
}

/// Alasan dokumen preset ditolak parser.
enum HutatsuSkipPresetReject {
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
  badKinds,
  badSources,
  badButtonKinds,
  badAutoKinds,
  badStartTrim,
  badEndTrim,
  badMinSegment,
  badMaxSegment,
  badAdult,
}

/// Alasan pendaftaran ditolak (fail-closed).
enum HutatsuSkipRegisterReject {
  gateDenied,
  notPlayerKind,
  installActionNotActivation,
  missingPlaybackCapability,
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

/// Alasan rencana skip tidak dibuat. Tidak pernah
/// memuat judul, URL, atau isi media.
enum HutatsuSkipPlanBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  presetNotFound,
  presetInactive,
  notOptedIn,
  adultNeedsToggle,
  adultNotInPreset,
  invalidPlayback,
  tooManyCandidates,
  invalidCandidate,
}

/// Satu preset skip deklaratif terikat identitas
/// plugin (id + versi manifest persis). Preset
/// adalah kebijakan, bukan penanda per judul:
/// jenis segmen yang ditangani, sumber kandidat
/// yang diterima, jenis yang boleh menampilkan
/// tombol, jenis yang diminta auto-skip (tetap
/// butuh toggle pengguna), pemangkasan tepi, dan
/// rentang panjang segmen yang diterima.
class HutatsuSkipPluginPreset {
  HutatsuSkipPluginPreset({
    required this.pluginId,
    required this.pluginVersion,
    required this.presetId,
    required this.name,
    required List<HutatsuSkipPluginKind> kinds,
    required List<HutatsuSkipPluginSource> sources,
    required List<HutatsuSkipPluginKind> buttonKinds,
    List<HutatsuSkipPluginKind> autoKinds = const [],
    this.startTrimMs = 0,
    this.endTrimMs = 0,
    this.minSegmentMs = 3000,
    this.maxSegmentMs = hutatsuSkipPluginMaxSegmentMs,
    this.adult = false,
  })  : kinds = List.unmodifiable(kinds),
        sources = List.unmodifiable(sources),
        buttonKinds = List.unmodifiable(buttonKinds),
        autoKinds = List.unmodifiable(autoKinds);

  final String pluginId;
  final String pluginVersion;
  final String presetId;
  final String name;

  /// Jenis segmen yang ditangani preset ini.
  final List<HutatsuSkipPluginKind> kinds;

  /// Sumber kandidat yang diterima, urutan
  /// preferensi deklaratif plugin.
  final List<HutatsuSkipPluginSource> sources;

  /// Jenis yang boleh menampilkan tombol skip
  /// manual (tetap butuh toggle tombol pengguna).
  final List<HutatsuSkipPluginKind> buttonKinds;

  /// Jenis yang DIMINTA auto-skip oleh preset.
  /// Permintaan saja: efektif hanya bila toggle
  /// auto-skip pengguna untuk jenis itu menyala
  /// dan opt-in per pemakaian diberikan.
  final List<HutatsuSkipPluginKind> autoKinds;

  /// Pangkas awal/akhir segmen kandidat (ms).
  final int startTrimMs;
  final int endTrimMs;

  /// Panjang segmen sesudah pangkas yang diterima.
  final int minSegmentMs;
  final int maxSegmentMs;

  /// Preset dewasa: hanya sah pada plugin NSFW dan
  /// hanya aktif saat toggle 18+ menyala.
  final bool adult;

  bool get usesNetworkSource => sources
      .contains(HutatsuSkipPluginSource.officialSkipService);

  bool get requestsAutoSkip => autoKinds.isNotEmpty;
}

class HutatsuSkipPresetResult {
  const HutatsuSkipPresetResult.ok(this.preset) : reject = null;
  const HutatsuSkipPresetResult.rejected(this.reject)
      : preset = null;

  final HutatsuSkipPluginPreset? preset;
  final HutatsuSkipPresetReject? reject;
  bool get isOk => preset != null;
}

const Set<String> _presetFields = {
  'schemaVersion',
  'pluginId',
  'pluginVersion',
  'presetId',
  'name',
  'kinds',
  'sources',
  'buttonKinds',
  'autoKinds',
  'startTrimMs',
  'endTrimMs',
  'minSegmentMs',
  'maxSegmentMs',
  'adult',
};

const Set<String> _presetRequiredFields = {
  'schemaVersion',
  'pluginId',
  'pluginVersion',
  'presetId',
  'name',
  'kinds',
  'sources',
  'buttonKinds',
};

final RegExp _presetIdPattern =
    RegExp(r'^[a-z][a-z0-9]*(-[a-z0-9]+)*$');

/// Parse dokumen preset ketat dari byte entry.
/// Field tak dikenal (termasuk penanda per judul,
/// URL, atau teks label bebas — semuanya tidak
/// punya field), kunci duplikat (termasuk
/// bersarang), field kredensial, dan tipe longgar
/// (double/bool/string untuk int) ditolak
/// fail-closed. autoKinds yang tidak dinyatakan
/// berarti tidak ada permintaan auto-skip.
HutatsuSkipPresetResult hutatsuSkipPluginParsePreset(
  List<int> bytes,
) {
  HutatsuSkipPresetResult reject(
    HutatsuSkipPresetReject reason,
  ) =>
      HutatsuSkipPresetResult.rejected(reason);

  if (bytes.length > hutatsuSkipPluginPresetMaxBytes) {
    return reject(HutatsuSkipPresetReject.tooLarge);
  }
  for (final byte in bytes) {
    if (byte < 0 || byte > 255) {
      return reject(HutatsuSkipPresetReject.invalidBytes);
    }
  }
  final String raw;
  try {
    raw = utf8.decode(bytes);
  } on FormatException {
    return reject(HutatsuSkipPresetReject.invalidBytes);
  }
  final scan = hutatsuPluginScanJsonKeys(raw);
  if (scan == HutatsuPluginJsonKeyScan.duplicate) {
    return reject(HutatsuSkipPresetReject.duplicateKey);
  }
  if (scan != HutatsuPluginJsonKeyScan.ok) {
    return reject(HutatsuSkipPresetReject.notJsonObject);
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return reject(HutatsuSkipPresetReject.notJsonObject);
  }
  if (decoded is! Map<String, dynamic>) {
    return reject(HutatsuSkipPresetReject.notJsonObject);
  }
  if (hutatsuPluginHasCredentialField(decoded)) {
    return reject(HutatsuSkipPresetReject.credentialField);
  }
  for (final key in decoded.keys) {
    if (!_presetFields.contains(key)) {
      return reject(HutatsuSkipPresetReject.unknownField);
    }
  }
  for (final field in _presetRequiredFields) {
    if (!decoded.containsKey(field)) {
      return reject(HutatsuSkipPresetReject.missingField);
    }
  }
  final schemaVersion = decoded['schemaVersion'];
  if (schemaVersion is! int ||
      schemaVersion != hutatsuSkipPluginPresetSchemaVersion) {
    return reject(HutatsuSkipPresetReject.badSchemaVersion);
  }
  final pluginId = decoded['pluginId'];
  if (pluginId is! String || !hutatsuPluginIsValidId(pluginId)) {
    return reject(HutatsuSkipPresetReject.badPluginId);
  }
  final pluginVersion = decoded['pluginVersion'];
  if (pluginVersion is! String ||
      !hutatsuPluginIsSemver(pluginVersion)) {
    return reject(HutatsuSkipPresetReject.badPluginVersion);
  }
  final presetId = decoded['presetId'];
  if (presetId is! String || !_validPresetId(presetId)) {
    return reject(HutatsuSkipPresetReject.badPresetId);
  }
  final name = decoded['name'];
  if (name is! String ||
      !hutatsuPluginIsValidText(
        name,
        hutatsuSkipPluginMaxNameLength,
      )) {
    return reject(HutatsuSkipPresetReject.badName);
  }
  final kinds = _parseEnumList(
    decoded['kinds'],
    HutatsuSkipPluginKind.values,
  );
  if (kinds == null) {
    return reject(HutatsuSkipPresetReject.badKinds);
  }
  final sources = _parseEnumList(
    decoded['sources'],
    HutatsuSkipPluginSource.values,
  );
  if (sources == null) {
    return reject(HutatsuSkipPresetReject.badSources);
  }
  final buttonKinds = _parseEnumList(
    decoded['buttonKinds'],
    HutatsuSkipPluginKind.values,
  );
  if (buttonKinds == null) {
    return reject(HutatsuSkipPresetReject.badButtonKinds);
  }
  final autoRaw = decoded['autoKinds'];
  final autoKinds = autoRaw == null
      ? const <HutatsuSkipPluginKind>[]
      : _parseEnumList(autoRaw, HutatsuSkipPluginKind.values);
  if (autoKinds == null) {
    return reject(HutatsuSkipPresetReject.badAutoKinds);
  }
  final startTrimRaw = decoded['startTrimMs'];
  if (startTrimRaw != null && startTrimRaw is! int) {
    return reject(HutatsuSkipPresetReject.badStartTrim);
  }
  final endTrimRaw = decoded['endTrimMs'];
  if (endTrimRaw != null && endTrimRaw is! int) {
    return reject(HutatsuSkipPresetReject.badEndTrim);
  }
  final minSegmentRaw = decoded['minSegmentMs'];
  if (minSegmentRaw != null && minSegmentRaw is! int) {
    return reject(HutatsuSkipPresetReject.badMinSegment);
  }
  final maxSegmentRaw = decoded['maxSegmentMs'];
  if (maxSegmentRaw != null && maxSegmentRaw is! int) {
    return reject(HutatsuSkipPresetReject.badMaxSegment);
  }
  final adultRaw = decoded['adult'];
  if (adultRaw != null && adultRaw is! bool) {
    return reject(HutatsuSkipPresetReject.badAdult);
  }

  final preset = HutatsuSkipPluginPreset(
    pluginId: pluginId,
    pluginVersion: pluginVersion,
    presetId: presetId,
    name: name,
    kinds: kinds,
    sources: sources,
    buttonKinds: buttonKinds,
    autoKinds: autoKinds,
    startTrimMs: startTrimRaw as int? ?? 0,
    endTrimMs: endTrimRaw as int? ?? 0,
    minSegmentMs: minSegmentRaw as int? ?? 3000,
    maxSegmentMs:
        maxSegmentRaw as int? ?? hutatsuSkipPluginMaxSegmentMs,
    adult: adultRaw == true,
  );
  final invalid = _validatePreset(preset);
  if (invalid != null) return reject(invalid);
  return HutatsuSkipPresetResult.ok(preset);
}

bool _validPresetId(String presetId) =>
    presetId.length >= 3 &&
    presetId.length <= 64 &&
    _presetIdPattern.hasMatch(presetId);

List<T>? _parseEnumList<T extends Enum>(
  Object? raw,
  List<T> values,
) {
  if (raw is! List) return null;
  final parsed = <T>[];
  for (final entry in raw) {
    if (entry is! String) return null;
    T? match;
    for (final value in values) {
      if (value.name == entry) match = value;
    }
    if (match == null) return null;
    parsed.add(match);
  }
  return parsed;
}

bool _uniqueNonEmpty<T>(List<T> values, int maxLength) =>
    values.isNotEmpty &&
    values.length <= maxLength &&
    values.toSet().length == values.length;

bool _uniqueSubset<T>(List<T> values, List<T> universe) =>
    values.length <= universe.length &&
    values.toSet().length == values.length &&
    values.every(universe.contains);

/// Validasi nilai preset utuh; dipakai parser dan
/// registry supaya preset yang dibangun manual
/// melewati parser tetap diperiksa sama ketatnya.
HutatsuSkipPresetReject? _validatePreset(
  HutatsuSkipPluginPreset preset,
) {
  if (!hutatsuPluginIsValidId(preset.pluginId)) {
    return HutatsuSkipPresetReject.badPluginId;
  }
  if (!hutatsuPluginIsSemver(preset.pluginVersion)) {
    return HutatsuSkipPresetReject.badPluginVersion;
  }
  if (!_validPresetId(preset.presetId)) {
    return HutatsuSkipPresetReject.badPresetId;
  }
  if (!hutatsuPluginIsValidText(
        preset.name,
        hutatsuSkipPluginMaxNameLength,
      ) ||
      hutatsuPluginClaimsHutatsuOfficial(preset.name)) {
    return HutatsuSkipPresetReject.badName;
  }
  if (!_uniqueNonEmpty(
    preset.kinds,
    HutatsuSkipPluginKind.values.length,
  )) {
    return HutatsuSkipPresetReject.badKinds;
  }
  if (!_uniqueNonEmpty(
    preset.sources,
    HutatsuSkipPluginSource.values.length,
  )) {
    return HutatsuSkipPresetReject.badSources;
  }
  if (!_uniqueSubset(preset.buttonKinds, preset.kinds)) {
    return HutatsuSkipPresetReject.badButtonKinds;
  }
  if (!_uniqueSubset(preset.autoKinds, preset.kinds)) {
    return HutatsuSkipPresetReject.badAutoKinds;
  }
  // Preset yang tidak menampilkan tombol dan tidak
  // meminta auto-skip tidak melakukan apa pun;
  // ditolak supaya pemilih preset tidak menawarkan
  // pilihan kosong yang terlihat bekerja.
  if (preset.buttonKinds.isEmpty && preset.autoKinds.isEmpty) {
    return HutatsuSkipPresetReject.badButtonKinds;
  }
  if (preset.startTrimMs < 0 ||
      preset.startTrimMs > hutatsuSkipPluginMaxTrimMs) {
    return HutatsuSkipPresetReject.badStartTrim;
  }
  if (preset.endTrimMs < 0 ||
      preset.endTrimMs > hutatsuSkipPluginMaxTrimMs) {
    return HutatsuSkipPresetReject.badEndTrim;
  }
  if (preset.minSegmentMs < hutatsuSkipPluginMinSegmentFloorMs ||
      preset.minSegmentMs > hutatsuSkipPluginMaxMinSegmentMs) {
    return HutatsuSkipPresetReject.badMinSegment;
  }
  if (preset.maxSegmentMs < hutatsuSkipPluginMinMaxSegmentMs ||
      preset.maxSegmentMs > hutatsuSkipPluginMaxSegmentMs ||
      preset.maxSegmentMs < preset.minSegmentMs) {
    return HutatsuSkipPresetReject.badMaxSegment;
  }
  return null;
}

/// Kandidat segmen dari host: hanya jenis, rentang
/// waktu, dan sumber. Tanpa judul, id media, URL,
/// atau profil — plugin tidak pernah menerimanya
/// dan rencana tidak pernah membawanya.
class HutatsuSkipPluginCandidate {
  const HutatsuSkipPluginCandidate({
    required this.kind,
    required this.startMs,
    required this.endMs,
    required this.source,
  });

  final HutatsuSkipPluginKind kind;
  final int startMs;
  final int endMs;
  final HutatsuSkipPluginSource source;
}

/// Satu segmen rencana sesudah pangkas preset.
/// [seekToMs] selalu [endMs] dan tidak pernah
/// melewati durasi media.
class HutatsuSkipPluginSegment {
  const HutatsuSkipPluginSegment({
    required this.kind,
    required this.source,
    required this.startMs,
    required this.endMs,
    required this.action,
    required this.isActiveAtPosition,
  });

  final HutatsuSkipPluginKind kind;
  final HutatsuSkipPluginSource source;
  final int startMs;
  final int endMs;
  final HutatsuSkipPluginAction action;
  final bool isActiveAtPosition;

  int get seekToMs => endMs;

  HutatsuSkipPluginButtonLabel get buttonLabel =>
      switch (kind) {
        HutatsuSkipPluginKind.intro =>
          HutatsuSkipPluginButtonLabel.skipIntro,
        HutatsuSkipPluginKind.recap =>
          HutatsuSkipPluginButtonLabel.skipRecap,
        HutatsuSkipPluginKind.credits =>
          HutatsuSkipPluginButtonLabel.skipCredits,
      };
}

/// Rencana skip immutable untuk host player. Host
/// menerapkannya lewat permukaan yang sudah ada
/// (tombol skip manual + autoSkipAt PlaybackPrefs,
/// seek player, tombol fokus D-pad di TV); rencana
/// ini tidak membawa judul, URL, atau kredensial,
/// dan toString-nya hanya id + jumlah segmen.
class HutatsuSkipPluginPlan {
  HutatsuSkipPluginPlan({
    required this.pluginId,
    required this.presetId,
    required List<HutatsuSkipPluginSegment> segments,
    required this.droppedCandidates,
    required this.adult,
  }) : segments = List.unmodifiable(segments);

  final String pluginId;
  final String presetId;

  /// Segmen yang diterima, urut waktu mulai.
  final List<HutatsuSkipPluginSegment> segments;

  /// Kandidat yang dibuang kebijakan preset (jenis
  /// atau sumber di luar preset, terlalu
  /// pendek/panjang sesudah pangkas). Dibuang
  /// berarti tidak pernah di-seek; jumlahnya
  /// dinyatakan jujur, bukan disembunyikan.
  final int droppedCandidates;

  /// Hanya true bila item dewasa direncanakan pada
  /// preset dewasa saat toggle 18+ menyala.
  final bool adult;

  /// Segmen aktif yang menuntut aksi host sekarang
  /// (auto-skip atau tombol), atau null.
  HutatsuSkipPluginSegment? get activeActionSegment {
    for (final segment in segments) {
      if (segment.action != HutatsuSkipPluginAction.none) {
        return segment;
      }
    }
    return null;
  }

  @override
  String toString() =>
      'HutatsuSkipPluginPlan($pluginId/$presetId, '
      'segments: ${segments.length}, '
      'dropped: $droppedCandidates)';
}

class HutatsuSkipPlanResult {
  const HutatsuSkipPlanResult.planned(this.plan) : block = null;
  const HutatsuSkipPlanResult.blocked(this.block) : plan = null;

  final HutatsuSkipPluginPlan? plan;
  final HutatsuSkipPlanBlock? block;
  bool get isPlanned => plan != null;
}

/// Ringkasan preset yang boleh ditampilkan pemilih
/// preset. Preset dewasa tidak pernah masuk daftar
/// saat toggle 18+ mati; preset yang meminta
/// auto-skip ditandai supaya pemilih bisa
/// memperingatkan sebelum opt-in.
class HutatsuSkipPresetSummary {
  const HutatsuSkipPresetSummary({
    required this.pluginId,
    required this.presetId,
    required this.name,
    required this.kinds,
    required this.usesNetworkSource,
    required this.requestsAutoSkip,
    required this.adult,
  });

  final String pluginId;
  final String presetId;
  final String name;
  final List<HutatsuSkipPluginKind> kinds;
  final bool usesNetworkSource;
  final bool requestsAutoSkip;
  final bool adult;
}

class HutatsuSkipPresetListResult {
  HutatsuSkipPresetListResult({
    required this.block,
    required List<HutatsuSkipPresetSummary> presets,
  }) : presets = List.unmodifiable(presets);

  final HutatsuSkipPlanBlock? block;
  final List<HutatsuSkipPresetSummary> presets;
  bool get isBlocked => block != null;
}

class HutatsuSkipRegisterResult {
  const HutatsuSkipRegisterResult.ok()
      : reject = null,
        gateDecision = null,
        presetReject = null;
  const HutatsuSkipRegisterResult.rejected(
    this.reject, {
    this.gateDecision,
    this.presetReject,
  });

  final HutatsuSkipRegisterReject? reject;

  /// Keputusan gate fondasi bila [reject] adalah
  /// [HutatsuSkipRegisterReject.gateDenied].
  final HutatsuPluginGateDecision? gateDecision;

  /// Rincian preset rusak bila [reject] adalah
  /// [HutatsuSkipRegisterReject.invalidPreset].
  final HutatsuSkipPresetReject? presetReject;
  bool get isOk => reject == null;
}

class _Registration {
  const _Registration({
    required this.manifest,
    required this.presets,
    required this.priority,
  });

  final HutatsuPluginManifest manifest;
  final List<HutatsuSkipPluginPreset> presets;
  final int priority;
}

/// Registry plugin skip deklaratif. Urutan
/// deterministik: prioritas menaik, seri dipecah
/// id plugin lalu id preset leksikografis.
class HutatsuSkipPluginRegistry {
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

  /// Daftarkan plugin skip sesudah gate fondasi
  /// mengizinkan. Hanya manifest kind=player
  /// berkemampuan playbackProvide (kemampuan hook
  /// skip yang sudah ada); preset yang menyebut
  /// layanan skip resmi mewajibkan networkFetch
  /// sensitif di manifest yang sama. Aksi install
  /// ditolak karena terpasang bukan berarti aktif.
  /// Gate dipanggil di sini dari [context] dan
  /// [gateRequest] yang sama, jadi hasil gate
  /// tidak bisa dipalsukan pemanggil.
  HutatsuSkipRegisterResult register({
    required HutatsuPluginGateContext context,
    required HutatsuPluginGateRequest gateRequest,
    required List<HutatsuSkipPluginPreset> presets,
    int priority = 0,
  }) {
    HutatsuSkipRegisterResult reject(
      HutatsuSkipRegisterReject reason, {
      HutatsuPluginGateDecision? gateDecision,
      HutatsuSkipPresetReject? presetReject,
    }) =>
        HutatsuSkipRegisterResult.rejected(
          reason,
          gateDecision: gateDecision,
          presetReject: presetReject,
        );

    final manifest = gateRequest.manifest;
    if (manifest.kind != HutatsuPluginKind.player) {
      return reject(HutatsuSkipRegisterReject.notPlayerKind);
    }
    if (gateRequest.action == HutatsuPluginGateAction.install) {
      return reject(
        HutatsuSkipRegisterReject.installActionNotActivation,
      );
    }
    if (!manifest.capabilities
        .contains(HutatsuPluginCapability.playbackProvide)) {
      return reject(
        HutatsuSkipRegisterReject.missingPlaybackCapability,
      );
    }
    if (presets.isEmpty) {
      return reject(HutatsuSkipRegisterReject.noPresets);
    }
    if (presets.length > hutatsuSkipPluginMaxPresetsPerPlugin) {
      return reject(HutatsuSkipRegisterReject.tooManyPresets);
    }
    if (priority < hutatsuSkipPluginMinPriority ||
        priority > hutatsuSkipPluginMaxPriority) {
      return reject(HutatsuSkipRegisterReject.badPriority);
    }
    final presetIds = <String>{};
    for (final preset in presets) {
      final invalid = _validatePreset(preset);
      if (invalid != null) {
        return reject(
          HutatsuSkipRegisterReject.invalidPreset,
          presetReject: invalid,
        );
      }
      if (preset.pluginId != manifest.id ||
          preset.pluginVersion != manifest.version) {
        return reject(
          HutatsuSkipRegisterReject.presetIdentityMismatch,
        );
      }
      if (preset.adult && !manifest.nsfw) {
        return reject(
          HutatsuSkipRegisterReject.adultPresetNeedsNsfwPlugin,
        );
      }
      if (!presetIds.add(preset.presetId)) {
        return reject(
          HutatsuSkipRegisterReject.duplicatePresetId,
        );
      }
    }
    // Layanan skip resmi menyentuh jaringan atas
    // nama pengguna: tanpa networkFetch sensitif
    // yang disetujui eksplisit di gate, preset
    // bersumber layanan resmi tidak boleh terdaftar
    // sama sekali.
    if (presets.any((preset) => preset.usesNetworkSource) &&
        !manifest.capabilities
            .contains(HutatsuPluginCapability.networkFetch)) {
      return reject(
        HutatsuSkipRegisterReject.missingNetworkCapability,
      );
    }
    if (_byId.containsKey(manifest.id)) {
      return reject(HutatsuSkipRegisterReject.duplicatePluginId);
    }
    if (_byId.length >= hutatsuSkipPluginMaxPlugins) {
      return reject(HutatsuSkipRegisterReject.registryFull);
    }
    final gate = hutatsuPluginGate(context, gateRequest);
    if (!gate.isAllowed) {
      return reject(
        HutatsuSkipRegisterReject.gateDenied,
        gateDecision: gate.decision,
      );
    }
    _byId[manifest.id] = _Registration(
      manifest: manifest,
      presets: List.unmodifiable(presets),
      priority: priority,
    );
    return const HutatsuSkipRegisterResult.ok();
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

  HutatsuSkipPlanBlock? _runtimeBlock(
    HutatsuPluginGateContext context,
  ) {
    if (!context.identityLoaded) {
      return HutatsuSkipPlanBlock.identityNotLoaded;
    }
    if (context.isKids) {
      return HutatsuSkipPlanBlock.kidsProfile;
    }
    if (context.isIncognito) {
      return HutatsuSkipPlanBlock.incognito;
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
  HutatsuSkipPresetListResult listPresets(
    HutatsuPluginGateContext context,
  ) {
    final block = _runtimeBlock(context);
    if (block != null) {
      return HutatsuSkipPresetListResult(
        block: block,
        presets: const [],
      );
    }
    final summaries = <HutatsuSkipPresetSummary>[];
    for (final registration in _ordered()) {
      if (!_activeInContext(registration, context)) continue;
      final presets = [...registration.presets]
        ..sort((a, b) => a.presetId.compareTo(b.presetId));
      for (final preset in presets) {
        if (preset.adult && !context.adultToggle18) continue;
        summaries.add(
          HutatsuSkipPresetSummary(
            pluginId: preset.pluginId,
            presetId: preset.presetId,
            name: preset.name,
            kinds: preset.kinds,
            usesNetworkSource: preset.usesNetworkSource,
            requestsAutoSkip: preset.requestsAutoSkip,
            adult: preset.adult,
          ),
        );
      }
    }
    return HutatsuSkipPresetListResult(
      block: null,
      presets: summaries,
    );
  }

  /// Buat rencana skip immutable dari satu preset
  /// pilihan pengguna dan kandidat segmen host.
  ///
  /// Urutan fail-closed: konteks runtime
  /// (identitas/Kids/incognito) diperiksa pertama;
  /// preset tak dikenal atau tidak aktif ditolak;
  /// opt-in eksplisit pengguna wajib; item dewasa
  /// hanya pada preset dewasa saat toggle 18+
  /// menyala; posisi/durasi rusak ditolak;
  /// kandidat rusak struktural (rentang negatif,
  /// akhir melewati durasi, tumpang tindih, awal
  /// duplikat) memblokir seluruh rencana — tidak
  /// ada seek dari penanda yang tidak bisa
  /// dipercaya. Kandidat di luar kebijakan preset
  /// (jenis/sumber tak diterima, terlalu
  /// pendek/panjang sesudah pangkas) dibuang dan
  /// dihitung, bukan di-seek.
  ///
  /// Aksi per segmen hanya memperketat toggle
  /// pengguna: tombol wajib [userButtonEnabled]
  /// (toggle skip manual aplikasi) dan jenisnya di
  /// buttonKinds preset; auto-skip wajib jenisnya
  /// di autoKinds preset DAN di [userAutoKinds]
  /// (toggle auto-skip per jenis aplikasi), posisi
  /// di dalam segmen sebelum detik terakhirnya,
  /// akhir segmen tidak di ujung durasi media, dan
  /// awal segmen (sesudah pangkas) belum ada di
  /// [firedStartMs] — host menambahkan awal segmen
  /// rencana ke himpunan itu sesudah auto-skip
  /// menyala dan membersihkannya saat episode
  /// berganti, sama seperti autoSkipAt aplikasi.
  /// Segmen yang sudah pernah auto-skip tetap
  /// boleh menampilkan tombol manual.
  HutatsuSkipPlanResult planSkip(
    HutatsuPluginGateContext context, {
    required String pluginId,
    required String presetId,
    required bool optIn,
    required int durationMs,
    required int positionMs,
    required List<HutatsuSkipPluginCandidate> candidates,
    required bool userButtonEnabled,
    required Set<HutatsuSkipPluginKind> userAutoKinds,
    Set<int> firedStartMs = const {},
    bool adultItem = false,
  }) {
    HutatsuSkipPlanResult blocked(HutatsuSkipPlanBlock block) =>
        HutatsuSkipPlanResult.blocked(block);

    final block = _runtimeBlock(context);
    if (block != null) return blocked(block);
    final registration = _byId[pluginId];
    if (registration == null) {
      return blocked(HutatsuSkipPlanBlock.presetNotFound);
    }
    HutatsuSkipPluginPreset? preset;
    for (final candidate in registration.presets) {
      if (candidate.presetId == presetId) preset = candidate;
    }
    if (preset == null) {
      return blocked(HutatsuSkipPlanBlock.presetNotFound);
    }
    if (!_activeInContext(registration, context) ||
        (preset.adult && !context.adultToggle18)) {
      return blocked(HutatsuSkipPlanBlock.presetInactive);
    }
    if (!optIn) {
      return blocked(HutatsuSkipPlanBlock.notOptedIn);
    }
    if (adultItem && !context.adultToggle18) {
      return blocked(HutatsuSkipPlanBlock.adultNeedsToggle);
    }
    if (adultItem && !preset.adult) {
      return blocked(HutatsuSkipPlanBlock.adultNotInPreset);
    }
    if (durationMs <= 0 ||
        durationMs > hutatsuSkipPluginMaxDurationMs ||
        positionMs < 0 ||
        positionMs > durationMs) {
      return blocked(HutatsuSkipPlanBlock.invalidPlayback);
    }
    if (candidates.length > hutatsuSkipPluginMaxCandidates) {
      return blocked(HutatsuSkipPlanBlock.tooManyCandidates);
    }
    final sorted = [...candidates]
      ..sort((a, b) {
        final byStart = a.startMs.compareTo(b.startMs);
        if (byStart != 0) return byStart;
        return a.endMs.compareTo(b.endMs);
      });
    for (var i = 0; i < sorted.length; i++) {
      final candidate = sorted[i];
      if (candidate.startMs < 0 ||
          candidate.endMs <= candidate.startMs ||
          candidate.endMs > durationMs) {
        return blocked(HutatsuSkipPlanBlock.invalidCandidate);
      }
      if (i > 0) {
        final previous = sorted[i - 1];
        if (candidate.startMs < previous.endMs ||
            candidate.startMs == previous.startMs) {
          return blocked(HutatsuSkipPlanBlock.invalidCandidate);
        }
      }
    }

    final segments = <HutatsuSkipPluginSegment>[];
    var dropped = 0;
    for (final candidate in sorted) {
      if (!preset.kinds.contains(candidate.kind) ||
          !preset.sources.contains(candidate.source)) {
        dropped++;
        continue;
      }
      final startMs = candidate.startMs + preset.startTrimMs;
      final endMs = candidate.endMs - preset.endTrimMs;
      final lengthMs = endMs - startMs;
      if (lengthMs < preset.minSegmentMs ||
          lengthMs > preset.maxSegmentMs) {
        dropped++;
        continue;
      }
      final isActive =
          positionMs >= startMs && positionMs < endMs;
      final autoEligible = isActive &&
          preset.autoKinds.contains(candidate.kind) &&
          userAutoKinds.contains(candidate.kind) &&
          positionMs <
              endMs - hutatsuSkipPluginLastSecondGuardMs &&
          endMs <=
              durationMs - hutatsuSkipPluginLastSecondGuardMs &&
          !firedStartMs.contains(startMs);
      final buttonEligible = isActive &&
          userButtonEnabled &&
          preset.buttonKinds.contains(candidate.kind);
      segments.add(
        HutatsuSkipPluginSegment(
          kind: candidate.kind,
          source: candidate.source,
          startMs: startMs,
          endMs: endMs,
          action: autoEligible
              ? HutatsuSkipPluginAction.autoSkip
              : buttonEligible
                  ? HutatsuSkipPluginAction.button
                  : HutatsuSkipPluginAction.none,
          isActiveAtPosition: isActive,
        ),
      );
    }

    return HutatsuSkipPlanResult.planned(
      HutatsuSkipPluginPlan(
        pluginId: preset.pluginId,
        presetId: preset.presetId,
        segments: segments,
        droppedCandidates: dropped,
        adult: adultItem && context.adultToggle18,
      ),
    );
  }
}
