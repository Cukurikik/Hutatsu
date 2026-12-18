/// Planner poster/artwork: rencana deklaratif terverifikasi
/// + kandidat artwork milik host menjadi rencana artwork
/// immutable (satu pilihan per jenis artwork), atau
/// penolakan fail-closed dengan alasan jujur.
///
/// Plugin tidak mengambil gambar dan tidak menyerahkan URL:
/// kandidat datang dari jalur host sendiri (mis. hasil
/// dispatcher metadata/TMDB bawaan), planner hanya
/// menyaringnya terhadap profil terverifikasi — sumber dan
/// host wajib dinyatakan profil, URL wajib HTTPS kanonik
/// raster persis seperti hasil poster dispatcher metadata,
/// format wajib dinyatakan, dimensi wajib berpasangan dan
/// rasio masuk akal untuk jenisnya, dan artwork NSFW
/// (flag kandidat ATAU sumber) disaring bila toggle 18+
/// mati. Kids/incognito/identitas belum termuat ditolak
/// sebelum kandidat disentuh, jadi poster NSFW tidak
/// pernah bocor ke Kids lewat jalur ini.
///
/// Batas decode/cache hasil adalah minimum batas host dan
/// batas profil: profil hanya memperketat. Ukuran decode
/// tidak pernah melebihi dimensi sumber (tidak upscale)
/// dan rasio dipertahankan. Host yang mengambil gambar
/// tetap wajib memeriksa resolusi DNS/IP, redirect, dan
/// isi gambar yang benar-benar diterima; URL sah di sini
/// bukan bukti isi aman.
library;

import 'dart:convert';
import 'dart:math' as math;

import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_execution.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import 'hutatsu_plugin_metadata.dart';
import 'hutatsu_plugin_poster.dart';

const int hutatsuPluginPosterMaxCandidates = 64;

/// Batas host untuk decode/cache artwork. Nilai di luar
/// rentang profil dianggap keadaan host rusak dan planner
/// menolak, bukan menebak batas aman sendiri.
class HutatsuPluginPosterHostCaps {
  const HutatsuPluginPosterHostCaps({
    this.maxDecodeWidth,
    this.maxDecodeHeight,
    this.maxCacheBytes,
    this.maxCacheAgeDays,
  });

  final int? maxDecodeWidth;
  final int? maxDecodeHeight;
  final int? maxCacheBytes;
  final int? maxCacheAgeDays;
}

/// Kandidat artwork dari jalur host sendiri. Bukan data
/// plugin: [sourceId] wajib menunjuk sumber yang dinyatakan
/// profil dan host [url] wajib ada di allowlist sumber itu.
class HutatsuPluginPosterCandidate {
  const HutatsuPluginPosterCandidate({
    required this.sourceId,
    required this.kind,
    required this.url,
    required this.width,
    required this.height,
    this.languageTag,
    this.nsfw = false,
  });

  final String sourceId;
  final HutatsuPluginArtworkKind kind;
  final String url;

  /// Dimensi piksel sumber; wajib sah berpasangan supaya
  /// batas decode bisa dihitung tanpa menebak.
  final int width;
  final int height;

  /// Tag bahasa artwork (mis. logo `id`); opsional.
  final String? languageTag;

  /// Flag NSFW kandidat dari host; sumber NSFW juga
  /// menyaring kandidatnya walau flag ini false.
  final bool nsfw;
}

enum HutatsuPluginPosterDecision {
  allowed,
  identityNotLoaded,
  kidsProfile,
  incognito,
  notMetadataPlugin,
  capabilityNotApproved,
  pluginNsfwBlocked,
  noPosterProfile,
  invalidRequest,
  noArtwork,
}

/// Alasan kandidat dibuang; hanya hitungan yang disimpan,
/// URL kandidat tidak pernah masuk diagnostik/log.
enum HutatsuPluginPosterDrop {
  unknownSource,
  kindNotDeclared,
  mediaKindNotDeclared,
  hostNotDeclared,
  invalidUrl,
  formatNotDeclared,
  invalidDimensions,
  aspectMismatch,
  invalidLanguage,
  nsfwFiltered,
  duplicateUrl,
}

/// Satu artwork terpilih untuk host tampilkan/ambil.
class HutatsuPluginPosterSelection {
  const HutatsuPluginPosterSelection({
    required this.kind,
    required this.sourceId,
    required this.url,
    required this.width,
    required this.height,
    required this.decodeWidth,
    required this.decodeHeight,
    required this.cacheKey,
    required this.nsfw,
    this.languageTag,
  });

  final HutatsuPluginArtworkKind kind;
  final String sourceId;
  final String url;
  final int width;
  final int height;

  /// Ukuran decode maksimum untuk host (cacheWidth/
  /// cacheHeight): tidak melebihi sumber, rasio sama,
  /// dibatasi minimum batas host dan profil.
  final int decodeWidth;
  final int decodeHeight;

  /// Kunci cache stabil turunan hash; URL mentah tidak
  /// perlu jadi kunci/log. Berubah hanya bila plugin,
  /// sumber, jenis, atau URL berubah.
  final String cacheKey;

  /// True hanya bila toggle 18+ menyala saat rencana
  /// dibuat; host tetap wajib gerbang tampilnya sendiri
  /// bila profil berubah sesudah rencana dibuat.
  final bool nsfw;
  final String? languageTag;
}

/// Rencana artwork tervalidasi; immutable.
class HutatsuPluginPosterPlan {
  HutatsuPluginPosterPlan({
    required this.pluginId,
    required Map<HutatsuPluginArtworkKind, HutatsuPluginPosterSelection>
        selections,
    required this.maxCacheBytes,
    required this.maxCacheAgeDays,
    required Map<HutatsuPluginPosterDrop, int> dropped,
  })  : selections = Map.unmodifiable(selections),
        dropped = Map.unmodifiable(dropped);

  final String pluginId;

  /// Pilihan per jenis artwork; jenis tanpa kandidat sah
  /// tidak ada di peta (bukan pilihan kosong).
  final Map<HutatsuPluginArtworkKind, HutatsuPluginPosterSelection>
      selections;

  /// Batas cache efektif (minimum host/profil); null =
  /// tidak ada batas dinyatakan salah satu pihak, host
  /// memakai batas bawaannya sendiri.
  final int? maxCacheBytes;
  final int? maxCacheAgeDays;

  /// Hitungan kandidat dibuang per alasan, tanpa URL.
  final Map<HutatsuPluginPosterDrop, int> dropped;

  HutatsuPluginPosterSelection? selectionFor(
    HutatsuPluginArtworkKind kind,
  ) =>
      selections[kind];

  /// Ringkasan aman log: tanpa URL/host/judul apa pun.
  String get logSummary =>
      'posterPlan plugin=$pluginId kinds='
      '${selections.keys.map((k) => k.name).join(',')} '
      'dropped=${dropped.values.fold<int>(0, (a, b) => a + b)} '
      'maxCacheBytes=$maxCacheBytes '
      'maxCacheAgeDays=$maxCacheAgeDays';
}

class HutatsuPluginPosterResult {
  const HutatsuPluginPosterResult(
    this.decision, {
    this.plan,
    this.dropped = const {},
  });

  final HutatsuPluginPosterDecision decision;
  final HutatsuPluginPosterPlan? plan;

  /// Hitungan kandidat dibuang per alasan (juga saat
  /// noArtwork), tanpa URL kandidat.
  final Map<HutatsuPluginPosterDrop, int> dropped;

  bool get isAllowed =>
      decision == HutatsuPluginPosterDecision.allowed && plan != null;

  String get message => switch (decision) {
        HutatsuPluginPosterDecision.allowed =>
          'Rencana artwork tervalidasi dan boleh dipakai host.',
        HutatsuPluginPosterDecision.identityNotLoaded =>
          'Identitas profil belum termuat, artwork ditahan.',
        HutatsuPluginPosterDecision.kidsProfile =>
          'Profil Kids tidak boleh memakai plugin poster.',
        HutatsuPluginPosterDecision.incognito =>
          'Mode incognito tidak boleh memakai plugin poster.',
        HutatsuPluginPosterDecision.notMetadataPlugin =>
          'Plugin ini bukan plugin metadata, artwork ditahan.',
        HutatsuPluginPosterDecision.capabilityNotApproved =>
          'Kemampuan metadata belum disetujui eksplisit, '
              'artwork ditahan.',
        HutatsuPluginPosterDecision.pluginNsfwBlocked =>
          'Plugin dewasa butuh toggle 18+, artwork ditahan.',
        HutatsuPluginPosterDecision.noPosterProfile =>
          'Plugin tidak menyatakan profil poster, artwork '
              'ditahan.',
        HutatsuPluginPosterDecision.invalidRequest =>
          'Permintaan artwork host tidak sah, ditahan.',
        HutatsuPluginPosterDecision.noArtwork =>
          'Tidak ada kandidat artwork yang lolos profil, '
              'ditahan.',
      };
}

bool _capsValid(HutatsuPluginPosterHostCaps caps) {
  bool decodeOk(int? value) =>
      value == null ||
      (value >= hutatsuPluginPosterMinDecodeDimension &&
          value <= hutatsuPluginPosterMaxDecodeDimension);
  return decodeOk(caps.maxDecodeWidth) &&
      decodeOk(caps.maxDecodeHeight) &&
      (caps.maxCacheBytes == null ||
          (caps.maxCacheBytes! >= hutatsuPluginPosterMinCacheBytes &&
              caps.maxCacheBytes! <=
                  hutatsuPluginPosterMaxCacheBytes)) &&
      (caps.maxCacheAgeDays == null ||
          (caps.maxCacheAgeDays! >= 1 &&
              caps.maxCacheAgeDays! <=
                  hutatsuPluginPosterMaxCacheAgeDays));
}

int? _tighter(int? host, int? profile) {
  if (host == null) return profile;
  if (profile == null) return host;
  return math.min(host, profile);
}

/// Rencanakan artwork. Urutan fail-closed: konteks profil
/// (identitas/Kids/incognito) sebelum kandidat disentuh,
/// lalu jenis+kemampuan+persetujuan eksplisit, NSFW
/// plugin, profil ada, permintaan sah, baru penyaringan
/// kandidat. Pemilihan deterministik: sumber default
/// profil lalu urutan deklarasi sumber, lalu urutan bahasa
/// pilihan profil, lalu urutan
/// kandidat host; satu pilihan per jenis artwork.
HutatsuPluginPosterResult hutatsuPluginPlanPoster({
  required HutatsuPluginGateContext context,
  required HutatsuPluginDeclarativePlan plan,
  required HutatsuMetadataMediaKind mediaKind,
  required List<HutatsuPluginPosterCandidate> candidates,
  HutatsuPluginPosterHostCaps hostCaps =
      const HutatsuPluginPosterHostCaps(),
}) {
  HutatsuPluginPosterResult blocked(
    HutatsuPluginPosterDecision decision,
  ) =>
      HutatsuPluginPosterResult(decision);

  if (!context.identityLoaded) {
    return blocked(HutatsuPluginPosterDecision.identityNotLoaded);
  }
  if (context.isKids) {
    return blocked(HutatsuPluginPosterDecision.kidsProfile);
  }
  if (context.isIncognito) {
    return blocked(HutatsuPluginPosterDecision.incognito);
  }
  if (plan.kind != HutatsuPluginKind.metadata) {
    return blocked(HutatsuPluginPosterDecision.notMetadataPlugin);
  }
  // metadataProvide bukan kemampuan sensitif fondasi, tapi
  // artwork membawa host gambar pihak ketiga ke permukaan
  // tampil: planner tetap mewajibkan persetujuan eksplisit
  // tercatat, fail-closed.
  if (!plan.allowsHook(HutatsuPluginCapability.metadataProvide) ||
      !context.approvedCapabilities
          .contains(HutatsuPluginCapability.metadataProvide)) {
    return blocked(HutatsuPluginPosterDecision.capabilityNotApproved);
  }
  if (plan.nsfw && !context.adultToggle18) {
    return blocked(HutatsuPluginPosterDecision.pluginNsfwBlocked);
  }
  final profile = plan.posterProfile;
  if (profile == null || profile.sources.isEmpty) {
    return blocked(HutatsuPluginPosterDecision.noPosterProfile);
  }
  if (candidates.length > hutatsuPluginPosterMaxCandidates ||
      !_capsValid(hostCaps)) {
    return blocked(HutatsuPluginPosterDecision.invalidRequest);
  }

  final maxDecodeWidth =
      _tighter(hostCaps.maxDecodeWidth, profile.maxDecodeWidth);
  final maxDecodeHeight =
      _tighter(hostCaps.maxDecodeHeight, profile.maxDecodeHeight);

  final dropped = <HutatsuPluginPosterDrop, int>{};
  void drop(HutatsuPluginPosterDrop reason) =>
      dropped[reason] = (dropped[reason] ?? 0) + 1;

  // Kandidat sah dikumpulkan dengan kunci urut
  // deterministik; duplikat URL persis dibuang sesudah
  // kemunculan sah pertama.
  final seenUrls = <String>{};
  final valid = <(int, int, int, HutatsuPluginPosterCandidate)>[];
  for (var index = 0; index < candidates.length; index++) {
    final candidate = candidates[index];
    final sourceIndex = profile.sources
        .indexWhere((source) => source.id == candidate.sourceId);
    if (sourceIndex < 0) {
      drop(HutatsuPluginPosterDrop.unknownSource);
      continue;
    }
    final source = profile.sources[sourceIndex];
    if (!source.kinds.contains(candidate.kind)) {
      drop(HutatsuPluginPosterDrop.kindNotDeclared);
      continue;
    }
    if (!source.mediaKinds.contains(mediaKind)) {
      drop(HutatsuPluginPosterDrop.mediaKindNotDeclared);
      continue;
    }
    if (!hutatsuMetadataIsValidPosterUrl(candidate.url)) {
      drop(HutatsuPluginPosterDrop.invalidUrl);
      continue;
    }
    final uri = Uri.parse(candidate.url);
    if (!source.hosts.contains(uri.host)) {
      drop(HutatsuPluginPosterDrop.hostNotDeclared);
      continue;
    }
    final path = uri.path;
    final extension =
        path.substring(path.lastIndexOf('.') + 1).toLowerCase();
    if (!profile.formats.contains(extension)) {
      drop(HutatsuPluginPosterDrop.formatNotDeclared);
      continue;
    }
    if (candidate.width < hutatsuMetadataPluginMinPosterDimension ||
        candidate.width > hutatsuMetadataPluginMaxPosterDimension ||
        candidate.height < hutatsuMetadataPluginMinPosterDimension ||
        candidate.height > hutatsuMetadataPluginMaxPosterDimension) {
      drop(HutatsuPluginPosterDrop.invalidDimensions);
      continue;
    }
    final (minAspect, maxAspect) = candidate.kind.aspectRange;
    final aspect = candidate.width / candidate.height;
    if (aspect < minAspect || aspect > maxAspect) {
      drop(HutatsuPluginPosterDrop.aspectMismatch);
      continue;
    }
    final languageTag = candidate.languageTag;
    if (languageTag != null &&
        !hutatsuPluginPosterIsValidLanguageTag(languageTag)) {
      drop(HutatsuPluginPosterDrop.invalidLanguage);
      continue;
    }
    if ((candidate.nsfw || source.nsfw) && !context.adultToggle18) {
      drop(HutatsuPluginPosterDrop.nsfwFiltered);
      continue;
    }
    if (!seenUrls.add(candidate.url)) {
      drop(HutatsuPluginPosterDrop.duplicateUrl);
      continue;
    }
    var languageRank = profile.preferredLanguages.length;
    if (languageTag != null) {
      // Cocok persis atau subtag utama sama (id-ID cocok
      // pilihan id); urutan pilihan profil yang menentukan.
      final primary = languageTag.split('-').first.toLowerCase();
      final rank = profile.preferredLanguages.indexWhere(
        (preferred) =>
            preferred.toLowerCase() == languageTag.toLowerCase() ||
            preferred.split('-').first.toLowerCase() == primary,
      );
      if (rank >= 0) languageRank = rank;
    }
    // Sumber default profil adalah prioritas pertama;
    // sumber lain mengikuti urutan deklarasi sesudahnya.
    final sourceRank = candidate.sourceId == profile.defaultSourceId
        ? 0
        : sourceIndex + 1;
    valid.add((sourceRank, languageRank, index, candidate));
  }

  if (valid.isEmpty) {
    return HutatsuPluginPosterResult(
      HutatsuPluginPosterDecision.noArtwork,
      dropped: Map.unmodifiable(dropped),
    );
  }
  valid.sort((a, b) {
    final bySource = a.$1.compareTo(b.$1);
    if (bySource != 0) return bySource;
    final byLanguage = a.$2.compareTo(b.$2);
    if (byLanguage != 0) return byLanguage;
    return a.$3.compareTo(b.$3);
  });

  final selections =
      <HutatsuPluginArtworkKind, HutatsuPluginPosterSelection>{};
  for (final (_, _, _, candidate) in valid) {
    if (selections.containsKey(candidate.kind)) continue;
    final source = profile.sourceById(candidate.sourceId)!;
    var scale = 1.0;
    if (maxDecodeWidth != null && candidate.width > maxDecodeWidth) {
      scale = math.min(scale, maxDecodeWidth / candidate.width);
    }
    if (maxDecodeHeight != null && candidate.height > maxDecodeHeight) {
      scale = math.min(scale, maxDecodeHeight / candidate.height);
    }
    final decodeWidth =
        math.max(1, (candidate.width * scale).floor());
    final decodeHeight =
        math.max(1, (candidate.height * scale).floor());
    selections[candidate.kind] = HutatsuPluginPosterSelection(
      kind: candidate.kind,
      sourceId: candidate.sourceId,
      url: candidate.url,
      width: candidate.width,
      height: candidate.height,
      decodeWidth: decodeWidth,
      decodeHeight: decodeHeight,
      cacheKey: hutatsuPluginSha256Hex(
        utf8.encode(
          '${plan.pluginId}|${candidate.sourceId}|'
          '${candidate.kind.name}|${candidate.url}',
        ),
      ),
      nsfw: candidate.nsfw || source.nsfw,
      languageTag: candidate.languageTag,
    );
  }

  return HutatsuPluginPosterResult(
    HutatsuPluginPosterDecision.allowed,
    plan: HutatsuPluginPosterPlan(
      pluginId: plan.pluginId,
      selections: selections,
      maxCacheBytes:
          _tighter(hostCaps.maxCacheBytes, profile.maxCacheBytes),
      maxCacheAgeDays:
          _tighter(hostCaps.maxCacheAgeDays, profile.maxCacheAgeDays),
      dropped: dropped,
    ),
    dropped: Map.unmodifiable(dropped),
  );
}
