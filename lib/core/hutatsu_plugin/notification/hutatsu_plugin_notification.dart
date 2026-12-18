/// Plugin notifikasi Hutatsu: rencana notifikasi
/// deklaratif immutable (pemicu rilis, jam tenang, cap
/// frekuensi).
///
/// Lapisan fondasi Dart murni, pola sama unduhan/
/// sideload/update: install manager + seam UI (box5)
/// dan seam eksekusi deklaratif `entrySha256` wajib di
/// manifest (box7) belum merge ke branch ini, jadi
/// modul ini dibangun di atas gate fondasi yang sudah
/// ada dan mewajibkan pin `entrySha256` eksplisit
/// sebagai parameter terikat persetujuan. Saat merge,
/// pin wajib dicocokkan dengan `entrySha256` manifest
/// box7 dan hasil prepare wajib melewati seam eksekusi
/// fase install+load sebelum aktivasi; modul ini tidak
/// menjalankan kode apa pun dan tidak mengklaimnya.
///
/// Model keamanan:
/// - Plugin kind `notification` hanya menyatakan
///   kebijakan berupa enum/angka/bool tertutup di entry
///   deklaratif: pemicu allowlist (rilis episode/
///   chapter saja), jendela jam tenang, cap frekuensi
///   harian/per judul, interval minimum, umur event
///   maksimum, visibilitas judul, dan pengelompokan.
///   Tidak ada teks bebas, judul, URL, path,
///   kredensial, token, atau profil di dokumen
///   kebijakan maupun di tipe planner, sehingga plugin
///   tidak bisa memintanya lewat kontrak.
/// - Tanpa network dan tanpa kode pihak ketiga: kind
///   ini tidak boleh meminta `networkFetch`,
///   `ownStorage`, atau `notificationShow` (lihat
///   allowedKinds di manifest) — plugin tidak
///   menampilkan notifikasi sendiri, host yang
///   menampilkan sesudah planner menyetujui. Runtime
///   entry wajib persis `declarative`.
/// - Judul dewasa tidak bocor: tipe event/delivery
///   tidak membawa judul sama sekali (hanya id buram
///   host), event dewasa selalu presentasi generik
///   walau kebijakan mengizinkan judul, dan event
///   dewasa ditolak planner bila toggle 18+ profil
///   mati. Manifest NSFW juga hanya lolos gate bila
///   toggle 18+ menyala.
/// - Opt-in per profil: fase load prepare mewajibkan
///   `enabledForProfile` dan planner mewajibkan
///   `optedInForProfile` (keduanya default false,
///   fail-closed). Kids/incognito/identitas belum
///   termuat fail-closed di prepare dan planner,
///   diperiksa sebelum entry di-parse / event
///   diungkap. Hash entry terhadap pin diperiksa
///   sebelum entry ditafsirkan.
/// - Kebijakan plugin hanya bisa MEMPERKETAT batas
///   pengguna: cap harian efektif adalah minimum,
///   interval minimum efektif adalah maksimum, dan
///   jam tenang efektif adalah gabungan jendela
///   kebijakan dan pengguna.
library;

import 'dart:convert';

import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';

const int hutatsuNotificationPolicySchemaVersion = 1;

/// Batas dokumen entry kebijakan: kebijakan hanya
/// enum/angka/bool, jadi jauh di bawah batas entry
/// seam eksekusi.
const int hutatsuNotificationPolicyEntryMaxBytes = 64 * 1024;

const int hutatsuNotificationMaxPerDayCap = 24;
const int hutatsuNotificationMaxIntervalMinutes = 1440;
const int hutatsuNotificationMaxEventAgeHoursCap = 168;
const int hutatsuNotificationMaxBatchItemsCap = 50;
const int hutatsuNotificationMaxEventsPerPlan = 500;
const int hutatsuNotificationMinutesPerDay = 1440;

/// Pemicu allowlist tertutup: hanya rilis episode dan
/// rilis chapter. Tidak ada pemicu bebas/URL/jadwal
/// arbitrer yang bisa dinyatakan plugin.
enum HutatsuNotificationTrigger {
  episodeRelease,
  chapterRelease,
}

HutatsuNotificationTrigger? hutatsuNotificationTriggerFromWire(
  String wire,
) {
  for (final trigger in HutatsuNotificationTrigger.values) {
    if (trigger.name == wire) return trigger;
  }
  return null;
}

/// Visibilitas judul yang diminta kebijakan. Event
/// dewasa mengabaikan ini: selalu generik.
enum HutatsuNotificationTitleVisibility {
  genericOnly,
  titleAllowed,
}

HutatsuNotificationTitleVisibility?
    hutatsuNotificationTitleVisibilityFromWire(String wire) {
  for (final value in HutatsuNotificationTitleVisibility.values) {
    if (value.name == wire) return value;
  }
  return null;
}

/// Pengelompokan pengiriman: satu notifikasi per event
/// atau satu ringkasan (digest) untuk seluruh batch.
enum HutatsuNotificationGrouping {
  individual,
  digest,
}

HutatsuNotificationGrouping? hutatsuNotificationGroupingFromWire(
  String wire,
) {
  for (final value in HutatsuNotificationGrouping.values) {
    if (value.name == wire) return value;
  }
  return null;
}

/// Kebijakan notifikasi deklaratif terverifikasi.
/// Semua field wajib eksplisit di entry; tidak ada
/// default diam-diam yang bisa dilonggarkan plugin.
/// Immutable: daftar pemicu tidak bisa diubah.
class HutatsuNotificationPolicy {
  HutatsuNotificationPolicy({
    required List<HutatsuNotificationTrigger> triggers,
    required this.quietHoursEnabled,
    required this.quietStartMinuteOfDay,
    required this.quietEndMinuteOfDay,
    required this.maxPerDay,
    required this.minIntervalMinutes,
    required this.maxPerTitlePerDay,
    required this.maxEventAgeHours,
    required this.titleVisibility,
    required this.grouping,
    required this.maxBatchItems,
  }) : triggers = List.unmodifiable(triggers);

  final List<HutatsuNotificationTrigger> triggers;

  /// Jendela jam tenang lokal [start, end) menit
  /// sejak tengah malam; boleh melewati tengah malam
  /// (start > end). Nonaktif wajib start=end=0.
  final bool quietHoursEnabled;
  final int quietStartMinuteOfDay;
  final int quietEndMinuteOfDay;

  /// Cap notifikasi per hari (digest = 1).
  final int maxPerDay;

  /// Jeda minimum antar notifikasi, menit.
  final int minIntervalMinutes;

  /// Cap event per judul per hari.
  final int maxPerTitlePerDay;

  /// Event lebih tua dari ini tidak dinotifikasikan.
  final int maxEventAgeHours;
  final HutatsuNotificationTitleVisibility titleVisibility;
  final HutatsuNotificationGrouping grouping;

  /// Maksimum event dalam satu rencana; individual
  /// wajib 1, digest 2..50.
  final int maxBatchItems;
}

enum HutatsuNotificationPolicyReject {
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
  badPolicy,
  outOfRange,
  incoherent,
}

class HutatsuNotificationPolicyResult {
  const HutatsuNotificationPolicyResult.ok(this.policy)
      : reject = null;
  const HutatsuNotificationPolicyResult.rejected(this.reject)
      : policy = null;

  final HutatsuNotificationPolicy? policy;
  final HutatsuNotificationPolicyReject? reject;
  bool get isOk => policy != null;
}

const Set<String> _entryFields = {
  'schemaVersion',
  'id',
  'version',
  'kind',
  'runtime',
  'hooks',
  'policy',
};

const Set<String> _policyFields = {
  'triggers',
  'quietHoursEnabled',
  'quietStartMinuteOfDay',
  'quietEndMinuteOfDay',
  'maxPerDay',
  'minIntervalMinutes',
  'maxPerTitlePerDay',
  'maxEventAgeHours',
  'titleVisibility',
  'grouping',
  'maxBatchItems',
};

bool _quietWindowValid(bool enabled, int start, int end) {
  if (!enabled) return start == 0 && end == 0;
  return start >= 0 &&
      start < hutatsuNotificationMinutesPerDay &&
      end >= 0 &&
      end < hutatsuNotificationMinutesPerDay &&
      start != end;
}

/// Apakah [minuteOfDay] di dalam jendela [start, end)
/// yang boleh melewati tengah malam.
bool hutatsuNotificationInQuietWindow(
  int minuteOfDay,
  int start,
  int end,
) {
  if (start < end) {
    return minuteOfDay >= start && minuteOfDay < end;
  }
  return minuteOfDay >= start || minuteOfDay < end;
}

/// Rentang + koherensi kebijakan. Dipakai parser entry
/// dan planner (kebijakan yang dibangun manual
/// melewati parser tetap divalidasi ulang).
HutatsuNotificationPolicyReject? hutatsuNotificationPolicyValidate(
  HutatsuNotificationPolicy policy,
) {
  if (policy.triggers.isEmpty ||
      policy.triggers.length >
          HutatsuNotificationTrigger.values.length ||
      policy.triggers.toSet().length != policy.triggers.length) {
    return HutatsuNotificationPolicyReject.incoherent;
  }
  if (!_quietWindowValid(
    policy.quietHoursEnabled,
    policy.quietStartMinuteOfDay,
    policy.quietEndMinuteOfDay,
  )) {
    return HutatsuNotificationPolicyReject.incoherent;
  }
  if (policy.maxPerDay < 1 ||
      policy.maxPerDay > hutatsuNotificationMaxPerDayCap ||
      policy.minIntervalMinutes < 0 ||
      policy.minIntervalMinutes >
          hutatsuNotificationMaxIntervalMinutes ||
      policy.maxPerTitlePerDay < 1 ||
      policy.maxPerTitlePerDay >
          hutatsuNotificationMaxBatchItemsCap ||
      policy.maxEventAgeHours < 1 ||
      policy.maxEventAgeHours >
          hutatsuNotificationMaxEventAgeHoursCap ||
      policy.maxBatchItems < 1 ||
      policy.maxBatchItems > hutatsuNotificationMaxBatchItemsCap) {
    return HutatsuNotificationPolicyReject.outOfRange;
  }
  // Cap per judul melebihi cap harian tidak pernah
  // mengikat: kebijakan tidak jujur, ditolak.
  if (policy.maxPerTitlePerDay > policy.maxPerDay &&
      policy.grouping == HutatsuNotificationGrouping.individual) {
    return HutatsuNotificationPolicyReject.incoherent;
  }
  if (policy.grouping == HutatsuNotificationGrouping.individual &&
      policy.maxBatchItems != 1) {
    return HutatsuNotificationPolicyReject.incoherent;
  }
  if (policy.grouping == HutatsuNotificationGrouping.digest &&
      policy.maxBatchItems < 2) {
    return HutatsuNotificationPolicyReject.incoherent;
  }
  return null;
}

/// Parse ketat entry deklaratif kebijakan notifikasi.
/// Identitas entry (id/versi/kind) wajib sama persis
/// manifest, runtime wajib persis `declarative`, hooks
/// wajib memuat `notificationPolicyProvide` dan hanya
/// kemampuan yang dinyatakan manifest. Field tertutup,
/// kunci ganda (termasuk bersarang), dan field
/// kredensial di kedalaman mana pun ditolak. Pemanggil
/// wajib memverifikasi hash entry terhadap pin sebelum
/// memanggil ini (prepare melakukannya); fungsi ini
/// sendiri tidak mengklaim provenance byte.
HutatsuNotificationPolicyResult
    hutatsuPluginParseNotificationPolicyEntry(
  List<int> entryBytes,
  HutatsuPluginManifest manifest,
) {
  HutatsuNotificationPolicyResult rejected(
    HutatsuNotificationPolicyReject reject,
  ) =>
      HutatsuNotificationPolicyResult.rejected(reject);

  if (entryBytes.length > hutatsuNotificationPolicyEntryMaxBytes) {
    return rejected(HutatsuNotificationPolicyReject.tooLarge);
  }
  if (!hutatsuPluginHasValidByteValues(entryBytes)) {
    return rejected(HutatsuNotificationPolicyReject.invalidBytes);
  }
  String raw;
  try {
    raw = utf8.decode(entryBytes);
  } on FormatException {
    return rejected(HutatsuNotificationPolicyReject.invalidBytes);
  }
  final keyScan = hutatsuPluginScanJsonKeys(raw);
  if (keyScan == HutatsuPluginJsonKeyScan.duplicate) {
    return rejected(HutatsuNotificationPolicyReject.duplicateKey);
  }
  if (keyScan == HutatsuPluginJsonKeyScan.malformed) {
    return rejected(HutatsuNotificationPolicyReject.notJsonObject);
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return rejected(HutatsuNotificationPolicyReject.notJsonObject);
  }
  if (decoded is! Map<String, dynamic>) {
    return rejected(HutatsuNotificationPolicyReject.notJsonObject);
  }
  if (hutatsuPluginHasCredentialField(decoded)) {
    return rejected(HutatsuNotificationPolicyReject.credentialField);
  }
  for (final key in decoded.keys) {
    if (!_entryFields.contains(key)) {
      return rejected(HutatsuNotificationPolicyReject.unknownField);
    }
  }
  for (final key in _entryFields) {
    if (!decoded.containsKey(key)) {
      return rejected(HutatsuNotificationPolicyReject.missingField);
    }
  }
  final schemaVersion = decoded['schemaVersion'];
  if (schemaVersion is! int ||
      schemaVersion != hutatsuNotificationPolicySchemaVersion) {
    return rejected(
      HutatsuNotificationPolicyReject.badSchemaVersion,
    );
  }
  if (decoded['id'] != manifest.id ||
      decoded['version'] != manifest.version ||
      decoded['kind'] != HutatsuPluginKind.notification.name ||
      manifest.kind != HutatsuPluginKind.notification) {
    return rejected(
      HutatsuNotificationPolicyReject.identityMismatch,
    );
  }
  if (decoded['runtime'] != 'declarative') {
    return rejected(HutatsuNotificationPolicyReject.badRuntime);
  }
  final hooks = decoded['hooks'];
  if (hooks is! List || hooks.isEmpty) {
    return rejected(HutatsuNotificationPolicyReject.badHooks);
  }
  final seenHooks = <String>{};
  var hasPolicyHook = false;
  for (final hook in hooks) {
    if (hook is! String || !seenHooks.add(hook)) {
      return rejected(HutatsuNotificationPolicyReject.badHooks);
    }
    final capability = hutatsuPluginCapabilityFromWire(hook);
    if (capability == null ||
        !manifest.capabilities.contains(capability)) {
      return rejected(HutatsuNotificationPolicyReject.badHooks);
    }
    if (capability ==
        HutatsuPluginCapability.notificationPolicyProvide) {
      hasPolicyHook = true;
    }
  }
  if (!hasPolicyHook) {
    return rejected(HutatsuNotificationPolicyReject.badHooks);
  }
  final policyRaw = decoded['policy'];
  if (policyRaw is! Map<String, dynamic>) {
    return rejected(HutatsuNotificationPolicyReject.badPolicy);
  }
  for (final key in policyRaw.keys) {
    if (!_policyFields.contains(key)) {
      return rejected(HutatsuNotificationPolicyReject.unknownField);
    }
  }
  for (final key in _policyFields) {
    if (!policyRaw.containsKey(key)) {
      return rejected(HutatsuNotificationPolicyReject.missingField);
    }
  }
  final triggersRaw = policyRaw['triggers'];
  if (triggersRaw is! List || triggersRaw.isEmpty) {
    return rejected(HutatsuNotificationPolicyReject.badPolicy);
  }
  final triggers = <HutatsuNotificationTrigger>[];
  final seenTriggers = <HutatsuNotificationTrigger>{};
  for (final rawTrigger in triggersRaw) {
    final trigger = rawTrigger is String
        ? hutatsuNotificationTriggerFromWire(rawTrigger)
        : null;
    if (trigger == null || !seenTriggers.add(trigger)) {
      return rejected(HutatsuNotificationPolicyReject.badPolicy);
    }
    triggers.add(trigger);
  }
  // Tipe persis: double (termasuk 3.0) dan bool bukan
  // int di JSON Dart, keduanya ditolak, tidak dilipat.
  int? intField(String key) {
    final value = policyRaw[key];
    return value is int ? value : null;
  }

  final quietEnabled = policyRaw['quietHoursEnabled'];
  final quietStart = intField('quietStartMinuteOfDay');
  final quietEnd = intField('quietEndMinuteOfDay');
  final maxPerDay = intField('maxPerDay');
  final minInterval = intField('minIntervalMinutes');
  final maxPerTitle = intField('maxPerTitlePerDay');
  final maxAgeHours = intField('maxEventAgeHours');
  final maxBatch = intField('maxBatchItems');
  final titleRaw = policyRaw['titleVisibility'];
  final titleVisibility = titleRaw is String
      ? hutatsuNotificationTitleVisibilityFromWire(titleRaw)
      : null;
  final groupingRaw = policyRaw['grouping'];
  final grouping = groupingRaw is String
      ? hutatsuNotificationGroupingFromWire(groupingRaw)
      : null;
  if (quietEnabled is! bool ||
      quietStart == null ||
      quietEnd == null ||
      maxPerDay == null ||
      minInterval == null ||
      maxPerTitle == null ||
      maxAgeHours == null ||
      maxBatch == null ||
      titleVisibility == null ||
      grouping == null) {
    return rejected(HutatsuNotificationPolicyReject.badPolicy);
  }
  final policy = HutatsuNotificationPolicy(
    triggers: triggers,
    quietHoursEnabled: quietEnabled,
    quietStartMinuteOfDay: quietStart,
    quietEndMinuteOfDay: quietEnd,
    maxPerDay: maxPerDay,
    minIntervalMinutes: minInterval,
    maxPerTitlePerDay: maxPerTitle,
    maxEventAgeHours: maxAgeHours,
    titleVisibility: titleVisibility,
    grouping: grouping,
    maxBatchItems: maxBatch,
  );
  final invalid = hutatsuNotificationPolicyValidate(policy);
  if (invalid != null) return rejected(invalid);
  return HutatsuNotificationPolicyResult.ok(policy);
}

enum HutatsuNotificationPolicyPhase { install, load }

enum HutatsuNotificationPolicyPrepareReject {
  identityNotLoaded,
  kidsProfile,
  incognito,
  notNotificationKind,
  capabilityMissing,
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

/// Rencana kebijakan terverifikasi yang ditafsirkan
/// host. Hanya ini yang keluar dari prepare: kebijakan
/// enum/angka/bool + identitas plugin + pin entry.
class HutatsuNotificationPolicyPlan {
  const HutatsuNotificationPolicyPlan({
    required this.pluginId,
    required this.version,
    required this.entrySha256,
    required this.policy,
  });

  final String pluginId;
  final String version;
  final String entrySha256;
  final HutatsuNotificationPolicy policy;
}

class HutatsuNotificationPolicyPrepareResult {
  const HutatsuNotificationPolicyPrepareResult.ok(this.plan)
      : reject = null,
        gateDecision = null,
        entryReject = null;
  const HutatsuNotificationPolicyPrepareResult.rejected(
    this.reject, {
    this.gateDecision,
    this.entryReject,
  }) : plan = null;

  final HutatsuNotificationPolicyPlan? plan;
  final HutatsuNotificationPolicyPrepareReject? reject;
  final HutatsuPluginGateDecision? gateDecision;
  final HutatsuNotificationPolicyReject? entryReject;
  bool get isOk => plan != null;
}

/// Siapkan kebijakan notifikasi plugin untuk fase
/// install atau load. [entrySha256] adalah pin hash
/// entry yang terikat persetujuan (dari index/manifest
/// terverifikasi, bukan dihitung dari byte yang baru
/// diunduh). [consentBinding] wajib ada dan cocok
/// manifest persis. Fase load mewajibkan
/// [enabledForProfile] true (opt-in per profil,
/// default false, fail-closed) dan mengulang seluruh
/// pemeriksaan dari byte tersimpan, termasuk gate
/// sideload penuh dari persetujuan tercatat untuk
/// sumber sideload. Manifest NSFW hanya lolos gate
/// bila toggle 18+ konteks menyala.
HutatsuNotificationPolicyPrepareResult
    hutatsuPluginPrepareNotificationPolicy(
  HutatsuPluginGateContext context,
  HutatsuPluginManifest manifest, {
  required HutatsuNotificationPolicyPhase phase,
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
  HutatsuNotificationPolicyPrepareResult rejected(
    HutatsuNotificationPolicyPrepareReject reject, {
    HutatsuPluginGateDecision? gateDecision,
    HutatsuNotificationPolicyReject? entryReject,
  }) =>
      HutatsuNotificationPolicyPrepareResult.rejected(
        reject,
        gateDecision: gateDecision,
        entryReject: entryReject,
      );

  // Konteks sebelum byte entry disentuh: profil
  // Kids/incognito/belum termuat tidak mendapat
  // bocoran isi kebijakan.
  if (!context.identityLoaded) {
    return rejected(
      HutatsuNotificationPolicyPrepareReject.identityNotLoaded,
    );
  }
  if (context.isKids) {
    return rejected(
      HutatsuNotificationPolicyPrepareReject.kidsProfile,
    );
  }
  if (context.isIncognito) {
    return rejected(
      HutatsuNotificationPolicyPrepareReject.incognito,
    );
  }
  if (manifest.kind != HutatsuPluginKind.notification) {
    return rejected(
      HutatsuNotificationPolicyPrepareReject.notNotificationKind,
    );
  }
  if (!manifest.capabilities.contains(
    HutatsuPluginCapability.notificationPolicyProvide,
  )) {
    return rejected(
      HutatsuNotificationPolicyPrepareReject.capabilityMissing,
    );
  }
  if (consentBinding == null) {
    return rejected(
      HutatsuNotificationPolicyPrepareReject.consentBindingMissing,
    );
  }
  if (!consentBinding.matches(manifest)) {
    return rejected(
      HutatsuNotificationPolicyPrepareReject.consentBindingMismatch,
    );
  }
  if (!hutatsuPluginIsSha256(entrySha256)) {
    return rejected(
      HutatsuNotificationPolicyPrepareReject.entryPinMalformed,
    );
  }
  if (entryBytes.isEmpty) {
    return rejected(
      HutatsuNotificationPolicyPrepareReject.entryEmpty,
    );
  }
  if (entryBytes.length > hutatsuNotificationPolicyEntryMaxBytes) {
    return rejected(
      HutatsuNotificationPolicyPrepareReject.entryTooLarge,
    );
  }
  if (!hutatsuPluginHasValidByteValues(entryBytes)) {
    return rejected(
      HutatsuNotificationPolicyPrepareReject.entryInvalidBytes,
    );
  }
  // Hash entry terhadap pin SEBELUM entry ditafsirkan.
  if (hutatsuPluginVerifyArtifact(
        bytes: entryBytes,
        expectedSha256: entrySha256,
      ) !=
      HutatsuPluginHashVerdict.match) {
    return rejected(
      HutatsuNotificationPolicyPrepareReject.entryPinMismatch,
    );
  }
  final parsed = hutatsuPluginParseNotificationPolicyEntry(
    entryBytes,
    manifest,
  );
  if (!parsed.isOk) {
    return rejected(
      HutatsuNotificationPolicyPrepareReject.entryInvalid,
      entryReject: parsed.reject,
    );
  }
  if (phase == HutatsuNotificationPolicyPhase.load &&
      !enabledForProfile) {
    return rejected(
      HutatsuNotificationPolicyPrepareReject.notEnabledForProfile,
    );
  }
  final isSideload = source == HutatsuPluginSource.manualSideload;
  final gate = hutatsuPluginGate(
    context,
    HutatsuPluginGateRequest(
      manifest: manifest,
      action: isSideload
          ? HutatsuPluginGateAction.sideload
          : phase == HutatsuNotificationPolicyPhase.install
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
      HutatsuNotificationPolicyPrepareReject.gateRejected,
      gateDecision: gate.decision,
    );
  }
  return HutatsuNotificationPolicyPrepareResult.ok(
    HutatsuNotificationPolicyPlan(
      pluginId: manifest.id,
      version: manifest.version,
      entrySha256: entrySha256,
      policy: parsed.policy!,
    ),
  );
}

/// Satu event rilis abstrak dari host. Sengaja tanpa
/// judul/teks/URL: planner hanya butuh id buram, scope
/// pemilik, kunci judul buram, pemicu, flag dewasa,
/// dan umur event. Judul nyata tidak pernah masuk
/// modul ini, jadi tidak bisa bocor ke notifikasi
/// atau log lewat planner.
class HutatsuNotificationEvent {
  const HutatsuNotificationEvent({
    required this.eventId,
    required this.ownerScope,
    required this.titleKey,
    required this.trigger,
    required this.isAdult,
    required this.ageMinutes,
  });

  final String eventId;

  /// Scope pemilik buram dari host (profil+akun).
  /// Event scope lain tidak pernah direncanakan untuk
  /// scope aktif dan tidak muncul di hasil.
  final String ownerScope;

  /// Kunci judul buram (hash/id host), bukan judul.
  final String titleKey;
  final HutatsuNotificationTrigger trigger;

  /// Konten dewasa/NSFW: hanya direncanakan bila
  /// toggle 18+ menyala, dan selalu generik.
  final bool isAdult;

  /// Umur event sejak rilis, menit; negatif tidak sah.
  final int ageMinutes;
}

/// Batas pengguna dari pengaturan aplikasi. Kebijakan
/// plugin hanya bisa memperketat nilai ini.
class HutatsuNotificationUserLimits {
  const HutatsuNotificationUserLimits({
    required this.maxPerDay,
    required this.minIntervalMinutes,
    required this.quietHoursEnabled,
    required this.quietStartMinuteOfDay,
    required this.quietEndMinuteOfDay,
  });

  final int maxPerDay;
  final int minIntervalMinutes;
  final bool quietHoursEnabled;
  final int quietStartMinuteOfDay;
  final int quietEndMinuteOfDay;
}

enum HutatsuNotificationPlanBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  notOptedIn,
  invalidPolicy,
  invalidScope,
  invalidUserLimits,
  invalidClock,
  invalidSentCounts,
  tooManyEvents,
}

enum HutatsuNotificationDeferReason {
  invalidEvent,
  duplicateEventId,
  triggerNotAllowed,
  adultNotAllowed,
  staleEvent,
  quietHours,
  minInterval,
  dailyCap,
  perTitleCap,
  batchFull,
}

/// Presentasi yang host boleh pakai. `generic` berarti
/// teks generik tanpa judul (wajib untuk dewasa);
/// `titleAllowed` berarti host boleh menampilkan judul
/// yang ia miliki sendiri untuk event non-dewasa.
enum HutatsuNotificationPresentation {
  generic,
  titleAllowed,
}

class HutatsuNotificationDelivery {
  const HutatsuNotificationDelivery({
    required this.eventId,
    required this.presentation,
  });

  final String eventId;
  final HutatsuNotificationPresentation presentation;
}

class HutatsuNotificationDeferred {
  const HutatsuNotificationDeferred({
    required this.eventId,
    required this.reason,
  });

  final String eventId;
  final HutatsuNotificationDeferReason reason;
}

class HutatsuNotificationPlan {
  HutatsuNotificationPlan({
    required this.block,
    required List<HutatsuNotificationDelivery> deliver,
    required List<HutatsuNotificationDeferred> deferred,
    required this.grouping,
    required this.notificationsToSend,
    required this.effectiveMaxPerDay,
    required this.effectiveMinIntervalMinutes,
    required this.inQuietHours,
  })  : deliver = List.unmodifiable(deliver),
        deferred = List.unmodifiable(deferred);

  final HutatsuNotificationPlanBlock? block;
  final List<HutatsuNotificationDelivery> deliver;
  final List<HutatsuNotificationDeferred> deferred;
  final HutatsuNotificationGrouping grouping;

  /// Notifikasi yang host kirim: digest = 1 untuk
  /// seluruh batch, individual = jumlah delivery.
  final int notificationsToSend;
  final int effectiveMaxPerDay;
  final int effectiveMinIntervalMinutes;
  final bool inQuietHours;

  bool get isBlocked => block != null;
}

final RegExp _opaqueIdPattern =
    RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:-]*$');

bool _isOpaqueId(String value) =>
    value.isNotEmpty &&
    value.length <= 128 &&
    _opaqueIdPattern.hasMatch(value);

/// Rencanakan notifikasi host di bawah kebijakan
/// plugin terverifikasi. Deterministik, tanpa network,
/// tanpa menampilkan apa pun: hasil hanya keputusan
/// deliver/deferred untuk host jalankan dengan teks
/// generik/judul miliknya sendiri.
///
/// [optedInForProfile] adalah opt-in eksplisit profil
/// aktif untuk plugin ini (default tidak ada: wajib
/// diisi pemanggil, false memblokir). [localMinuteOfDay]
/// adalah jam dinding lokal host (0..1439) untuk jam
/// tenang; modul ini tidak membaca jam sistem.
/// [sentToday] dan [sentTodayByTitle] adalah hitungan
/// host hari ini; [minutesSinceLastNotification] null
/// berarti belum ada notifikasi terakhir.
HutatsuNotificationPlan hutatsuPluginPlanNotifications(
  HutatsuPluginGateContext context,
  HutatsuNotificationPolicy policy, {
  required String currentScope,
  required bool optedInForProfile,
  required List<HutatsuNotificationEvent> events,
  required HutatsuNotificationUserLimits userLimits,
  required int localMinuteOfDay,
  required int sentToday,
  Map<String, int> sentTodayByTitle = const {},
  int? minutesSinceLastNotification,
}) {
  HutatsuNotificationPlan blocked(
    HutatsuNotificationPlanBlock block,
  ) =>
      HutatsuNotificationPlan(
        block: block,
        deliver: const [],
        deferred: const [],
        grouping: policy.grouping,
        notificationsToSend: 0,
        effectiveMaxPerDay: 0,
        effectiveMinIntervalMinutes: 0,
        inQuietHours: false,
      );

  // Gate identitas/profil/opt-in sebelum event apa pun
  // diungkap: hasil blokir tidak membawa eventId.
  if (!context.identityLoaded) {
    return blocked(
      HutatsuNotificationPlanBlock.identityNotLoaded,
    );
  }
  if (context.isKids) {
    return blocked(HutatsuNotificationPlanBlock.kidsProfile);
  }
  if (context.isIncognito) {
    return blocked(HutatsuNotificationPlanBlock.incognito);
  }
  if (!optedInForProfile) {
    return blocked(HutatsuNotificationPlanBlock.notOptedIn);
  }
  if (hutatsuNotificationPolicyValidate(policy) != null) {
    return blocked(HutatsuNotificationPlanBlock.invalidPolicy);
  }
  if (!_isOpaqueId(currentScope)) {
    return blocked(HutatsuNotificationPlanBlock.invalidScope);
  }
  if (userLimits.maxPerDay < 1 ||
      userLimits.maxPerDay > hutatsuNotificationMaxPerDayCap ||
      userLimits.minIntervalMinutes < 0 ||
      userLimits.minIntervalMinutes >
          hutatsuNotificationMaxIntervalMinutes ||
      !_quietWindowValid(
        userLimits.quietHoursEnabled,
        userLimits.quietStartMinuteOfDay,
        userLimits.quietEndMinuteOfDay,
      )) {
    return blocked(
      HutatsuNotificationPlanBlock.invalidUserLimits,
    );
  }
  if (localMinuteOfDay < 0 ||
      localMinuteOfDay >= hutatsuNotificationMinutesPerDay ||
      sentToday < 0 ||
      (minutesSinceLastNotification != null &&
          minutesSinceLastNotification < 0)) {
    return blocked(HutatsuNotificationPlanBlock.invalidClock);
  }
  for (final entry in sentTodayByTitle.entries) {
    if (!_isOpaqueId(entry.key) || entry.value < 0) {
      return blocked(
        HutatsuNotificationPlanBlock.invalidSentCounts,
      );
    }
  }
  if (events.length > hutatsuNotificationMaxEventsPerPlan) {
    return blocked(HutatsuNotificationPlanBlock.tooManyEvents);
  }

  // Plugin hanya memperketat batas pengguna.
  final effectiveMaxPerDay = policy.maxPerDay < userLimits.maxPerDay
      ? policy.maxPerDay
      : userLimits.maxPerDay;
  final effectiveMinInterval =
      policy.minIntervalMinutes > userLimits.minIntervalMinutes
          ? policy.minIntervalMinutes
          : userLimits.minIntervalMinutes;
  final inQuietHours = (policy.quietHoursEnabled &&
          hutatsuNotificationInQuietWindow(
            localMinuteOfDay,
            policy.quietStartMinuteOfDay,
            policy.quietEndMinuteOfDay,
          )) ||
      (userLimits.quietHoursEnabled &&
          hutatsuNotificationInQuietWindow(
            localMinuteOfDay,
            userLimits.quietStartMinuteOfDay,
            userLimits.quietEndMinuteOfDay,
          ));

  final deferred = <HutatsuNotificationDeferred>[];
  final candidates = <HutatsuNotificationEvent>[];
  final seenIds = <String>{};
  final maxAgeMinutes = policy.maxEventAgeHours * 60;
  for (final event in events) {
    // Scope lain: tidak direncanakan, tidak dihitung,
    // tidak muncul di hasil.
    if (event.ownerScope != currentScope) continue;
    if (!_isOpaqueId(event.eventId) ||
        !_isOpaqueId(event.titleKey) ||
        event.ageMinutes < 0) {
      deferred.add(
        HutatsuNotificationDeferred(
          eventId: event.eventId,
          reason: HutatsuNotificationDeferReason.invalidEvent,
        ),
      );
      continue;
    }
    if (!seenIds.add(event.eventId)) {
      deferred.add(
        HutatsuNotificationDeferred(
          eventId: event.eventId,
          reason: HutatsuNotificationDeferReason.duplicateEventId,
        ),
      );
      continue;
    }
    if (!policy.triggers.contains(event.trigger)) {
      deferred.add(
        HutatsuNotificationDeferred(
          eventId: event.eventId,
          reason: HutatsuNotificationDeferReason.triggerNotAllowed,
        ),
      );
      continue;
    }
    // Dewasa tanpa toggle 18+: ditolak tanpa judul
    // (tipe ini memang tidak membawa judul).
    if (event.isAdult && !context.adultToggle18) {
      deferred.add(
        HutatsuNotificationDeferred(
          eventId: event.eventId,
          reason: HutatsuNotificationDeferReason.adultNotAllowed,
        ),
      );
      continue;
    }
    if (event.ageMinutes > maxAgeMinutes) {
      deferred.add(
        HutatsuNotificationDeferred(
          eventId: event.eventId,
          reason: HutatsuNotificationDeferReason.staleEvent,
        ),
      );
      continue;
    }
    candidates.add(event);
  }

  HutatsuNotificationPlan finish(
    List<HutatsuNotificationDelivery> deliver,
    int notificationsToSend,
  ) =>
      HutatsuNotificationPlan(
        block: null,
        deliver: deliver,
        deferred: deferred,
        grouping: policy.grouping,
        notificationsToSend: notificationsToSend,
        effectiveMaxPerDay: effectiveMaxPerDay,
        effectiveMinIntervalMinutes: effectiveMinInterval,
        inQuietHours: inQuietHours,
      );

  // Jam tenang dan interval minimum menunda seluruh
  // kandidat; cap per judul/batch/harian per event.
  HutatsuNotificationDeferReason? holdReason;
  if (inQuietHours) {
    holdReason = HutatsuNotificationDeferReason.quietHours;
  } else if (minutesSinceLastNotification != null &&
      minutesSinceLastNotification < effectiveMinInterval) {
    holdReason = HutatsuNotificationDeferReason.minInterval;
  }
  if (holdReason != null) {
    for (final event in candidates) {
      deferred.add(
        HutatsuNotificationDeferred(
          eventId: event.eventId,
          reason: holdReason,
        ),
      );
    }
    return finish(const [], 0);
  }

  final remainingToday = effectiveMaxPerDay - sentToday;
  final perTitleSent = Map<String, int>.of(sentTodayByTitle);
  final deliver = <HutatsuNotificationDelivery>[];
  var notificationsPlanned = 0;
  for (final event in candidates) {
    if (deliver.length >= policy.maxBatchItems) {
      deferred.add(
        HutatsuNotificationDeferred(
          eventId: event.eventId,
          reason: HutatsuNotificationDeferReason.batchFull,
        ),
      );
      continue;
    }
    final titleSent = perTitleSent[event.titleKey] ?? 0;
    if (titleSent >= policy.maxPerTitlePerDay) {
      deferred.add(
        HutatsuNotificationDeferred(
          eventId: event.eventId,
          reason: HutatsuNotificationDeferReason.perTitleCap,
        ),
      );
      continue;
    }
    // Cap harian menghitung notifikasi, bukan event:
    // digest pertama memakai 1 slot untuk seluruh
    // batch, individual memakai 1 slot per event.
    final needsSlot =
        policy.grouping == HutatsuNotificationGrouping.individual ||
            notificationsPlanned == 0;
    if (needsSlot && notificationsPlanned >= remainingToday) {
      deferred.add(
        HutatsuNotificationDeferred(
          eventId: event.eventId,
          reason: HutatsuNotificationDeferReason.dailyCap,
        ),
      );
      continue;
    }
    if (needsSlot) notificationsPlanned++;
    perTitleSent[event.titleKey] = titleSent + 1;
    deliver.add(
      HutatsuNotificationDelivery(
        eventId: event.eventId,
        // Dewasa selalu generik, apa pun kebijakan.
        presentation: event.isAdult ||
                policy.titleVisibility ==
                    HutatsuNotificationTitleVisibility.genericOnly
            ? HutatsuNotificationPresentation.generic
            : HutatsuNotificationPresentation.titleAllowed,
      ),
    );
  }
  return finish(deliver, notificationsPlanned);
}
