/// Gate pasang/aktifkan/sideload plugin, fail-closed.
///
/// Urutan pemeriksaan: identitas profil belum termuat →
/// Kids → incognito → manifest rusak struktural / versi
/// aplikasi terlalu lama → sumber non-https/user-info/
/// privat (entry, artifact, homepage) → blacklist domain
/// → NSFW tanpa toggle 18+ → kemampuan sensitif tanpa
/// persetujuan eksplisit per kemampuan → sideload tanpa
/// peringatan/persetujuan eksplisit → hash artefak belum/
/// rusak/tidak cocok (sideload: hash eksplisit wajib).
///
/// Permintaan terikat pada SATU manifest utuh: id, jenis,
/// kemampuan, flag NSFW, URL, dan hash semuanya dibaca
/// dari manifest yang sama. Manifest yang dibangun manual
/// melewati parser tetap divalidasi ulang di sini.
library;

import 'hutatsu_plugin_artifact.dart';
import 'hutatsu_plugin_manifest.dart';
import 'hutatsu_plugin_url.dart';

enum HutatsuPluginGateAction { install, activate, sideload }

enum HutatsuPluginSource {
  officialIndex,
  communityVerified,
  manualSideload,
}

enum HutatsuPluginGateDecision {
  allowed,
  identityNotLoaded,
  kidsProfile,
  incognito,
  manifestInvalid,
  appVersionTooOld,
  nonHttpsUrl,
  privateHost,
  blacklistedHost,
  nsfwNeedsAdultToggle,
  sensitiveCapabilityNotApproved,
  sideloadSourceMismatch,
  sideloadWarningNotAcknowledged,
  sideloadConsentMissing,
  artifactMissing,
  artifactEmpty,
  hashMissing,
  hashMalformed,
  hashMismatch,
  sideloadHashMissing,
  sideloadHashMalformed,
  sideloadHashMismatch,
}

class HutatsuPluginGateContext {
  const HutatsuPluginGateContext({
    required this.identityLoaded,
    required this.isKids,
    required this.isIncognito,
    required this.adultToggle18,
    required this.currentAppVersion,
    this.approvedCapabilities = const {},
  });

  final bool identityLoaded;
  final bool isKids;
  final bool isIncognito;

  /// Toggle 18+ eksplisit pada profil dewasa.
  final bool adultToggle18;

  /// Versi aplikasi berjalan (semver) untuk minAppVersion.
  final String currentAppVersion;

  /// Persetujuan eksplisit per kemampuan sensitif.
  final Set<HutatsuPluginCapability> approvedCapabilities;
}

class HutatsuPluginGateRequest {
  const HutatsuPluginGateRequest({
    required this.manifest,
    required this.action,
    this.source = HutatsuPluginSource.officialIndex,
    this.artifactBytes,
    this.sideloadWarningAcknowledged = false,
    this.sideloadExplicitConsent = false,
    this.sideloadExpectedSha256,
  });

  final HutatsuPluginManifest manifest;
  final HutatsuPluginGateAction action;
  final HutatsuPluginSource source;
  final List<int>? artifactBytes;

  /// Sideload manual: pengguna sudah melihat peringatan
  /// risiko plugin dari luar index resmi.
  final bool sideloadWarningAcknowledged;

  /// Sideload manual: persetujuan eksplisit pengguna.
  final bool sideloadExplicitConsent;

  /// Sideload manual: hash SHA-256 yang dinyatakan
  /// eksplisit pengguna dari sumber tepercaya; wajib ada
  /// dan wajib sama dengan hash manifest. Tanpa hash,
  /// sideload ditolak.
  final String? sideloadExpectedSha256;
}

class HutatsuPluginGateResult {
  const HutatsuPluginGateResult(
    this.decision, {
    this.missingCapabilities = const {},
    this.manifestReject,
  });

  final HutatsuPluginGateDecision decision;

  /// Kemampuan sensitif yang belum disetujui eksplisit,
  /// terisi pada keputusan sensitiveCapabilityNotApproved.
  final Set<HutatsuPluginCapability> missingCapabilities;

  /// Rincian kerusakan manifest pada keputusan
  /// manifestInvalid.
  final HutatsuPluginManifestReject? manifestReject;

  bool get isAllowed =>
      decision == HutatsuPluginGateDecision.allowed;

  String get message => hutatsuPluginGateMessage(decision);
}

HutatsuPluginGateResult hutatsuPluginGate(
  HutatsuPluginGateContext context,
  HutatsuPluginGateRequest request,
) {
  HutatsuPluginGateResult decide(HutatsuPluginGateDecision decision) =>
      HutatsuPluginGateResult(decision);

  if (!context.identityLoaded) {
    return decide(HutatsuPluginGateDecision.identityNotLoaded);
  }
  if (context.isKids) {
    return decide(HutatsuPluginGateDecision.kidsProfile);
  }
  if (context.isIncognito) {
    return decide(HutatsuPluginGateDecision.incognito);
  }
  final manifest = request.manifest;
  final structureReject =
      hutatsuPluginValidateManifestStructure(manifest);
  if (structureReject != null) {
    return HutatsuPluginGateResult(
      HutatsuPluginGateDecision.manifestInvalid,
      manifestReject: structureReject,
    );
  }
  final versionCompare = hutatsuPluginCompareSemver(
    context.currentAppVersion,
    manifest.minAppVersion,
  );
  if (versionCompare == null) {
    return HutatsuPluginGateResult(
      HutatsuPluginGateDecision.manifestInvalid,
      manifestReject: HutatsuPluginManifestReject.badMinAppVersion,
    );
  }
  if (versionCompare < 0) {
    return decide(HutatsuPluginGateDecision.appVersionTooOld);
  }
  final urls = <String>[
    manifest.entryUrl,
    manifest.artifactUrl,
    if (manifest.homepageUrl != null) manifest.homepageUrl!,
  ];
  final classes = urls.map(hutatsuPluginClassifyUrl).toList();
  // Tahap sumber: non-https/user-info/privat pada URL
  // mana pun ditolak sebelum blacklist diperiksa.
  for (final urlClass in classes) {
    if (urlClass == HutatsuPluginUrlClass.nonHttpsOrUserinfo) {
      return decide(HutatsuPluginGateDecision.nonHttpsUrl);
    }
    if (urlClass == HutatsuPluginUrlClass.privateOrInvalidHost) {
      return decide(HutatsuPluginGateDecision.privateHost);
    }
  }
  if (classes.contains(HutatsuPluginUrlClass.blacklistedHost)) {
    return decide(HutatsuPluginGateDecision.blacklistedHost);
  }
  if (manifest.nsfw && !context.adultToggle18) {
    return decide(HutatsuPluginGateDecision.nsfwNeedsAdultToggle);
  }
  final missing = manifest.sensitiveCapabilities
      .difference(context.approvedCapabilities);
  if (missing.isNotEmpty) {
    return HutatsuPluginGateResult(
      HutatsuPluginGateDecision.sensitiveCapabilityNotApproved,
      missingCapabilities: Set.unmodifiable(missing),
    );
  }
  final isSideload =
      request.action == HutatsuPluginGateAction.sideload ||
          request.source == HutatsuPluginSource.manualSideload;
  if (isSideload &&
      (request.action != HutatsuPluginGateAction.sideload ||
          request.source != HutatsuPluginSource.manualSideload)) {
    return decide(HutatsuPluginGateDecision.sideloadSourceMismatch);
  }
  if (isSideload && !request.sideloadWarningAcknowledged) {
    return decide(
      HutatsuPluginGateDecision.sideloadWarningNotAcknowledged,
    );
  }
  if (isSideload && !request.sideloadExplicitConsent) {
    return decide(HutatsuPluginGateDecision.sideloadConsentMissing);
  }
  final bytes = request.artifactBytes;
  if (bytes == null) {
    return decide(HutatsuPluginGateDecision.artifactMissing);
  }
  if (bytes.isEmpty) {
    return decide(HutatsuPluginGateDecision.artifactEmpty);
  }
  if (manifest.sha256.isEmpty) {
    return decide(HutatsuPluginGateDecision.hashMissing);
  }
  if (!hutatsuPluginIsSha256(manifest.sha256)) {
    return decide(HutatsuPluginGateDecision.hashMalformed);
  }
  if (isSideload) {
    final expected = request.sideloadExpectedSha256;
    if (expected == null || expected.isEmpty) {
      return decide(HutatsuPluginGateDecision.sideloadHashMissing);
    }
    if (!hutatsuPluginIsSha256(expected)) {
      return decide(HutatsuPluginGateDecision.sideloadHashMalformed);
    }
    if (expected != manifest.sha256) {
      return decide(HutatsuPluginGateDecision.sideloadHashMismatch);
    }
  }
  return switch (hutatsuPluginVerifyArtifact(
    bytes: bytes,
    expectedSha256: manifest.sha256,
  )) {
    HutatsuPluginHashVerdict.match =>
      decide(HutatsuPluginGateDecision.allowed),
    HutatsuPluginHashVerdict.mismatch =>
      decide(HutatsuPluginGateDecision.hashMismatch),
    HutatsuPluginHashVerdict.malformedExpected =>
      decide(HutatsuPluginGateDecision.hashMalformed),
    HutatsuPluginHashVerdict.emptyArtifact =>
      decide(HutatsuPluginGateDecision.artifactEmpty),
  };
}

String hutatsuPluginGateMessage(HutatsuPluginGateDecision decision) {
  return switch (decision) {
    HutatsuPluginGateDecision.allowed => 'Plugin boleh dipasang.',
    HutatsuPluginGateDecision.identityNotLoaded =>
      'Profil belum termuat, plugin belum bisa dipasang.',
    HutatsuPluginGateDecision.kidsProfile =>
      'Plugin tidak tersedia untuk profil Anak.',
    HutatsuPluginGateDecision.incognito =>
      'Plugin tidak bisa dipasang dalam mode samaran.',
    HutatsuPluginGateDecision.manifestInvalid =>
      'Manifest plugin tidak sah, pemasangan ditahan.',
    HutatsuPluginGateDecision.appVersionTooOld =>
      'Plugin butuh versi aplikasi yang lebih baru, pemasangan ditahan.',
    HutatsuPluginGateDecision.nonHttpsUrl =>
      'URL sumber plugin wajib HTTPS absolut tanpa user-info, '
          'pemasangan ditahan.',
    HutatsuPluginGateDecision.privateHost =>
      'Domain plugin menunjuk alamat privat, pemasangan ditahan.',
    HutatsuPluginGateDecision.blacklistedHost =>
      'Domain plugin ini diblokir, pemasangan ditahan.',
    HutatsuPluginGateDecision.nsfwNeedsAdultToggle =>
      'Plugin khusus dewasa: aktifkan toggle 18+ pada profil '
          'dewasa dulu.',
    HutatsuPluginGateDecision.sensitiveCapabilityNotApproved =>
      'Kemampuan sensitif plugin belum disetujui satu per satu, '
          'pemasangan ditahan.',
    HutatsuPluginGateDecision.sideloadSourceMismatch =>
      'Sideload manual wajib dinyatakan sebagai sideload, '
          'pemasangan ditahan.',
    HutatsuPluginGateDecision.sideloadWarningNotAcknowledged =>
      'Peringatan sideload plugin belum diakui, pemasangan ditahan.',
    HutatsuPluginGateDecision.sideloadConsentMissing =>
      'Sideload plugin butuh persetujuan eksplisit, '
          'pemasangan ditahan.',
    HutatsuPluginGateDecision.artifactMissing =>
      'Artefak plugin belum tersedia, pemasangan ditahan.',
    HutatsuPluginGateDecision.artifactEmpty =>
      'Artefak plugin kosong, pemasangan ditahan.',
    HutatsuPluginGateDecision.hashMissing =>
      'Hash artefak plugin belum tersedia, pemasangan ditahan.',
    HutatsuPluginGateDecision.hashMalformed =>
      'Hash artefak plugin rusak, pemasangan ditahan.',
    HutatsuPluginGateDecision.hashMismatch =>
      'Hash artefak plugin tidak cocok, pemasangan ditahan.',
    HutatsuPluginGateDecision.sideloadHashMissing =>
      'Sideload plugin wajib hash SHA-256 eksplisit, '
          'pemasangan ditahan.',
    HutatsuPluginGateDecision.sideloadHashMalformed =>
      'Hash sideload plugin rusak, pemasangan ditahan.',
    HutatsuPluginGateDecision.sideloadHashMismatch =>
      'Hash sideload tidak sama dengan hash manifest, '
          'pemasangan ditahan.',
  };
}
