/// Gate pasang/aktifkan ekstensi klaster A, fail-closed.
///
/// Urutan pemeriksaan: identitas profil belum termuat →
/// Kids → incognito → entri tak dikenal → entry index tidak
/// cocok katalog (nama/bahasa) → sumber belum terbukti
/// (animesub/animeplay ditahan) → setiap baseURL + URL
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

import 'hutatsu_ext_a_artifact.dart';
import 'hutatsu_ext_a_catalog.dart';
import 'hutatsu_ext_a_index.dart';
import 'hutatsu_ext_a_url.dart';

export 'hutatsu_ext_a_url.dart'
    show hutatsuExtACanonicalHttpsUrl, hutatsuExtAIsCleanHttpsUrl;

enum HutatsuExtAGateDecision {
  allowed,
  identityNotLoaded,
  kidsProfile,
  incognito,
  parentalBlocked,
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

class HutatsuExtAGateContext {
  const HutatsuExtAGateContext({
    required this.identityLoaded,
    required this.isKids,
    required this.isIncognito,
    required this.adultToggle18,
    this.parentalBlockExtensions = false,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool isIncognito;

  /// Toggle 18+ eksplisit pada profil dewasa.
  final bool adultToggle18;

  /// Kontrol orang tua lokal (B18) memblokir ekstensi untuk
  /// profil ini. Default false = orang tua belum opt-in.
  final bool parentalBlockExtensions;
}

class HutatsuExtAGateRequest {
  const HutatsuExtAGateRequest({
    required this.indexEntry,
    this.artifactBytes,
  });

  /// Entry index utuh hasil parser index (atau setara):
  /// satu-satunya sumber id/NSFW/URL/hash untuk gate.
  final HutatsuExtAIndexEntry indexEntry;
  final List<int>? artifactBytes;

  String get entryId => indexEntry.id;
  String get artifactUrl => indexEntry.artifactUrl;
  bool get indexNsfw => indexEntry.nsfw;
  String get expectedSha256 => indexEntry.sha256;
}

/// Klasifikasi URL untuk gate: null berarti lolos.
HutatsuExtAGateDecision? _urlDecision(String raw) {
  final canonical = hutatsuExtACanonicalHttpsUrl(raw);
  if (canonical == null) {
    final host = hutatsuExtANormalizedUrlHost(raw);
    if (host != null && hutatsuExtAIsBlacklistedHost(host)) {
      return HutatsuExtAGateDecision.blacklistedHost;
    }
    final parsed = Uri.tryParse(raw.trim());
    if (parsed != null &&
        parsed.scheme.toLowerCase() == 'https' &&
        parsed.host.isNotEmpty &&
        host == null) {
      return HutatsuExtAGateDecision.privateHost;
    }
    return HutatsuExtAGateDecision.nonHttpsUrl;
  }
  if (canonical.contains('#')) {
    return HutatsuExtAGateDecision.nonHttpsUrl;
  }
  if (hutatsuExtAIsBlacklistedHost(Uri.parse(canonical).host)) {
    return HutatsuExtAGateDecision.blacklistedHost;
  }
  return null;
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
  if (context.parentalBlockExtensions) {
    return HutatsuExtAGateDecision.parentalBlocked;
  }
  final entry = request.indexEntry;
  final site = hutatsuExtAById(entry.id);
  if (site == null) return HutatsuExtAGateDecision.unknownEntry;
  // Entry yang dibangun manual melewati parser tetap wajib
  // lolos validasi yang sama dengan parser index: versi
  // semver ketat, format tag bahasa (`id`/`id-ID`, bukan
  // `id-`/`id-ID-extra` yang subtag pertamanya kebetulan
  // cocok), nama persis, bahasa salah satu katalog.
  if (!hutatsuExtAIsSemver(entry.version) ||
      !hutatsuExtAIsLangTag(entry.lang) ||
      entry.name != site.name ||
      !site.languages.contains(entry.lang.split('-').first)) {
    return HutatsuExtAGateDecision.indexEntryMismatch;
  }
  if (site.activationHeld) {
    return HutatsuExtAGateDecision.sourceUnprovenHeld;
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
      site.nsfw == HutatsuExtANsfw.assessedNsfw ||
      site.nsfw == HutatsuExtANsfw.unassessed;
  if (needsAdult && !context.adultToggle18) {
    return HutatsuExtAGateDecision.nsfwNeedsAdultToggle;
  }
  final bytes = request.artifactBytes;
  if (bytes == null) return HutatsuExtAGateDecision.artifactMissing;
  if (bytes.isEmpty) return HutatsuExtAGateDecision.artifactEmpty;
  if (entry.sha256.isEmpty) return HutatsuExtAGateDecision.hashMissing;
  return switch (
      hutatsuExtAVerifyArtifact(bytes: bytes, expectedSha256: entry.sha256)) {
    HutatsuExtAHashVerdict.match => HutatsuExtAGateDecision.allowed,
    HutatsuExtAHashVerdict.mismatch => HutatsuExtAGateDecision.hashMismatch,
    HutatsuExtAHashVerdict.malformedExpected =>
      HutatsuExtAGateDecision.hashMalformed,
    HutatsuExtAHashVerdict.emptyArtifact =>
      HutatsuExtAGateDecision.artifactEmpty,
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
    HutatsuExtAGateDecision.parentalBlocked =>
      'Ekstensi diblokir kontrol orang tua untuk profil ini.',
    HutatsuExtAGateDecision.unknownEntry =>
      'Ekstensi tidak dikenal di katalog resmi.',
    HutatsuExtAGateDecision.indexEntryMismatch =>
      'Data ekstensi tidak cocok katalog resmi, aktivasi ditahan.',
    HutatsuExtAGateDecision.sourceUnprovenHeld =>
      'Sumber video ekstensi ini belum terbukti, aktivasi ditahan.',
    HutatsuExtAGateDecision.nonHttpsUrl =>
      'URL ekstensi wajib HTTPS absolut yang bersih.',
    HutatsuExtAGateDecision.blacklistedHost =>
      'Domain ekstensi ini diblokir.',
    HutatsuExtAGateDecision.privateHost =>
      'Domain ekstensi menunjuk alamat privat, aktivasi ditahan.',
    HutatsuExtAGateDecision.nsfwNeedsAdultToggle =>
      'Konten belum dinilai atau khusus dewasa: aktifkan '
          'toggle 18+ pada profil dewasa dulu.',
    HutatsuExtAGateDecision.artifactMissing =>
      'Artefak ekstensi belum tersedia, aktivasi ditahan.',
    HutatsuExtAGateDecision.artifactEmpty =>
      'Artefak ekstensi kosong, aktivasi ditahan.',
    HutatsuExtAGateDecision.hashMissing =>
      'Hash artefak belum tersedia, aktivasi ditahan.',
    HutatsuExtAGateDecision.hashMalformed =>
      'Hash artefak rusak, aktivasi ditahan.',
    HutatsuExtAGateDecision.hashMismatch =>
      'Hash artefak tidak cocok, aktivasi ditahan.',
  };
}
