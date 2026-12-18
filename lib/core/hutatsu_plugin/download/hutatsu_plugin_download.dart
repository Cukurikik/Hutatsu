/// Plugin unduhan Hutatsu (antrean plugin P14):
/// kebijakan antrean/budget/konkurensi deklaratif.
///
/// Lapisan fondasi Dart murni, pola sama sideload/update:
/// install manager + seam UI (box5) dan seam eksekusi
/// deklaratif `entrySha256` wajib di manifest (box7)
/// belum merge ke branch ini, jadi modul ini dibangun di
/// atas gate fondasi yang sudah ada dan mewajibkan pin
/// `entrySha256` eksplisit sebagai parameter terikat
/// persetujuan. Saat merge, pin wajib dicocokkan dengan
/// `entrySha256` manifest box7 dan hasil prepare wajib
/// melewati seam eksekusi fase install+load sebelum
/// aktivasi; modul ini tidak menjalankan kode apa pun
/// dan tidak mengklaimnya.
///
/// Model keamanan:
/// - Plugin kind `download` hanya menyatakan kebijakan
///   berupa angka/bool/enum tertutup di entry
///   deklaratif. Tidak ada URL, judul, path, kredensial,
///   token, atau profil di dokumen kebijakan maupun di
///   tipe planner, sehingga plugin tidak bisa memintanya
///   lewat kontrak. Plugin tidak menulis unduhan sendiri
///   (`downloadWrite` bukan untuk kind ini); host
///   (DownloadManager) yang menjalankan unduhan.
/// - Kebijakan plugin hanya bisa MEMPERKETAT batas
///   pengguna, tidak pernah melonggarkannya: konkurensi,
///   koneksi, Wi-Fi-only, dan cap byte efektif adalah
///   minimum/gabungan ketat dari kebijakan, pengaturan
///   pengguna, dan ruang tersedia host.
/// - Budget jujur: item berukuran tak dikenal hanya
///   diterima bila kebijakan mengizinkan eksplisit, dan
///   saat diterima ia mencadangkan `maxItemBytes` penuh
///   terhadap budget (kasus terburuk), bukan nol.
/// - Downloads aplikasi belum profile-scoped (caveat
///   Profil v2: `DownloadManager.all` tanpa filter
///   profil). Planner ini karena itu mewajibkan scope
///   pemilik eksplisit dari host dan item scope lain
///   tidak direncanakan, tidak dihitung, dan tidak
///   muncul di hasil sama sekali. Modul ini tidak
///   memperbaiki layar Downloads; wiring merge wajib
///   memasok scope profil+akun yang benar dan tidak
///   boleh mengumpankan daftar global tanpa scope.
/// - Kids/incognito/identitas belum termuat fail-closed
///   di prepare dan planner, diperiksa sebelum entry
///   di-parse. Hash entry terhadap pin diperiksa sebelum
///   entry ditafsirkan: byte tak terikat tidak di-parse.
library;

import 'dart:convert';

import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';

const int hutatsuDownloadPolicySchemaVersion = 1;

/// Batas dokumen entry kebijakan: jauh lebih ketat dari
/// batas entry seam eksekusi (1 MiB) karena kebijakan
/// hanya angka/bool/enum.
const int hutatsuDownloadPolicyEntryMaxBytes = 64 * 1024;

/// Batas keras host, selaras DownloadPrefs aplikasi
/// (parallel 1..10, connections 1..8). Modul ini sengaja
/// tidak mengimpor lapisan download aplikasi (yang
/// menarik smart-download wilayah lain); angka yang sama
/// dinyatakan di sini dan wiring merge wajib menjaga
/// keduanya selaras.
const int hutatsuDownloadPolicyMaxConcurrent = 10;
const int hutatsuDownloadPolicyMaxConnections = 8;
const int hutatsuDownloadPolicyMaxQueueItems = 200;
const int hutatsuDownloadPolicyMaxItemBytesCap =
    64 * 1024 * 1024 * 1024;
const int hutatsuDownloadPolicyMaxTotalBytesCap =
    512 * 1024 * 1024 * 1024;
const int hutatsuDownloadPolicyMaxRetriesCap = 5;
const int hutatsuDownloadPolicyMinBackoffSeconds = 5;
const int hutatsuDownloadPolicyMaxBackoffSeconds = 3600;

/// Urutan antrean deklaratif tertutup.
enum HutatsuDownloadPriorityOrder {
  fifo,
  smallestFirst,
  largestFirst,
}

HutatsuDownloadPriorityOrder? hutatsuDownloadPriorityOrderFromWire(
  String wire,
) {
  for (final order in HutatsuDownloadPriorityOrder.values) {
    if (order.name == wire) return order;
  }
  return null;
}

/// Kebijakan unduhan deklaratif terverifikasi. Semua
/// field wajib eksplisit di entry; tidak ada default
/// diam-diam yang bisa dilonggarkan plugin.
class HutatsuDownloadPolicy {
  const HutatsuDownloadPolicy({
    required this.maxConcurrentDownloads,
    required this.maxConnectionsPerDownload,
    required this.maxQueueItems,
    required this.maxItemBytes,
    required this.maxTotalQueuedBytes,
    required this.wifiOnly,
    required this.requiresCharging,
    required this.allowUnknownSize,
    required this.maxRetries,
    required this.retryBackoffSeconds,
    required this.priorityOrder,
  });

  final int maxConcurrentDownloads;
  final int maxConnectionsPerDownload;
  final int maxQueueItems;
  final int maxItemBytes;
  final int maxTotalQueuedBytes;
  final bool wifiOnly;
  final bool requiresCharging;
  final bool allowUnknownSize;
  final int maxRetries;
  final int retryBackoffSeconds;
  final HutatsuDownloadPriorityOrder priorityOrder;
}

enum HutatsuDownloadPolicyReject {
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

class HutatsuDownloadPolicyResult {
  const HutatsuDownloadPolicyResult.ok(this.policy) : reject = null;
  const HutatsuDownloadPolicyResult.rejected(this.reject)
      : policy = null;

  final HutatsuDownloadPolicy? policy;
  final HutatsuDownloadPolicyReject? reject;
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
  'maxConcurrentDownloads',
  'maxConnectionsPerDownload',
  'maxQueueItems',
  'maxItemBytes',
  'maxTotalQueuedBytes',
  'wifiOnly',
  'requiresCharging',
  'allowUnknownSize',
  'maxRetries',
  'retryBackoffSeconds',
  'priorityOrder',
};

/// Rentang + koherensi kebijakan. Dipakai parser entry
/// dan planner (kebijakan yang dibangun manual melewati
/// parser tetap divalidasi ulang, tidak lolos diam-diam).
HutatsuDownloadPolicyReject? hutatsuDownloadPolicyValidate(
  HutatsuDownloadPolicy policy,
) {
  if (policy.maxConcurrentDownloads < 1 ||
      policy.maxConcurrentDownloads >
          hutatsuDownloadPolicyMaxConcurrent ||
      policy.maxConnectionsPerDownload < 1 ||
      policy.maxConnectionsPerDownload >
          hutatsuDownloadPolicyMaxConnections ||
      policy.maxQueueItems < 1 ||
      policy.maxQueueItems > hutatsuDownloadPolicyMaxQueueItems ||
      policy.maxItemBytes < 1 ||
      policy.maxItemBytes > hutatsuDownloadPolicyMaxItemBytesCap ||
      policy.maxTotalQueuedBytes < 1 ||
      policy.maxTotalQueuedBytes >
          hutatsuDownloadPolicyMaxTotalBytesCap ||
      policy.maxRetries < 0 ||
      policy.maxRetries > hutatsuDownloadPolicyMaxRetriesCap) {
    return HutatsuDownloadPolicyReject.outOfRange;
  }
  // Backoff hanya bermakna dengan retry: retry tanpa
  // backoff (badai permintaan) dan backoff tanpa retry
  // (field mati yang menyamarkan maksud) sama-sama
  // ditolak.
  if (policy.maxRetries == 0) {
    if (policy.retryBackoffSeconds != 0) {
      return HutatsuDownloadPolicyReject.incoherent;
    }
  } else if (policy.retryBackoffSeconds <
          hutatsuDownloadPolicyMinBackoffSeconds ||
      policy.retryBackoffSeconds >
          hutatsuDownloadPolicyMaxBackoffSeconds) {
    return HutatsuDownloadPolicyReject.outOfRange;
  }
  // Budget total yang lebih kecil dari satu item
  // maksimum tidak pernah bisa menerima item maksimum:
  // kebijakan seperti itu tidak jujur, ditolak.
  if (policy.maxTotalQueuedBytes < policy.maxItemBytes) {
    return HutatsuDownloadPolicyReject.incoherent;
  }
  return null;
}

/// Parse ketat entry deklaratif kebijakan unduhan.
/// Identitas entry (id/versi/kind) wajib sama persis
/// manifest, runtime wajib persis `declarative`, hooks
/// wajib memuat `downloadPolicyProvide` dan hanya
/// kemampuan yang dinyatakan manifest. Field tertutup,
/// kunci ganda (termasuk bersarang), dan field
/// kredensial di kedalaman mana pun ditolak. Pemanggil
/// wajib memverifikasi hash entry terhadap pin sebelum
/// memanggil ini (prepare melakukannya); fungsi ini
/// sendiri tidak mengklaim provenance byte.
HutatsuDownloadPolicyResult hutatsuPluginParseDownloadPolicyEntry(
  List<int> entryBytes,
  HutatsuPluginManifest manifest,
) {
  HutatsuDownloadPolicyResult rejected(
    HutatsuDownloadPolicyReject reject,
  ) =>
      HutatsuDownloadPolicyResult.rejected(reject);

  if (entryBytes.length > hutatsuDownloadPolicyEntryMaxBytes) {
    return rejected(HutatsuDownloadPolicyReject.tooLarge);
  }
  if (!hutatsuPluginHasValidByteValues(entryBytes)) {
    return rejected(HutatsuDownloadPolicyReject.invalidBytes);
  }
  String raw;
  try {
    raw = utf8.decode(entryBytes);
  } on FormatException {
    return rejected(HutatsuDownloadPolicyReject.invalidBytes);
  }
  final keyScan = hutatsuPluginScanJsonKeys(raw);
  if (keyScan == HutatsuPluginJsonKeyScan.duplicate) {
    return rejected(HutatsuDownloadPolicyReject.duplicateKey);
  }
  if (keyScan == HutatsuPluginJsonKeyScan.malformed) {
    return rejected(HutatsuDownloadPolicyReject.notJsonObject);
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return rejected(HutatsuDownloadPolicyReject.notJsonObject);
  }
  if (decoded is! Map<String, dynamic>) {
    return rejected(HutatsuDownloadPolicyReject.notJsonObject);
  }
  if (hutatsuPluginHasCredentialField(decoded)) {
    return rejected(HutatsuDownloadPolicyReject.credentialField);
  }
  for (final key in decoded.keys) {
    if (!_entryFields.contains(key)) {
      return rejected(HutatsuDownloadPolicyReject.unknownField);
    }
  }
  for (final key in _entryFields) {
    if (!decoded.containsKey(key)) {
      return rejected(HutatsuDownloadPolicyReject.missingField);
    }
  }
  final schemaVersion = decoded['schemaVersion'];
  if (schemaVersion is! int ||
      schemaVersion != hutatsuDownloadPolicySchemaVersion) {
    return rejected(HutatsuDownloadPolicyReject.badSchemaVersion);
  }
  if (decoded['id'] != manifest.id ||
      decoded['version'] != manifest.version ||
      decoded['kind'] != HutatsuPluginKind.download.name ||
      manifest.kind != HutatsuPluginKind.download) {
    return rejected(HutatsuDownloadPolicyReject.identityMismatch);
  }
  if (decoded['runtime'] != 'declarative') {
    return rejected(HutatsuDownloadPolicyReject.badRuntime);
  }
  final hooks = decoded['hooks'];
  if (hooks is! List || hooks.isEmpty) {
    return rejected(HutatsuDownloadPolicyReject.badHooks);
  }
  final seenHooks = <String>{};
  var hasPolicyHook = false;
  for (final hook in hooks) {
    if (hook is! String || !seenHooks.add(hook)) {
      return rejected(HutatsuDownloadPolicyReject.badHooks);
    }
    final capability = hutatsuPluginCapabilityFromWire(hook);
    if (capability == null ||
        !manifest.capabilities.contains(capability)) {
      return rejected(HutatsuDownloadPolicyReject.badHooks);
    }
    if (capability ==
        HutatsuPluginCapability.downloadPolicyProvide) {
      hasPolicyHook = true;
    }
  }
  if (!hasPolicyHook) {
    return rejected(HutatsuDownloadPolicyReject.badHooks);
  }
  final policyRaw = decoded['policy'];
  if (policyRaw is! Map<String, dynamic>) {
    return rejected(HutatsuDownloadPolicyReject.badPolicy);
  }
  for (final key in policyRaw.keys) {
    if (!_policyFields.contains(key)) {
      return rejected(HutatsuDownloadPolicyReject.unknownField);
    }
  }
  for (final key in _policyFields) {
    if (!policyRaw.containsKey(key)) {
      return rejected(HutatsuDownloadPolicyReject.missingField);
    }
  }
  // Tipe persis: double (termasuk 3.0) dan bool bukan
  // int di JSON Dart, keduanya ditolak, tidak dilipat.
  int? intField(String key) {
    final value = policyRaw[key];
    return value is int ? value : null;
  }

  bool? boolField(String key) {
    final value = policyRaw[key];
    return value is bool ? value : null;
  }

  final maxConcurrent = intField('maxConcurrentDownloads');
  final maxConnections = intField('maxConnectionsPerDownload');
  final maxQueueItems = intField('maxQueueItems');
  final maxItemBytes = intField('maxItemBytes');
  final maxTotalQueuedBytes = intField('maxTotalQueuedBytes');
  final wifiOnly = boolField('wifiOnly');
  final requiresCharging = boolField('requiresCharging');
  final allowUnknownSize = boolField('allowUnknownSize');
  final maxRetries = intField('maxRetries');
  final retryBackoffSeconds = intField('retryBackoffSeconds');
  final priorityRaw = policyRaw['priorityOrder'];
  final priorityOrder = priorityRaw is String
      ? hutatsuDownloadPriorityOrderFromWire(priorityRaw)
      : null;
  if (maxConcurrent == null ||
      maxConnections == null ||
      maxQueueItems == null ||
      maxItemBytes == null ||
      maxTotalQueuedBytes == null ||
      wifiOnly == null ||
      requiresCharging == null ||
      allowUnknownSize == null ||
      maxRetries == null ||
      retryBackoffSeconds == null ||
      priorityOrder == null) {
    return rejected(HutatsuDownloadPolicyReject.badPolicy);
  }
  final policy = HutatsuDownloadPolicy(
    maxConcurrentDownloads: maxConcurrent,
    maxConnectionsPerDownload: maxConnections,
    maxQueueItems: maxQueueItems,
    maxItemBytes: maxItemBytes,
    maxTotalQueuedBytes: maxTotalQueuedBytes,
    wifiOnly: wifiOnly,
    requiresCharging: requiresCharging,
    allowUnknownSize: allowUnknownSize,
    maxRetries: maxRetries,
    retryBackoffSeconds: retryBackoffSeconds,
    priorityOrder: priorityOrder,
  );
  final invalid = hutatsuDownloadPolicyValidate(policy);
  if (invalid != null) return rejected(invalid);
  return HutatsuDownloadPolicyResult.ok(policy);
}

enum HutatsuDownloadPolicyPhase { install, load }

enum HutatsuDownloadPolicyPrepareReject {
  identityNotLoaded,
  kidsProfile,
  incognito,
  notDownloadKind,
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
/// angka/bool/enum + identitas plugin + pin entry.
class HutatsuDownloadPolicyPlan {
  const HutatsuDownloadPolicyPlan({
    required this.pluginId,
    required this.version,
    required this.entrySha256,
    required this.policy,
  });

  final String pluginId;
  final String version;
  final String entrySha256;
  final HutatsuDownloadPolicy policy;
}

class HutatsuDownloadPolicyPrepareResult {
  const HutatsuDownloadPolicyPrepareResult.ok(this.plan)
      : reject = null,
        gateDecision = null,
        entryReject = null;
  const HutatsuDownloadPolicyPrepareResult.rejected(
    this.reject, {
    this.gateDecision,
    this.entryReject,
  }) : plan = null;

  final HutatsuDownloadPolicyPlan? plan;
  final HutatsuDownloadPolicyPrepareReject? reject;
  final HutatsuPluginGateDecision? gateDecision;
  final HutatsuDownloadPolicyReject? entryReject;
  bool get isOk => plan != null;
}

/// Siapkan kebijakan unduhan plugin untuk fase install
/// atau load. [entrySha256] adalah pin hash entry yang
/// terikat persetujuan (dari index/manifest
/// terverifikasi, bukan dihitung dari byte yang baru
/// diunduh). [consentBinding] wajib ada dan cocok
/// manifest persis. Fase load mewajibkan
/// [enabledForProfile] true (default false,
/// fail-closed) dan mengulang seluruh pemeriksaan dari
/// byte tersimpan, termasuk gate sideload penuh dari
/// persetujuan tercatat untuk sumber sideload.
HutatsuDownloadPolicyPrepareResult
    hutatsuPluginPrepareDownloadPolicy(
  HutatsuPluginGateContext context,
  HutatsuPluginManifest manifest, {
  required HutatsuDownloadPolicyPhase phase,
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
  HutatsuDownloadPolicyPrepareResult rejected(
    HutatsuDownloadPolicyPrepareReject reject, {
    HutatsuPluginGateDecision? gateDecision,
    HutatsuDownloadPolicyReject? entryReject,
  }) =>
      HutatsuDownloadPolicyPrepareResult.rejected(
        reject,
        gateDecision: gateDecision,
        entryReject: entryReject,
      );

  // Konteks sebelum byte entry disentuh: profil
  // Kids/incognito/belum termuat tidak mendapat
  // bocoran isi kebijakan.
  if (!context.identityLoaded) {
    return rejected(
      HutatsuDownloadPolicyPrepareReject.identityNotLoaded,
    );
  }
  if (context.isKids) {
    return rejected(HutatsuDownloadPolicyPrepareReject.kidsProfile);
  }
  if (context.isIncognito) {
    return rejected(HutatsuDownloadPolicyPrepareReject.incognito);
  }
  if (manifest.kind != HutatsuPluginKind.download) {
    return rejected(
      HutatsuDownloadPolicyPrepareReject.notDownloadKind,
    );
  }
  if (!manifest.capabilities.contains(
    HutatsuPluginCapability.downloadPolicyProvide,
  )) {
    return rejected(
      HutatsuDownloadPolicyPrepareReject.capabilityMissing,
    );
  }
  if (consentBinding == null) {
    return rejected(
      HutatsuDownloadPolicyPrepareReject.consentBindingMissing,
    );
  }
  if (!consentBinding.matches(manifest)) {
    return rejected(
      HutatsuDownloadPolicyPrepareReject.consentBindingMismatch,
    );
  }
  if (!hutatsuPluginIsSha256(entrySha256)) {
    return rejected(
      HutatsuDownloadPolicyPrepareReject.entryPinMalformed,
    );
  }
  if (entryBytes.isEmpty) {
    return rejected(HutatsuDownloadPolicyPrepareReject.entryEmpty);
  }
  if (entryBytes.length > hutatsuDownloadPolicyEntryMaxBytes) {
    return rejected(
      HutatsuDownloadPolicyPrepareReject.entryTooLarge,
    );
  }
  if (!hutatsuPluginHasValidByteValues(entryBytes)) {
    return rejected(
      HutatsuDownloadPolicyPrepareReject.entryInvalidBytes,
    );
  }
  // Hash entry terhadap pin SEBELUM entry ditafsirkan.
  if (hutatsuPluginVerifyArtifact(
        bytes: entryBytes,
        expectedSha256: entrySha256,
      ) !=
      HutatsuPluginHashVerdict.match) {
    return rejected(
      HutatsuDownloadPolicyPrepareReject.entryPinMismatch,
    );
  }
  final parsed = hutatsuPluginParseDownloadPolicyEntry(
    entryBytes,
    manifest,
  );
  if (!parsed.isOk) {
    return rejected(
      HutatsuDownloadPolicyPrepareReject.entryInvalid,
      entryReject: parsed.reject,
    );
  }
  if (phase == HutatsuDownloadPolicyPhase.load &&
      !enabledForProfile) {
    return rejected(
      HutatsuDownloadPolicyPrepareReject.notEnabledForProfile,
    );
  }
  final isSideload = source == HutatsuPluginSource.manualSideload;
  final gate = hutatsuPluginGate(
    context,
    HutatsuPluginGateRequest(
      manifest: manifest,
      // Sideload mengulang gate sideload penuh di kedua
      // fase; selain itu install saat pasang, activate
      // saat load.
      action: isSideload
          ? HutatsuPluginGateAction.sideload
          : phase == HutatsuDownloadPolicyPhase.install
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
      HutatsuDownloadPolicyPrepareReject.gateRejected,
      gateDecision: gate.decision,
    );
  }
  return HutatsuDownloadPolicyPrepareResult.ok(
    HutatsuDownloadPolicyPlan(
      pluginId: manifest.id,
      version: manifest.version,
      entrySha256: entrySha256,
      policy: parsed.policy!,
    ),
  );
}

enum HutatsuDownloadNetwork { wifi, metered, offline }

/// Satu item antrean abstrak dari host. Sengaja tanpa
/// judul/URL/path: planner hanya butuh id antrean buram,
/// scope pemilik, dan perkiraan ukuran.
class HutatsuDownloadQueueItem {
  const HutatsuDownloadQueueItem({
    required this.queueId,
    required this.ownerScope,
    required this.estimatedBytes,
  });

  final String queueId;

  /// Scope pemilik buram dari host (profil+akun).
  /// Item scope lain tidak pernah direncanakan untuk
  /// scope aktif.
  final String ownerScope;

  /// Perkiraan ukuran byte; null = tak dikenal.
  /// Nol/negatif tidak sah (tak dikenal wajib null).
  final int? estimatedBytes;
}

/// Batas pengguna dari pengaturan aplikasi. Kebijakan
/// plugin hanya bisa memperketat nilai ini.
class HutatsuDownloadUserLimits {
  const HutatsuDownloadUserLimits({
    required this.maxConcurrentDownloads,
    required this.maxConnectionsPerDownload,
    required this.wifiOnly,
    required this.capBytes,
  });

  final int maxConcurrentDownloads;
  final int maxConnectionsPerDownload;
  final bool wifiOnly;

  /// Cap total byte pengguna; 0 = tanpa cap pengguna
  /// (cap kebijakan + ruang tersedia tetap berlaku).
  final int capBytes;
}

class HutatsuDownloadEnvironment {
  const HutatsuDownloadEnvironment({
    required this.network,
    required this.charging,
    required this.availableBytes,
  });

  final HutatsuDownloadNetwork network;
  final bool charging;

  /// Ruang byte yang host izinkan untuk antrean ini.
  final int availableBytes;
}

enum HutatsuDownloadPlanBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  invalidPolicy,
  invalidScope,
  invalidUserLimits,
  invalidEnvironment,
}

enum HutatsuDownloadDeferReason {
  invalidItem,
  duplicateQueueId,
  overItemBudget,
  unknownSizeNotAllowed,
  offline,
  wifiOnly,
  chargingRequired,
  queueFull,
  overTotalBudget,
}

class HutatsuDownloadDeferred {
  const HutatsuDownloadDeferred({
    required this.queueId,
    required this.reason,
  });

  final String queueId;
  final HutatsuDownloadDeferReason reason;
}

class HutatsuDownloadQueuePlan {
  HutatsuDownloadQueuePlan({
    required this.block,
    required List<String> startNow,
    required List<String> queued,
    required List<HutatsuDownloadDeferred> deferred,
    required this.effectiveConcurrent,
    required this.effectiveConnections,
    required this.effectiveWifiOnly,
    required this.effectiveBudgetBytes,
    required this.reservedBytes,
  })  : startNow = List.unmodifiable(startNow),
        queued = List.unmodifiable(queued),
        deferred = List.unmodifiable(deferred);

  final HutatsuDownloadPlanBlock? block;
  final List<String> startNow;
  final List<String> queued;
  final List<HutatsuDownloadDeferred> deferred;
  final int effectiveConcurrent;
  final int effectiveConnections;
  final bool effectiveWifiOnly;
  final int effectiveBudgetBytes;

  /// Total byte tercadangkan startNow+queued; item tak
  /// dikenal mencadangkan maxItemBytes penuh.
  final int reservedBytes;

  bool get isBlocked => block != null;
}

final RegExp _opaqueIdPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:-]*$');

bool _isOpaqueId(String value) =>
    value.isNotEmpty &&
    value.length <= 128 &&
    _opaqueIdPattern.hasMatch(value);

/// Rencanakan antrean unduhan host di bawah kebijakan
/// plugin terverifikasi. Deterministik, tanpa network,
/// tanpa mengunduh apa pun: hasil hanya keputusan
/// startNow/queued/deferred untuk host jalankan.
///
/// Urutan alasan tunda: item tidak sah/duplikat/melebihi
/// budget per item/ukuran tak dikenal tanpa izin →
/// lingkungan (offline, Wi-Fi-only, wajib charging) →
/// antrean penuh/budget total. Item yang ditunda karena
/// budget tidak menghentikan item berikutnya yang lebih
/// kecil dan masih muat.
HutatsuDownloadQueuePlan hutatsuPluginPlanDownloadQueue(
  HutatsuPluginGateContext context,
  HutatsuDownloadPolicy policy, {
  required String currentScope,
  required List<HutatsuDownloadQueueItem> items,
  required HutatsuDownloadUserLimits userLimits,
  required HutatsuDownloadEnvironment environment,
}) {
  HutatsuDownloadQueuePlan blocked(HutatsuDownloadPlanBlock block) =>
      HutatsuDownloadQueuePlan(
        block: block,
        startNow: const [],
        queued: const [],
        deferred: const [],
        effectiveConcurrent: 0,
        effectiveConnections: 0,
        effectiveWifiOnly: true,
        effectiveBudgetBytes: 0,
        reservedBytes: 0,
      );

  if (!context.identityLoaded) {
    return blocked(HutatsuDownloadPlanBlock.identityNotLoaded);
  }
  if (context.isKids) {
    return blocked(HutatsuDownloadPlanBlock.kidsProfile);
  }
  if (context.isIncognito) {
    return blocked(HutatsuDownloadPlanBlock.incognito);
  }
  if (hutatsuDownloadPolicyValidate(policy) != null) {
    return blocked(HutatsuDownloadPlanBlock.invalidPolicy);
  }
  if (!_isOpaqueId(currentScope)) {
    return blocked(HutatsuDownloadPlanBlock.invalidScope);
  }
  if (userLimits.maxConcurrentDownloads < 1 ||
      userLimits.maxConcurrentDownloads >
          hutatsuDownloadPolicyMaxConcurrent ||
      userLimits.maxConnectionsPerDownload < 1 ||
      userLimits.maxConnectionsPerDownload >
          hutatsuDownloadPolicyMaxConnections ||
      userLimits.capBytes < 0) {
    return blocked(HutatsuDownloadPlanBlock.invalidUserLimits);
  }
  if (environment.availableBytes < 0) {
    return blocked(HutatsuDownloadPlanBlock.invalidEnvironment);
  }

  // Plugin hanya memperketat: efektif = paling ketat
  // dari kebijakan, pengguna, dan ruang host.
  final effectiveConcurrent =
      policy.maxConcurrentDownloads < userLimits.maxConcurrentDownloads
          ? policy.maxConcurrentDownloads
          : userLimits.maxConcurrentDownloads;
  final effectiveConnections =
      policy.maxConnectionsPerDownload <
              userLimits.maxConnectionsPerDownload
          ? policy.maxConnectionsPerDownload
          : userLimits.maxConnectionsPerDownload;
  final effectiveWifiOnly = policy.wifiOnly || userLimits.wifiOnly;
  var effectiveBudget = policy.maxTotalQueuedBytes;
  if (environment.availableBytes < effectiveBudget) {
    effectiveBudget = environment.availableBytes;
  }
  if (userLimits.capBytes > 0 &&
      userLimits.capBytes < effectiveBudget) {
    effectiveBudget = userLimits.capBytes;
  }

  final deferred = <HutatsuDownloadDeferred>[];
  final candidates = <(int, HutatsuDownloadQueueItem, int)>[];
  final seenIds = <String>{};
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    // Scope lain: tidak direncanakan, tidak dihitung,
    // tidak muncul di hasil (Downloads belum
    // profile-scoped; planner tidak boleh membocorkan
    // keberadaan unduhan profil/akun lain).
    if (item.ownerScope != currentScope) continue;
    if (!_isOpaqueId(item.queueId) ||
        (item.estimatedBytes != null &&
            item.estimatedBytes! < 1)) {
      deferred.add(
        HutatsuDownloadDeferred(
          queueId: item.queueId,
          reason: HutatsuDownloadDeferReason.invalidItem,
        ),
      );
      continue;
    }
    if (!seenIds.add(item.queueId)) {
      deferred.add(
        HutatsuDownloadDeferred(
          queueId: item.queueId,
          reason: HutatsuDownloadDeferReason.duplicateQueueId,
        ),
      );
      continue;
    }
    final estimated = item.estimatedBytes;
    if (estimated != null && estimated > policy.maxItemBytes) {
      deferred.add(
        HutatsuDownloadDeferred(
          queueId: item.queueId,
          reason: HutatsuDownloadDeferReason.overItemBudget,
        ),
      );
      continue;
    }
    if (estimated == null && !policy.allowUnknownSize) {
      deferred.add(
        HutatsuDownloadDeferred(
          queueId: item.queueId,
          reason: HutatsuDownloadDeferReason.unknownSizeNotAllowed,
        ),
      );
      continue;
    }
    // Cadangan jujur: tak dikenal = kasus terburuk.
    candidates.add((i, item, estimated ?? policy.maxItemBytes));
  }

  HutatsuDownloadDeferReason? environmentBlock;
  if (environment.network == HutatsuDownloadNetwork.offline) {
    environmentBlock = HutatsuDownloadDeferReason.offline;
  } else if (effectiveWifiOnly &&
      environment.network != HutatsuDownloadNetwork.wifi) {
    environmentBlock = HutatsuDownloadDeferReason.wifiOnly;
  } else if (policy.requiresCharging && !environment.charging) {
    environmentBlock = HutatsuDownloadDeferReason.chargingRequired;
  }
  if (environmentBlock != null) {
    for (final candidate in candidates) {
      deferred.add(
        HutatsuDownloadDeferred(
          queueId: candidate.$2.queueId,
          reason: environmentBlock,
        ),
      );
    }
    return HutatsuDownloadQueuePlan(
      block: null,
      startNow: const [],
      queued: const [],
      deferred: deferred,
      effectiveConcurrent: effectiveConcurrent,
      effectiveConnections: effectiveConnections,
      effectiveWifiOnly: effectiveWifiOnly,
      effectiveBudgetBytes: effectiveBudget,
      reservedBytes: 0,
    );
  }

  final ordered = [...candidates];
  switch (policy.priorityOrder) {
    case HutatsuDownloadPriorityOrder.fifo:
      break;
    case HutatsuDownloadPriorityOrder.smallestFirst:
      ordered.sort((a, b) {
        final bySize = a.$3.compareTo(b.$3);
        return bySize != 0 ? bySize : a.$1.compareTo(b.$1);
      });
    case HutatsuDownloadPriorityOrder.largestFirst:
      ordered.sort((a, b) {
        final bySize = b.$3.compareTo(a.$3);
        return bySize != 0 ? bySize : a.$1.compareTo(b.$1);
      });
  }

  final admitted = <String>[];
  var reserved = 0;
  for (final candidate in ordered) {
    if (admitted.length >= policy.maxQueueItems) {
      deferred.add(
        HutatsuDownloadDeferred(
          queueId: candidate.$2.queueId,
          reason: HutatsuDownloadDeferReason.queueFull,
        ),
      );
      continue;
    }
    if (reserved + candidate.$3 > effectiveBudget) {
      deferred.add(
        HutatsuDownloadDeferred(
          queueId: candidate.$2.queueId,
          reason: HutatsuDownloadDeferReason.overTotalBudget,
        ),
      );
      continue;
    }
    admitted.add(candidate.$2.queueId);
    reserved += candidate.$3;
  }

  return HutatsuDownloadQueuePlan(
    block: null,
    startNow: admitted.take(effectiveConcurrent).toList(),
    queued: admitted.skip(effectiveConcurrent).toList(),
    deferred: deferred,
    effectiveConcurrent: effectiveConcurrent,
    effectiveConnections: effectiveConnections,
    effectiveWifiOnly: effectiveWifiOnly,
    effectiveBudgetBytes: effectiveBudget,
    reservedBytes: reserved,
  );
}
