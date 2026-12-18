/// Profil rating metadata deklaratif plugin Hutatsu.
///
/// Profil adalah DATA di dalam entry terverifikasi hash:
/// sumber rating yang plugin deklarasikan (skala skor,
/// jenis media), strategi penggabungan multi-sumber, dan
/// batas kesegaran/jumlah suara yang hanya boleh
/// memperketat batas host. Ini BUKAN pengambil rating dan
/// BUKAN kode: plugin tidak menyerahkan URL, template,
/// header, kredensial, atau kode; host yang mengambil
/// kandidat rating dari jalurnya sendiri dan planner
/// rating mencocokkan kandidat itu dengan profil ini.
/// Kandidat dari sumber yang tidak dinyatakan profil
/// tidak pernah masuk rencana.
///
/// Unknown jujur adalah inti profil ini: sumber yang
/// belum punya skor menyatakan unknown eksplisit, dan
/// planner tidak pernah mengarang skor (unknown bukan
/// nol, tidak menimpa nilai valid sumber lain, dan bila
/// semua sumber unknown hasilnya unknown, bukan angka).
///
/// Fail-closed: hanya kind=metadata dengan hook tunggal
/// metadataProvide, field tertutup, tanpa field
/// kredensial, skala tertutup, label bersih bukan klaim
/// resmi, dan semua batas jumlah/nilai ditegakkan
/// parser. Sumber yang bisa memuat rating konten NSFW
/// wajib menyatakan `nsfw: true` eksplisit; planner
/// menyaringnya bila toggle 18+ mati dan profil
/// Kids/incognito tidak pernah sampai ke planner yang
/// lolos.
library;

import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';
import 'hutatsu_plugin_metadata.dart';
import 'hutatsu_plugin_poster.dart';

/// Skala skor sumber rating. Planner menormalisasi semua
/// skala ke 0..10 yang sama dengan hasil rating
/// dispatcher metadata; skor di luar skala sumbernya
/// dianggap rusak dan dibuang, bukan di-clamp diam-diam
/// menjadi nilai yang tidak pernah dinyatakan sumber.
enum HutatsuPluginRatingScale {
  fiveStar,
  tenPoint,
  hundredPoint,
}

extension HutatsuPluginRatingScaleInfo on HutatsuPluginRatingScale {
  String get wireName => name;

  /// Skor maksimum skala ini; minimum selalu nol.
  double get maxScore => switch (this) {
        HutatsuPluginRatingScale.fiveStar => 5,
        HutatsuPluginRatingScale.tenPoint => 10,
        HutatsuPluginRatingScale.hundredPoint => 100,
      };

  /// Normalisasi skor sah skala ini ke 0..10.
  double normalize(double score) => score / maxScore * 10;
}

HutatsuPluginRatingScale? hutatsuPluginRatingScaleFromWire(
  String raw,
) {
  for (final scale in HutatsuPluginRatingScale.values) {
    if (scale.wireName == raw) return scale;
  }
  return null;
}

/// Strategi menggabungkan skor valid multi-sumber.
/// Unknown tidak pernah ikut strategi mana pun: ia
/// dilewati, bukan dihitung nol.
enum HutatsuPluginRatingMergeStrategy {
  /// Rata-rata ternormalisasi berbobot jumlah suara
  /// (suara tak diketahui berbobot satu, dinyatakan
  /// jujur di rencana; bukan dikarang jumlah suaranya).
  weightedByVotes,

  /// Median skor ternormalisasi; tahan satu sumber
  /// menyimpang tanpa membuang sumber lain diam-diam.
  median,

  /// Skor valid pertama menurut prioritas sumber
  /// (sumber default, lalu urutan deklarasi); sumber
  /// lain tetap tercatat sebagai kontribusi pembanding.
  priority,
}

extension HutatsuPluginRatingMergeStrategyInfo
    on HutatsuPluginRatingMergeStrategy {
  String get wireName => name;
}

HutatsuPluginRatingMergeStrategy?
    hutatsuPluginRatingMergeStrategyFromWire(String raw) {
  for (final strategy in HutatsuPluginRatingMergeStrategy.values) {
    if (strategy.wireName == raw) return strategy;
  }
  return null;
}

const int hutatsuPluginRatingMaxSources = 8;
const int hutatsuPluginRatingMaxLabelLength = 64;
const int hutatsuPluginRatingMaxAgeDays = 365;
const int hutatsuPluginRatingMaxDisplayDecimals = 2;

/// Satu sumber rating terdeklarasi; tak bisa diubah.
class HutatsuPluginRatingSource {
  HutatsuPluginRatingSource({
    required this.id,
    required this.label,
    required this.scale,
    required Set<HutatsuMetadataMediaKind> mediaKinds,
    this.nsfw = false,
  }) : mediaKinds = Set.unmodifiable(mediaKinds);

  final String id;
  final String label;
  final HutatsuPluginRatingScale scale;
  final Set<HutatsuMetadataMediaKind> mediaKinds;

  /// Sumber ini bisa memuat rating konten NSFW. Wajib
  /// eksplisit di entry; planner menyaring kandidat
  /// sumber ini bila toggle 18+ mati, apa pun flag
  /// kandidatnya.
  final bool nsfw;
}

/// Profil rating terverifikasi dari entry; tak bisa
/// diubah. Urutan [sources] adalah prioritas sumber
/// sesudah sumber default, bukan urutan abjad.
class HutatsuPluginRatingProfile {
  HutatsuPluginRatingProfile({
    required List<HutatsuPluginRatingSource> sources,
    required this.defaultSourceId,
    required this.mergeStrategy,
    this.minVoteCount,
    this.maxRatingAgeDays,
    this.displayDecimals = 1,
  }) : sources = List.unmodifiable(sources);

  final List<HutatsuPluginRatingSource> sources;
  final String defaultSourceId;
  final HutatsuPluginRatingMergeStrategy mergeStrategy;

  /// Suara minimum agar skor sumber dihitung; kandidat
  /// di bawah batas (atau suara tak diketahui saat batas
  /// dinyatakan) dibuang jujur, bukan dihitung diam-diam.
  /// Planner mengambil maksimum dengan batas host:
  /// profil hanya memperketat.
  final int? minVoteCount;

  /// Umur maksimum rating yang diterima; kandidat lebih
  /// tua, dari masa depan, atau tanpa waktu observasi
  /// saat batas dinyatakan dibuang, bukan dianggap
  /// segar. Planner mengambil minimum dengan batas host.
  final int? maxRatingAgeDays;

  /// Desimal skor tampil 0..2; skor mentah ternormalisasi
  /// di rencana tidak dibulatkan, hanya skor tampil.
  final int displayDecimals;

  HutatsuPluginRatingSource? sourceById(String id) {
    for (final source in sources) {
      if (source.id == id) return source;
    }
    return null;
  }

  HutatsuPluginRatingSource get defaultSource =>
      sourceById(defaultSourceId) ?? sources.first;
}

const Set<String> _ratingFields = {
  'sources',
  'defaultSourceId',
  'mergeStrategy',
  'minVoteCount',
  'maxRatingAgeDays',
  'displayDecimals',
};

const Set<String> _sourceFields = {
  'id',
  'label',
  'scale',
  'mediaKinds',
  'nsfw',
};

final RegExp _sourceIdPattern = RegExp(r'^[a-z][a-z0-9-]{0,47}$');

/// Parse blok `rating` entry. Null bila bentuk apa pun
/// tidak sah (pemanggil memetakan ke reject entry).
/// [hooks] wajib tepat hook tunggal metadataProvide:
/// hook ekstra (network/notifikasi/unduhan dll.) adalah
/// permukaan pelacakan/phishing yang tidak dibutuhkan
/// deklarasi rating, jadi ditolak di parser entry.
HutatsuPluginRatingProfile? hutatsuPluginParseRatingProfile(
  Object? raw,
  List<HutatsuPluginCapability> hooks,
) {
  if (hooks.length != 1 ||
      hooks.single != HutatsuPluginCapability.metadataProvide) {
    return null;
  }
  if (raw is! Map<String, dynamic>) return null;
  if (hutatsuPluginHasCredentialField(raw)) return null;
  for (final key in raw.keys) {
    if (!_ratingFields.contains(key)) return null;
  }
  final sourcesRaw = raw['sources'];
  if (sourcesRaw is! List ||
      sourcesRaw.isEmpty ||
      sourcesRaw.length > hutatsuPluginRatingMaxSources) {
    return null;
  }
  final sources = <HutatsuPluginRatingSource>[];
  final seenIds = <String>{};
  for (final sourceRaw in sourcesRaw) {
    final source = _parseSource(sourceRaw);
    if (source == null || !seenIds.add(source.id)) return null;
    sources.add(source);
  }
  final defaultSourceId = raw['defaultSourceId'];
  if (defaultSourceId is! String ||
      !seenIds.contains(defaultSourceId)) {
    return null;
  }
  // Strategi merge wajib dinyatakan eksplisit: planner
  // tidak menebak cara menggabungkan skor multi-sumber.
  final strategyRaw = raw['mergeStrategy'];
  final mergeStrategy = strategyRaw is String
      ? hutatsuPluginRatingMergeStrategyFromWire(strategyRaw)
      : null;
  if (mergeStrategy == null) return null;
  final minVoteCount = _boundedOptionalInt(
    raw,
    'minVoteCount',
    0,
    hutatsuMetadataPluginMaxVoteCount,
  );
  final maxRatingAgeDays = _boundedOptionalInt(
    raw,
    'maxRatingAgeDays',
    1,
    hutatsuPluginRatingMaxAgeDays,
  );
  final displayDecimals = _boundedOptionalInt(
    raw,
    'displayDecimals',
    0,
    hutatsuPluginRatingMaxDisplayDecimals,
  );
  if (minVoteCount == _invalid ||
      maxRatingAgeDays == _invalid ||
      displayDecimals == _invalid) {
    return null;
  }
  return HutatsuPluginRatingProfile(
    sources: sources,
    defaultSourceId: defaultSourceId,
    mergeStrategy: mergeStrategy,
    minVoteCount: minVoteCount,
    maxRatingAgeDays: maxRatingAgeDays,
    displayDecimals: displayDecimals ?? 1,
  );
}

const int _invalid = -1;

/// Null = tidak dinyatakan; [_invalid] = dinyatakan tapi
/// di luar batas/bukan int (tolak seluruh profil).
int? _boundedOptionalInt(
  Map<String, dynamic> raw,
  String key,
  int min,
  int max,
) {
  if (!raw.containsKey(key)) return null;
  final value = raw[key];
  if (value is! int || value < min || value > max) return _invalid;
  return value;
}

HutatsuPluginRatingSource? _parseSource(Object? raw) {
  if (raw is! Map<String, dynamic>) return null;
  if (hutatsuPluginHasCredentialField(raw)) return null;
  for (final key in raw.keys) {
    if (!_sourceFields.contains(key)) return null;
  }
  final id = raw['id'];
  if (id is! String || !_sourceIdPattern.hasMatch(id)) return null;
  final label = raw['label'];
  if (label is! String ||
      !hutatsuPluginIsValidText(
        label,
        hutatsuPluginRatingMaxLabelLength,
      ) ||
      hutatsuPluginIsCredentialName(label) ||
      hutatsuPluginClaimsHutatsuOfficial(label)) {
    return null;
  }
  final scaleRaw = raw['scale'];
  final scale =
      scaleRaw is String ? hutatsuPluginRatingScaleFromWire(scaleRaw) : null;
  if (scale == null) return null;
  final mediaKinds = _parseMediaKinds(raw['mediaKinds']);
  if (mediaKinds == null) return null;
  var nsfw = false;
  if (raw.containsKey('nsfw')) {
    final value = raw['nsfw'];
    if (value is! bool) return null;
    nsfw = value;
  }
  return HutatsuPluginRatingSource(
    id: id,
    label: label,
    scale: scale,
    mediaKinds: mediaKinds,
    nsfw: nsfw,
  );
}

Set<HutatsuMetadataMediaKind>? _parseMediaKinds(Object? raw) {
  if (raw is! List ||
      raw.isEmpty ||
      raw.length > HutatsuMetadataMediaKind.values.length) {
    return null;
  }
  final mediaKinds = <HutatsuMetadataMediaKind>{};
  for (final mediaRaw in raw) {
    final mediaKind = mediaRaw is String
        ? hutatsuPluginPosterMediaKindFromWire(mediaRaw)
        : null;
    if (mediaKind == null || !mediaKinds.add(mediaKind)) return null;
  }
  return mediaKinds;
}
