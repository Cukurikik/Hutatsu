/// Gate pasang/aktifkan ekstensi klaster A, fail-closed.
///
/// Urutan pemeriksaan: identitas profil belum termuat →
/// Kids → incognito → entri tak dikenal → sumber belum
/// terbukti (animesub/animeplay ditahan) → setiap baseURL
/// + URL artefak wajib https absolut bersih → blacklist →
/// NSFW / NSFW belum dinilai tanpa toggle 18+ eksplisit
/// profil dewasa → hash artefak.
///
/// NSFW katalog saat ini semuanya belum dinilai; gate
/// memperlakukannya sama konservatifnya dengan NSFW:
/// butuh toggle 18+, dan Kids selalu ditolak di depan.
library;

import 'hutatsu_ext_a_artifact.dart';
import 'hutatsu_ext_a_catalog.dart';

enum HutatsuExtAGateDecision {
  allowed,
  identityNotLoaded,
  kidsProfile,
  incognito,
  unknownEntry,
  sourceUnprovenHeld,
  nonHttpsUrl,
  blacklistedHost,
  nsfwNeedsAdultToggle,
  hashMissing,
  hashMalformed,
  hashMismatch,
}

class HutatsuExtAGateContext {
  const HutatsuExtAGateContext({
    required this.identityLoaded,
    required this.isKids,
    required this.isIncognito,
    required this.adultToggle18,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool isIncognito;

  /// Toggle 18+ eksplisit pada profil dewasa.
  final bool adultToggle18;
}

class HutatsuExtAGateRequest {
  const HutatsuExtAGateRequest({
    required this.entryId,
    required this.artifactUrl,
    required this.indexNsfw,
    this.artifactBytes,
    this.expectedSha256,
  });

  final String entryId;
  final String artifactUrl;

  /// Flag nsfw dari index (bool eksplisit, divalidasi parser).
  final bool indexNsfw;
  final List<int>? artifactBytes;
  final String? expectedSha256;
}

/// URL https absolut bersih: skema https, host ada, tanpa
/// user-info. Menolak javascript:/data:/http:/relatif/#.
bool hutatsuExtAIsCleanHttpsUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;
}

HutatsuExtAGateDecision hutatsuExtAGate(
  HutatsuExtAGateContext context,
  HutatsuExtAGateRequest request,
) {
  if (!context.identityLoaded) {
    return HutatsuExtAGateDecision.identityNotLoaded;
  }
  if (context.isKids) return HutatsuExtAGateDecision.kidsProfile;
  if (context.isIncognito) return HutatsuExtAGateDecision.incognito;
  final site = hutatsuExtAById(request.entryId);
  if (site == null) return HutatsuExtAGateDecision.unknownEntry;
  if (site.activationHeld) {
    return HutatsuExtAGateDecision.sourceUnprovenHeld;
  }
  // Per baseURL: mirror kedua tidak lolos hanya karena
  // baseURL pertama bersih.
  for (final baseUrl in site.baseUrls) {
    if (!hutatsuExtAIsCleanHttpsUrl(baseUrl)) {
      return HutatsuExtAGateDecision.nonHttpsUrl;
    }
    if (hutatsuExtAIsBlacklistedHost(Uri.parse(baseUrl).host)) {
      return HutatsuExtAGateDecision.blacklistedHost;
    }
  }
  if (!hutatsuExtAIsCleanHttpsUrl(request.artifactUrl)) {
    return HutatsuExtAGateDecision.nonHttpsUrl;
  }
  if (hutatsuExtAIsBlacklistedHost(Uri.parse(request.artifactUrl).host)) {
    return HutatsuExtAGateDecision.blacklistedHost;
  }
  final needsAdult = request.indexNsfw ||
      site.nsfw == HutatsuExtANsfw.assessedNsfw ||
      site.nsfw == HutatsuExtANsfw.unassessed;
  if (needsAdult && !context.adultToggle18) {
    return HutatsuExtAGateDecision.nsfwNeedsAdultToggle;
  }
  final bytes = request.artifactBytes;
  final expected = request.expectedSha256;
  if (bytes == null || expected == null) {
    return HutatsuExtAGateDecision.hashMissing;
  }
  return switch (
      hutatsuExtAVerifyArtifact(bytes: bytes, expectedSha256: expected)) {
    HutatsuExtAHashVerdict.match => HutatsuExtAGateDecision.allowed,
    HutatsuExtAHashVerdict.mismatch => HutatsuExtAGateDecision.hashMismatch,
    HutatsuExtAHashVerdict.malformedExpected =>
      HutatsuExtAGateDecision.hashMalformed,
  };
}

String hutatsuExtAGateMessage(HutatsuExtAGateDecision decision) {
  return switch (decision) {
    HutatsuExtAGateDecision.allowed => 'Ekstensi boleh diaktifkan.',
    HutatsuExtAGateDecision.identityNotLoaded =>
      'Profil belum termuat, ekstensi belum bisa diaktifkan.',
    HutatsuExtAGateDecision.kidsProfile =>
      'Ekstensi ini tidak tersedia untuk profil Anak.',
    HutatsuExtAGateDecision.incognito =>
      'Ekstensi tidak bisa diaktifkan dalam mode samaran.',
    HutatsuExtAGateDecision.unknownEntry =>
      'Ekstensi tidak dikenal di katalog resmi.',
    HutatsuExtAGateDecision.sourceUnprovenHeld =>
      'Sumber video ekstensi ini belum terbukti, aktivasi ditahan.',
    HutatsuExtAGateDecision.nonHttpsUrl =>
      'URL ekstensi wajib HTTPS absolut yang bersih.',
    HutatsuExtAGateDecision.blacklistedHost =>
      'Domain ekstensi ini diblokir.',
    HutatsuExtAGateDecision.nsfwNeedsAdultToggle =>
      'Konten belum dinilai atau khusus dewasa: aktifkan '
          'toggle 18+ pada profil dewasa dulu.',
    HutatsuExtAGateDecision.hashMissing =>
      'Hash artefak belum tersedia, aktivasi ditahan.',
    HutatsuExtAGateDecision.hashMalformed =>
      'Hash artefak rusak, aktivasi ditahan.',
    HutatsuExtAGateDecision.hashMismatch =>
      'Hash artefak tidak cocok, aktivasi ditahan.',
  };
}
