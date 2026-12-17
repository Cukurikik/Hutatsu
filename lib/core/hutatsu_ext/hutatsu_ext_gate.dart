/// Gate pasang/aktifkan ekstensi resmi Hutatsu — fail-closed.
///
/// Urutan pemeriksaan (yang pertama gagal menentukan alasan):
/// 1. identitas/profil belum termuat → tolak (jangan menebak siapa yang
///    sedang memakai aplikasi);
/// 2. profil Kids → tolak semua pemasangan/pengaktifan ekstensi;
/// 3. mode incognito → tolak (pemasangan adalah perubahan persisten,
///    bertentangan dengan janji incognito);
/// 4. domain artefak blacklist → tolak;
/// 5. entri nsfw → tolak kecuali toggle 18+ eksplisit pada profil
///    dewasa (Kids sudah tertolak di langkah 2);
/// 6. hash artefak belum diverifikasi / rusak / tidak cocok → tolak.
///
/// Keputusan membawa alasan enum + pesan Bahasa Indonesia yang jujur
/// untuk ditampilkan UI nanti. Gate ini murni: pemanggil yang memasok
/// konteks profil (mis. dari `ViewerProfile.isKids`,
/// `isLoadedForCurrentUser`, mode incognito, toggle `nsfwSources`)
/// dan hasil verifikasi hash.
library;

import 'hutatsu_ext_artifact.dart';
import 'hutatsu_ext_catalog.dart';
import 'hutatsu_ext_index.dart';

/// Alasan keputusan gate.
enum HutatsuExtGateReason {
  allowed,
  identityNotLoaded,
  kidsProfile,
  incognito,
  blacklistedDomain,
  nonHttpsArtifact,
  nsfwNotEnabled,
  hashMissing,
  hashMalformed,
  hashMismatch,
}

/// Konteks profil saat gate dievaluasi.
class HutatsuExtGateContext {
  const HutatsuExtGateContext({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    required this.adultToggleEnabled,
  });

  /// Profil/identitas pengguna sudah termuat untuk pengguna saat ini.
  final bool identityLoaded;

  /// Profil aktif adalah profil Kids.
  final bool isKids;

  /// Mode incognito sedang aktif.
  final bool incognito;

  /// Toggle 18+/sumber nsfw dinyalakan eksplisit oleh profil dewasa.
  /// Default mati; tidak pernah dianggap menyala.
  final bool adultToggleEnabled;
}

/// Permintaan evaluasi gate untuk satu entri.
class HutatsuExtGateRequest {
  const HutatsuExtGateRequest({
    required this.context,
    required this.nsfw,
    required this.artifactUrl,
    required this.hashVerdict,
  });

  /// Dari entri index yang sudah lolos validasi parser.
  factory HutatsuExtGateRequest.fromIndexEntry(
    HutatsuExtIndexEntry entry, {
    required HutatsuExtGateContext context,
    required HutatsuExtHashVerdict? hashVerdict,
  }) {
    return HutatsuExtGateRequest(
      context: context,
      nsfw: entry.nsfw,
      artifactUrl: entry.artifactUrl,
      hashVerdict: hashVerdict,
    );
  }

  final HutatsuExtGateContext context;

  /// Flag nsfw entri (eksplisit dari index/katalog).
  final bool nsfw;

  /// URL artefak; host-nya diperiksa terhadap blacklist.
  final Uri artifactUrl;

  /// Hasil verifikasi hash; null berarti belum diverifikasi → tolak.
  final HutatsuExtHashVerdict? hashVerdict;
}

/// Keputusan gate: boleh/tidak + alasan yang bisa ditampilkan.
class HutatsuExtGateDecision {
  const HutatsuExtGateDecision(this.reason, this.message);

  final HutatsuExtGateReason reason;

  /// Pesan jujur Bahasa Indonesia untuk UI.
  final String message;

  bool get allowed => reason == HutatsuExtGateReason.allowed;
}

/// Evaluasi gate pasang/aktifkan. Tidak pernah melempar untuk input
/// yang sekadar tidak layak — semua penolakan berupa keputusan.
HutatsuExtGateDecision evaluateHutatsuExtGate(HutatsuExtGateRequest request) {
  final context = request.context;
  if (!context.identityLoaded) {
    return const HutatsuExtGateDecision(
      HutatsuExtGateReason.identityNotLoaded,
      'Profil belum termuat, ekstensi belum bisa dipasang.',
    );
  }
  if (context.isKids) {
    return const HutatsuExtGateDecision(
      HutatsuExtGateReason.kidsProfile,
      'Profil Kids tidak bisa memasang atau mengaktifkan ekstensi.',
    );
  }
  if (context.incognito) {
    return const HutatsuExtGateDecision(
      HutatsuExtGateReason.incognito,
      'Matikan mode incognito dulu untuk memasang ekstensi.',
    );
  }
  if (request.artifactUrl.scheme != 'https' ||
      request.artifactUrl.host.isEmpty ||
      request.artifactUrl.userInfo.isNotEmpty) {
    return const HutatsuExtGateDecision(
      HutatsuExtGateReason.nonHttpsArtifact,
      'URL artefak wajib https tanpa user-info, pemasangan ditolak.',
    );
  }
  if (isHutatsuExtBlacklistedHost(request.artifactUrl.host)) {
    return const HutatsuExtGateDecision(
      HutatsuExtGateReason.blacklistedDomain,
      'Domain artefak masuk daftar blacklist dan ditolak.',
    );
  }
  if (request.nsfw && !context.adultToggleEnabled) {
    return const HutatsuExtGateDecision(
      HutatsuExtGateReason.nsfwNotEnabled,
      'Ekstensi 18+ hanya bisa dipasang bila toggle 18+ dinyalakan '
      'eksplisit di profil dewasa.',
    );
  }
  switch (request.hashVerdict) {
    case null:
      return const HutatsuExtGateDecision(
        HutatsuExtGateReason.hashMissing,
        'Hash artefak belum diverifikasi, pemasangan ditolak.',
      );
    case HutatsuExtHashVerdict.malformedExpected:
      return const HutatsuExtGateDecision(
        HutatsuExtGateReason.hashMalformed,
        'Hash artefak di index rusak, pemasangan ditolak.',
      );
    case HutatsuExtHashVerdict.mismatch:
      return const HutatsuExtGateDecision(
        HutatsuExtGateReason.hashMismatch,
        'Hash artefak tidak cocok dengan index, pemasangan ditolak.',
      );
    case HutatsuExtHashVerdict.match:
      return const HutatsuExtGateDecision(
        HutatsuExtGateReason.allowed,
        'Ekstensi boleh dipasang/diaktifkan.',
      );
  }
}
