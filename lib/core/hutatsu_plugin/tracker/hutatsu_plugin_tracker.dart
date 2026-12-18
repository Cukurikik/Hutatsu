/// Lapisan plugin tracker di atas fondasi plugin
/// Hutatsu: profil sinkronisasi deklaratif per layanan
/// tracker resmi aplikasi (AniList, MyAnimeList,
/// Simkl, Trakt) dan rencana sync immutable yang
/// ditafsirkan host.
///
/// Dart murni: dokumen profil ketat, registry, dan
/// pembangun rencana sync. Ini BUKAN eksekusi kode
/// pihak ketiga dan BUKAN klien tracker: tidak ada
/// callback, hook, network, atau kode plugin yang
/// dijalankan. Token OAuth/PKCE tetap milik aplikasi
/// dan tracker resmi (skill tracker-oauth: PKCE tanpa
/// client secret di aplikasi, code_verifier per sesi
/// milik host); plugin tidak pernah melihat token,
/// code, verifier, atau kredensial apa pun — field
/// semacam itu ditolak parser, dan tidak ada field
/// untuk membawanya di tipe mana pun. Seam eksekusi
/// deklaratif entrySha256 (ronde box7, belum merge ke
/// branch ini) wajib memverifikasi byte entry profil
/// terhadap manifest sebelum dokumen ini di-parse
/// saat merge; modul ini tidak mengklaim verifikasi
/// itu sudah terhubung.
///
/// Opt-in berlapis, semuanya wajib: kemampuan
/// trackerSyncProvide sensitif disetujui eksplisit
/// terikat manifest persis di gate fondasi, profil
/// dipilih pengguna (optIn per pemakaian), dan akun
/// layanan resmi terhubung di aplikasi
/// (accountConnected adalah klaim boolean host,
/// bukan token). Tanpa satu pun, rencana tidak
/// dibuat. Item hanya berupa snapshot tanpa judul:
/// id eksternal opaque, jenis media, status enum
/// tertutup kontrak sync, progres/skor angka
/// terbatas, cap waktu opsional, flag dewasa.
/// Judul — termasuk judul dewasa — tidak punya jalan
/// masuk ke rencana, blokir, diagnostik, atau
/// toString; item dewasa hanya direncanakan bila
/// profil dewasa pada plugin NSFW dan toggle 18+
/// menyala.
library;

import 'dart:convert';

import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';
import '../hutatsu_plugin_sync.dart';

/// Batas registry dan dokumen profil. Semua
/// ditegakkan fail-closed.
const int hutatsuTrackerPluginMaxPlugins = 32;
const int hutatsuTrackerPluginMaxProfilesPerPlugin = 8;
const int hutatsuTrackerPluginMinPriority = -100;
const int hutatsuTrackerPluginMaxPriority = 100;
const int hutatsuTrackerPluginProfileMaxBytes = 64 * 1024;
const int hutatsuTrackerPluginProfileSchemaVersion = 1;
const int hutatsuTrackerPluginMaxNameLength = 80;
const int hutatsuTrackerPluginMaxRepeatCount = 1000;

/// Layanan tracker resmi aplikasi. Enum tertutup:
/// plugin tidak bisa menunjuk endpoint/layanan bebas;
/// host yang memegang akun dan token layanan ini.
enum HutatsuTrackerPluginService {
  anilist,
  myAnimeList,
  simkl,
  trakt,
}

/// Arah sync deklaratif satu profil.
enum HutatsuTrackerPluginDirection {
  pushOnly,
  pullOnly,
  bidirectional,
}

/// Field yang boleh menyeberang, allowlist tertutup.
/// Tidak ada judul, catatan, ulasan, tag, atau teks
/// bebas apa pun di enum ini.
enum HutatsuTrackerPluginField {
  status,
  progress,
  scorePercent,
  repeatCount,
  startedAt,
  finishedAt,
}

/// Kebijakan konflik dua arah. askUser adalah
/// bawaan jujur: perbedaan dua sisi tidak pernah
/// ditimpa diam-diam. preferNewer/preferHigherProgress
/// yang tidak bisa diputuskan dari data (cap waktu
/// hilang/seri, progres seri) jatuh ke konflik yang
/// butuh pengguna, bukan tebakan.
enum HutatsuTrackerPluginConflictPolicy {
  askUser,
  preferLocal,
  preferRemote,
  preferNewer,
  preferHigherProgress,
}

/// Jenis media yang sah per layanan, mengikuti
/// permukaan tracker aplikasi: AniList anime/manga
/// (novel di daftar manga), MyAnimeList anime/manga
/// (novel di daftar manga), Simkl anime/film, Trakt
/// film (TV tidak ada di kosakata media plugin).
const Map<HutatsuTrackerPluginService,
    Set<HutatsuPluginSyncMediaKind>>
    hutatsuTrackerPluginServiceMediaKinds = {
  HutatsuTrackerPluginService.anilist: {
    HutatsuPluginSyncMediaKind.anime,
    HutatsuPluginSyncMediaKind.manga,
    HutatsuPluginSyncMediaKind.novel,
  },
  HutatsuTrackerPluginService.myAnimeList: {
    HutatsuPluginSyncMediaKind.anime,
    HutatsuPluginSyncMediaKind.manga,
    HutatsuPluginSyncMediaKind.novel,
  },
  HutatsuTrackerPluginService.simkl: {
    HutatsuPluginSyncMediaKind.anime,
    HutatsuPluginSyncMediaKind.movie,
  },
  HutatsuTrackerPluginService.trakt: {
    HutatsuPluginSyncMediaKind.movie,
  },
};

/// Alasan dokumen profil ditolak parser.
enum HutatsuTrackerProfileReject {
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
  badProfileId,
  badName,
  badService,
  badDirection,
  badFields,
  badMediaKinds,
  mediaKindNotForService,
  badConflictPolicy,
  conflictPolicyNeedsBidirectional,
  badAdult,
}

/// Alasan pendaftaran ditolak (fail-closed).
enum HutatsuTrackerRegisterReject {
  gateDenied,
  notSyncKind,
  installActionNotActivation,
  missingTrackerCapability,
  noProfiles,
  tooManyProfiles,
  invalidProfile,
  profileIdentityMismatch,
  adultProfileNeedsNsfwPlugin,
  duplicateProfileId,
  duplicateService,
  duplicatePluginId,
  registryFull,
  badPriority,
}

/// Alasan rencana sync tidak dibuat. Tidak pernah
/// memuat judul, id eksternal, atau isi snapshot.
enum HutatsuTrackerPlanBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  profileNotFound,
  profileInactive,
  notOptedIn,
  accountNotConnected,
  invalidSnapshot,
  mediaKindNotInProfile,
  adultNeedsToggle,
  adultNotInProfile,
}

/// Aksi rencana sync immutable hasil host.
enum HutatsuTrackerPlanAction {
  push,
  pull,
  noChange,
  conflictNeedsUser,
  skipDirection,
}

/// Satu profil tracker deklaratif terikat identitas
/// plugin (id + versi manifest persis).
class HutatsuTrackerPluginProfile {
  HutatsuTrackerPluginProfile({
    required this.pluginId,
    required this.pluginVersion,
    required this.profileId,
    required this.name,
    required this.service,
    required this.direction,
    required List<HutatsuTrackerPluginField> fields,
    required List<HutatsuPluginSyncMediaKind> mediaKinds,
    this.conflictPolicy =
        HutatsuTrackerPluginConflictPolicy.askUser,
    this.adult = false,
  })  : fields = List.unmodifiable(fields),
        mediaKinds = List.unmodifiable(mediaKinds);

  final String pluginId;
  final String pluginVersion;
  final String profileId;
  final String name;
  final HutatsuTrackerPluginService service;
  final HutatsuTrackerPluginDirection direction;

  /// Allowlist field yang boleh menyeberang.
  final List<HutatsuTrackerPluginField> fields;
  final List<HutatsuPluginSyncMediaKind> mediaKinds;
  final HutatsuTrackerPluginConflictPolicy conflictPolicy;

  /// Profil dewasa: hanya sah pada plugin NSFW dan
  /// hanya aktif saat toggle 18+ menyala.
  final bool adult;
}

class HutatsuTrackerProfileResult {
  const HutatsuTrackerProfileResult.ok(this.profile)
      : reject = null;
  const HutatsuTrackerProfileResult.rejected(this.reject)
      : profile = null;

  final HutatsuTrackerPluginProfile? profile;
  final HutatsuTrackerProfileReject? reject;
  bool get isOk => profile != null;
}

const Set<String> _profileFields = {
  'schemaVersion',
  'pluginId',
  'pluginVersion',
  'profileId',
  'name',
  'service',
  'direction',
  'fields',
  'mediaKinds',
  'conflictPolicy',
  'adult',
};

const Set<String> _profileRequiredFields = {
  'schemaVersion',
  'pluginId',
  'pluginVersion',
  'profileId',
  'name',
  'service',
  'direction',
  'fields',
  'mediaKinds',
};

final RegExp _profileIdPattern =
    RegExp(r'^[a-z][a-z0-9]*(-[a-z0-9]+)*$');

/// Parse dokumen profil ketat dari byte entry.
/// Field tak dikenal, kunci duplikat (termasuk
/// bersarang), field kredensial, dan tipe longgar
/// (double/bool untuk int) ditolak fail-closed.
HutatsuTrackerProfileResult hutatsuTrackerPluginParseProfile(
  List<int> bytes,
) {
  HutatsuTrackerProfileResult reject(
    HutatsuTrackerProfileReject reason,
  ) =>
      HutatsuTrackerProfileResult.rejected(reason);

  if (bytes.length > hutatsuTrackerPluginProfileMaxBytes) {
    return reject(HutatsuTrackerProfileReject.tooLarge);
  }
  for (final byte in bytes) {
    if (byte < 0 || byte > 255) {
      return reject(HutatsuTrackerProfileReject.invalidBytes);
    }
  }
  final String raw;
  try {
    raw = utf8.decode(bytes);
  } on FormatException {
    return reject(HutatsuTrackerProfileReject.invalidBytes);
  }
  final scan = hutatsuPluginScanJsonKeys(raw);
  if (scan == HutatsuPluginJsonKeyScan.duplicate) {
    return reject(HutatsuTrackerProfileReject.duplicateKey);
  }
  if (scan != HutatsuPluginJsonKeyScan.ok) {
    return reject(HutatsuTrackerProfileReject.notJsonObject);
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return reject(HutatsuTrackerProfileReject.notJsonObject);
  }
  if (decoded is! Map<String, dynamic>) {
    return reject(HutatsuTrackerProfileReject.notJsonObject);
  }
  if (hutatsuPluginHasCredentialField(decoded)) {
    return reject(HutatsuTrackerProfileReject.credentialField);
  }
  for (final key in decoded.keys) {
    if (!_profileFields.contains(key)) {
      return reject(HutatsuTrackerProfileReject.unknownField);
    }
  }
  for (final field in _profileRequiredFields) {
    if (!decoded.containsKey(field)) {
      return reject(HutatsuTrackerProfileReject.missingField);
    }
  }
  final schemaVersion = decoded['schemaVersion'];
  if (schemaVersion is! int ||
      schemaVersion !=
          hutatsuTrackerPluginProfileSchemaVersion) {
    return reject(HutatsuTrackerProfileReject.badSchemaVersion);
  }
  final pluginId = decoded['pluginId'];
  if (pluginId is! String || !hutatsuPluginIsValidId(pluginId)) {
    return reject(HutatsuTrackerProfileReject.badPluginId);
  }
  final pluginVersion = decoded['pluginVersion'];
  if (pluginVersion is! String ||
      !hutatsuPluginIsSemver(pluginVersion)) {
    return reject(HutatsuTrackerProfileReject.badPluginVersion);
  }
  final profileId = decoded['profileId'];
  if (profileId is! String || !_validProfileId(profileId)) {
    return reject(HutatsuTrackerProfileReject.badProfileId);
  }
  final name = decoded['name'];
  if (name is! String ||
      !hutatsuPluginIsValidText(
        name,
        hutatsuTrackerPluginMaxNameLength,
      )) {
    return reject(HutatsuTrackerProfileReject.badName);
  }
  final service = _parseEnum(
    decoded['service'],
    HutatsuTrackerPluginService.values,
  );
  if (service.invalid || service.value == null) {
    return reject(HutatsuTrackerProfileReject.badService);
  }
  final direction = _parseEnum(
    decoded['direction'],
    HutatsuTrackerPluginDirection.values,
  );
  if (direction.invalid || direction.value == null) {
    return reject(HutatsuTrackerProfileReject.badDirection);
  }
  final fields = _parseEnumList(
    decoded['fields'],
    HutatsuTrackerPluginField.values,
  );
  if (fields == null) {
    return reject(HutatsuTrackerProfileReject.badFields);
  }
  final mediaKinds = _parseEnumList(
    decoded['mediaKinds'],
    HutatsuPluginSyncMediaKind.values,
  );
  if (mediaKinds == null) {
    return reject(HutatsuTrackerProfileReject.badMediaKinds);
  }
  final conflictPolicy = _parseEnum(
    decoded['conflictPolicy'],
    HutatsuTrackerPluginConflictPolicy.values,
  );
  if (conflictPolicy.invalid) {
    return reject(HutatsuTrackerProfileReject.badConflictPolicy);
  }
  final adultRaw = decoded['adult'];
  if (adultRaw != null && adultRaw is! bool) {
    return reject(HutatsuTrackerProfileReject.badAdult);
  }

  final profile = HutatsuTrackerPluginProfile(
    pluginId: pluginId,
    pluginVersion: pluginVersion,
    profileId: profileId,
    name: name,
    service: service.value!,
    direction: direction.value!,
    fields: fields,
    mediaKinds: mediaKinds,
    conflictPolicy: conflictPolicy.value ??
        HutatsuTrackerPluginConflictPolicy.askUser,
    adult: adultRaw == true,
  );
  final invalid = _validateProfile(profile);
  if (invalid != null) return reject(invalid);
  return HutatsuTrackerProfileResult.ok(profile);
}

bool _validProfileId(String profileId) =>
    profileId.length >= 3 &&
    profileId.length <= 64 &&
    _profileIdPattern.hasMatch(profileId);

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

/// Validasi nilai profil utuh; dipakai parser dan
/// registry supaya profil yang dibangun manual
/// melewati parser tetap diperiksa sama ketatnya.
HutatsuTrackerProfileReject? _validateProfile(
  HutatsuTrackerPluginProfile profile,
) {
  if (!hutatsuPluginIsValidId(profile.pluginId)) {
    return HutatsuTrackerProfileReject.badPluginId;
  }
  if (!hutatsuPluginIsSemver(profile.pluginVersion)) {
    return HutatsuTrackerProfileReject.badPluginVersion;
  }
  if (!_validProfileId(profile.profileId)) {
    return HutatsuTrackerProfileReject.badProfileId;
  }
  if (!hutatsuPluginIsValidText(
        profile.name,
        hutatsuTrackerPluginMaxNameLength,
      ) ||
      hutatsuPluginClaimsHutatsuOfficial(profile.name)) {
    return HutatsuTrackerProfileReject.badName;
  }
  if (profile.fields.isEmpty ||
      profile.fields.length >
          HutatsuTrackerPluginField.values.length ||
      profile.fields.toSet().length != profile.fields.length) {
    return HutatsuTrackerProfileReject.badFields;
  }
  // Profil tanpa status dan tanpa progres tidak
  // menyinkronkan inti tracker apa pun: ditolak,
  // bukan didaftarkan sebagai profil kosong.
  if (!profile.fields.contains(HutatsuTrackerPluginField.status) &&
      !profile.fields
          .contains(HutatsuTrackerPluginField.progress)) {
    return HutatsuTrackerProfileReject.badFields;
  }
  if (profile.mediaKinds.isEmpty ||
      profile.mediaKinds.length >
          HutatsuPluginSyncMediaKind.values.length ||
      profile.mediaKinds.toSet().length !=
          profile.mediaKinds.length) {
    return HutatsuTrackerProfileReject.badMediaKinds;
  }
  final allowedKinds =
      hutatsuTrackerPluginServiceMediaKinds[profile.service]!;
  for (final kind in profile.mediaKinds) {
    if (!allowedKinds.contains(kind)) {
      return HutatsuTrackerProfileReject.mediaKindNotForService;
    }
  }
  if (profile.direction !=
          HutatsuTrackerPluginDirection.bidirectional &&
      profile.conflictPolicy !=
          HutatsuTrackerPluginConflictPolicy.askUser) {
    return HutatsuTrackerProfileReject
        .conflictPolicyNeedsBidirectional;
  }
  return null;
}

/// Snapshot satu item tracker tanpa judul. Host
/// membangunnya dari data lokal/remote yang sudah
/// disetujui; kelas ini sengaja tidak menimpa
/// toString dengan id eksternal.
class HutatsuTrackerPluginItemSnapshot {
  const HutatsuTrackerPluginItemSnapshot({
    required this.externalId,
    required this.mediaKind,
    required this.status,
    required this.progress,
    this.scorePercent,
    this.repeatCount,
    this.startedAtEpochSeconds,
    this.finishedAtEpochSeconds,
    this.updatedAtEpochSeconds,
    this.adult = false,
  });

  /// Id eksternal opaque layanan resmi; bukan URL,
  /// bukan judul.
  final String externalId;
  final HutatsuPluginSyncMediaKind mediaKind;
  final HutatsuPluginSyncTrackerStatus status;
  final int progress;
  final int? scorePercent;
  final int? repeatCount;
  final int? startedAtEpochSeconds;
  final int? finishedAtEpochSeconds;
  final int? updatedAtEpochSeconds;

  /// Item dewasa: hanya direncanakan pada profil
  /// dewasa plugin NSFW saat toggle 18+ menyala.
  final bool adult;

  @override
  String toString() =>
      'HutatsuTrackerPluginItemSnapshot(${mediaKind.name}, '
      '${status.name}, adult: $adult)';
}

final RegExp _externalIdPattern =
    RegExp(r'^[A-Za-z0-9][A-Za-z0-9._~:-]{0,63}$');

bool _validSnapshot(HutatsuTrackerPluginItemSnapshot snapshot) {
  final id = snapshot.externalId;
  if (id.isEmpty ||
      id.length > hutatsuPluginSyncMaxExternalIdLength ||
      !_externalIdPattern.hasMatch(id) ||
      id.contains('..') ||
      id.endsWith('.')) {
    return false;
  }
  if (snapshot.progress < 0 ||
      snapshot.progress > hutatsuPluginSyncMaxProgress) {
    return false;
  }
  final score = snapshot.scorePercent;
  if (score != null &&
      (score < 0 || score > hutatsuPluginSyncMaxScorePercent)) {
    return false;
  }
  final repeat = snapshot.repeatCount;
  if (repeat != null &&
      (repeat < 0 || repeat > hutatsuTrackerPluginMaxRepeatCount)) {
    return false;
  }
  for (final epoch in [
    snapshot.startedAtEpochSeconds,
    snapshot.finishedAtEpochSeconds,
    snapshot.updatedAtEpochSeconds,
  ]) {
    if (epoch != null &&
        (epoch < 0 ||
            epoch > hutatsuPluginSyncMaxUpdatedAtEpochSeconds)) {
      return false;
    }
  }
  final started = snapshot.startedAtEpochSeconds;
  final finished = snapshot.finishedAtEpochSeconds;
  if (started != null && finished != null && finished < started) {
    return false;
  }
  return true;
}

Object? _fieldValue(
  HutatsuTrackerPluginItemSnapshot snapshot,
  HutatsuTrackerPluginField field,
) =>
    switch (field) {
      HutatsuTrackerPluginField.status => snapshot.status,
      HutatsuTrackerPluginField.progress => snapshot.progress,
      HutatsuTrackerPluginField.scorePercent =>
        snapshot.scorePercent,
      HutatsuTrackerPluginField.repeatCount =>
        snapshot.repeatCount,
      HutatsuTrackerPluginField.startedAt =>
        snapshot.startedAtEpochSeconds,
      HutatsuTrackerPluginField.finishedAt =>
        snapshot.finishedAtEpochSeconds,
    };

/// Rencana sync immutable untuk host tracker resmi.
/// [fields] adalah field allowlist yang berbeda dan
/// boleh menyeberang pada [action]; host tetap wajib
/// memakai token aplikasinya sendiri dan tidak
/// mencatat judul item dewasa ke log rencana ini.
class HutatsuTrackerPluginSyncPlan {
  HutatsuTrackerPluginSyncPlan({
    required this.pluginId,
    required this.profileId,
    required this.service,
    required this.direction,
    required this.action,
    required this.externalId,
    required this.mediaKind,
    required List<HutatsuTrackerPluginField> fields,
    required this.adult,
  }) : fields = List.unmodifiable(fields);

  final String pluginId;
  final String profileId;
  final HutatsuTrackerPluginService service;
  final HutatsuTrackerPluginDirection direction;
  final HutatsuTrackerPlanAction action;
  final String externalId;
  final HutatsuPluginSyncMediaKind mediaKind;
  final List<HutatsuTrackerPluginField> fields;

  /// Hanya true bila item dewasa direncanakan pada
  /// profil dewasa saat toggle 18+ menyala.
  final bool adult;

  @override
  String toString() =>
      'HutatsuTrackerPluginSyncPlan($pluginId/$profileId, '
      '${service.name}, ${action.name}, '
      'fields: ${fields.map((f) => f.name).join(',')})';
}

class HutatsuTrackerPlanResult {
  const HutatsuTrackerPlanResult.planned(this.plan)
      : block = null;
  const HutatsuTrackerPlanResult.blocked(this.block)
      : plan = null;

  final HutatsuTrackerPluginSyncPlan? plan;
  final HutatsuTrackerPlanBlock? block;
  bool get isPlanned => plan != null;
}

/// Ringkasan profil yang boleh ditampilkan pemilih
/// profil. Profil dewasa tidak pernah masuk daftar
/// saat toggle 18+ mati.
class HutatsuTrackerProfileSummary {
  const HutatsuTrackerProfileSummary({
    required this.pluginId,
    required this.profileId,
    required this.name,
    required this.service,
    required this.direction,
    required this.adult,
  });

  final String pluginId;
  final String profileId;
  final String name;
  final HutatsuTrackerPluginService service;
  final HutatsuTrackerPluginDirection direction;
  final bool adult;
}

class HutatsuTrackerProfileListResult {
  HutatsuTrackerProfileListResult({
    required this.block,
    required List<HutatsuTrackerProfileSummary> profiles,
  }) : profiles = List.unmodifiable(profiles);

  final HutatsuTrackerPlanBlock? block;
  final List<HutatsuTrackerProfileSummary> profiles;
  bool get isBlocked => block != null;
}

class HutatsuTrackerRegisterResult {
  const HutatsuTrackerRegisterResult.ok()
      : reject = null,
        gateDecision = null,
        profileReject = null;
  const HutatsuTrackerRegisterResult.rejected(
    this.reject, {
    this.gateDecision,
    this.profileReject,
  });

  final HutatsuTrackerRegisterReject? reject;

  /// Keputusan gate fondasi bila [reject] adalah
  /// [HutatsuTrackerRegisterReject.gateDenied].
  final HutatsuPluginGateDecision? gateDecision;

  /// Rincian profil rusak bila [reject] adalah
  /// [HutatsuTrackerRegisterReject.invalidProfile].
  final HutatsuTrackerProfileReject? profileReject;
  bool get isOk => reject == null;
}

class _Registration {
  const _Registration({
    required this.manifest,
    required this.profiles,
    required this.priority,
  });

  final HutatsuPluginManifest manifest;
  final List<HutatsuTrackerPluginProfile> profiles;
  final int priority;
}

/// Registry plugin tracker deklaratif. Urutan
/// deterministik: prioritas menaik, seri dipecah id
/// plugin lalu id profil leksikografis.
class HutatsuTrackerPluginRegistry {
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

  /// Daftarkan plugin tracker sesudah gate fondasi
  /// mengizinkan. Hanya manifest kind=sync
  /// berkemampuan trackerSyncProvide (sensitif:
  /// wajib persetujuan eksplisit terikat manifest
  /// persis di gate); aksi install ditolak karena
  /// terpasang bukan berarti aktif. Gate dipanggil
  /// di sini dari [context] dan [gateRequest] yang
  /// sama, jadi hasil gate tidak bisa dipalsukan
  /// pemanggil.
  HutatsuTrackerRegisterResult register({
    required HutatsuPluginGateContext context,
    required HutatsuPluginGateRequest gateRequest,
    required List<HutatsuTrackerPluginProfile> profiles,
    int priority = 0,
  }) {
    HutatsuTrackerRegisterResult reject(
      HutatsuTrackerRegisterReject reason, {
      HutatsuPluginGateDecision? gateDecision,
      HutatsuTrackerProfileReject? profileReject,
    }) =>
        HutatsuTrackerRegisterResult.rejected(
          reason,
          gateDecision: gateDecision,
          profileReject: profileReject,
        );

    final manifest = gateRequest.manifest;
    if (manifest.kind != HutatsuPluginKind.sync) {
      return reject(HutatsuTrackerRegisterReject.notSyncKind);
    }
    if (gateRequest.action == HutatsuPluginGateAction.install) {
      return reject(
        HutatsuTrackerRegisterReject.installActionNotActivation,
      );
    }
    if (!manifest.capabilities
        .contains(HutatsuPluginCapability.trackerSyncProvide)) {
      return reject(
        HutatsuTrackerRegisterReject.missingTrackerCapability,
      );
    }
    if (profiles.isEmpty) {
      return reject(HutatsuTrackerRegisterReject.noProfiles);
    }
    if (profiles.length >
        hutatsuTrackerPluginMaxProfilesPerPlugin) {
      return reject(HutatsuTrackerRegisterReject.tooManyProfiles);
    }
    if (priority < hutatsuTrackerPluginMinPriority ||
        priority > hutatsuTrackerPluginMaxPriority) {
      return reject(HutatsuTrackerRegisterReject.badPriority);
    }
    final profileIds = <String>{};
    final services = <HutatsuTrackerPluginService>{};
    for (final profile in profiles) {
      final invalid = _validateProfile(profile);
      if (invalid != null) {
        return reject(
          HutatsuTrackerRegisterReject.invalidProfile,
          profileReject: invalid,
        );
      }
      if (profile.pluginId != manifest.id ||
          profile.pluginVersion != manifest.version) {
        return reject(
          HutatsuTrackerRegisterReject.profileIdentityMismatch,
        );
      }
      if (profile.adult && !manifest.nsfw) {
        return reject(
          HutatsuTrackerRegisterReject
              .adultProfileNeedsNsfwPlugin,
        );
      }
      if (!profileIds.add(profile.profileId)) {
        return reject(
          HutatsuTrackerRegisterReject.duplicateProfileId,
        );
      }
      // Satu layanan satu profil per plugin: opt-in
      // pengguna tidak boleh ambigu antar profil.
      if (!services.add(profile.service)) {
        return reject(
          HutatsuTrackerRegisterReject.duplicateService,
        );
      }
    }
    if (_byId.containsKey(manifest.id)) {
      return reject(HutatsuTrackerRegisterReject.duplicatePluginId);
    }
    if (_byId.length >= hutatsuTrackerPluginMaxPlugins) {
      return reject(HutatsuTrackerRegisterReject.registryFull);
    }
    final gate = hutatsuPluginGate(context, gateRequest);
    if (!gate.isAllowed) {
      return reject(
        HutatsuTrackerRegisterReject.gateDenied,
        gateDecision: gate.decision,
      );
    }
    _byId[manifest.id] = _Registration(
      manifest: manifest,
      profiles: List.unmodifiable(profiles),
      priority: priority,
    );
    return const HutatsuTrackerRegisterResult.ok();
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

  HutatsuTrackerPlanBlock? _runtimeBlock(
    HutatsuPluginGateContext context,
  ) {
    if (!context.identityLoaded) {
      return HutatsuTrackerPlanBlock.identityNotLoaded;
    }
    if (context.isKids) {
      return HutatsuTrackerPlanBlock.kidsProfile;
    }
    if (context.isIncognito) {
      return HutatsuTrackerPlanBlock.incognito;
    }
    return null;
  }

  /// Plugin yang boleh jalan pada konteks runtime
  /// ini: konteks dicek ulang tiap pemakaian
  /// sehingga pindah ke Kids/incognito, identitas
  /// lepas, toggle 18+ mati, atau persetujuan
  /// sensitif dicabut langsung mematikan plugin.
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

  /// Daftar profil yang boleh ditawarkan pada
  /// konteks ini. Konteks terblokir menghasilkan
  /// daftar kosong; profil dewasa tersembunyi saat
  /// toggle 18+ mati.
  HutatsuTrackerProfileListResult listProfiles(
    HutatsuPluginGateContext context,
  ) {
    final block = _runtimeBlock(context);
    if (block != null) {
      return HutatsuTrackerProfileListResult(
        block: block,
        profiles: const [],
      );
    }
    final summaries = <HutatsuTrackerProfileSummary>[];
    for (final registration in _ordered()) {
      if (!_activeInContext(registration, context)) continue;
      final profiles = [...registration.profiles]
        ..sort((a, b) => a.profileId.compareTo(b.profileId));
      for (final profile in profiles) {
        if (profile.adult && !context.adultToggle18) continue;
        summaries.add(
          HutatsuTrackerProfileSummary(
            pluginId: profile.pluginId,
            profileId: profile.profileId,
            name: profile.name,
            service: profile.service,
            direction: profile.direction,
            adult: profile.adult,
          ),
        );
      }
    }
    return HutatsuTrackerProfileListResult(
      block: null,
      profiles: summaries,
    );
  }

  /// Buat rencana sync satu item dari snapshot lokal
  /// dan/atau remote.
  ///
  /// Urutan fail-closed: konteks runtime (identitas/
  /// Kids/incognito) diperiksa sebelum snapshot
  /// disentuh; plugin/profil tak dikenal atau tidak
  /// aktif ditolak; opt-in eksplisit pengguna dan
  /// akun layanan resmi terhubung wajib sebelum isi
  /// snapshot dibaca; baru sesudah itu snapshot
  /// divalidasi, jenis media dan gate dewasa
  /// diperiksa, dan perbedaan field allowlist
  /// dihitung. Judul tidak pernah ada di sini.
  HutatsuTrackerPlanResult planSync(
    HutatsuPluginGateContext context, {
    required String pluginId,
    required String profileId,
    required bool optIn,
    required bool accountConnected,
    HutatsuTrackerPluginItemSnapshot? local,
    HutatsuTrackerPluginItemSnapshot? remote,
  }) {
    HutatsuTrackerPlanResult blocked(
      HutatsuTrackerPlanBlock block,
    ) =>
        HutatsuTrackerPlanResult.blocked(block);

    final block = _runtimeBlock(context);
    if (block != null) return blocked(block);
    final registration = _byId[pluginId];
    if (registration == null) {
      return blocked(HutatsuTrackerPlanBlock.profileNotFound);
    }
    HutatsuTrackerPluginProfile? profile;
    for (final candidate in registration.profiles) {
      if (candidate.profileId == profileId) profile = candidate;
    }
    if (profile == null) {
      return blocked(HutatsuTrackerPlanBlock.profileNotFound);
    }
    if (!_activeInContext(registration, context) ||
        (profile.adult && !context.adultToggle18)) {
      return blocked(HutatsuTrackerPlanBlock.profileInactive);
    }
    if (!optIn) {
      return blocked(HutatsuTrackerPlanBlock.notOptedIn);
    }
    if (!accountConnected) {
      return blocked(HutatsuTrackerPlanBlock.accountNotConnected);
    }
    if (local == null && remote == null) {
      return blocked(HutatsuTrackerPlanBlock.invalidSnapshot);
    }
    for (final snapshot in [local, remote]) {
      if (snapshot != null && !_validSnapshot(snapshot)) {
        return blocked(HutatsuTrackerPlanBlock.invalidSnapshot);
      }
    }
    if (local != null &&
        remote != null &&
        (local.externalId != remote.externalId ||
            local.mediaKind != remote.mediaKind)) {
      return blocked(HutatsuTrackerPlanBlock.invalidSnapshot);
    }
    final present = local ?? remote!;
    if (!profile.mediaKinds.contains(present.mediaKind)) {
      return blocked(
        HutatsuTrackerPlanBlock.mediaKindNotInProfile,
      );
    }
    final adultItem =
        (local?.adult ?? false) || (remote?.adult ?? false);
    if (adultItem && !context.adultToggle18) {
      return blocked(HutatsuTrackerPlanBlock.adultNeedsToggle);
    }
    if (adultItem && !profile.adult) {
      return blocked(HutatsuTrackerPlanBlock.adultNotInProfile);
    }

    // Sisi hilang (buat baru): hanya field bernilai
    // nyata di sisi yang ada yang boleh menyeberang;
    // field null tidak direncanakan supaya host tidak
    // menafsirkannya sebagai penghapusan di layanan.
    final differing = <HutatsuTrackerPluginField>[
      for (final field in HutatsuTrackerPluginField.values)
        if (profile.fields.contains(field) &&
            ((local == null || remote == null)
                ? _fieldValue(present, field) != null
                : _fieldValue(local, field) !=
                    _fieldValue(remote, field)))
          field,
    ];

    HutatsuTrackerPlanResult planned(
      HutatsuTrackerPlanAction action,
      List<HutatsuTrackerPluginField> fields,
    ) =>
        HutatsuTrackerPlanResult.planned(
          HutatsuTrackerPluginSyncPlan(
            pluginId: profile!.pluginId,
            profileId: profile.profileId,
            service: profile.service,
            direction: profile.direction,
            action: action,
            externalId: present.externalId,
            mediaKind: present.mediaKind,
            fields: fields,
            adult: adultItem && context.adultToggle18,
          ),
        );

    if (local != null && remote != null && differing.isEmpty) {
      return planned(HutatsuTrackerPlanAction.noChange, const []);
    }
    switch (profile.direction) {
      case HutatsuTrackerPluginDirection.pushOnly:
        if (local == null) {
          return planned(
            HutatsuTrackerPlanAction.skipDirection,
            const [],
          );
        }
        return planned(HutatsuTrackerPlanAction.push, differing);
      case HutatsuTrackerPluginDirection.pullOnly:
        if (remote == null) {
          return planned(
            HutatsuTrackerPlanAction.skipDirection,
            const [],
          );
        }
        return planned(HutatsuTrackerPlanAction.pull, differing);
      case HutatsuTrackerPluginDirection.bidirectional:
        if (remote == null) {
          return planned(HutatsuTrackerPlanAction.push, differing);
        }
        if (local == null) {
          return planned(HutatsuTrackerPlanAction.pull, differing);
        }
        switch (profile.conflictPolicy) {
          case HutatsuTrackerPluginConflictPolicy.askUser:
            return planned(
              HutatsuTrackerPlanAction.conflictNeedsUser,
              differing,
            );
          case HutatsuTrackerPluginConflictPolicy.preferLocal:
            return planned(
              HutatsuTrackerPlanAction.push,
              differing,
            );
          case HutatsuTrackerPluginConflictPolicy.preferRemote:
            return planned(
              HutatsuTrackerPlanAction.pull,
              differing,
            );
          case HutatsuTrackerPluginConflictPolicy.preferNewer:
            final localAt = local.updatedAtEpochSeconds;
            final remoteAt = remote.updatedAtEpochSeconds;
            if (localAt == null ||
                remoteAt == null ||
                localAt == remoteAt) {
              return planned(
                HutatsuTrackerPlanAction.conflictNeedsUser,
                differing,
              );
            }
            return planned(
              localAt > remoteAt
                  ? HutatsuTrackerPlanAction.push
                  : HutatsuTrackerPlanAction.pull,
              differing,
            );
          case HutatsuTrackerPluginConflictPolicy
                .preferHigherProgress:
            if (!profile.fields
                    .contains(HutatsuTrackerPluginField.progress) ||
                local.progress == remote.progress) {
              return planned(
                HutatsuTrackerPlanAction.conflictNeedsUser,
                differing,
              );
            }
            return planned(
              local.progress > remote.progress
                  ? HutatsuTrackerPlanAction.push
                  : HutatsuTrackerPlanAction.pull,
              differing,
            );
        }
    }
  }
}
