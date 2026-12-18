/// Planner rating: rencana deklaratif terverifikasi +
/// kandidat rating milik host menjadi rencana rating
/// immutable hasil gabungan multi-sumber, penolakan
/// fail-closed, atau unknown jujur bila tidak ada skor
/// valid.
///
/// Plugin tidak mengambil rating dan tidak menyerahkan
/// URL/kredensial: kandidat datang dari jalur host
/// sendiri (mis. hasil dispatcher metadata bawaan),
/// planner hanya menyaringnya terhadap profil
/// terverifikasi — sumber wajib dinyatakan profil, skor
/// wajib finite di dalam skala sumbernya, suara dan
/// kesegaran wajib memenuhi batas efektif (profil hanya
/// memperketat host), dan rating NSFW (flag kandidat
/// ATAU sumber) disaring bila toggle 18+ mati.
/// Kids/incognito/identitas belum termuat ditolak
/// sebelum kandidat disentuh.
///
/// Unknown jujur: kandidat berskor null adalah unknown
/// eksplisit. Ia tidak pernah dihitung nol, tidak
/// menimpa dan tidak menghalangi nilai valid sumber
/// yang sama, dan bila semua kandidat unknown/dibuang
/// hasilnya `noRating` tanpa angka karangan. Skor nol
/// yang dinyatakan sumber adalah nilai valid dan
/// dibedakan tegas dari unknown. Satu sumber hanya
/// menyumbang satu nilai valid (yang pertama) supaya
/// satu sumber tidak bisa menggandakan bobotnya dalam
/// gabungan.
library;

import 'dart:math' as math;

import '../hutatsu_plugin_execution.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import 'hutatsu_plugin_metadata.dart';
import 'hutatsu_plugin_rating.dart';

const int hutatsuPluginRatingMaxCandidates = 64;

/// Toleransi jam kandidat dari masa depan; lebih dari
/// ini waktu observasi dianggap rusak, bukan segar.
const Duration hutatsuPluginRatingMaxFutureSkew = Duration(days: 1);

/// Batas host untuk rating. Nilai di luar rentang profil
/// dianggap keadaan host rusak dan planner menolak,
/// bukan menebak batas aman sendiri.
class HutatsuPluginRatingHostCaps {
  const HutatsuPluginRatingHostCaps({
    this.minVoteCount,
    this.maxRatingAgeDays,
  });

  final int? minVoteCount;
  final int? maxRatingAgeDays;
}

/// Kandidat rating dari jalur host sendiri. Bukan data
/// plugin: [sourceId] wajib menunjuk sumber yang
/// dinyatakan profil.
class HutatsuPluginRatingCandidate {
  const HutatsuPluginRatingCandidate({
    required this.sourceId,
    this.score,
    this.voteCount,
    this.observedAt,
    this.nsfw = false,
  });

  final String sourceId;

  /// Skor pada skala sumbernya; null = unknown eksplisit
  /// (sumber belum punya skor). Nol adalah skor valid.
  final double? score;

  /// Jumlah suara; null = tak diketahui, tidak dikarang.
  final int? voteCount;

  /// Waktu host mengamati rating ini; null = tak
  /// diketahui, tidak dianggap segar bila batas umur
  /// dinyatakan.
  final DateTime? observedAt;

  /// Flag NSFW kandidat dari host; sumber NSFW juga
  /// menyaring kandidatnya walau flag ini false.
  final bool nsfw;
}

enum HutatsuPluginRatingDecision {
  allowed,
  identityNotLoaded,
  kidsProfile,
  incognito,
  notMetadataPlugin,
  capabilityNotApproved,
  pluginNsfwBlocked,
  noRatingProfile,
  invalidRequest,

  /// Tidak ada skor valid: rating unknown jujur. Ini
  /// bukan penolakan keamanan dan bukan skor nol; host
  /// wajib menampilkan unknown, bukan angka karangan.
  noRating,
}

/// Alasan kandidat dibuang; hanya hitungan yang
/// disimpan, skor/judul tidak pernah masuk diagnostik.
enum HutatsuPluginRatingDrop {
  unknownSource,
  mediaKindNotDeclared,
  invalidScore,
  invalidVoteCount,
  insufficientVotes,
  unknownAge,
  stale,
  futureTimestamp,
  nsfwFiltered,
  duplicateSource,
}

/// Satu kontribusi sumber valid dalam gabungan.
class HutatsuPluginRatingContribution {
  const HutatsuPluginRatingContribution({
    required this.sourceId,
    required this.label,
    required this.scale,
    required this.rawScore,
    required this.normalizedScore,
    required this.nsfw,
    this.voteCount,
  });

  final String sourceId;
  final String label;
  final HutatsuPluginRatingScale scale;

  /// Skor persis seperti dinyatakan sumber, pada
  /// skalanya sendiri.
  final double rawScore;

  /// Skor ternormalisasi 0..10.
  final double normalizedScore;

  /// Jumlah suara; null = tak diketahui sumber/host.
  final int? voteCount;

  /// True hanya bila toggle 18+ menyala saat rencana
  /// dibuat; host tetap wajib gerbang tampilnya sendiri
  /// bila profil berubah sesudah rencana dibuat.
  final bool nsfw;
}

/// Rencana rating tervalidasi; immutable.
class HutatsuPluginRatingPlan {
  HutatsuPluginRatingPlan({
    required this.pluginId,
    required this.score,
    required this.displayScore,
    required this.mergeStrategy,
    required List<HutatsuPluginRatingContribution> contributions,
    required this.unknownCount,
    required Map<HutatsuPluginRatingDrop, int> dropped,
    this.totalVoteCount,
  })  : contributions = List.unmodifiable(contributions),
        dropped = Map.unmodifiable(dropped);

  final String pluginId;

  /// Skor gabungan ternormalisasi 0..10, tidak
  /// dibulatkan. Selalu berasal dari skor valid sumber;
  /// unknown tidak pernah menjadi angka ini.
  final double score;

  /// Skor tampil dibulatkan menurut desimal profil dan
  /// di-clamp 0..10.
  final double displayScore;

  final HutatsuPluginRatingMergeStrategy mergeStrategy;

  /// Kontribusi valid per sumber, urutan deklarasi
  /// profil (deterministik, bukan urutan kandidat).
  final List<HutatsuPluginRatingContribution> contributions;

  /// Total suara yang diketahui; null bila tidak ada
  /// kontribusi yang jumlah suaranya diketahui (unknown
  /// jujur, bukan nol karangan). Bila sebagian
  /// diketahui, ini jumlah yang diketahui saja.
  final int? totalVoteCount;

  /// Kandidat unknown eksplisit yang dilewati; mereka
  /// tidak menimpa nilai valid mana pun.
  final int unknownCount;

  /// Hitungan kandidat dibuang per alasan, tanpa skor.
  final Map<HutatsuPluginRatingDrop, int> dropped;

  /// Ringkasan aman log: tanpa skor/judul apa pun.
  String get logSummary =>
      'ratingPlan plugin=$pluginId '
      'strategy=${mergeStrategy.name} '
      'sources=${contributions.length} '
      'unknown=$unknownCount '
      'dropped=${dropped.values.fold<int>(0, (a, b) => a + b)}';
}

class HutatsuPluginRatingResult {
  const HutatsuPluginRatingResult(
    this.decision, {
    this.plan,
    this.unknownCount = 0,
    this.dropped = const {},
  });

  final HutatsuPluginRatingDecision decision;
  final HutatsuPluginRatingPlan? plan;

  /// Kandidat unknown eksplisit (juga saat noRating).
  final int unknownCount;

  /// Hitungan kandidat dibuang per alasan (juga saat
  /// noRating), tanpa skor kandidat.
  final Map<HutatsuPluginRatingDrop, int> dropped;

  bool get isAllowed =>
      decision == HutatsuPluginRatingDecision.allowed && plan != null;

  /// True bila rating unknown jujur: host menampilkan
  /// unknown, bukan nol dan bukan angka karangan.
  bool get isUnknown =>
      decision == HutatsuPluginRatingDecision.noRating;

  String get message => switch (decision) {
        HutatsuPluginRatingDecision.allowed =>
          'Rencana rating tervalidasi dan boleh dipakai host.',
        HutatsuPluginRatingDecision.identityNotLoaded =>
          'Identitas profil belum termuat, rating ditahan.',
        HutatsuPluginRatingDecision.kidsProfile =>
          'Profil Kids tidak boleh memakai plugin rating.',
        HutatsuPluginRatingDecision.incognito =>
          'Mode incognito tidak boleh memakai plugin rating.',
        HutatsuPluginRatingDecision.notMetadataPlugin =>
          'Plugin ini bukan plugin metadata, rating ditahan.',
        HutatsuPluginRatingDecision.capabilityNotApproved =>
          'Kemampuan metadata belum disetujui eksplisit, '
              'rating ditahan.',
        HutatsuPluginRatingDecision.pluginNsfwBlocked =>
          'Plugin dewasa butuh toggle 18+, rating ditahan.',
        HutatsuPluginRatingDecision.noRatingProfile =>
          'Plugin tidak menyatakan profil rating, rating '
              'ditahan.',
        HutatsuPluginRatingDecision.invalidRequest =>
          'Permintaan rating host tidak sah, ditahan.',
        HutatsuPluginRatingDecision.noRating =>
          'Tidak ada skor valid dari sumber mana pun; '
              'rating unknown, bukan nol.',
      };
}

bool _capsValid(HutatsuPluginRatingHostCaps caps) {
  return (caps.minVoteCount == null ||
          (caps.minVoteCount! >= 0 &&
              caps.minVoteCount! <=
                  hutatsuMetadataPluginMaxVoteCount)) &&
      (caps.maxRatingAgeDays == null ||
          (caps.maxRatingAgeDays! >= 1 &&
              caps.maxRatingAgeDays! <=
                  hutatsuPluginRatingMaxAgeDays));
}

/// Rencanakan rating gabungan. Urutan fail-closed:
/// konteks profil (identitas/Kids/incognito) sebelum
/// kandidat disentuh, lalu jenis+kemampuan+persetujuan
/// eksplisit, NSFW plugin, profil ada, permintaan sah,
/// baru penyaringan kandidat dan penggabungan. [now]
/// wajib diserahkan host supaya kesegaran deterministik
/// dan bisa diuji; planner tidak membaca jam sendiri.
HutatsuPluginRatingResult hutatsuPluginPlanRating({
  required HutatsuPluginGateContext context,
  required HutatsuPluginDeclarativePlan plan,
  required HutatsuMetadataMediaKind mediaKind,
  required List<HutatsuPluginRatingCandidate> candidates,
  required DateTime now,
  HutatsuPluginRatingHostCaps hostCaps =
      const HutatsuPluginRatingHostCaps(),
}) {
  HutatsuPluginRatingResult blocked(
    HutatsuPluginRatingDecision decision,
  ) =>
      HutatsuPluginRatingResult(decision);

  if (!context.identityLoaded) {
    return blocked(HutatsuPluginRatingDecision.identityNotLoaded);
  }
  if (context.isKids) {
    return blocked(HutatsuPluginRatingDecision.kidsProfile);
  }
  if (context.isIncognito) {
    return blocked(HutatsuPluginRatingDecision.incognito);
  }
  if (plan.kind != HutatsuPluginKind.metadata) {
    return blocked(HutatsuPluginRatingDecision.notMetadataPlugin);
  }
  // metadataProvide bukan kemampuan sensitif fondasi,
  // tapi rating sumber pihak ketiga masuk permukaan
  // tampil: planner tetap mewajibkan persetujuan
  // eksplisit tercatat, fail-closed (pola poster).
  if (!plan.allowsHook(HutatsuPluginCapability.metadataProvide) ||
      !context.approvedCapabilities
          .contains(HutatsuPluginCapability.metadataProvide)) {
    return blocked(HutatsuPluginRatingDecision.capabilityNotApproved);
  }
  if (plan.nsfw && !context.adultToggle18) {
    return blocked(HutatsuPluginRatingDecision.pluginNsfwBlocked);
  }
  final profile = plan.ratingProfile;
  if (profile == null || profile.sources.isEmpty) {
    return blocked(HutatsuPluginRatingDecision.noRatingProfile);
  }
  if (candidates.length > hutatsuPluginRatingMaxCandidates ||
      !_capsValid(hostCaps)) {
    return blocked(HutatsuPluginRatingDecision.invalidRequest);
  }

  // Batas efektif: profil hanya memperketat host.
  final minVoteCount = math.max(
    hostCaps.minVoteCount ?? 0,
    profile.minVoteCount ?? 0,
  );
  final maxAgeDays = switch ((hostCaps.maxRatingAgeDays,
      profile.maxRatingAgeDays)) {
    (final int host, final int prof) => math.min(host, prof),
    (final int host, null) => host,
    (null, final int prof) => prof,
    (null, null) => null,
  };

  final dropped = <HutatsuPluginRatingDrop, int>{};
  void drop(HutatsuPluginRatingDrop reason) =>
      dropped[reason] = (dropped[reason] ?? 0) + 1;

  var unknownCount = 0;
  final accepted = <String, HutatsuPluginRatingContribution>{};
  for (final candidate in candidates) {
    final source = profile.sourceById(candidate.sourceId);
    if (source == null) {
      drop(HutatsuPluginRatingDrop.unknownSource);
      continue;
    }
    if (!source.mediaKinds.contains(mediaKind)) {
      drop(HutatsuPluginRatingDrop.mediaKindNotDeclared);
      continue;
    }
    if ((candidate.nsfw || source.nsfw) && !context.adultToggle18) {
      // Disaring sebelum unknown dihitung: keberadaan
      // rating dewasa tidak bocor lewat hitungan unknown
      // saat toggle 18+ mati.
      drop(HutatsuPluginRatingDrop.nsfwFiltered);
      continue;
    }
    final score = candidate.score;
    if (score == null) {
      // Unknown eksplisit: dilewati utuh. Ia tidak
      // menimpa nilai valid yang sudah diterima dan
      // tidak menghalangi nilai valid berikutnya dari
      // sumber yang sama.
      unknownCount++;
      continue;
    }
    if (!score.isFinite || score < 0 || score > source.scale.maxScore) {
      drop(HutatsuPluginRatingDrop.invalidScore);
      continue;
    }
    final voteCount = candidate.voteCount;
    if (voteCount != null &&
        (voteCount < 0 ||
            voteCount > hutatsuMetadataPluginMaxVoteCount)) {
      drop(HutatsuPluginRatingDrop.invalidVoteCount);
      continue;
    }
    if (minVoteCount > 0 &&
        (voteCount == null || voteCount < minVoteCount)) {
      drop(HutatsuPluginRatingDrop.insufficientVotes);
      continue;
    }
    final observedAt = candidate.observedAt;
    if (observedAt != null &&
        observedAt.isAfter(
          now.add(hutatsuPluginRatingMaxFutureSkew),
        )) {
      drop(HutatsuPluginRatingDrop.futureTimestamp);
      continue;
    }
    if (maxAgeDays != null) {
      if (observedAt == null) {
        drop(HutatsuPluginRatingDrop.unknownAge);
        continue;
      }
      if (now.difference(observedAt) > Duration(days: maxAgeDays)) {
        drop(HutatsuPluginRatingDrop.stale);
        continue;
      }
    }
    if (accepted.containsKey(candidate.sourceId)) {
      // Satu sumber satu suara: nilai valid pertama
      // menang, duplikat tidak menggandakan bobot.
      drop(HutatsuPluginRatingDrop.duplicateSource);
      continue;
    }
    // Nol negatif dinormalisasi ke nol positif supaya
    // skor tampil tidak pernah "-0.0".
    final cleanScore = score == 0 ? 0.0 : score;
    accepted[candidate.sourceId] = HutatsuPluginRatingContribution(
      sourceId: source.id,
      label: source.label,
      scale: source.scale,
      rawScore: cleanScore,
      normalizedScore: source.scale.normalize(cleanScore),
      voteCount: voteCount,
      nsfw: candidate.nsfw || source.nsfw,
    );
  }

  if (accepted.isEmpty) {
    return HutatsuPluginRatingResult(
      HutatsuPluginRatingDecision.noRating,
      unknownCount: unknownCount,
      dropped: Map.unmodifiable(dropped),
    );
  }

  // Kontribusi urut deklarasi profil, deterministik.
  final contributions = [
    for (final source in profile.sources)
      if (accepted.containsKey(source.id)) accepted[source.id]!,
  ];

  final score = switch (profile.mergeStrategy) {
    HutatsuPluginRatingMergeStrategy.weightedByVotes =>
      _weightedScore(contributions),
    HutatsuPluginRatingMergeStrategy.median =>
      _medianScore(contributions),
    HutatsuPluginRatingMergeStrategy.priority =>
      _priorityScore(profile, contributions),
  };

  int? totalVoteCount;
  for (final contribution in contributions) {
    final votes = contribution.voteCount;
    if (votes != null) totalVoteCount = (totalVoteCount ?? 0) + votes;
  }

  final factor = math.pow(10, profile.displayDecimals).toDouble();
  final displayScore =
      ((score * factor).round() / factor).clamp(0.0, 10.0).toDouble();

  return HutatsuPluginRatingResult(
    HutatsuPluginRatingDecision.allowed,
    plan: HutatsuPluginRatingPlan(
      pluginId: plan.pluginId,
      score: score,
      displayScore: displayScore,
      mergeStrategy: profile.mergeStrategy,
      contributions: contributions,
      totalVoteCount: totalVoteCount,
      unknownCount: unknownCount,
      dropped: dropped,
    ),
    unknownCount: unknownCount,
    dropped: Map.unmodifiable(dropped),
  );
}

double _weightedScore(
  List<HutatsuPluginRatingContribution> contributions,
) {
  var weightedSum = 0.0;
  var totalWeight = 0.0;
  for (final contribution in contributions) {
    // Suara tak diketahui berbobot satu (bukan dikarang
    // jumlah suaranya); suara diketahui berbobot
    // jumlahnya ditambah satu supaya skor bersuara nol
    // tetap menyumbang, bukan hilang diam-diam.
    final weight = (contribution.voteCount ?? 0) + 1.0;
    weightedSum += contribution.normalizedScore * weight;
    totalWeight += weight;
  }
  return weightedSum / totalWeight;
}

double _medianScore(
  List<HutatsuPluginRatingContribution> contributions,
) {
  final scores = [
    for (final contribution in contributions)
      contribution.normalizedScore,
  ]..sort();
  final middle = scores.length ~/ 2;
  if (scores.length.isOdd) return scores[middle];
  return (scores[middle - 1] + scores[middle]) / 2;
}

double _priorityScore(
  HutatsuPluginRatingProfile profile,
  List<HutatsuPluginRatingContribution> contributions,
) {
  for (final contribution in contributions) {
    if (contribution.sourceId == profile.defaultSourceId) {
      return contribution.normalizedScore;
    }
  }
  return contributions.first.normalizedScore;
}
