/// Install manager plugin/ekstensi terkelola (tahap 2.1).
///
/// Kontrak seam eksekusi dipisah dari manager (contract /
/// implementation / consumer): manager adalah consumer,
/// [HutatsuPluginExecutionSeam] kontraknya, dan
/// [hutatsuPluginDeclarativeInstallSeam] implementasi
/// deklaratif bawaan branch ini. Saat merge dengan seam
/// eksekusi box7 (`hutatsuPluginPrepareExecution`,
/// entrySha256 di manifest), pemanggil wajib menyuntikkan
/// adapter seam itu; manager tidak berubah.
///
/// Aturan keras:
/// - identitas belum termuat / Kids / incognito menolak
///   sebelum seam dipanggil dan sebelum rincian kandidat
///   dipakai;
/// - persetujuan wajib terikat manifest persis DAN pin
///   entrySha256 persis yang disetujui; pin berasal dari
///   index/manifest terverifikasi, pemanggil tidak boleh
///   menghitung pin dari byte yang baru diunduh;
/// - hash artefak (gate fondasi) dan hash entry terhadap
///   pin diverifikasi sebelum entry ditafsirkan seam;
/// - install selalu mulai nonaktif semua profil; enable
///   per profil mengulang gate aktivasi + seam fase load;
/// - versi beda tidak menimpa diam-diam (jalur update
///   2.2), versi sama isi beda = republish ditolak;
/// - disable arah aman selalu boleh; uninstall butuh
///   identitas termuat dan record NSFW tersembunyi dari
///   Kids (tidak bisa dihapus/dilihat profil Anak).
///
/// Nol network, nol kredensial, nol kode pihak ketiga
/// dijalankan: entry hanya dokumen deklaratif yang
/// ditafsirkan host. Provenance official/community tetap
/// klaim pemanggil (caveat fondasi); gate tidak memberi
/// kelonggaran untuk official.
library;

import 'dart:convert';

import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_execution.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';

/// Batas artefak install terkelola (sama update 2.2 dan
/// sideload; lebih ketat dari cap gate fondasi 64 MiB).
const int hutatsuManagedInstallArtifactMaxBytes = 16 * 1024 * 1024;

/// Batas entry deklaratif (sama seam eksekusi box7).
const int hutatsuManagedInstallEntryMaxBytes = 1024 * 1024;

const int hutatsuPluginInstallMaxRecords = 128;
const int hutatsuPluginInstallMaxProfileKeys = 64;
const int hutatsuPluginInstallStateMaxBytes = 64 * 1024 * 1024;
const int hutatsuPluginInstallStateSchemaVersion = 1;

enum HutatsuPluginSeamDecision {
  allowed,
  entryHashMismatch,
  entryInvalid,
  runtimeNotDeclarative,
  identityMismatch,
  hooksNotSubset,
  credentialField,
  duplicateKey,
}

class HutatsuPluginSeamRequest {
  HutatsuPluginSeamRequest({
    required this.context,
    required this.manifest,
    required List<int> entryBytes,
    required this.entrySha256,
    required this.phase,
    required this.enabledForProfile,
  }) : entryBytes = List<int>.unmodifiable(entryBytes);

  final HutatsuPluginGateContext context;
  final HutatsuPluginManifest manifest;
  final List<int> entryBytes;
  final String entrySha256;
  final HutatsuPluginExecutionPhase phase;

  /// Fase load hanya sah bila plugin aktif untuk profil
  /// pemanggil; fase install selalu false.
  final bool enabledForProfile;
}

class HutatsuPluginSeamResult {
  HutatsuPluginSeamResult(
    this.decision, {
    Set<HutatsuPluginCapability> hooks = const {},
  }) : hooks = Set<HutatsuPluginCapability>.unmodifiable(hooks);

  final HutatsuPluginSeamDecision decision;
  final Set<HutatsuPluginCapability> hooks;
  bool get isAllowed =>
      decision == HutatsuPluginSeamDecision.allowed;
}

/// Kontrak seam eksekusi. Implementasi wajib fail-closed
/// dan tidak boleh menjalankan kode pihak ketiga.
typedef HutatsuPluginExecutionSeam =
    HutatsuPluginSeamResult Function(HutatsuPluginSeamRequest request);

/// Implementasi deklaratif bawaan: hash entry terhadap
/// pin diverifikasi ulang sebelum parse, runtime wajib
/// persis `declarative`, identitas entry sama persis
/// manifest, hooks ⊆ kemampuan manifest, field tertutup,
/// kunci duplikat dan field kredensial ditolak.
HutatsuPluginSeamResult hutatsuPluginDeclarativeInstallSeam(
  HutatsuPluginSeamRequest request,
) {
  HutatsuPluginSeamResult reject(HutatsuPluginSeamDecision d) =>
      HutatsuPluginSeamResult(d);
  final bytes = request.entryBytes;
  if (bytes.isEmpty ||
      bytes.length > hutatsuManagedInstallEntryMaxBytes ||
      !hutatsuPluginHasValidByteValues(bytes)) {
    return reject(HutatsuPluginSeamDecision.entryInvalid);
  }
  if (!hutatsuPluginIsSha256(request.entrySha256) ||
      hutatsuPluginSha256Hex(bytes) != request.entrySha256) {
    return reject(HutatsuPluginSeamDecision.entryHashMismatch);
  }
  if (request.phase == HutatsuPluginExecutionPhase.load &&
      !request.enabledForProfile) {
    return reject(HutatsuPluginSeamDecision.entryInvalid);
  }
  final String raw;
  try {
    raw = utf8.decode(bytes);
  } on FormatException {
    return reject(HutatsuPluginSeamDecision.entryInvalid);
  }
  final scan = hutatsuPluginScanJsonKeys(raw);
  if (scan == HutatsuPluginJsonKeyScan.duplicate) {
    return reject(HutatsuPluginSeamDecision.duplicateKey);
  }
  if (scan != HutatsuPluginJsonKeyScan.ok) {
    return reject(HutatsuPluginSeamDecision.entryInvalid);
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return reject(HutatsuPluginSeamDecision.entryInvalid);
  }
  if (decoded is! Map<String, dynamic>) {
    return reject(HutatsuPluginSeamDecision.entryInvalid);
  }
  if (hutatsuPluginHasCredentialField(decoded)) {
    return reject(HutatsuPluginSeamDecision.credentialField);
  }
  const allowedFields = {
    'schemaVersion',
    'id',
    'version',
    'kind',
    'runtime',
    'hooks',
    'provides',
  };
  for (final key in decoded.keys) {
    if (!allowedFields.contains(key)) {
      return reject(HutatsuPluginSeamDecision.entryInvalid);
    }
  }
  final schemaVersion = decoded['schemaVersion'];
  if (schemaVersion is! int || schemaVersion != 1) {
    return reject(HutatsuPluginSeamDecision.entryInvalid);
  }
  if (decoded['runtime'] != 'declarative') {
    return reject(HutatsuPluginSeamDecision.runtimeNotDeclarative);
  }
  final manifest = request.manifest;
  if (decoded['id'] != manifest.id ||
      decoded['version'] != manifest.version ||
      decoded['kind'] != manifest.kind.name) {
    return reject(HutatsuPluginSeamDecision.identityMismatch);
  }
  final hooksRaw = decoded['hooks'];
  if (hooksRaw is! List ||
      hooksRaw.isEmpty ||
      hooksRaw.length > hutatsuPluginMaxCapabilities) {
    return reject(HutatsuPluginSeamDecision.entryInvalid);
  }
  final hooks = <HutatsuPluginCapability>{};
  for (final rawHook in hooksRaw) {
    if (rawHook is! String) {
      return reject(HutatsuPluginSeamDecision.entryInvalid);
    }
    final hook = hutatsuPluginCapabilityFromWire(rawHook);
    if (hook == null || !hooks.add(hook)) {
      return reject(HutatsuPluginSeamDecision.entryInvalid);
    }
    if (!manifest.capabilities.contains(hook)) {
      return reject(HutatsuPluginSeamDecision.hooksNotSubset);
    }
  }
  final provides = decoded['provides'];
  if (provides != null) {
    if (provides is! Map<String, dynamic> || provides.length > 16) {
      return reject(HutatsuPluginSeamDecision.entryInvalid);
    }
    for (final entry in provides.entries) {
      if (entry.value is! bool ||
          !RegExp(r'^[A-Za-z][A-Za-z0-9_]{0,63}$')
              .hasMatch(entry.key) ||
          hutatsuPluginIsCredentialName(entry.key) ||
          hutatsuPluginIsHostControlName(entry.key)) {
        return reject(HutatsuPluginSeamDecision.entryInvalid);
      }
    }
  }
  return HutatsuPluginSeamResult(
    HutatsuPluginSeamDecision.allowed,
    hooks: hooks,
  );
}

class HutatsuPluginInstallRequest {
  HutatsuPluginInstallRequest({
    required this.manifest,
    required this.source,
    required List<int> artifactBytes,
    required List<int> entryBytes,
    required this.entrySha256Pin,
    required this.consentBinding,
    required this.approvedEntrySha256,
    this.sideloadWarningAcknowledged = false,
    this.sideloadExplicitConsent = false,
    this.sideloadExpectedSha256,
  }) : artifactBytes = List<int>.unmodifiable(artifactBytes),
       entryBytes = List<int>.unmodifiable(entryBytes);

  final HutatsuPluginManifest manifest;
  final HutatsuPluginSource source;
  final List<int> artifactBytes;
  final List<int> entryBytes;

  /// Pin entry dari index/manifest terverifikasi.
  final String entrySha256Pin;

  /// Binding persetujuan manifest persis yang ditampilkan.
  final HutatsuPluginConsentBinding? consentBinding;

  /// Pin entry persis yang ikut ditampilkan/disetujui.
  final String? approvedEntrySha256;
  final bool sideloadWarningAcknowledged;
  final bool sideloadExplicitConsent;
  final String? sideloadExpectedSha256;
}

class HutatsuPluginInstallRecord {
  HutatsuPluginInstallRecord({
    required this.manifest,
    required this.source,
    required this.entrySha256,
    required List<int> artifactBytes,
    required List<int> entryBytes,
    Set<String> enabledProfileKeys = const {},
    Set<HutatsuPluginCapability> approvedCapabilities = const {},
    this.sideloadWarningAcknowledged = false,
    this.sideloadExplicitConsent = false,
    this.sideloadExpectedSha256,
  }) : artifactBytes = List<int>.unmodifiable(artifactBytes),
       entryBytes = List<int>.unmodifiable(entryBytes),
       enabledProfileKeys = Set<String>.unmodifiable(
         enabledProfileKeys,
       ),
       approvedCapabilities =
           Set<HutatsuPluginCapability>.unmodifiable(
             approvedCapabilities,
           );

  final HutatsuPluginManifest manifest;
  final HutatsuPluginSource source;
  final String entrySha256;
  final List<int> artifactBytes;
  final List<int> entryBytes;
  final Set<String> enabledProfileKeys;
  final Set<HutatsuPluginCapability> approvedCapabilities;
  final bool sideloadWarningAcknowledged;
  final bool sideloadExplicitConsent;
  final String? sideloadExpectedSha256;

  String get pluginId => manifest.id;

  HutatsuPluginInstallRecord copyWith({
    Set<String>? enabledProfileKeys,
  }) {
    return HutatsuPluginInstallRecord(
      manifest: manifest,
      source: source,
      entrySha256: entrySha256,
      artifactBytes: artifactBytes,
      entryBytes: entryBytes,
      enabledProfileKeys: enabledProfileKeys ?? this.enabledProfileKeys,
      approvedCapabilities: approvedCapabilities,
      sideloadWarningAcknowledged: sideloadWarningAcknowledged,
      sideloadExplicitConsent: sideloadExplicitConsent,
      sideloadExpectedSha256: sideloadExpectedSha256,
    );
  }
}

enum HutatsuManagedInstallDecision {
  installed,
  alreadyInstalled,
  identityNotLoaded,
  kidsProfile,
  incognito,
  consentBindingMissing,
  consentBindingMismatch,
  entryPinMalformed,
  entryPinNotApproved,
  entryEmpty,
  entryTooLarge,
  entryInvalidBytes,
  entryHashMismatch,
  artifactTooLarge,
  alreadyInstalledDifferentVersion,
  republishRejected,
  capacityExceeded,
  gateRejected,
  seamRejected,
  seamFailed,
}

class HutatsuManagedInstallResult {
  const HutatsuManagedInstallResult(
    this.decision, {
    this.record,
    this.gateResult,
    this.seamResult,
  });

  final HutatsuManagedInstallDecision decision;
  final HutatsuPluginInstallRecord? record;
  final HutatsuPluginGateResult? gateResult;
  final HutatsuPluginSeamResult? seamResult;
  bool get isInstalled =>
      decision == HutatsuManagedInstallDecision.installed ||
      decision == HutatsuManagedInstallDecision.alreadyInstalled;
}

enum HutatsuPluginEnableDecision {
  enabled,
  alreadyEnabled,
  notInstalled,
  invalidProfileKey,
  identityNotLoaded,
  kidsProfile,
  incognito,
  recordCorrupt,
  gateRejected,
  seamRejected,
  seamFailed,
}

class HutatsuPluginEnableResult {
  const HutatsuPluginEnableResult(
    this.decision, {
    this.gateResult,
    this.seamResult,
  });

  final HutatsuPluginEnableDecision decision;
  final HutatsuPluginGateResult? gateResult;
  final HutatsuPluginSeamResult? seamResult;
  bool get isEnabled =>
      decision == HutatsuPluginEnableDecision.enabled ||
      decision == HutatsuPluginEnableDecision.alreadyEnabled;
}

enum HutatsuPluginInstallStatus {
  notInstalled,
  installedDisabled,
  enabled,
  enabledButBlocked,
}

enum HutatsuPluginUninstallDecision {
  uninstalled,
  notInstalled,
  identityNotLoaded,
  hiddenForKids,
}

final RegExp _profileKeyPattern = RegExp(
  r'^[A-Za-z0-9][A-Za-z0-9._:@-]{0,127}$',
);

bool hutatsuPluginIsValidProfileKey(String key) =>
    _profileKeyPattern.hasMatch(key);

class HutatsuManagedInstallManager {
  HutatsuManagedInstallManager({
    HutatsuPluginExecutionSeam seam =
        hutatsuPluginDeclarativeInstallSeam,
    List<HutatsuPluginInstallRecord> records = const [],
  }) : _seam = seam,
       _records = _dedupeRecords(records);

  static List<HutatsuPluginInstallRecord> _dedupeRecords(
    List<HutatsuPluginInstallRecord> records,
  ) {
    final seen = <String>{};
    return [
      for (final record in records)
        if (seen.add(record.pluginId)) record,
    ];
  }

  final HutatsuPluginExecutionSeam _seam;
  final List<HutatsuPluginInstallRecord> _records;

  List<HutatsuPluginInstallRecord> get records =>
      List<HutatsuPluginInstallRecord>.unmodifiable(_records);

  HutatsuPluginInstallRecord? recordFor(String pluginId) {
    for (final record in _records) {
      if (record.pluginId == pluginId) return record;
    }
    return null;
  }

  HutatsuManagedInstallResult install(
    HutatsuPluginGateContext context,
    HutatsuPluginInstallRequest request,
  ) {
    HutatsuManagedInstallResult reject(
      HutatsuManagedInstallDecision decision, {
      HutatsuPluginGateResult? gateResult,
      HutatsuPluginSeamResult? seamResult,
    }) => HutatsuManagedInstallResult(
      decision,
      gateResult: gateResult,
      seamResult: seamResult,
    );

    if (!context.identityLoaded) {
      return reject(HutatsuManagedInstallDecision.identityNotLoaded);
    }
    if (context.isKids) {
      return reject(HutatsuManagedInstallDecision.kidsProfile);
    }
    if (context.isIncognito) {
      return reject(HutatsuManagedInstallDecision.incognito);
    }
    final manifest = request.manifest;
    final binding = request.consentBinding;
    if (binding == null) {
      return reject(
        HutatsuManagedInstallDecision.consentBindingMissing,
      );
    }
    if (!binding.matches(manifest)) {
      return reject(
        HutatsuManagedInstallDecision.consentBindingMismatch,
      );
    }
    if (!hutatsuPluginIsSha256(request.entrySha256Pin)) {
      return reject(HutatsuManagedInstallDecision.entryPinMalformed);
    }
    if (request.approvedEntrySha256 != request.entrySha256Pin) {
      return reject(HutatsuManagedInstallDecision.entryPinNotApproved);
    }
    if (request.entryBytes.isEmpty) {
      return reject(HutatsuManagedInstallDecision.entryEmpty);
    }
    if (request.entryBytes.length >
        hutatsuManagedInstallEntryMaxBytes) {
      return reject(HutatsuManagedInstallDecision.entryTooLarge);
    }
    if (!hutatsuPluginHasValidByteValues(request.entryBytes)) {
      return reject(HutatsuManagedInstallDecision.entryInvalidBytes);
    }
    if (request.artifactBytes.length >
        hutatsuManagedInstallArtifactMaxBytes) {
      return reject(HutatsuManagedInstallDecision.artifactTooLarge);
    }
    final existing = recordFor(manifest.id);
    if (existing == null &&
        _records.length >= hutatsuPluginInstallMaxRecords) {
      return reject(HutatsuManagedInstallDecision.capacityExceeded);
    }
    final isSideload =
        request.source == HutatsuPluginSource.manualSideload;
    final gate = hutatsuPluginGate(
      context,
      HutatsuPluginGateRequest(
        manifest: manifest,
        action: isSideload
            ? HutatsuPluginGateAction.sideload
            : HutatsuPluginGateAction.install,
        source: request.source,
        artifactBytes: request.artifactBytes,
        consentBinding: binding,
        sideloadWarningAcknowledged:
            request.sideloadWarningAcknowledged,
        sideloadExplicitConsent: request.sideloadExplicitConsent,
        sideloadExpectedSha256: request.sideloadExpectedSha256,
      ),
    );
    if (!gate.isAllowed) {
      return reject(
        HutatsuManagedInstallDecision.gateRejected,
        gateResult: gate,
      );
    }
    if (hutatsuPluginSha256Hex(request.entryBytes) !=
        request.entrySha256Pin) {
      return reject(HutatsuManagedInstallDecision.entryHashMismatch);
    }
    if (existing != null) {
      final sameVersion =
          hutatsuPluginCompareSemver(
            existing.manifest.version,
            manifest.version,
          ) ==
          0;
      if (!sameVersion) {
        return reject(
          HutatsuManagedInstallDecision
              .alreadyInstalledDifferentVersion,
        );
      }
      final identicalInstall =
          existing.manifest.sha256 == manifest.sha256 &&
          existing.entrySha256 == request.entrySha256Pin &&
          existing.source == request.source &&
          HutatsuPluginConsentBinding.fromManifest(
            existing.manifest,
          ).matches(manifest);
      if (!identicalInstall) {
        return reject(HutatsuManagedInstallDecision.republishRejected);
      }
    }
    final seam = _callSeam(
      HutatsuPluginSeamRequest(
        context: context,
        manifest: manifest,
        entryBytes: request.entryBytes,
        entrySha256: request.entrySha256Pin,
        phase: HutatsuPluginExecutionPhase.install,
        enabledForProfile: false,
      ),
    );
    if (seam == null) {
      return reject(HutatsuManagedInstallDecision.seamFailed);
    }
    if (!seam.isAllowed) {
      return reject(
        HutatsuManagedInstallDecision.seamRejected,
        seamResult: seam,
      );
    }
    if (existing != null) {
      return HutatsuManagedInstallResult(
        HutatsuManagedInstallDecision.alreadyInstalled,
        record: existing,
        seamResult: seam,
      );
    }
    final record = HutatsuPluginInstallRecord(
      manifest: manifest,
      source: request.source,
      entrySha256: request.entrySha256Pin,
      artifactBytes: request.artifactBytes,
      entryBytes: request.entryBytes,
      approvedCapabilities: context.approvedCapabilities
          .intersection(manifest.capabilities.toSet()),
      sideloadWarningAcknowledged:
          isSideload && request.sideloadWarningAcknowledged,
      sideloadExplicitConsent:
          isSideload && request.sideloadExplicitConsent,
      sideloadExpectedSha256: isSideload
          ? request.sideloadExpectedSha256
          : null,
    );
    _records.add(record);
    return HutatsuManagedInstallResult(
      HutatsuManagedInstallDecision.installed,
      record: record,
      seamResult: seam,
    );
  }

  HutatsuPluginEnableResult enable(
    HutatsuPluginGateContext context,
    String pluginId,
    String profileKey,
  ) {
    final checked = _checkLoadable(context, pluginId, profileKey);
    if (checked.decision != null) return checked.decision!;
    final record = checked.record!;
    final alreadyEnabled =
        record.enabledProfileKeys.contains(profileKey);
    final seam = _callSeam(
      HutatsuPluginSeamRequest(
        context: context,
        manifest: record.manifest,
        entryBytes: record.entryBytes,
        entrySha256: record.entrySha256,
        phase: HutatsuPluginExecutionPhase.load,
        enabledForProfile: true,
      ),
    );
    if (seam == null) {
      return const HutatsuPluginEnableResult(
        HutatsuPluginEnableDecision.seamFailed,
      );
    }
    if (!seam.isAllowed) {
      return HutatsuPluginEnableResult(
        HutatsuPluginEnableDecision.seamRejected,
        seamResult: seam,
      );
    }
    if (!alreadyEnabled &&
        record.enabledProfileKeys.length >=
            hutatsuPluginInstallMaxProfileKeys) {
      return const HutatsuPluginEnableResult(
        HutatsuPluginEnableDecision.recordCorrupt,
      );
    }
    if (!alreadyEnabled) {
      _replace(
        record.copyWith(
          enabledProfileKeys: {
            ...record.enabledProfileKeys,
            profileKey,
          },
        ),
      );
    }
    return HutatsuPluginEnableResult(
      alreadyEnabled
          ? HutatsuPluginEnableDecision.alreadyEnabled
          : HutatsuPluginEnableDecision.enabled,
      seamResult: seam,
    );
  }

  /// Seam fase load untuk pemakaian nyata: hanya plugin
  /// yang sudah aktif untuk profil ini, gate + integritas
  /// + seam diulang dari byte tersimpan.
  HutatsuPluginEnableResult prepareLoad(
    HutatsuPluginGateContext context,
    String pluginId,
    String profileKey,
  ) {
    final checked = _checkLoadable(context, pluginId, profileKey);
    if (checked.decision != null) return checked.decision!;
    final record = checked.record!;
    if (!record.enabledProfileKeys.contains(profileKey)) {
      return const HutatsuPluginEnableResult(
        HutatsuPluginEnableDecision.notInstalled,
      );
    }
    final seam = _callSeam(
      HutatsuPluginSeamRequest(
        context: context,
        manifest: record.manifest,
        entryBytes: record.entryBytes,
        entrySha256: record.entrySha256,
        phase: HutatsuPluginExecutionPhase.load,
        enabledForProfile: true,
      ),
    );
    if (seam == null) {
      return const HutatsuPluginEnableResult(
        HutatsuPluginEnableDecision.seamFailed,
      );
    }
    if (!seam.isAllowed) {
      return HutatsuPluginEnableResult(
        HutatsuPluginEnableDecision.seamRejected,
        seamResult: seam,
      );
    }
    return HutatsuPluginEnableResult(
      HutatsuPluginEnableDecision.enabled,
      seamResult: seam,
    );
  }

  /// Arah aman: selalu boleh, termasuk Kids/incognito/
  /// identitas belum termuat. Kunci tidak sah mematikan
  /// semua profil.
  bool disable(String pluginId, String profileKey) {
    final record = recordFor(pluginId);
    if (record == null) return false;
    if (!hutatsuPluginIsValidProfileKey(profileKey)) {
      _replace(record.copyWith(enabledProfileKeys: const {}));
      return true;
    }
    if (!record.enabledProfileKeys.contains(profileKey)) {
      return false;
    }
    _replace(
      record.copyWith(
        enabledProfileKeys: {...record.enabledProfileKeys}
          ..remove(profileKey),
      ),
    );
    return true;
  }

  HutatsuPluginUninstallDecision uninstall(
    HutatsuPluginGateContext context,
    String pluginId,
  ) {
    if (!context.identityLoaded) {
      return HutatsuPluginUninstallDecision.identityNotLoaded;
    }
    final record = recordFor(pluginId);
    if (record == null) {
      return HutatsuPluginUninstallDecision.notInstalled;
    }
    if (context.isKids && record.manifest.nsfw) {
      return HutatsuPluginUninstallDecision.hiddenForKids;
    }
    _records.remove(record);
    return HutatsuPluginUninstallDecision.uninstalled;
  }

  HutatsuPluginInstallStatus status(
    HutatsuPluginGateContext context,
    String pluginId,
    String profileKey,
  ) {
    final record = recordFor(pluginId);
    if (record == null) {
      return HutatsuPluginInstallStatus.notInstalled;
    }
    if (record.manifest.nsfw &&
        (!context.identityLoaded || context.isKids)) {
      return HutatsuPluginInstallStatus.notInstalled;
    }
    final enabled =
        hutatsuPluginIsValidProfileKey(profileKey) &&
        record.enabledProfileKeys.contains(profileKey);
    if (!enabled) {
      return HutatsuPluginInstallStatus.installedDisabled;
    }
    if (!context.identityLoaded ||
        context.isKids ||
        context.isIncognito ||
        (record.manifest.nsfw && !context.adultToggle18) ||
        !_recordIntegrityOk(record)) {
      return HutatsuPluginInstallStatus.enabledButBlocked;
    }
    return HutatsuPluginInstallStatus.enabled;
  }

  /// Serialisasi state device-local (di luar backup).
  /// Null bila dokumen melewati cap; pemanggil wajib
  /// menyimpan per record, bukan memaksa dokumen raksasa.
  String? encodeState() {
    final doc = <String, Object?>{
      'schemaVersion': hutatsuPluginInstallStateSchemaVersion,
      'records': [for (final record in _records) _recordToJson(record)],
    };
    final raw = jsonEncode(doc);
    if (utf8.encode(raw).length >
        hutatsuPluginInstallStateMaxBytes) {
      return null;
    }
    return raw;
  }

  /// Parse state ketat: dokumen rusak apa pun = null,
  /// tidak pernah setengah dimuat.
  static HutatsuManagedInstallManager? decodeState(
    String raw, {
    HutatsuPluginExecutionSeam seam =
        hutatsuPluginDeclarativeInstallSeam,
  }) {
    if (raw.length > hutatsuPluginInstallStateMaxBytes ||
        utf8.encode(raw).length >
            hutatsuPluginInstallStateMaxBytes) {
      return null;
    }
    if (hutatsuPluginScanJsonKeys(raw) !=
        HutatsuPluginJsonKeyScan.ok) {
      return null;
    }
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, dynamic> ||
        hutatsuPluginHasCredentialField(decoded)) {
      return null;
    }
    if (decoded.keys.length != 2 ||
        decoded.keys.toSet().difference({
          'schemaVersion',
          'records',
        }).isNotEmpty) {
      return null;
    }
    if (decoded['schemaVersion'] !=
        hutatsuPluginInstallStateSchemaVersion) {
      return null;
    }
    final recordsRaw = decoded['records'];
    if (recordsRaw is! List ||
        recordsRaw.length > hutatsuPluginInstallMaxRecords) {
      return null;
    }
    final records = <HutatsuPluginInstallRecord>[];
    final seenIds = <String>{};
    for (final rawRecord in recordsRaw) {
      final record = _recordFromJson(rawRecord);
      if (record == null || !seenIds.add(record.pluginId)) {
        return null;
      }
      records.add(record);
    }
    return HutatsuManagedInstallManager(seam: seam, records: records);
  }

  ({HutatsuPluginEnableResult? decision, HutatsuPluginInstallRecord? record})
  _checkLoadable(
    HutatsuPluginGateContext context,
    String pluginId,
    String profileKey,
  ) {
    HutatsuPluginEnableResult reject(
      HutatsuPluginEnableDecision decision, {
      HutatsuPluginGateResult? gateResult,
    }) => HutatsuPluginEnableResult(decision, gateResult: gateResult);
    if (!hutatsuPluginIsValidProfileKey(profileKey)) {
      return (
        decision: reject(
          HutatsuPluginEnableDecision.invalidProfileKey,
        ),
        record: null,
      );
    }
    if (!context.identityLoaded) {
      return (
        decision: reject(
          HutatsuPluginEnableDecision.identityNotLoaded,
        ),
        record: null,
      );
    }
    if (context.isKids) {
      return (
        decision: reject(HutatsuPluginEnableDecision.kidsProfile),
        record: null,
      );
    }
    if (context.isIncognito) {
      return (
        decision: reject(HutatsuPluginEnableDecision.incognito),
        record: null,
      );
    }
    final record = recordFor(pluginId);
    if (record == null) {
      return (
        decision: reject(HutatsuPluginEnableDecision.notInstalled),
        record: null,
      );
    }
    if (!_recordIntegrityOk(record)) {
      return (
        decision: reject(HutatsuPluginEnableDecision.recordCorrupt),
        record: null,
      );
    }
    final isSideload =
        record.source == HutatsuPluginSource.manualSideload;
    final gate = hutatsuPluginGate(
      context,
      HutatsuPluginGateRequest(
        manifest: record.manifest,
        action: isSideload
            ? HutatsuPluginGateAction.sideload
            : HutatsuPluginGateAction.activate,
        source: record.source,
        artifactBytes: record.artifactBytes,
        consentBinding: HutatsuPluginConsentBinding.fromManifest(
          record.manifest,
        ),
        sideloadWarningAcknowledged:
            record.sideloadWarningAcknowledged,
        sideloadExplicitConsent: record.sideloadExplicitConsent,
        sideloadExpectedSha256: record.sideloadExpectedSha256,
      ),
    );
    if (!gate.isAllowed) {
      return (
        decision: reject(
          HutatsuPluginEnableDecision.gateRejected,
          gateResult: gate,
        ),
        record: null,
      );
    }
    return (decision: null, record: record);
  }

  HutatsuPluginSeamResult? _callSeam(HutatsuPluginSeamRequest request) {
    try {
      return _seam(request);
    } catch (_) {
      return null;
    }
  }

  void _replace(HutatsuPluginInstallRecord record) {
    final index = _records.indexWhere(
      (r) => r.pluginId == record.pluginId,
    );
    if (index >= 0) _records[index] = record;
  }

  bool _recordIntegrityOk(HutatsuPluginInstallRecord record) {
    final manifest = record.manifest;
    if (hutatsuPluginValidateManifestStructure(manifest) != null) {
      return false;
    }
    if (!hutatsuPluginIsSha256(record.entrySha256)) return false;
    if (record.artifactBytes.isEmpty ||
        record.artifactBytes.length >
            hutatsuManagedInstallArtifactMaxBytes ||
        record.entryBytes.isEmpty ||
        record.entryBytes.length >
            hutatsuManagedInstallEntryMaxBytes ||
        !hutatsuPluginHasValidByteValues(record.artifactBytes) ||
        !hutatsuPluginHasValidByteValues(record.entryBytes)) {
      return false;
    }
    if (hutatsuPluginSha256Hex(record.artifactBytes) !=
        manifest.sha256) {
      return false;
    }
    if (hutatsuPluginSha256Hex(record.entryBytes) !=
        record.entrySha256) {
      return false;
    }
    if (record.enabledProfileKeys.length >
            hutatsuPluginInstallMaxProfileKeys ||
        !record.enabledProfileKeys.every(
          hutatsuPluginIsValidProfileKey,
        )) {
      return false;
    }
    if (!record.approvedCapabilities.containsAll(
      manifest.sensitiveCapabilities,
    )) {
      return false;
    }
    if (!manifest.capabilities.toSet().containsAll(
      record.approvedCapabilities,
    )) {
      return false;
    }
    final isSideload =
        record.source == HutatsuPluginSource.manualSideload;
    if (isSideload) {
      return record.sideloadWarningAcknowledged &&
          record.sideloadExplicitConsent &&
          record.sideloadExpectedSha256 == manifest.sha256;
    }
    return !record.sideloadWarningAcknowledged &&
        !record.sideloadExplicitConsent &&
        record.sideloadExpectedSha256 == null;
  }

  Map<String, Object?> _recordToJson(
    HutatsuPluginInstallRecord record,
  ) {
    final manifest = record.manifest;
    return <String, Object?>{
      'manifest': <String, Object?>{
        'schemaVersion': manifest.schemaVersion,
        'id': manifest.id,
        'name': manifest.name,
        'version': manifest.version,
        'kind': manifest.kind.name,
        'capabilities': [
          for (final c in manifest.capabilities) c.wireName,
        ],
        'entry': manifest.entryUrl,
        'artifact': manifest.artifactUrl,
        'sha256': manifest.sha256,
        'entrySha256': manifest.entrySha256,
        'nsfw': manifest.nsfw,
        'minAppVersion': manifest.minAppVersion,
        if (manifest.author != null) 'author': manifest.author,
        if (manifest.homepageUrl != null)
          'homepage': manifest.homepageUrl,
      },
      'source': record.source.name,
      'entrySha256': record.entrySha256,
      'artifactBase64': base64Encode(record.artifactBytes),
      'entryBase64': base64Encode(record.entryBytes),
      'enabledProfileKeys': record.enabledProfileKeys.toList()..sort(),
      'approvedCapabilities': [
        for (final c in record.approvedCapabilities) c.wireName,
      ]..sort(),
      'sideloadWarningAcknowledged':
          record.sideloadWarningAcknowledged,
      'sideloadExplicitConsent': record.sideloadExplicitConsent,
      'sideloadExpectedSha256': record.sideloadExpectedSha256,
    };
  }

  static HutatsuPluginInstallRecord? _recordFromJson(Object? raw) {
    if (raw is! Map<String, dynamic> ||
        hutatsuPluginHasCredentialField(raw)) {
      return null;
    }
    const fields = {
      'manifest',
      'source',
      'entrySha256',
      'artifactBase64',
      'entryBase64',
      'enabledProfileKeys',
      'approvedCapabilities',
      'sideloadWarningAcknowledged',
      'sideloadExplicitConsent',
      'sideloadExpectedSha256',
    };
    if (raw.keys.length != fields.length ||
        raw.keys.toSet().difference(fields).isNotEmpty) {
      return null;
    }
    final manifestRaw = raw['manifest'];
    if (manifestRaw is! Map<String, dynamic>) return null;
    final manifestResult = hutatsuPluginManifestFromMap(manifestRaw);
    final manifest = manifestResult.manifest;
    if (manifest == null) return null;
    // Manifest tersimpan wajib kanonik persis hasil parser.
    if (manifest.entryUrl != manifestRaw['entry'] ||
        manifest.artifactUrl != manifestRaw['artifact'] ||
        manifest.homepageUrl != manifestRaw['homepage']) {
      return null;
    }
    HutatsuPluginSource? source;
    for (final candidate in HutatsuPluginSource.values) {
      if (candidate.name == raw['source']) source = candidate;
    }
    if (source == null) return null;
    final entrySha256 = raw['entrySha256'];
    if (entrySha256 is! String ||
        !hutatsuPluginIsSha256(entrySha256)) {
      return null;
    }
    final artifactBytes = _decodeBase64Strict(
      raw['artifactBase64'],
      hutatsuManagedInstallArtifactMaxBytes,
    );
    final entryBytes = _decodeBase64Strict(
      raw['entryBase64'],
      hutatsuManagedInstallEntryMaxBytes,
    );
    if (artifactBytes == null || entryBytes == null) return null;
    final enabledRaw = raw['enabledProfileKeys'];
    if (enabledRaw is! List ||
        enabledRaw.length > hutatsuPluginInstallMaxProfileKeys) {
      return null;
    }
    final enabled = <String>{};
    for (final key in enabledRaw) {
      if (key is! String ||
          !hutatsuPluginIsValidProfileKey(key) ||
          !enabled.add(key)) {
        return null;
      }
    }
    final approvedRaw = raw['approvedCapabilities'];
    if (approvedRaw is! List ||
        approvedRaw.length > hutatsuPluginMaxCapabilities) {
      return null;
    }
    final approved = <HutatsuPluginCapability>{};
    for (final wire in approvedRaw) {
      if (wire is! String) return null;
      final capability = hutatsuPluginCapabilityFromWire(wire);
      if (capability == null || !approved.add(capability)) {
        return null;
      }
    }
    final warning = raw['sideloadWarningAcknowledged'];
    final consent = raw['sideloadExplicitConsent'];
    final sideloadHash = raw['sideloadExpectedSha256'];
    if (warning is! bool ||
        consent is! bool ||
        (sideloadHash != null && sideloadHash is! String)) {
      return null;
    }
    final record = HutatsuPluginInstallRecord(
      manifest: manifest,
      source: source,
      entrySha256: entrySha256,
      artifactBytes: artifactBytes,
      entryBytes: entryBytes,
      enabledProfileKeys: enabled,
      approvedCapabilities: approved,
      sideloadWarningAcknowledged: warning,
      sideloadExplicitConsent: consent,
      sideloadExpectedSha256: sideloadHash as String?,
    );
    final probe = HutatsuManagedInstallManager(records: [record]);
    return probe._recordIntegrityOk(record) ? record : null;
  }

  static List<int>? _decodeBase64Strict(Object? raw, int maxBytes) {
    if (raw is! String || raw.isEmpty || raw.length % 4 != 0) {
      return null;
    }
    final maxLength = ((maxBytes + 2) ~/ 3) * 4;
    if (raw.length > maxLength) return null;
    if (!RegExp(r'^[A-Za-z0-9+/]+={0,2}$').hasMatch(raw)) {
      return null;
    }
    List<int> decoded;
    try {
      decoded = base64Decode(raw);
    } on FormatException {
      return null;
    }
    if (decoded.isEmpty || decoded.length > maxBytes) return null;
    if (base64Encode(decoded) != raw) return null;
    return decoded;
  }
}
