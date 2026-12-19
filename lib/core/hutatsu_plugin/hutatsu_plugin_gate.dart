/// Gate pasang/aktifkan/sideload plugin, fail-closed.
///
/// Urutan pemeriksaan: identitas profil belum termuat →
/// Kids → incognito → manifest rusak struktural → NSFW
/// tanpa toggle 18+ (sebelum URL/hash ditafsirkan) →
/// versi aplikasi terlalu lama / downgrade → sumber
/// non-https/user-info/privat (entry, artifact, homepage)
/// → blacklist domain → kemampuan sensitif tanpa
/// persetujuan eksplisit per kemampuan → sideload tanpa
/// peringatan/persetujuan eksplisit → hash artefak belum/
/// rusak/tidak cocok (sideload: hash eksplisit wajib).
///
/// Permintaan terikat pada SATU manifest utuh: id, jenis,
/// kemampuan, flag NSFW, URL, dan hash semuanya dibaca
/// dari manifest yang sama. Manifest yang dibangun manual
/// melewati parser tetap divalidasi ulang di sini, dan
/// URL-nya wajib sudah bentuk kanonik persis.
///
/// Persetujuan kemampuan sensitif dan sideload terikat
/// lewat [HutatsuPluginConsentBinding] ke manifest
/// persis yang disetujui (id, nama, author, versi,
/// minAppVersion, sha256, jenis, kemampuan tersortir,
/// URL entry, URL artefak, URL homepage, flag NSFW):
/// persetujuan untuk plugin lain — termasuk yang id,
/// versi, dan hash-nya sama tetapi nama/author/
/// minAppVersion/jenis/kemampuan/entry/artefak/
/// homepage/NSFW-nya beda —
/// tidak bisa dipakai ulang,
/// sehingga kemampuan yang disetujui untuk plugin lain
/// tidak terbawa.
/// Entry terikat hash di manifest ([entrySha256] ikut
/// ikatan persetujuan) dan seam eksekusi memverifikasi
/// byte entry saat install DAN load.
/// CAVEAT SEAM: gate tidak bisa membuktikan UI benar
/// menampilkan manifest itu dan sumber (official/
/// community) masih klaim pemanggil — seam UI/index/
/// pemasangan wajib membuat binding dari manifest yang
/// ditampilkan ke pengguna dan memverifikasi provenance
/// index. Fondasi ini tidak mengklaim keduanya selesai.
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
  downgradeRejected,
  sameVersionHashChanged,
  nonHttpsUrl,
  privateHost,
  blacklistedHost,
  nsfwNeedsAdultToggle,
  nonCanonicalUrl,
  consentBindingMissing,
  consentBindingMismatch,
  sensitiveCapabilityNotApproved,
  sideloadSourceMismatch,
  sideloadWarningNotAcknowledged,
  sideloadConsentMissing,
  artifactMissing,
  artifactEmpty,
  artifactTooLarge,
  artifactInvalidBytes,
  hashMissing,
  hashMalformed,
  hashMismatch,
  entryHashMalformed,
  sideloadHashMissing,
  sideloadHashMalformed,
  sideloadHashMismatch,
}

class HutatsuPluginGateContext {
  HutatsuPluginGateContext({
    required this.identityLoaded,
    required this.isKids,
    required this.isIncognito,
    required this.adultToggle18,
    required this.currentAppVersion,
    Set<HutatsuPluginCapability> approvedCapabilities = const {},
    this.installedVersion,
    this.installedSha256,
    this.allowRollback = false,
  }) : approvedCapabilities = Set.unmodifiable(approvedCapabilities);

  final bool identityLoaded;
  final bool isKids;
  final bool isIncognito;

  /// Toggle 18+ eksplisit pada profil dewasa.
  final bool adultToggle18;

  /// Versi aplikasi berjalan (semver) untuk minAppVersion.
  final String currentAppVersion;

  /// Persetujuan eksplisit per kemampuan sensitif.
  final Set<HutatsuPluginCapability> approvedCapabilities;

  /// Versi plugin yang sudah terpasang (null = pasang
  /// pertama / pemanggil belum tahu). Bila dinyatakan,
  /// downgrade ditolak kecuali [allowRollback] eksplisit
  /// (rollback satu versi yang disengaja pengguna), dan
  /// versi sama dengan hash artefak beda dari
  /// [installedSha256] ditolak sebagai rebuild senyap.
  /// Pemanggil lifecycle wajib mengisinya pada update;
  /// null tidak diklaim sebagai bukti tidak ada downgrade.
  final String? installedVersion;
  final String? installedSha256;
  final bool allowRollback;
}

/// Ikatan persetujuan ke manifest persis yang disetujui
/// pengguna: id + nama + author + versi +
/// minAppVersion + sha256 artefak + jenis + kemampuan
/// tersortir + URL entry + URL artefak + URL homepage
/// + flag NSFW. Wajib ada bila manifest meminta
/// kemampuan sensitif atau aksinya sideload;
/// ketidakcocokan apa pun ditolak, termasuk manifest
/// ber-id/versi/hash sama yang nama, author,
/// minAppVersion, kemampuan, jenis, entry, artefak,
/// homepage, atau NSFW-nya diganti sesudah
/// persetujuan (author/homepage null dan terisi juga
/// beda). Seam UI wajib membuatnya dari
/// manifest yang benar-benar ditampilkan saat
/// persetujuan diberikan.
class HutatsuPluginConsentBinding {
  HutatsuPluginConsentBinding({
    required this.pluginId,
    required this.name,
    required this.author,
    required this.version,
    required this.minAppVersion,
    required this.sha256,
    required this.entrySha256,
    required this.kind,
    required List<HutatsuPluginCapability> capabilities,
    required this.entryUrl,
    required this.artifactUrl,
    required this.homepageUrl,
    required this.nsfw,
  }) : capabilities = List<HutatsuPluginCapability>.unmodifiable(
          <HutatsuPluginCapability>[...capabilities]
            ..sort(
              (HutatsuPluginCapability a, HutatsuPluginCapability b) =>
                  a.wireName.compareTo(b.wireName),
            ),
        );

  factory HutatsuPluginConsentBinding.fromManifest(
    HutatsuPluginManifest manifest,
  ) {
    return HutatsuPluginConsentBinding(
      pluginId: manifest.id,
      name: manifest.name,
      author: manifest.author,
      version: manifest.version,
      minAppVersion: manifest.minAppVersion,
      sha256: manifest.sha256,
      entrySha256: manifest.entrySha256,
      kind: manifest.kind,
      capabilities: manifest.capabilities,
      entryUrl: manifest.entryUrl,
      artifactUrl: manifest.artifactUrl,
      homepageUrl: manifest.homepageUrl,
      nsfw: manifest.nsfw,
    );
  }

  final String pluginId;
  final String name;
  final String? author;
  final String version;
  final String minAppVersion;
  final String sha256;

  /// Hash entry yang disetujui: mengganti entry (atau
  /// hash-nya) sesudah persetujuan membatalkan binding.
  final String entrySha256;
  final HutatsuPluginKind kind;

  /// Kemampuan manifest yang disetujui, tersortir nama
  /// dan tak bisa diubah; urutan kemampuan di manifest
  /// tidak memengaruhi kecocokan.
  final List<HutatsuPluginCapability> capabilities;
  final String entryUrl;
  final String artifactUrl;
  final String? homepageUrl;
  final bool nsfw;

  bool matches(HutatsuPluginManifest manifest) {
    if (pluginId != manifest.id ||
        name != manifest.name ||
        author != manifest.author ||
        version != manifest.version ||
        minAppVersion != manifest.minAppVersion ||
        sha256 != manifest.sha256 ||
        entrySha256 != manifest.entrySha256 ||
        kind != manifest.kind ||
        entryUrl != manifest.entryUrl ||
        artifactUrl != manifest.artifactUrl ||
        homepageUrl != manifest.homepageUrl ||
        nsfw != manifest.nsfw) {
      return false;
    }
    final manifestCapabilities = [...manifest.capabilities]
      ..sort((a, b) => a.wireName.compareTo(b.wireName));
    if (manifestCapabilities.length != capabilities.length) {
      return false;
    }
    for (var i = 0; i < capabilities.length; i++) {
      if (manifestCapabilities[i] != capabilities[i]) return false;
    }
    return true;
  }
}

class HutatsuPluginGateRequest {
  HutatsuPluginGateRequest({
    required this.manifest,
    required this.action,
    this.source = HutatsuPluginSource.officialIndex,
    List<int>? artifactBytes,
    this.consentBinding,
    this.sideloadWarningAcknowledged = false,
    this.sideloadExplicitConsent = false,
    this.sideloadExpectedSha256,
  }) : artifactBytes = artifactBytes == null
            ? null
            : List.unmodifiable(artifactBytes);

  final HutatsuPluginManifest manifest;
  final HutatsuPluginGateAction action;
  final HutatsuPluginSource source;

  /// Salinan defensif tak bisa diubah dari byte artefak:
  /// mutasi list asal sesudah permintaan dibuat tidak
  /// mengubah byte yang diverifikasi gate. Nilai di
  /// luar 0..255 ditolak gate, tidak dilipat modulo.
  final List<int>? artifactBytes;

  /// Ikatan persetujuan sensitif/sideload ke manifest
  /// persis (id, nama, author, versi, minAppVersion,
  /// sha256, jenis, kemampuan tersortir, URL entry,
  /// URL artefak, URL homepage, NSFW); wajib bila
  /// sensitif atau sideload, dan bila diberikan
  /// selalu wajib cocok.
  final HutatsuPluginConsentBinding? consentBinding;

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
  HutatsuPluginGateResult(
    this.decision, {
    Set<HutatsuPluginCapability> missingCapabilities = const {},
    this.manifestReject,
  }) : missingCapabilities = Set.unmodifiable(missingCapabilities);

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
    // Pin entry rusak punya keputusan spesifik fail-closed,
    // bukan manifestInvalid generik.
    if (structureReject ==
        HutatsuPluginManifestReject.badEntrySha256) {
      return decide(HutatsuPluginGateDecision.entryHashMalformed);
    }
    return HutatsuPluginGateResult(
      HutatsuPluginGateDecision.manifestInvalid,
      manifestReject: structureReject,
    );
  }
  if (manifest.nsfw && !context.adultToggle18) {
    return decide(HutatsuPluginGateDecision.nsfwNeedsAdultToggle);
  }
  final installedVersion = context.installedVersion;
  if (installedVersion != null) {
    final downgradeCompare = hutatsuPluginCompareSemver(
      manifest.version,
      installedVersion,
    );
    if (downgradeCompare == null) {
      return HutatsuPluginGateResult(
        HutatsuPluginGateDecision.manifestInvalid,
        manifestReject: HutatsuPluginManifestReject.badVersion,
      );
    }
    if (downgradeCompare < 0 && !context.allowRollback) {
      return decide(HutatsuPluginGateDecision.downgradeRejected);
    }
    final installedSha = context.installedSha256;
    if (downgradeCompare == 0 &&
        installedSha != null &&
        installedSha != manifest.sha256) {
      return decide(HutatsuPluginGateDecision.sameVersionHashChanged);
    }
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
  final urls = <(String, HutatsuPluginUrlRole)>[
    (manifest.entryUrl, HutatsuPluginUrlRole.entryOrArtifact),
    (manifest.artifactUrl, HutatsuPluginUrlRole.entryOrArtifact),
    if (manifest.homepageUrl != null)
      (manifest.homepageUrl!, HutatsuPluginUrlRole.homepage),
  ];
  final classes = urls
      .map((url) => hutatsuPluginClassifyUrl(url.$1, role: url.$2))
      .toList();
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
  // Manifest manual wajib URL kanonik persis seperti
  // hasil parser: varian huruf besar/port 443/trailing
  // dot/dot-segment/spasi tidak boleh lolos gate lalu
  // ditafsir berbeda oleh seam pemasangan.
  for (final url in urls) {
    if (hutatsuPluginCanonicalHttpsUrl(url.$1, role: url.$2) != url.$1) {
      return decide(HutatsuPluginGateDecision.nonCanonicalUrl);
    }
  }
  final isSideload =
      request.action == HutatsuPluginGateAction.sideload ||
          request.source == HutatsuPluginSource.manualSideload;
  // Persetujuan sensitif/sideload wajib terikat ke
  // manifest persis ini (id, nama, author, versi,
  // minAppVersion, sha256, jenis, kemampuan tersortir,
  // URL entry, URL artefak, URL homepage, NSFW);
  // binding yang diberikan pada permintaan lain pun
  // wajib cocok,
  // sehingga kemampuan yang disetujui untuk plugin lain
  // tidak terbawa lewat binding manifest yang beda.
  final binding = request.consentBinding;
  if (binding == null &&
      (manifest.sensitiveCapabilities.isNotEmpty || isSideload)) {
    return decide(HutatsuPluginGateDecision.consentBindingMissing);
  }
  if (binding != null && !binding.matches(manifest)) {
    return decide(HutatsuPluginGateDecision.consentBindingMismatch);
  }
  final missing = manifest.sensitiveCapabilities
      .difference(context.approvedCapabilities);
  if (missing.isNotEmpty) {
    return HutatsuPluginGateResult(
      HutatsuPluginGateDecision.sensitiveCapabilityNotApproved,
      missingCapabilities: Set.unmodifiable(missing),
    );
  }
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
  if (bytes.length > hutatsuPluginArtifactMaxBytes) {
    return decide(HutatsuPluginGateDecision.artifactTooLarge);
  }
  if (!hutatsuPluginHasValidByteValues(bytes)) {
    return decide(HutatsuPluginGateDecision.artifactInvalidBytes);
  }
  if (manifest.sha256.isEmpty) {
    return decide(HutatsuPluginGateDecision.hashMissing);
  }
  if (!hutatsuPluginIsSha256(manifest.sha256)) {
    return decide(HutatsuPluginGateDecision.hashMalformed);
  }
  // Entry wajib terikat hash sah di manifest sebelum
  // install/aktivasi apa pun; byte entry sendiri
  // diverifikasi seam eksekusi saat install dan load.
  if (!hutatsuPluginIsSha256(manifest.entrySha256)) {
    return decide(HutatsuPluginGateDecision.entryHashMalformed);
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
    HutatsuPluginHashVerdict.tooLarge =>
      decide(HutatsuPluginGateDecision.artifactTooLarge),
    HutatsuPluginHashVerdict.invalidBytes =>
      decide(HutatsuPluginGateDecision.artifactInvalidBytes),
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
    HutatsuPluginGateDecision.downgradeRejected =>
      'Versi plugin lebih lama dari yang terpasang, '
          'pemasangan ditahan.',
    HutatsuPluginGateDecision.sameVersionHashChanged =>
      'Versi plugin sama tetapi hash artefak berubah, '
          'pemasangan ditahan.',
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
    HutatsuPluginGateDecision.nonCanonicalUrl =>
      'URL sumber plugin wajib bentuk kanonik persis, '
          'pemasangan ditahan.',
    HutatsuPluginGateDecision.consentBindingMissing =>
      'Persetujuan plugin belum terikat ke manifest '
          'persis (id, nama, author, versi, '
          'minAppVersion, hash, jenis, kemampuan, entry, '
          'artefak, homepage, NSFW), pemasangan ditahan.',
    HutatsuPluginGateDecision.consentBindingMismatch =>
      'Persetujuan plugin untuk manifest lain (id, '
          'nama, author, versi, minAppVersion, hash, '
          'jenis, kemampuan, entry, artefak, homepage, '
          'atau NSFW beda), pemasangan ditahan.',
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
    HutatsuPluginGateDecision.artifactTooLarge =>
      'Artefak plugin terlalu besar, pemasangan ditahan.',
    HutatsuPluginGateDecision.artifactInvalidBytes =>
      'Byte artefak plugin di luar rentang 0..255, '
          'pemasangan ditahan.',
    HutatsuPluginGateDecision.hashMissing =>
      'Hash artefak plugin belum tersedia, pemasangan ditahan.',
    HutatsuPluginGateDecision.hashMalformed =>
      'Hash artefak plugin rusak, pemasangan ditahan.',
    HutatsuPluginGateDecision.hashMismatch =>
      'Hash artefak plugin tidak cocok, pemasangan ditahan.',
    HutatsuPluginGateDecision.entryHashMalformed =>
      'Hash entry plugin rusak atau belum terikat di '
          'manifest, pemasangan ditahan.',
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
