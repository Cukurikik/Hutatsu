/// Gate pasang/aktifkan/sideload/runtime plugin ekstensi —
/// fail-closed, berurutan.
///
/// Urutan pemeriksaan (yang pertama gagal menentukan alasan):
/// 1. identitas/profil belum termuat;
/// 2. profil Kids;
/// 3. mode incognito;
/// 4. manifest tidak valid / versi aplikasi di bawah minAppVersion;
/// 5. URL non-kanonik / host privat / query kredensial;
/// 6. host blacklist;
/// 7. nsfw tanpa toggle 18+ eksplisit;
/// 8. capability sensitif (semua capability ekstensi) tanpa
///    persetujuan eksplisit terikat manifest persis;
/// 9. sideload (mode ATAU sumber) tanpa peringatan + persetujuan
///    + hash eksplisit — di semua mode, termasuk install/runtime;
/// 10. byte artefak belum diberikan / hash rusak / tidak cocok /
///     artefak terlalu besar. Gate memverifikasi byte SENDIRI;
///     tidak ada verdict honor-system dari pemanggil.
///
/// Terpasang bukan berarti aktif: mode [HutatsuExtPluginGateMode.install]
/// dari index tidak menuntut persetujuan capability, tetapi plugin
/// hasil install tidak boleh di-dispatch sampai activate/sideload
/// lolos. Install dari sumber sideload tetap menuntut persetujuan
/// penuh + peringatan + pengakuan hash. Mode runtime wajib
/// menyebut capability yang akan di-dispatch.
library;

import 'extension_artifact.dart';
import 'extension_manifest.dart';
import 'extension_validation.dart';

/// Asal plugin.
enum HutatsuExtPluginSource { officialIndex, communityVerified, sideload }

/// Mode evaluasi gate.
enum HutatsuExtPluginGateMode { install, activate, sideload, runtime }

/// Alasan keputusan gate.
enum HutatsuExtPluginGateReason {
  allowed,
  identityNotLoaded,
  kidsProfile,
  incognito,
  manifestInvalid,
  appVersionTooOld,
  urlNotCanonical,
  privateHost,
  blacklistedHost,
  nsfwNotEnabled,
  capabilityNotDeclared,
  consentMissing,
  consentMismatch,
  sideloadNotAcknowledged,
  hashMissing,
  hashMalformed,
  hashMismatch,
  artifactTooLarge,
  siteMismatch,
}

/// Konteks profil/aplikasi saat gate dievaluasi.
class HutatsuExtPluginGateContext {
  const HutatsuExtPluginGateContext({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    required this.adultToggleEnabled,
    required this.appVersion,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool incognito;

  /// Toggle 18+ eksplisit profil dewasa; default mati di pemanggil.
  final bool adultToggleEnabled;

  /// Versi aplikasi semver ketat, mis. `2.3.7`.
  final String appVersion;
}

/// Persetujuan eksplisit pengguna, terikat manifest PERSIS lewat
/// sidik jari (id/versi/hash/kind/capabilities/situs/entry/
/// artifact/nsfw/minAppVersion semuanya ikut). Manifest berubah
/// sedikit saja = persetujuan tidak berlaku lagi.
class HutatsuExtPluginConsent {
  const HutatsuExtPluginConsent({
    required this.manifestFingerprint,
    required this.sensitiveCapabilitiesApproved,
    required this.sideloadWarningAcknowledged,
    required this.artifactHashAcknowledged,
  });

  /// Persetujuan untuk [manifest] persis ini.
  factory HutatsuExtPluginConsent.forManifest(
    HutatsuExtPluginManifest manifest, {
    required bool sensitiveCapabilitiesApproved,
    bool sideloadWarningAcknowledged = false,
    bool artifactHashAcknowledged = false,
  }) {
    return HutatsuExtPluginConsent(
      manifestFingerprint: manifest.fingerprint,
      sensitiveCapabilitiesApproved: sensitiveCapabilitiesApproved,
      sideloadWarningAcknowledged: sideloadWarningAcknowledged,
      artifactHashAcknowledged: artifactHashAcknowledged,
    );
  }

  final String manifestFingerprint;

  /// Pengguna menyetujui capability sensitif manifest ini.
  final bool sensitiveCapabilitiesApproved;

  /// Pengguna membaca peringatan sideload (hanya mode sideload).
  final bool sideloadWarningAcknowledged;

  /// Pengguna menyetujui hash artefak persis manifest ini
  /// (hanya mode sideload).
  final bool artifactHashAcknowledged;

  bool matches(HutatsuExtPluginManifest manifest) =>
      manifestFingerprint == manifest.fingerprint;
}

/// Permintaan evaluasi gate.
class HutatsuExtPluginGateRequest {
  const HutatsuExtPluginGateRequest({
    required this.mode,
    required this.manifest,
    required this.context,
    required this.source,
    this.consent,
    this.artifactBytes,
    this.capability,
    this.targetUrl,
  });

  final HutatsuExtPluginGateMode mode;
  final HutatsuExtPluginManifest manifest;
  final HutatsuExtPluginGateContext context;
  final HutatsuExtPluginSource source;

  /// Wajib untuk activate/sideload/runtime.
  final HutatsuExtPluginConsent? consent;

  /// Byte artefak persis yang akan dipasang/diaktifkan; wajib
  /// untuk install/activate/sideload. Gate menghitung SHA-256
  /// sendiri terhadap manifest — pemanggil tidak bisa mengaku
  /// "hash cocok" tanpa menyerahkan byte-nya.
  final List<int>? artifactBytes;

  /// Capability yang akan di-dispatch; WAJIB di mode runtime
  /// (tanpa capability = ditolak, bukan fail-open).
  final HutatsuExtPluginCapability? capability;

  /// URL target hook (mode runtime): host-nya wajib host situs
  /// terdeklarasi — hook tidak boleh keluar ke host lain.
  final Uri? targetUrl;
}

/// Keputusan gate.
class HutatsuExtPluginGateDecision {
  const HutatsuExtPluginGateDecision(this.reason, this.message);

  final HutatsuExtPluginGateReason reason;
  final String message;

  bool get allowed => reason == HutatsuExtPluginGateReason.allowed;
}

HutatsuExtPluginGateDecision _deny(
        HutatsuExtPluginGateReason reason, String message) =>
    HutatsuExtPluginGateDecision(reason, message);

/// Evaluasi gate. Tidak pernah melempar untuk input tidak layak:
/// pengecualian tak terduga apa pun menjadi penolakan fail-closed.
HutatsuExtPluginGateDecision evaluateHutatsuExtPluginGate(
  HutatsuExtPluginGateRequest request,
) {
  try {
    return _evaluateGate(request);
  } catch (_) {
    return _deny(HutatsuExtPluginGateReason.manifestInvalid,
        'Manifest plugin tidak bisa dievaluasi dengan aman, ditolak.');
  }
}

HutatsuExtPluginGateDecision _evaluateGate(
  HutatsuExtPluginGateRequest request,
) {
  final context = request.context;
  final manifest = request.manifest;

  if (!context.identityLoaded) {
    return _deny(HutatsuExtPluginGateReason.identityNotLoaded,
        'Profil belum termuat, plugin ekstensi belum bisa dipakai.');
  }
  if (context.isKids) {
    return _deny(HutatsuExtPluginGateReason.kidsProfile,
        'Profil Kids tidak bisa memasang, mengaktifkan, atau '
        'menjalankan plugin ekstensi.');
  }
  if (context.incognito) {
    return _deny(HutatsuExtPluginGateReason.incognito,
        'Mode incognito memblokir plugin ekstensi.');
  }

  final problems = hutatsuExtPluginManifestProblems(manifest);
  final structural = problems.where((p) =>
      p != HutatsuExtPluginManifestReject.badUrl &&
      p != HutatsuExtPluginManifestReject.privateHost &&
      p != HutatsuExtPluginManifestReject.blacklistedHost);
  if (structural.isNotEmpty) {
    return _deny(HutatsuExtPluginGateReason.manifestInvalid,
        'Manifest plugin tidak valid (${structural.first.name}), '
        'ditolak.');
  }

  final versionCmp =
      hutatsuExtPluginCompareSemver(context.appVersion, manifest.minAppVersion);
  if (versionCmp == null || versionCmp < 0) {
    return _deny(HutatsuExtPluginGateReason.appVersionTooOld,
        'Plugin butuh aplikasi minimal ${manifest.minAppVersion}.');
  }

  if (problems.contains(HutatsuExtPluginManifestReject.privateHost)) {
    return _deny(HutatsuExtPluginGateReason.privateHost,
        'Manifest menunjuk host privat/lokal, ditolak.');
  }
  if (problems.contains(HutatsuExtPluginManifestReject.badUrl)) {
    return _deny(HutatsuExtPluginGateReason.urlNotCanonical,
        'URL manifest wajib https kanonik tanpa user-info/fragmen/'
        'query kredensial, ditolak.');
  }
  if (problems.contains(HutatsuExtPluginManifestReject.blacklistedHost)) {
    return _deny(HutatsuExtPluginGateReason.blacklistedHost,
        'Domain manifest masuk daftar blacklist dan ditolak.');
  }

  if (manifest.nsfw && !context.adultToggleEnabled) {
    return _deny(HutatsuExtPluginGateReason.nsfwNotEnabled,
        'Plugin 18+ hanya bisa dipakai bila toggle 18+ dinyalakan '
        'eksplisit di profil dewasa.');
  }

  // Sumber sideload menuntut persetujuan penuh di SEMUA mode
  // (install/runtime termasuk); mode install dari index tidak.
  final needsConsent = request.mode != HutatsuExtPluginGateMode.install ||
      request.source == HutatsuExtPluginSource.sideload;
  if (needsConsent) {
    final consent = request.consent;
    if (consent == null || !consent.sensitiveCapabilitiesApproved) {
      return _deny(HutatsuExtPluginGateReason.consentMissing,
          'Capability plugin ekstensi sensitif dan butuh persetujuan '
          'eksplisit untuk manifest ini.');
    }
    if (!consent.matches(manifest)) {
      return _deny(HutatsuExtPluginGateReason.consentMismatch,
          'Persetujuan tidak cocok dengan manifest persis ini '
          '(id/versi/hash/capability/situs berubah), ditolak.');
    }
  }

  final isSideload = request.mode == HutatsuExtPluginGateMode.sideload ||
      request.source == HutatsuExtPluginSource.sideload;
  if (isSideload) {
    final consent = request.consent;
    if (consent == null ||
        !consent.sideloadWarningAcknowledged ||
        !consent.artifactHashAcknowledged) {
      return _deny(HutatsuExtPluginGateReason.sideloadNotAcknowledged,
          'Sideload wajib peringatan + persetujuan + pengakuan hash '
          'artefak eksplisit.');
    }
  }

  if (request.mode != HutatsuExtPluginGateMode.runtime) {
    final bytes = request.artifactBytes;
    if (bytes == null) {
      return _deny(HutatsuExtPluginGateReason.hashMissing,
          'Byte artefak belum diberikan untuk diverifikasi, ditolak.');
    }
    // Verifikasi sendiri dari byte, bukan verdict pemanggil.
    switch (verifyHutatsuExtPluginArtifact(bytes, manifest)) {
      case HutatsuExtPluginHashVerdict.malformedExpected:
        return _deny(HutatsuExtPluginGateReason.hashMalformed,
            'Hash artefak di manifest rusak, ditolak.');
      case HutatsuExtPluginHashVerdict.mismatch:
        return _deny(HutatsuExtPluginGateReason.hashMismatch,
            'Hash artefak tidak cocok dengan manifest, ditolak.');
      case HutatsuExtPluginHashVerdict.tooLarge:
        return _deny(HutatsuExtPluginGateReason.artifactTooLarge,
            'Artefak melebihi batas ukuran, ditolak.');
      case HutatsuExtPluginHashVerdict.match:
        break;
    }
  }

  if (request.mode == HutatsuExtPluginGateMode.runtime) {
    final capability = request.capability;
    if (capability == null) {
      return _deny(HutatsuExtPluginGateReason.capabilityNotDeclared,
          'Mode runtime wajib menyebut capability yang di-dispatch, '
          'ditolak.');
    }
    if (!manifest.hasCapability(capability)) {
      return _deny(HutatsuExtPluginGateReason.capabilityNotDeclared,
          'Capability ${capability.name} tidak dideklarasikan '
          'manifest, ditolak.');
    }
    final target = request.targetUrl;
    if (target != null) {
      final problem = hutatsuExtPluginUrlProblem(target);
      if (problem == HutatsuExtPluginUrlProblem.blacklistedHost) {
        return _deny(HutatsuExtPluginGateReason.blacklistedHost,
            'URL target domain blacklist, ditolak.');
      }
      if (problem == HutatsuExtPluginUrlProblem.privateHost) {
        return _deny(HutatsuExtPluginGateReason.privateHost,
            'URL target host privat, ditolak.');
      }
      if (problem != null) {
        return _deny(HutatsuExtPluginGateReason.urlNotCanonical,
            'URL target wajib https kanonik, ditolak.');
      }
      if (!manifest.site.isSiteHost(target.host)) {
        return _deny(HutatsuExtPluginGateReason.siteMismatch,
            'URL target di luar situs terdeklarasi manifest, '
            'hook tidak boleh keluar ke host lain.');
      }
    }
  }

  return const HutatsuExtPluginGateDecision(
      HutatsuExtPluginGateReason.allowed, 'Plugin ekstensi diizinkan.');
}
