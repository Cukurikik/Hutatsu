/// Gate pasang/aktifkan ekstensi klaster B, fail-closed.
///
/// Urutan pemeriksaan: identitas profil belum termuat →
/// Kids → incognito → entri tak dikenal → entry index tidak
/// cocok katalog (nama/bahasa) → sumber belum terbukti
/// (4 MuviPro-ajax ditahan) → setiap baseURL + URL
/// artefak wajib https kanonik bersih, bukan blacklist,
/// bukan privat/loopback/link-local/IP alternatif → NSFW /
/// NSFW belum dinilai tanpa toggle 18+ eksplisit profil
/// dewasa → artefak kosong ditolak → hash artefak.
///
/// Permintaan terikat pada SATU entry index utuh: id, nama,
/// bahasa, flag NSFW, URL artefak, dan hash semuanya dibaca
/// dari entry yang sama, jadi pemanggil tidak bisa
/// mencampur id entri A dengan artefak/hash/NSFW entri B.
///
/// NSFW katalog saat ini semuanya belum dinilai; gate
/// memperlakukannya sama konservatifnya dengan NSFW:
/// butuh toggle 18+, dan Kids selalu ditolak di depan.
library;

import 'hutatsu_ext_b_artifact.dart';
import 'hutatsu_ext_b_catalog.dart';
import 'hutatsu_ext_b_index.dart';
import 'hutatsu_ext_b_url.dart';

export 'hutatsu_ext_b_url.dart'
    show hutatsuExtBCanonicalHttpsUrl, hutatsuExtBIsCleanHttpsUrl;

enum HutatsuExtBGateDecision {
  allowed,
  identityNotLoaded,
  kidsProfile,
  incognito,
  unknownEntry,
  indexEntryMismatch,
  sourceUnprovenHeld,
  nonHttpsUrl,
  blacklistedHost,
  privateHost,
  nsfwNeedsAdultToggle,
  artifactMissing,
  artifactEmpty,
  hashMissing,
  hashMalformed,
  hashMismatch,
}

class HutatsuExtBGateContext {
  const HutatsuExtBGateContext({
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

class HutatsuExtBGateRequest {
  const HutatsuExtBGateRequest({
    required this.indexEntry,
    this.artifactBytes,
  });

  /// Entry index utuh hasil parser index (atau setara):
  /// satu-satunya sumber id/NSFW/URL/hash untuk gate.
  final HutatsuExtBIndexEntry indexEntry;
  final List<int>? artifactBytes;

  String get entryId => indexEntry.id;
  String get artifactUrl => indexEntry.artifactUrl;
  bool get indexNsfw => indexEntry.nsfw;
  String get expectedSha256 => indexEntry.sha256;
}

/// Klasifikasi URL untuk gate: null berarti lolos.
HutatsuExtBGateDecision? _urlDecision(String raw) {
  final canonical = hutatsuExtBCanonicalHttpsUrl(raw);
  if (canonical == null) {
    final host = hutatsuExtBNormalizedUrlHost(raw);
    if (host != null && hutatsuExtBIsBlacklistedHost(host)) {
      return HutatsuExtBGateDecision.blacklistedHost;
    }
    final parsed = Uri.tryParse(raw.trim());
    if (parsed != null &&
        parsed.scheme.toLowerCase() == 'https' &&
        parsed.host.isNotEmpty &&
        host == null) {
      return HutatsuExtBGateDecision.privateHost;
    }
    return HutatsuExtBGateDecision.nonHttpsUrl;
  }
  if (canonical.contains('#')) {
    return HutatsuExtBGateDecision.nonHttpsUrl;
  }
  if (hutatsuExtBIsBlacklistedHost(Uri.parse(canonical).host)) {
    return HutatsuExtBGateDecision.blacklistedHost;
  }
  return null;
}

HutatsuExtBGateDecision hutatsuExtBGate(
  HutatsuExtBGateContext context,
  HutatsuExtBGateRequest request,
) {
  if (!context.identityLoaded) {
    return HutatsuExtBGateDecision.identityNotLoaded;
  }
  if (context.isKids) return HutatsuExtBGateDecision.kidsProfile;
  if (context.isIncognito) return HutatsuExtBGateDecision.incognito;
  final entry = request.indexEntry;
  final site = hutatsuExtBById(entry.id);
  if (site == null) return HutatsuExtBGateDecision.unknownEntry;
  // Entry yang dibangun manual melewati parser tetap wajib
  // lolos validasi yang sama dengan parser index: versi
  // semver ketat, format tag bahasa (`id`/`id-ID`, bukan
  // `id-`/`id-ID-extra` yang subtag pertamanya kebetulan
  // cocok), nama persis, bahasa salah satu katalog.
  if (!hutatsuExtBIsSemver(entry.version) ||
      !hutatsuExtBIsLangTag(entry.lang) ||
      entry.name != site.name ||
      !site.languages.contains(entry.lang.split('-').first)) {
    return HutatsuExtBGateDecision.indexEntryMismatch;
  }
  if (site.activationHeld) {
    return HutatsuExtBGateDecision.sourceUnprovenHeld;
  }
  // Per baseURL: mirror kedua tidak lolos hanya karena
  // baseURL pertama bersih.
  for (final baseUrl in site.baseUrls) {
    final decision = _urlDecision(baseUrl);
    if (decision != null) return decision;
  }
  final artifactDecision = _urlDecision(entry.artifactUrl);
  if (artifactDecision != null) return artifactDecision;
  final needsAdult = entry.nsfw ||
      site.nsfw == HutatsuExtBNsfw.assessedNsfw ||
      site.nsfw == HutatsuExtBNsfw.unassessed;
  if (needsAdult && !context.adultToggle18) {
    return HutatsuExtBGateDecision.nsfwNeedsAdultToggle;
  }
  final bytes = request.artifactBytes;
  if (bytes == null) return HutatsuExtBGateDecision.artifactMissing;
  if (bytes.isEmpty) return HutatsuExtBGateDecision.artifactEmpty;
  if (entry.sha256.isEmpty) return HutatsuExtBGateDecision.hashMissing;
  return switch (
      hutatsuExtBVerifyArtifact(bytes: bytes, expectedSha256: entry.sha256)) {
    HutatsuExtBHashVerdict.match => HutatsuExtBGateDecision.allowed,
    HutatsuExtBHashVerdict.mismatch => HutatsuExtBGateDecision.hashMismatch,
    HutatsuExtBHashVerdict.malformedExpected =>
      HutatsuExtBGateDecision.hashMalformed,
    HutatsuExtBHashVerdict.emptyArtifact =>
      HutatsuExtBGateDecision.artifactEmpty,
  };
}

String hutatsuExtBGateMessage(HutatsuExtBGateDecision decision) {
  return switch (decision) {
    HutatsuExtBGateDecision.allowed => 'Ekstensi boleh diaktifkan.',
    HutatsuExtBGateDecision.identityNotLoaded =>
      'Profil belum termuat, ekstensi belum bisa diaktifkan.',
    HutatsuExtBGateDecision.kidsProfile =>
      'Ekstensi ini tidak tersedia untuk profil Anak.',
    HutatsuExtBGateDecision.incognito =>
      'Ekstensi tidak bisa diaktifkan dalam mode samaran.',
    HutatsuExtBGateDecision.unknownEntry =>
      'Ekstensi tidak dikenal di katalog resmi.',
    HutatsuExtBGateDecision.indexEntryMismatch =>
      'Data ekstensi tidak cocok katalog resmi, aktivasi ditahan.',
    HutatsuExtBGateDecision.sourceUnprovenHeld =>
      'Sumber video ekstensi ini belum terbukti, aktivasi ditahan.',
    HutatsuExtBGateDecision.nonHttpsUrl =>
      'URL ekstensi wajib HTTPS absolut yang bersih.',
    HutatsuExtBGateDecision.blacklistedHost =>
      'Domain ekstensi ini diblokir.',
    HutatsuExtBGateDecision.privateHost =>
      'Domain ekstensi menunjuk alamat privat, aktivasi ditahan.',
    HutatsuExtBGateDecision.nsfwNeedsAdultToggle =>
      'Konten belum dinilai atau khusus dewasa: aktifkan '
          'toggle 18+ pada profil dewasa dulu.',
    HutatsuExtBGateDecision.artifactMissing =>
      'Artefak ekstensi belum tersedia, aktivasi ditahan.',
    HutatsuExtBGateDecision.artifactEmpty =>
      'Artefak ekstensi kosong, aktivasi ditahan.',
    HutatsuExtBGateDecision.hashMissing =>
      'Hash artefak belum tersedia, aktivasi ditahan.',
    HutatsuExtBGateDecision.hashMalformed =>
      'Hash artefak rusak, aktivasi ditahan.',
    HutatsuExtBGateDecision.hashMismatch =>
      'Hash artefak tidak cocok, aktivasi ditahan.',
  };
}
