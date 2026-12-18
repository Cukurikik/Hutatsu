/// Seam eksekusi plugin, fail-closed, deklaratif saja.
///
/// Satu gerbang untuk DUA fase, supaya hash entry tidak
/// hanya diperiksa sekali:
/// - [HutatsuPluginExecutionPhase.install]: sebelum plugin
///   tercatat terpasang, gate fondasi penuh + hash artefak
///   + hash entry terhadap `entrySha256` manifest +
///   identitas entry terikat manifest.
/// - [HutatsuPluginExecutionPhase.load]: sebelum plugin
///   aktif dipakai profil, SEMUA pemeriksaan yang sama
///   diulang dari byte tersimpan (gate aktivasi/sideload,
///   hash artefak, hash entry, identitas), ditambah plugin
///   wajib enabled untuk profil ini. Byte yang berubah
///   sesudah install tidak pernah sampai ke host.
///
/// Yang "dijalankan" hanya rencana deklaratif terverifikasi
/// ([HutatsuPluginDeclarativePlan]): host menafsirkan hook
/// yang terdaftar di rencana, plugin tidak menyerahkan
/// kode. Runtime non-deklaratif ditolak parser entry.
/// Plugin tanpa kredensial (field kredensial ditolak di
/// manifest dan entry), Kids/incognito/identitas belum
/// termuat fail-closed lewat gate fondasi.
///
/// CAVEAT SEAM: pemanggil wajib menyediakan byte artefak/
/// entry tersimpan dan consent tercatat apa adanya, dan
/// host wajib hanya memanggil hook yang
/// [HutatsuPluginDeclarativePlan.allowsHook] izinkan.
/// Provenance sumber tetap klaim pemanggil (lihat gate).
library;

import 'cast/hutatsu_plugin_cast.dart';
import 'extension/hutatsu_plugin_extension_catalog.dart';
import 'hutatsu_plugin_artifact.dart';
import 'hutatsu_plugin_entry.dart';
import 'hutatsu_plugin_gate.dart';
import 'hutatsu_plugin_manifest.dart';
import 'hutatsu_plugin_operations.dart';
import 'metadata/hutatsu_plugin_poster.dart';
import 'metadata/hutatsu_plugin_rating.dart';
import 'profile_security/hutatsu_plugin_profile_security.dart';

enum HutatsuPluginExecutionPhase { install, load }

enum HutatsuPluginExecutionDecision {
  allowed,

  /// Gate fondasi menolak; rincian di gateResult.
  gateRejected,

  /// Fase load: plugin tidak enabled untuk profil ini.
  notEnabledForProfile,
  entryMissing,
  entryEmpty,
  entryTooLarge,
  entryInvalidBytes,
  entryHashMismatch,

  /// Entry lolos hash tetapi dokumennya ditolak parser
  /// atau tidak terikat identitas manifest; rincian di
  /// entryReject.
  entryInvalid,

  /// Hook sensitif entry belum disetujui eksplisit
  /// (pertahanan berlapis di atas gate fondasi).
  sensitiveHookNotApproved,
}

class HutatsuPluginExecutionRequest {
  HutatsuPluginExecutionRequest({
    required this.manifest,
    this.source = HutatsuPluginSource.officialIndex,
    List<int>? artifactBytes,
    List<int>? entryBytes,
    this.consentBinding,
    this.sideloadWarningAcknowledged = false,
    this.sideloadExplicitConsent = false,
    this.sideloadExpectedSha256,
    this.enabledForProfile = false,
  })  : artifactBytes =
            artifactBytes == null ? null : List.unmodifiable(artifactBytes),
        entryBytes =
            entryBytes == null ? null : List.unmodifiable(entryBytes);

  final HutatsuPluginManifest manifest;
  final HutatsuPluginSource source;

  /// Salinan defensif tak bisa diubah; mutasi list asal
  /// sesudah permintaan dibuat tidak mengubah byte yang
  /// diverifikasi.
  final List<int>? artifactBytes;
  final List<int>? entryBytes;
  final HutatsuPluginConsentBinding? consentBinding;
  final bool sideloadWarningAcknowledged;
  final bool sideloadExplicitConsent;
  final String? sideloadExpectedSha256;

  /// Fase load saja: plugin enabled untuk profil aktif.
  /// Default false = fail-closed; fase install mengabaikan
  /// nilai ini (terpasang tidak berarti aktif).
  final bool enabledForProfile;
}

/// Rencana deklaratif terverifikasi: satu-satunya hasil
/// seam eksekusi. Tidak membawa kode, kredensial, atau
/// akses apa pun; host hanya boleh memanggil hook yang
/// [allowsHook] izinkan.
class HutatsuPluginDeclarativePlan {
  HutatsuPluginDeclarativePlan({
    required this.pluginId,
    required this.version,
    required this.kind,
    required Set<HutatsuPluginCapability> hooks,
    required Set<HutatsuPluginCapability> capabilities,
    required Map<String, bool> provides,
    Map<HutatsuPluginOperationKind, HutatsuPluginOperationSpec>
        operations = const {},
    this.castProfile,
    this.lockPolicy,
    this.posterProfile,
    this.ratingProfile,
    this.extensionCatalogProfile,
    this.nsfw = false,
  })  : hooks = Set.unmodifiable(hooks),
        capabilities = Set.unmodifiable(capabilities),
        provides = Map.unmodifiable(provides),
        operations = Map.unmodifiable(operations);

  final String pluginId;
  final String version;
  final HutatsuPluginKind kind;
  final Set<HutatsuPluginCapability> hooks;
  final Set<HutatsuPluginCapability> capabilities;
  final Map<String, bool> provides;

  /// Operasi deklaratif terverifikasi dari entry; executor
  /// hanya menjalankan operasi di peta ini.
  final Map<HutatsuPluginOperationKind, HutatsuPluginOperationSpec>
      operations;

  /// Profil target cast terverifikasi dari entry
  /// (kind=cast saja); planner sesi cast hanya memakai
  /// profil di rencana ini.
  final HutatsuPluginCastProfile? castProfile;

  /// Kebijakan kunci pengetat terverifikasi dari entry
  /// (kind=profileSecurity saja); planner kebijakan hanya
  /// memakai kebijakan di rencana ini.
  final HutatsuPluginLockPolicy? lockPolicy;

  /// Profil poster/artwork terverifikasi dari entry
  /// (kind=metadata saja); planner poster hanya memakai
  /// profil di rencana ini.
  final HutatsuPluginPosterProfile? posterProfile;

  /// Profil rating terverifikasi dari entry
  /// (kind=metadata saja); planner rating hanya memakai
  /// profil di rencana ini.
  final HutatsuPluginRatingProfile? ratingProfile;

  /// Profil katalog ekstensi terverifikasi dari entry
  /// (kind=extension saja); planner katalog hanya
  /// memakai profil di rencana ini.
  final HutatsuPluginExtCatalogProfile? extensionCatalogProfile;

  /// Flag NSFW manifest terverifikasi; executor menahan
  /// plugin NSFW utuh bila toggle 18+ mati.
  final bool nsfw;

  /// Fail-closed: hook wajib terdaftar di entry DAN di
  /// kemampuan manifest yang disetujui.
  bool allowsHook(HutatsuPluginCapability capability) =>
      hooks.contains(capability) && capabilities.contains(capability);
}

class HutatsuPluginExecutionResult {
  const HutatsuPluginExecutionResult(
    this.decision, {
    this.gateResult,
    this.entryReject,
    this.plan,
  });

  final HutatsuPluginExecutionDecision decision;
  final HutatsuPluginGateResult? gateResult;
  final HutatsuPluginEntryReject? entryReject;
  final HutatsuPluginDeclarativePlan? plan;

  bool get isAllowed =>
      decision == HutatsuPluginExecutionDecision.allowed && plan != null;

  String get message => switch (decision) {
        HutatsuPluginExecutionDecision.allowed =>
          'Plugin deklaratif terverifikasi dan boleh dipakai.',
        HutatsuPluginExecutionDecision.gateRejected =>
          gateResult?.message ?? 'Plugin ditahan gate keamanan.',
        HutatsuPluginExecutionDecision.notEnabledForProfile =>
          'Plugin tidak aktif untuk profil ini, ditahan.',
        HutatsuPluginExecutionDecision.entryMissing =>
          'Entry plugin belum tersedia, ditahan.',
        HutatsuPluginExecutionDecision.entryEmpty =>
          'Entry plugin kosong, ditahan.',
        HutatsuPluginExecutionDecision.entryTooLarge =>
          'Entry plugin terlalu besar, ditahan.',
        HutatsuPluginExecutionDecision.entryInvalidBytes =>
          'Byte entry plugin di luar rentang 0..255, ditahan.',
        HutatsuPluginExecutionDecision.entryHashMismatch =>
          'Hash entry plugin tidak cocok dengan manifest, ditahan.',
        HutatsuPluginExecutionDecision.entryInvalid => entryReject == null
            ? 'Entry plugin tidak sah, ditahan.'
            : hutatsuPluginEntryRejectMessage(entryReject!),
        HutatsuPluginExecutionDecision.sensitiveHookNotApproved =>
          'Hook sensitif plugin belum disetujui satu per satu, '
              'ditahan.',
      };
}

/// Gerbang seam eksekusi untuk fase install dan load.
/// Urutan fail-closed: gate fondasi penuh (identitas,
/// Kids, incognito, manifest, URL, NSFW, consent terikat
/// manifest termasuk entrySha256, sideload, hash artefak)
/// → enabled profil (load) → keberadaan/ukuran/byte entry
/// → hash entry terhadap manifest → parse deklaratif →
/// identitas entry terikat manifest → hook sensitif
/// disetujui. Rencana hanya lahir bila semuanya lolos.
HutatsuPluginExecutionResult hutatsuPluginPrepareExecution(
  HutatsuPluginGateContext context,
  HutatsuPluginExecutionRequest request, {
  required HutatsuPluginExecutionPhase phase,
}) {
  final isSideload = request.source == HutatsuPluginSource.manualSideload;
  // Load sideload mengulang gate sideload penuh dari
  // consent tercatat (peringatan + persetujuan + hash
  // eksplisit), bukan jalur aktivasi longgar.
  final action = isSideload
      ? HutatsuPluginGateAction.sideload
      : phase == HutatsuPluginExecutionPhase.install
          ? HutatsuPluginGateAction.install
          : HutatsuPluginGateAction.activate;
  final gateResult = hutatsuPluginGate(
    context,
    HutatsuPluginGateRequest(
      manifest: request.manifest,
      action: action,
      source: request.source,
      artifactBytes: request.artifactBytes,
      consentBinding: request.consentBinding,
      sideloadWarningAcknowledged: request.sideloadWarningAcknowledged,
      sideloadExplicitConsent: request.sideloadExplicitConsent,
      sideloadExpectedSha256: request.sideloadExpectedSha256,
    ),
  );
  if (!gateResult.isAllowed) {
    return HutatsuPluginExecutionResult(
      HutatsuPluginExecutionDecision.gateRejected,
      gateResult: gateResult,
    );
  }
  if (phase == HutatsuPluginExecutionPhase.load &&
      !request.enabledForProfile) {
    return const HutatsuPluginExecutionResult(
      HutatsuPluginExecutionDecision.notEnabledForProfile,
    );
  }
  final entryBytes = request.entryBytes;
  if (entryBytes == null) {
    return const HutatsuPluginExecutionResult(
      HutatsuPluginExecutionDecision.entryMissing,
    );
  }
  if (entryBytes.isEmpty) {
    return const HutatsuPluginExecutionResult(
      HutatsuPluginExecutionDecision.entryEmpty,
    );
  }
  if (entryBytes.length > hutatsuPluginEntryMaxBytes) {
    return const HutatsuPluginExecutionResult(
      HutatsuPluginExecutionDecision.entryTooLarge,
    );
  }
  if (!hutatsuPluginHasValidByteValues(entryBytes)) {
    return const HutatsuPluginExecutionResult(
      HutatsuPluginExecutionDecision.entryInvalidBytes,
    );
  }
  // Hash dulu, parse kemudian: byte yang tidak terikat
  // manifest tidak pernah ditafsirkan.
  final hashVerdict = hutatsuPluginVerifyArtifact(
    bytes: entryBytes,
    expectedSha256: request.manifest.entrySha256,
  );
  if (hashVerdict != HutatsuPluginHashVerdict.match) {
    return HutatsuPluginExecutionResult(
      switch (hashVerdict) {
        HutatsuPluginHashVerdict.emptyArtifact =>
          HutatsuPluginExecutionDecision.entryEmpty,
        HutatsuPluginHashVerdict.tooLarge =>
          HutatsuPluginExecutionDecision.entryTooLarge,
        HutatsuPluginHashVerdict.invalidBytes =>
          HutatsuPluginExecutionDecision.entryInvalidBytes,
        _ => HutatsuPluginExecutionDecision.entryHashMismatch,
      },
    );
  }
  final entryResult = hutatsuPluginParseEntry(entryBytes);
  final entry = entryResult.entry;
  if (entry == null) {
    return HutatsuPluginExecutionResult(
      HutatsuPluginExecutionDecision.entryInvalid,
      entryReject: entryResult.reject,
    );
  }
  final bindingReject =
      hutatsuPluginEntryManifestReject(entry, request.manifest);
  if (bindingReject != null) {
    return HutatsuPluginExecutionResult(
      HutatsuPluginExecutionDecision.entryInvalid,
      entryReject: bindingReject,
    );
  }
  final unapprovedSensitive = entry.hooks
      .where((hook) => hook.isSensitive)
      .toSet()
      .difference(context.approvedCapabilities);
  if (unapprovedSensitive.isNotEmpty) {
    return const HutatsuPluginExecutionResult(
      HutatsuPluginExecutionDecision.sensitiveHookNotApproved,
    );
  }
  return HutatsuPluginExecutionResult(
    HutatsuPluginExecutionDecision.allowed,
    plan: HutatsuPluginDeclarativePlan(
      pluginId: request.manifest.id,
      version: request.manifest.version,
      kind: request.manifest.kind,
      hooks: entry.hooks.toSet(),
      capabilities: request.manifest.capabilities.toSet(),
      provides: entry.provides,
      operations: entry.operations,
      castProfile: entry.castProfile,
      lockPolicy: entry.lockPolicy,
      posterProfile: entry.posterProfile,
      ratingProfile: entry.ratingProfile,
      extensionCatalogProfile: entry.extensionCatalogProfile,
      nsfw: request.manifest.nsfw,
    ),
  );
}
