/// Lapisan plugin preset EQ deklaratif di atas
/// fondasi plugin Hutatsu dan hook player yang
/// sudah ada: preset gain 10 band + preamp yang
/// ditafsirkan host, bukan pemrosesan audio oleh
/// plugin.
///
/// Dart murni: dokumen preset ketat, registry, dan
/// pembangun rencana EQ immutable. Ini BUKAN
/// eksekusi kode pihak ketiga dan BUKAN filter
/// audio: tidak ada callback, hook, network, URL,
/// judul, atau kode plugin yang dijalankan di
/// sini. Hook EQ callback tetap milik
/// hutatsu_plugin_player.dart; rencana di sini
/// menghasilkan nilai yang sama bentuknya
/// (10 band dB + preamp dB) untuk diterapkan host
/// lewat permukaan EQ-nya sendiri. Seam eksekusi
/// deklaratif entrySha256 (ronde box7, belum
/// merge ke branch ini) wajib memverifikasi byte
/// entry preset terhadap manifest sebelum
/// dokumen ini di-parse saat merge; modul ini
/// tidak mengklaim verifikasi itu sudah
/// terhubung.
///
/// Batas mencerminkan permukaan aplikasi nyata:
/// jumlah band dan rentang gain/preamp persis
/// konstanta hook EQ player yang sudah ada
/// (10 band, gain -12..+12 dB, preamp -12..+6 dB),
/// normalisasi dinamis adalah toggle pengguna
/// tersendiri (PlaybackPrefs audioNormalize,
/// filter dynaudnorm mpv) dan volume boost
/// pengguna (0..200%) tidak punya field di preset
/// sama sekali. Plugin hanya boleh MEMPERKETAT:
/// rencana wajib opt-in eksplisit per pemakaian
/// DAN toggle EQ pengguna menyala, gain/preamp
/// efektif tidak pernah melewati batas boost
/// pengguna, dan normalisasi efektif hanya bila
/// preset memintanya DAN toggle normalisasi
/// pengguna menyala. Preset juga wajib lolos
/// aturan headroom: preamp + gain band positif
/// terbesar tidak boleh melewati +12 dB, supaya
/// preset tidak bisa menumpuk boost sampai
/// clipping/terlalu keras melewati rentang yang
/// sudah diterima hook player.
library;

import 'dart:convert';
import 'dart:math' as math;

import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';
import 'hutatsu_plugin_player.dart';

/// Batas registry dan dokumen preset. Semua
/// ditegakkan fail-closed.
const int hutatsuEqPluginMaxPlugins = 32;
const int hutatsuEqPluginMaxPresetsPerPlugin = 8;
const int hutatsuEqPluginMinPriority = -100;
const int hutatsuEqPluginMaxPriority = 100;
const int hutatsuEqPluginPresetMaxBytes = 64 * 1024;
const int hutatsuEqPluginPresetSchemaVersion = 1;
const int hutatsuEqPluginMaxNameLength = 80;

/// Jumlah band persis hook EQ player yang sudah
/// ada. Urutan band 0..9 adalah rendah ke tinggi;
/// frekuensi tiap band milik permukaan EQ host,
/// preset tidak bisa mendefinisikan frekuensi,
/// Q, atau jenis filter sendiri.
const int hutatsuEqPluginBandCount =
    hutatsuPlayerPluginEqBandCount;
const double hutatsuEqPluginMinGainDb =
    hutatsuPlayerPluginEqMinGainDb;
const double hutatsuEqPluginMaxGainDb =
    hutatsuPlayerPluginEqMaxGainDb;
const double hutatsuEqPluginMinPreampDb =
    hutatsuPlayerPluginEqMinGainDb;
const double hutatsuEqPluginMaxPreampDb =
    hutatsuPlayerPluginEqMaxPreampDb;

/// Langkah gain/preamp yang diterima (0,5 dB).
/// Nilai di luar kisi ini ditolak, bukan
/// dibulatkan diam-diam: preset yang diterapkan
/// harus persis preset yang dinyatakan.
const double hutatsuEqPluginGainStepDb = 0.5;

/// Batas headroom preset: preamp + gain band
/// positif terbesar tidak boleh melewati nilai
/// ini. Sama dengan gain band maksimum hook
/// player, jadi preset tidak bisa menumpuk dua
/// boost maksimum sekaligus.
const double hutatsuEqPluginMaxCombinedBoostDb =
    hutatsuPlayerPluginEqMaxGainDb;

/// Ambang ringkasan "boost keras": preset dengan
/// boost gabungan di atas ini ditandai supaya
/// pemilih preset bisa memperingatkan sebelum
/// opt-in (pendengaran/clipping).
const double hutatsuEqPluginLoudBoostDb = 6;

/// Sasaran preset. Enum tertutup untuk label
/// pemilih yang dilokalkan host; teks sasaran
/// bebas dari plugin tidak ada.
enum HutatsuEqPluginTarget {
  general,
  dialogue,
  music,
  movie,
  podcast,
}

/// Alasan dokumen preset ditolak parser.
enum HutatsuEqPresetReject {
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
  badTarget,
  badBandGains,
  badPreamp,
  badHeadroom,
  badNormalize,
  badAdult,
}

/// Alasan pendaftaran ditolak (fail-closed).
enum HutatsuEqRegisterReject {
  gateDenied,
  notPlayerKind,
  installActionNotActivation,
  missingPlaybackCapability,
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

/// Alasan rencana EQ tidak dibuat. Tidak pernah
/// memuat judul, URL, atau isi media.
enum HutatsuEqPlanBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  presetNotFound,
  presetInactive,
  notOptedIn,
  userEqDisabled,
  adultNeedsToggle,
  adultNotInPreset,
  invalidUserLimits,
}

/// Satu preset EQ deklaratif terikat identitas
/// plugin (id + versi manifest persis). Preset
/// adalah kurva gain, bukan audio per judul:
/// 10 gain band rendah ke tinggi, preamp, sasaran
/// enum tertutup, dan permintaan normalisasi
/// (tetap butuh toggle pengguna).
class HutatsuEqPluginPreset {
  HutatsuEqPluginPreset({
    required this.pluginId,
    required this.pluginVersion,
    required this.presetId,
    required this.name,
    required this.target,
    required List<double> bandGainsDb,
    this.preampDb = 0,
    this.requestsNormalize = false,
    this.adult = false,
  }) : bandGainsDb = List.unmodifiable(bandGainsDb);

  final String pluginId;
  final String pluginVersion;
  final String presetId;
  final String name;
  final HutatsuEqPluginTarget target;

  /// Tepat 10 gain band (dB), rendah ke tinggi,
  /// masing-masing -12..+12 pada kisi 0,5 dB.
  final List<double> bandGainsDb;

  /// Preamp (dB), -12..+6 pada kisi 0,5 dB.
  final double preampDb;

  /// Permintaan normalisasi dinamis. Permintaan
  /// saja: efektif hanya bila toggle normalisasi
  /// pengguna menyala.
  final bool requestsNormalize;

  /// Preset dewasa: hanya sah pada plugin NSFW
  /// dan hanya aktif saat toggle 18+ menyala.
  final bool adult;

  /// Gain band positif terbesar (0 bila semua
  /// band memotong).
  double get maxBandBoostDb => bandGainsDb.fold<double>(
        0,
        (best, gain) => math.max(best, gain),
      );

  /// Boost gabungan terburuk preset ini:
  /// preamp + gain band positif terbesar.
  double get combinedBoostDb =>
      preampDb + maxBandBoostDb;

  bool get isLoudBoost =>
      combinedBoostDb > hutatsuEqPluginLoudBoostDb;
}

class HutatsuEqPresetResult {
  const HutatsuEqPresetResult.ok(this.preset)
      : reject = null;
  const HutatsuEqPresetResult.rejected(this.reject)
      : preset = null;

  final HutatsuEqPluginPreset? preset;
  final HutatsuEqPresetReject? reject;
  bool get isOk => preset != null;
}

const Set<String> _presetFields = {
  'schemaVersion',
  'pluginId',
  'pluginVersion',
  'presetId',
  'name',
  'target',
  'bandGainsDb',
  'preampDb',
  'requestsNormalize',
  'adult',
};

const Set<String> _presetRequiredFields = {
  'schemaVersion',
  'pluginId',
  'pluginVersion',
  'presetId',
  'name',
  'target',
  'bandGainsDb',
};

final RegExp _presetIdPattern =
    RegExp(r'^[a-z][a-z0-9]*(-[a-z0-9]+)*$');

/// Parse dokumen preset ketat dari byte entry.
/// Field tak dikenal (termasuk frekuensi band,
/// volume boost, judul, atau URL — semuanya tidak
/// punya field), kunci duplikat (termasuk
/// bersarang), field kredensial, dan tipe longgar
/// (string/bool untuk angka) ditolak fail-closed.
/// preampDb yang tidak dinyatakan berarti 0 dB;
/// requestsNormalize yang tidak dinyatakan
/// berarti tidak meminta normalisasi.
HutatsuEqPresetResult hutatsuEqPluginParsePreset(
  List<int> bytes,
) {
  HutatsuEqPresetResult reject(
    HutatsuEqPresetReject reason,
  ) =>
      HutatsuEqPresetResult.rejected(reason);

  if (bytes.length > hutatsuEqPluginPresetMaxBytes) {
    return reject(HutatsuEqPresetReject.tooLarge);
  }
  for (final byte in bytes) {
    if (byte < 0 || byte > 255) {
      return reject(HutatsuEqPresetReject.invalidBytes);
    }
  }
  final String raw;
  try {
    raw = utf8.decode(bytes);
  } on FormatException {
    return reject(HutatsuEqPresetReject.invalidBytes);
  }
  final scan = hutatsuPluginScanJsonKeys(raw);
  if (scan == HutatsuPluginJsonKeyScan.duplicate) {
    return reject(HutatsuEqPresetReject.duplicateKey);
  }
  if (scan != HutatsuPluginJsonKeyScan.ok) {
    return reject(HutatsuEqPresetReject.notJsonObject);
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return reject(HutatsuEqPresetReject.notJsonObject);
  }
  if (decoded is! Map<String, dynamic>) {
    return reject(HutatsuEqPresetReject.notJsonObject);
  }
  if (hutatsuPluginHasCredentialField(decoded)) {
    return reject(HutatsuEqPresetReject.credentialField);
  }
  for (final key in decoded.keys) {
    if (!_presetFields.contains(key)) {
      return reject(HutatsuEqPresetReject.unknownField);
    }
  }
  for (final field in _presetRequiredFields) {
    if (!decoded.containsKey(field)) {
      return reject(HutatsuEqPresetReject.missingField);
    }
  }
  final schemaVersion = decoded['schemaVersion'];
  if (schemaVersion is! int ||
      schemaVersion !=
          hutatsuEqPluginPresetSchemaVersion) {
    return reject(
      HutatsuEqPresetReject.badSchemaVersion,
    );
  }
  final pluginId = decoded['pluginId'];
  if (pluginId is! String ||
      !hutatsuPluginIsValidId(pluginId)) {
    return reject(HutatsuEqPresetReject.badPluginId);
  }
  final pluginVersion = decoded['pluginVersion'];
  if (pluginVersion is! String ||
      !hutatsuPluginIsSemver(pluginVersion)) {
    return reject(
      HutatsuEqPresetReject.badPluginVersion,
    );
  }
  final presetId = decoded['presetId'];
  if (presetId is! String || !_validPresetId(presetId)) {
    return reject(HutatsuEqPresetReject.badPresetId);
  }
  final name = decoded['name'];
  if (name is! String ||
      !hutatsuPluginIsValidText(
        name,
        hutatsuEqPluginMaxNameLength,
      )) {
    return reject(HutatsuEqPresetReject.badName);
  }
  final targetRaw = decoded['target'];
  HutatsuEqPluginTarget? target;
  if (targetRaw is String) {
    for (final value in HutatsuEqPluginTarget.values) {
      if (value.name == targetRaw) target = value;
    }
  }
  if (target == null) {
    return reject(HutatsuEqPresetReject.badTarget);
  }
  final bandGains = _parseBandGains(
    decoded['bandGainsDb'],
  );
  if (bandGains == null) {
    return reject(HutatsuEqPresetReject.badBandGains);
  }
  final preampRaw = decoded['preampDb'];
  if (preampRaw != null && preampRaw is! num) {
    return reject(HutatsuEqPresetReject.badPreamp);
  }
  final normalizeRaw = decoded['requestsNormalize'];
  if (normalizeRaw != null && normalizeRaw is! bool) {
    return reject(HutatsuEqPresetReject.badNormalize);
  }
  final adultRaw = decoded['adult'];
  if (adultRaw != null && adultRaw is! bool) {
    return reject(HutatsuEqPresetReject.badAdult);
  }

  final preset = HutatsuEqPluginPreset(
    pluginId: pluginId,
    pluginVersion: pluginVersion,
    presetId: presetId,
    name: name,
    target: target,
    bandGainsDb: bandGains,
    preampDb: (preampRaw as num?)?.toDouble() ?? 0,
    requestsNormalize: normalizeRaw == true,
    adult: adultRaw == true,
  );
  final invalid = _validatePreset(preset);
  if (invalid != null) return reject(invalid);
  return HutatsuEqPresetResult.ok(preset);
}

bool _validPresetId(String presetId) =>
    presetId.length >= 3 &&
    presetId.length <= 64 &&
    _presetIdPattern.hasMatch(presetId);

/// Tepat 10 angka JSON (int atau double); string,
/// bool, dan jumlah band lain ditolak. Rentang
/// dan kisi 0,5 dB diperiksa _validatePreset.
List<double>? _parseBandGains(Object? raw) {
  if (raw is! List ||
      raw.length != hutatsuEqPluginBandCount) {
    return null;
  }
  final gains = <double>[];
  for (final entry in raw) {
    if (entry is! num) return null;
    gains.add(entry.toDouble());
  }
  return gains;
}

bool _onGainGrid(double value) {
  if (!value.isFinite) return false;
  final doubled = value / hutatsuEqPluginGainStepDb;
  return doubled == doubled.roundToDouble();
}

/// Validasi nilai preset utuh; dipakai parser dan
/// registry supaya preset yang dibangun manual
/// melewati parser tetap diperiksa sama ketatnya.
HutatsuEqPresetReject? _validatePreset(
  HutatsuEqPluginPreset preset,
) {
  if (!hutatsuPluginIsValidId(preset.pluginId)) {
    return HutatsuEqPresetReject.badPluginId;
  }
  if (!hutatsuPluginIsSemver(preset.pluginVersion)) {
    return HutatsuEqPresetReject.badPluginVersion;
  }
  if (!_validPresetId(preset.presetId)) {
    return HutatsuEqPresetReject.badPresetId;
  }
  if (!hutatsuPluginIsValidText(
        preset.name,
        hutatsuEqPluginMaxNameLength,
      ) ||
      hutatsuPluginClaimsHutatsuOfficial(preset.name)) {
    return HutatsuEqPresetReject.badName;
  }
  if (preset.bandGainsDb.length !=
      hutatsuEqPluginBandCount) {
    return HutatsuEqPresetReject.badBandGains;
  }
  var anyBandNonZero = false;
  for (final gain in preset.bandGainsDb) {
    if (!_onGainGrid(gain) ||
        gain < hutatsuEqPluginMinGainDb ||
        gain > hutatsuEqPluginMaxGainDb) {
      return HutatsuEqPresetReject.badBandGains;
    }
    if (gain != 0) anyBandNonZero = true;
  }
  // Preset rata (semua band 0) tidak melakukan
  // apa pun sebagai EQ — termasuk bila hanya
  // preamp yang bergerak, itu volume boost
  // menyamar dan volume boost adalah permukaan
  // pengguna sendiri. Ditolak supaya pemilih
  // preset tidak menawarkan pilihan kosong yang
  // terlihat bekerja.
  if (!anyBandNonZero) {
    return HutatsuEqPresetReject.badBandGains;
  }
  if (!_onGainGrid(preset.preampDb) ||
      preset.preampDb < hutatsuEqPluginMinPreampDb ||
      preset.preampDb > hutatsuEqPluginMaxPreampDb) {
    return HutatsuEqPresetReject.badPreamp;
  }
  // Headroom: preamp positif menumpuk di atas
  // band yang sudah di-boost. Gabungan di atas
  // +12 dB ditolak utuh, bukan dipangkas
  // diam-diam menjadi kurva lain.
  if (preset.combinedBoostDb >
      hutatsuEqPluginMaxCombinedBoostDb) {
    return HutatsuEqPresetReject.badHeadroom;
  }
  return null;
}

/// Rencana EQ immutable untuk host player. Host
/// menerapkannya lewat permukaan EQ-nya sendiri
/// (nilai sama bentuknya dengan hasil hook EQ
/// player); rencana ini tidak membawa judul, URL,
/// atau kredensial, dan toString-nya hanya id +
/// boost gabungan.
class HutatsuEqPluginPlan {
  HutatsuEqPluginPlan({
    required this.pluginId,
    required this.presetId,
    required this.target,
    required List<double> bandGainsDb,
    required this.preampDb,
    required this.normalize,
    required this.clampedBands,
    required this.preampClamped,
    required this.adult,
  }) : bandGainsDb = List.unmodifiable(bandGainsDb);

  final String pluginId;
  final String presetId;
  final HutatsuEqPluginTarget target;

  /// Gain efektif sesudah batas boost pengguna:
  /// tepat 10 band rendah ke tinggi, tidak pernah
  /// melewati batas pengguna ke arah mana pun.
  final List<double> bandGainsDb;

  /// Preamp efektif sesudah batas pengguna.
  final double preampDb;

  /// Normalisasi efektif: hanya true bila preset
  /// memintanya DAN toggle normalisasi pengguna
  /// menyala.
  final bool normalize;

  /// Jumlah band yang dipangkas batas pengguna.
  /// Dinyatakan jujur, bukan disembunyikan:
  /// kurva efektif bisa berbeda dari kurva
  /// preset dan pemilih/host bisa menampilkannya.
  final int clampedBands;

  /// True bila preamp dipangkas batas pengguna.
  final bool preampClamped;

  /// Hanya true bila item dewasa direncanakan
  /// pada preset dewasa saat toggle 18+ menyala.
  final bool adult;

  bool get wasClamped => clampedBands > 0 || preampClamped;

  double get combinedBoostDb =>
      preampDb +
      bandGainsDb.fold<double>(
        0,
        (best, gain) => math.max(best, gain),
      );

  /// Bentuk hasil hook EQ player yang sudah ada,
  /// supaya host punya satu jalur penerapan.
  HutatsuPlayerEqResult asPlayerEqResult() {
    return HutatsuPlayerEqResult(
      bandGainsDb: bandGainsDb,
      preampDb: preampDb,
    );
  }

  @override
  String toString() =>
      'HutatsuEqPluginPlan($pluginId/$presetId, '
      'boost: ${combinedBoostDb.toStringAsFixed(1)} dB, '
      'clamped: $clampedBands)';
}

class HutatsuEqPlanResult {
  const HutatsuEqPlanResult.planned(this.plan)
      : block = null;
  const HutatsuEqPlanResult.blocked(this.block)
      : plan = null;

  final HutatsuEqPluginPlan? plan;
  final HutatsuEqPlanBlock? block;
  bool get isPlanned => plan != null;
}

/// Ringkasan preset yang boleh ditampilkan
/// pemilih preset. Preset dewasa tidak pernah
/// masuk daftar saat toggle 18+ mati; preset
/// boost keras dan yang meminta normalisasi
/// ditandai supaya pemilih bisa memperingatkan
/// sebelum opt-in.
class HutatsuEqPresetSummary {
  const HutatsuEqPresetSummary({
    required this.pluginId,
    required this.presetId,
    required this.name,
    required this.target,
    required this.combinedBoostDb,
    required this.isLoudBoost,
    required this.requestsNormalize,
    required this.adult,
  });

  final String pluginId;
  final String presetId;
  final String name;
  final HutatsuEqPluginTarget target;
  final double combinedBoostDb;
  final bool isLoudBoost;
  final bool requestsNormalize;
  final bool adult;
}

class HutatsuEqPresetListResult {
  HutatsuEqPresetListResult({
    required this.block,
    required List<HutatsuEqPresetSummary> presets,
  }) : presets = List.unmodifiable(presets);

  final HutatsuEqPlanBlock? block;
  final List<HutatsuEqPresetSummary> presets;
  bool get isBlocked => block != null;
}

class HutatsuEqRegisterResult {
  const HutatsuEqRegisterResult.ok()
      : reject = null,
        gateDecision = null,
        presetReject = null;
  const HutatsuEqRegisterResult.rejected(
    this.reject, {
    this.gateDecision,
    this.presetReject,
  });

  final HutatsuEqRegisterReject? reject;

  /// Keputusan gate fondasi bila [reject] adalah
  /// [HutatsuEqRegisterReject.gateDenied].
  final HutatsuPluginGateDecision? gateDecision;

  /// Rincian preset rusak bila [reject] adalah
  /// [HutatsuEqRegisterReject.invalidPreset].
  final HutatsuEqPresetReject? presetReject;
  bool get isOk => reject == null;
}

class _Registration {
  const _Registration({
    required this.manifest,
    required this.presets,
    required this.priority,
  });

  final HutatsuPluginManifest manifest;
  final List<HutatsuEqPluginPreset> presets;
  final int priority;
}

/// Registry plugin EQ deklaratif. Urutan
/// deterministik: prioritas menaik, seri dipecah
/// id plugin lalu id preset leksikografis.
class HutatsuEqPluginRegistry {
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

  /// Daftarkan plugin EQ sesudah gate fondasi
  /// mengizinkan. Hanya manifest kind=player
  /// berkemampuan playbackProvide (kemampuan hook
  /// EQ yang sudah ada). Aksi install ditolak
  /// karena terpasang bukan berarti aktif. Gate
  /// dipanggil di sini dari [context] dan
  /// [gateRequest] yang sama, jadi hasil gate
  /// tidak bisa dipalsukan pemanggil. Preset EQ
  /// murni offline: tidak ada kemampuan network
  /// yang dibutuhkan atau diterima sebagai
  /// syarat preset ini.
  HutatsuEqRegisterResult register({
    required HutatsuPluginGateContext context,
    required HutatsuPluginGateRequest gateRequest,
    required List<HutatsuEqPluginPreset> presets,
    int priority = 0,
  }) {
    HutatsuEqRegisterResult reject(
      HutatsuEqRegisterReject reason, {
      HutatsuPluginGateDecision? gateDecision,
      HutatsuEqPresetReject? presetReject,
    }) =>
        HutatsuEqRegisterResult.rejected(
          reason,
          gateDecision: gateDecision,
          presetReject: presetReject,
        );

    final manifest = gateRequest.manifest;
    if (manifest.kind != HutatsuPluginKind.player) {
      return reject(HutatsuEqRegisterReject.notPlayerKind);
    }
    if (gateRequest.action ==
        HutatsuPluginGateAction.install) {
      return reject(
        HutatsuEqRegisterReject
            .installActionNotActivation,
      );
    }
    if (!manifest.capabilities.contains(
      HutatsuPluginCapability.playbackProvide,
    )) {
      return reject(
        HutatsuEqRegisterReject
            .missingPlaybackCapability,
      );
    }
    if (presets.isEmpty) {
      return reject(HutatsuEqRegisterReject.noPresets);
    }
    if (presets.length >
        hutatsuEqPluginMaxPresetsPerPlugin) {
      return reject(
        HutatsuEqRegisterReject.tooManyPresets,
      );
    }
    if (priority < hutatsuEqPluginMinPriority ||
        priority > hutatsuEqPluginMaxPriority) {
      return reject(HutatsuEqRegisterReject.badPriority);
    }
    final presetIds = <String>{};
    for (final preset in presets) {
      final invalid = _validatePreset(preset);
      if (invalid != null) {
        return reject(
          HutatsuEqRegisterReject.invalidPreset,
          presetReject: invalid,
        );
      }
      if (preset.pluginId != manifest.id ||
          preset.pluginVersion != manifest.version) {
        return reject(
          HutatsuEqRegisterReject
              .presetIdentityMismatch,
        );
      }
      if (preset.adult && !manifest.nsfw) {
        return reject(
          HutatsuEqRegisterReject
              .adultPresetNeedsNsfwPlugin,
        );
      }
      if (!presetIds.add(preset.presetId)) {
        return reject(
          HutatsuEqRegisterReject.duplicatePresetId,
        );
      }
    }
    if (_byId.containsKey(manifest.id)) {
      return reject(
        HutatsuEqRegisterReject.duplicatePluginId,
      );
    }
    if (_byId.length >= hutatsuEqPluginMaxPlugins) {
      return reject(HutatsuEqRegisterReject.registryFull);
    }
    final gate = hutatsuPluginGate(context, gateRequest);
    if (!gate.isAllowed) {
      return reject(
        HutatsuEqRegisterReject.gateDenied,
        gateDecision: gate.decision,
      );
    }
    _byId[manifest.id] = _Registration(
      manifest: manifest,
      presets: List.unmodifiable(presets),
      priority: priority,
    );
    return const HutatsuEqRegisterResult.ok();
  }

  List<_Registration> _ordered() {
    final list = _byId.values.toList()
      ..sort((a, b) {
        final byPriority =
            a.priority.compareTo(b.priority);
        if (byPriority != 0) return byPriority;
        return a.manifest.id.compareTo(b.manifest.id);
      });
    return list;
  }

  HutatsuEqPlanBlock? _runtimeBlock(
    HutatsuPluginGateContext context,
  ) {
    if (!context.identityLoaded) {
      return HutatsuEqPlanBlock.identityNotLoaded;
    }
    if (context.isKids) {
      return HutatsuEqPlanBlock.kidsProfile;
    }
    if (context.isIncognito) {
      return HutatsuEqPlanBlock.incognito;
    }
    return null;
  }

  /// Plugin yang boleh jalan pada konteks runtime
  /// ini: konteks dicek ulang tiap pemakaian
  /// sehingga pindah ke Kids/incognito, identitas
  /// lepas, toggle 18+ mati, versi aplikasi turun,
  /// atau persetujuan sensitif dicabut langsung
  /// mematikan plugin.
  bool _activeInContext(
    _Registration registration,
    HutatsuPluginGateContext context,
  ) {
    if (!identical(
      _byId[registration.manifest.id],
      registration,
    )) {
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
    if (manifest.nsfw && !context.adultToggle18) {
      return false;
    }
    return manifest.sensitiveCapabilities
        .every(context.approvedCapabilities.contains);
  }

  /// Daftar preset yang boleh ditawarkan pada
  /// konteks ini. Konteks terblokir menghasilkan
  /// daftar kosong; preset dewasa tersembunyi
  /// saat toggle 18+ mati.
  HutatsuEqPresetListResult listPresets(
    HutatsuPluginGateContext context,
  ) {
    final block = _runtimeBlock(context);
    if (block != null) {
      return HutatsuEqPresetListResult(
        block: block,
        presets: const [],
      );
    }
    final summaries = <HutatsuEqPresetSummary>[];
    for (final registration in _ordered()) {
      if (!_activeInContext(registration, context)) {
        continue;
      }
      final presets = [...registration.presets]
        ..sort(
          (a, b) => a.presetId.compareTo(b.presetId),
        );
      for (final preset in presets) {
        if (preset.adult && !context.adultToggle18) {
          continue;
        }
        summaries.add(
          HutatsuEqPresetSummary(
            pluginId: preset.pluginId,
            presetId: preset.presetId,
            name: preset.name,
            target: preset.target,
            combinedBoostDb: preset.combinedBoostDb,
            isLoudBoost: preset.isLoudBoost,
            requestsNormalize:
                preset.requestsNormalize,
            adult: preset.adult,
          ),
        );
      }
    }
    return HutatsuEqPresetListResult(
      block: null,
      presets: summaries,
    );
  }

  /// Buat rencana EQ immutable dari satu preset
  /// pilihan pengguna.
  ///
  /// Urutan fail-closed: konteks runtime
  /// (identitas/Kids/incognito) diperiksa pertama;
  /// preset tak dikenal atau tidak aktif ditolak;
  /// opt-in eksplisit pengguna wajib; toggle EQ
  /// pengguna wajib menyala ([userEqEnabled] dari
  /// permukaan EQ host — plugin tidak bisa
  /// menyalakan EQ melewati pengguna); item
  /// dewasa hanya pada preset dewasa saat toggle
  /// 18+ menyala; batas pengguna rusak ditolak.
  ///
  /// [userMaxGainDb] adalah batas boost pengguna
  /// (0..12 dB, kisi 0,5): gain band efektif
  /// dipangkas ke ±batas itu dan preamp efektif
  /// ke batas yang sama (dan tidak pernah di atas
  /// +6 dB hook player), sehingga plugin hanya
  /// bisa memperketat, tidak pernah melewati
  /// batas pengguna. Pemangkasan dihitung jujur
  /// di rencana. [userNormalizeEnabled] adalah
  /// toggle normalisasi pengguna
  /// (PlaybackPrefs audioNormalize): normalisasi
  /// efektif hanya bila preset memintanya DAN
  /// toggle itu menyala.
  HutatsuEqPlanResult planEq(
    HutatsuPluginGateContext context, {
    required String pluginId,
    required String presetId,
    required bool optIn,
    required bool userEqEnabled,
    required double userMaxGainDb,
    required bool userNormalizeEnabled,
    bool adultItem = false,
  }) {
    HutatsuEqPlanResult blocked(
      HutatsuEqPlanBlock block,
    ) =>
        HutatsuEqPlanResult.blocked(block);

    final block = _runtimeBlock(context);
    if (block != null) return blocked(block);
    final registration = _byId[pluginId];
    if (registration == null) {
      return blocked(HutatsuEqPlanBlock.presetNotFound);
    }
    HutatsuEqPluginPreset? preset;
    for (final candidate in registration.presets) {
      if (candidate.presetId == presetId) {
        preset = candidate;
      }
    }
    if (preset == null) {
      return blocked(HutatsuEqPlanBlock.presetNotFound);
    }
    if (!_activeInContext(registration, context) ||
        (preset.adult && !context.adultToggle18)) {
      return blocked(HutatsuEqPlanBlock.presetInactive);
    }
    if (!optIn) {
      return blocked(HutatsuEqPlanBlock.notOptedIn);
    }
    if (!userEqEnabled) {
      return blocked(HutatsuEqPlanBlock.userEqDisabled);
    }
    if (adultItem && !context.adultToggle18) {
      return blocked(
        HutatsuEqPlanBlock.adultNeedsToggle,
      );
    }
    if (adultItem && !preset.adult) {
      return blocked(
        HutatsuEqPlanBlock.adultNotInPreset,
      );
    }
    if (!_onGainGrid(userMaxGainDb) ||
        userMaxGainDb < 0 ||
        userMaxGainDb > hutatsuEqPluginMaxGainDb) {
      return blocked(
        HutatsuEqPlanBlock.invalidUserLimits,
      );
    }

    var clampedBands = 0;
    final effectiveGains = <double>[];
    for (final gain in preset.bandGainsDb) {
      final effective =
          gain.clamp(-userMaxGainDb, userMaxGainDb);
      if (effective != gain) clampedBands++;
      effectiveGains.add(effective.toDouble());
    }
    final preampCeiling = math.min(
      hutatsuEqPluginMaxPreampDb,
      userMaxGainDb,
    );
    // Batas pengguna adalah batas deviasi: preamp
    // dipangkas dua arah sama seperti band, jadi
    // preset tidak bisa menggeser volume keseluruhan
    // melewati batas yang dipilih pengguna.
    final effectivePreamp = preset.preampDb
        .clamp(-userMaxGainDb, preampCeiling)
        .toDouble();

    return HutatsuEqPlanResult.planned(
      HutatsuEqPluginPlan(
        pluginId: preset.pluginId,
        presetId: preset.presetId,
        target: preset.target,
        bandGainsDb: effectiveGains,
        preampDb: effectivePreamp,
        normalize:
            preset.requestsNormalize &&
                userNormalizeEnabled,
        clampedBands: clampedBands,
        preampClamped: effectivePreamp != preset.preampDb,
        adult: adultItem && context.adultToggle18,
      ),
    );
  }
}
