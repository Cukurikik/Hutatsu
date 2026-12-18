/// Plugin rekomendasi metadata Hutatsu (P10 antrean
/// plugin): profil peringkat deklaratif di atas fondasi
/// plugin + kontrak metadata yang sudah ada.
///
/// Dart murni, TANPA callback/hook dan TANPA kode pihak
/// ketiga: plugin hanya menyerahkan dokumen data (bobot
/// peringkat, boost/exclude genre dari allowlist, saring
/// rating/tahun, batas diversitas). Host yang menafsirkan
/// profil dan memeringkat kandidat yang SUDAH dimiliki
/// aplikasi secara lokal. Plugin tidak menerima apa pun:
/// tidak ada judul benih, riwayat, profil mentah,
/// identitas akun, atau kredensial yang menyeberang ke
/// plugin — profil adalah data masuk satu arah.
///
/// Fail-closed: hanya manifest kind=metadata berkemampuan
/// metadataProvide yang lolos gate fondasi (registry yang
/// memanggil gate, bukan plugin) bisa terdaftar; profil
/// terikat id+versi manifest persis; profil dewasa hanya
/// pada plugin NSFW dan hanya aktif bila toggle 18+
/// menyala; tiap pemakaian memeriksa ulang konteks
/// (identitas belum termuat/Kids/incognito terblokir
/// SEBELUM kandidat disentuh, persetujuan sensitif yang
/// dicabut atau versi aplikasi turun mematikan plugin).
/// Kandidat NSFW disaring bila toggle 18+ mati walau
/// profilnya bukan profil dewasa. Alasan rekomendasi
/// adalah kode enum tertutup yang dilokalkan host, bukan
/// teks bebas dari plugin (tidak ada permukaan injeksi
/// teks/klaim resmi).
library;

import 'dart:convert';

import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';
import 'hutatsu_plugin_metadata.dart';

const int hutatsuRecommendationPluginMaxBytes = 64 * 1024;
const int hutatsuRecommendationPluginSchemaVersion = 1;
const int hutatsuRecommendationPluginMaxPlugins = 32;
const int hutatsuRecommendationPluginMaxProfiles = 16;
const int hutatsuRecommendationPluginMaxCandidates = 200;
const int hutatsuRecommendationPluginMaxGenreRules = 8;
const int hutatsuRecommendationPluginMaxWeight = 100;
const int hutatsuRecommendationPluginMaxGenreBoost = 50;

/// Genre dewasa aplikasi (kAdultGenre di zmode): hanya
/// boleh di-boost profil dewasa; meng-exclude-nya selalu
/// boleh (menyaring lebih ketat tidak pernah melonggarkan).
const String hutatsuRecommendationAdultGenre = 'Hentai';

/// Allowlist genre gabungan aplikasi (AniList + TMDB,
/// cermin metaGenresFor di core/zmode) tanpa mengimpor
/// zmode ke lapisan plugin. Genre di luar daftar ini
/// ditolak: profil tidak bisa mengarang label bebas yang
/// menyuntikkan istilah ke permukaan rekomendasi.
const Set<String> hutatsuRecommendationGenres = {
  'Action',
  'Adventure',
  'Animation',
  'Comedy',
  'Crime',
  'Documentary',
  'Drama',
  'Ecchi',
  'Family',
  'Fantasy',
  'History',
  'Horror',
  'Mahou Shoujo',
  'Mecha',
  'Music',
  'Mystery',
  'Psychological',
  'Romance',
  'Sci-Fi',
  'Science Fiction',
  'Slice of Life',
  'Sports',
  'Supernatural',
  'Thriller',
  'War',
  'Western',
  hutatsuRecommendationAdultGenre,
};

enum HutatsuRecommendationProfileReject {
  tooLarge,
  badBytes,
  notJsonObject,
  duplicateKey,
  credentialField,
  unknownField,
  missingField,
  badSchemaVersion,
  badIdentity,
  badProfile,
  emptyProfile,
}

enum HutatsuRecommendationRegisterReject {
  gateDenied,
  notMetadataKind,
  installActionNotActivation,
  profileWithoutCapability,
  noProfiles,
  tooManyProfiles,
  profileIdentityMismatch,
  duplicateProfileId,
  adultProfileOnNonNsfwPlugin,
  duplicatePluginId,
  registryFull,
  badPriority,
}

enum HutatsuRecommendationBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  invalidInput,
  unknownProfile,
  profileInactive,
}

/// Kode alasan tertutup; host melokalkannya. Plugin tidak
/// bisa menyuntikkan teks alasan bebas.
enum HutatsuRecommendationReason {
  genreMatch,
  genreBoost,
  highRating,
  popular,
  recent,
}

class HutatsuRecommendationWeights {
  const HutatsuRecommendationWeights({
    required this.genreAffinity,
    required this.rating,
    required this.popularity,
    required this.recency,
  });

  /// Semua bobot int 0..100, minimal satu > 0 kecuali
  /// profil punya aturan genre/saring lain (lihat parser).
  final int genreAffinity;
  final int rating;
  final int popularity;
  final int recency;

  int get total => genreAffinity + rating + popularity + recency;
}

class HutatsuRecommendationGenreBoost {
  const HutatsuRecommendationGenreBoost({
    required this.genre,
    required this.weight,
  });

  final String genre;

  /// -50..50, tidak nol. Negatif = turunkan, bukan saring.
  final int weight;
}

/// Profil peringkat deklaratif terverifikasi parser.
class HutatsuRecommendationProfile {
  HutatsuRecommendationProfile({
    required this.pluginId,
    required this.pluginVersion,
    required this.profileId,
    required this.name,
    required List<HutatsuMetadataMediaKind> mediaKinds,
    required this.adult,
    required this.weights,
    required List<HutatsuRecommendationGenreBoost> genreBoosts,
    required List<String> genreExcludes,
    required this.minRatingPercent,
    required this.yearFrom,
    required this.yearTo,
    required this.maxPerGenre,
    required this.limit,
  })  : mediaKinds = List.unmodifiable(mediaKinds),
        genreBoosts = List.unmodifiable(genreBoosts),
        genreExcludes = List.unmodifiable(genreExcludes);

  final String pluginId;
  final String pluginVersion;
  final String profileId;
  final String name;
  final List<HutatsuMetadataMediaKind> mediaKinds;

  /// Profil dewasa: hanya plugin NSFW, hanya aktif dengan
  /// toggle 18+, dan satu-satunya yang boleh meng-boost
  /// genre dewasa atau meloloskan kandidat NSFW.
  final bool adult;
  final HutatsuRecommendationWeights weights;
  final List<HutatsuRecommendationGenreBoost> genreBoosts;
  final List<String> genreExcludes;

  /// 0..100 (skala persen dari rating 0..10). Kandidat
  /// tanpa rating gugur bila ini > 0 (fail-closed).
  final int minRatingPercent;
  final int? yearFrom;
  final int? yearTo;

  /// Batas diversitas: maks item terpilih yang memuat satu
  /// genre yang sama. Null = tanpa batas.
  final int? maxPerGenre;

  /// Maks item hasil, 1..50.
  final int limit;
}

class HutatsuRecommendationProfileResult {
  const HutatsuRecommendationProfileResult.ok(this.profile)
      : reject = null;
  const HutatsuRecommendationProfileResult.rejected(this.reject)
      : profile = null;

  final HutatsuRecommendationProfile? profile;
  final HutatsuRecommendationProfileReject? reject;
  bool get isOk => profile != null;
}

const Set<String> _profileFields = {
  'schemaVersion',
  'pluginId',
  'pluginVersion',
  'profileId',
  'name',
  'mediaKinds',
  'adult',
  'weights',
  'genreBoosts',
  'genreExcludes',
  'minRatingPercent',
  'yearFrom',
  'yearTo',
  'maxPerGenre',
  'limit',
};

const Set<String> _requiredFields = {
  'schemaVersion',
  'pluginId',
  'pluginVersion',
  'profileId',
  'name',
  'mediaKinds',
  'adult',
  'weights',
  'limit',
};

final RegExp _slug = RegExp(r'^[a-z0-9][a-z0-9._-]{0,63}$');
final RegExp _profileSlug = RegExp(r'^[a-z0-9][a-z0-9-]{0,47}$');

bool _isIntIn(Object? value, int min, int max) =>
    value is int && value >= min && value <= max;

/// Parse dokumen profil deklaratif dari byte mentah.
/// Ketat: cap ukuran sebelum decode, byte 0..255, UTF-8
/// ketat, kunci duplikat (termasuk bersarang), field
/// kredensial di kedalaman mana pun, field tertutup,
/// schemaVersion int persis 1 (double/bool ditolak).
HutatsuRecommendationProfileResult
    hutatsuRecommendationParseProfile(List<int> bytes) {
  HutatsuRecommendationProfileResult reject(
    HutatsuRecommendationProfileReject reason,
  ) =>
      HutatsuRecommendationProfileResult.rejected(reason);

  if (bytes.length > hutatsuRecommendationPluginMaxBytes) {
    return reject(HutatsuRecommendationProfileReject.tooLarge);
  }
  if (bytes.any((b) => b < 0 || b > 255)) {
    return reject(HutatsuRecommendationProfileReject.badBytes);
  }
  final String raw;
  try {
    raw = utf8.decode(bytes);
  } on FormatException {
    return reject(HutatsuRecommendationProfileReject.badBytes);
  }
  final scan = hutatsuPluginScanJsonKeys(raw);
  if (scan == HutatsuPluginJsonKeyScan.duplicate) {
    return reject(HutatsuRecommendationProfileReject.duplicateKey);
  }
  if (scan != HutatsuPluginJsonKeyScan.ok) {
    return reject(HutatsuRecommendationProfileReject.notJsonObject);
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return reject(HutatsuRecommendationProfileReject.notJsonObject);
  }
  if (decoded is! Map<String, dynamic>) {
    return reject(HutatsuRecommendationProfileReject.notJsonObject);
  }
  final Map<String, dynamic> map = decoded;
  if (hutatsuPluginHasCredentialField(map)) {
    return reject(HutatsuRecommendationProfileReject.credentialField);
  }
  if (map.keys.any((k) => !_profileFields.contains(k))) {
    return reject(HutatsuRecommendationProfileReject.unknownField);
  }
  if (_requiredFields.any((k) => !map.containsKey(k))) {
    return reject(HutatsuRecommendationProfileReject.missingField);
  }
  final schema = map['schemaVersion'];
  if (schema is! int ||
      schema != hutatsuRecommendationPluginSchemaVersion) {
    return reject(HutatsuRecommendationProfileReject.badSchemaVersion);
  }
  final pluginId = map['pluginId'];
  final pluginVersion = map['pluginVersion'];
  final profileId = map['profileId'];
  final name = map['name'];
  if (pluginId is! String ||
      !_slug.hasMatch(pluginId) ||
      hutatsuPluginIsCredentialName(pluginId) ||
      pluginVersion is! String ||
      !hutatsuPluginIsSemver(pluginVersion) ||
      profileId is! String ||
      !_profileSlug.hasMatch(profileId) ||
      hutatsuPluginIsCredentialName(profileId) ||
      name is! String ||
      !hutatsuPluginIsValidText(name, 80)) {
    return reject(HutatsuRecommendationProfileReject.badIdentity);
  }
  final adult = map['adult'];
  if (adult is! bool) {
    return reject(HutatsuRecommendationProfileReject.badProfile);
  }
  final rawKinds = map['mediaKinds'];
  if (rawKinds is! List ||
      rawKinds.isEmpty ||
      rawKinds.length > HutatsuMetadataMediaKind.values.length) {
    return reject(HutatsuRecommendationProfileReject.badProfile);
  }
  final kinds = <HutatsuMetadataMediaKind>[];
  for (final rawKind in rawKinds) {
    final kind = HutatsuMetadataMediaKind.values
        .where((k) => k.name == rawKind)
        .firstOrNull;
    if (kind == null || kinds.contains(kind)) {
      return reject(HutatsuRecommendationProfileReject.badProfile);
    }
    kinds.add(kind);
  }
  final rawWeights = map['weights'];
  if (rawWeights is! Map<String, dynamic> ||
      rawWeights.length != 4 ||
      !rawWeights.keys.every(
        (k) => const {
          'genreAffinity',
          'rating',
          'popularity',
          'recency',
        }.contains(k),
      )) {
    return reject(HutatsuRecommendationProfileReject.badProfile);
  }
  for (final value in rawWeights.values) {
    if (!_isIntIn(value, 0, hutatsuRecommendationPluginMaxWeight)) {
      return reject(HutatsuRecommendationProfileReject.badProfile);
    }
  }
  final weights = HutatsuRecommendationWeights(
    genreAffinity: rawWeights['genreAffinity'] as int,
    rating: rawWeights['rating'] as int,
    popularity: rawWeights['popularity'] as int,
    recency: rawWeights['recency'] as int,
  );

  final boosts = <HutatsuRecommendationGenreBoost>[];
  final rawBoosts = map['genreBoosts'];
  if (rawBoosts != null) {
    if (rawBoosts is! List ||
        rawBoosts.length > hutatsuRecommendationPluginMaxGenreRules) {
      return reject(HutatsuRecommendationProfileReject.badProfile);
    }
    for (final entry in rawBoosts) {
      if (entry is! Map<String, dynamic> ||
          entry.length != 2 ||
          !entry.containsKey('genre') ||
          !entry.containsKey('weight')) {
        return reject(HutatsuRecommendationProfileReject.badProfile);
      }
      final genre = entry['genre'];
      final weight = entry['weight'];
      if (genre is! String ||
          !hutatsuRecommendationGenres.contains(genre) ||
          boosts.any((b) => b.genre == genre) ||
          weight is! int ||
          weight == 0 ||
          weight < -hutatsuRecommendationPluginMaxGenreBoost ||
          weight > hutatsuRecommendationPluginMaxGenreBoost) {
        return reject(HutatsuRecommendationProfileReject.badProfile);
      }
      // Genre dewasa hanya di-boost profil dewasa; profil
      // biasa tidak bisa menaikkan konten dewasa diam-diam.
      if (genre == hutatsuRecommendationAdultGenre && !adult) {
        return reject(HutatsuRecommendationProfileReject.badProfile);
      }
      boosts.add(
        HutatsuRecommendationGenreBoost(genre: genre, weight: weight),
      );
    }
  }
  final excludes = <String>[];
  final rawExcludes = map['genreExcludes'];
  if (rawExcludes != null) {
    if (rawExcludes is! List ||
        rawExcludes.length > hutatsuRecommendationPluginMaxGenreRules) {
      return reject(HutatsuRecommendationProfileReject.badProfile);
    }
    for (final genre in rawExcludes) {
      if (genre is! String ||
          !hutatsuRecommendationGenres.contains(genre) ||
          excludes.contains(genre) ||
          boosts.any((b) => b.genre == genre)) {
        return reject(HutatsuRecommendationProfileReject.badProfile);
      }
      excludes.add(genre);
    }
  }
  final minRating = map['minRatingPercent'] ?? 0;
  if (!_isIntIn(minRating, 0, 100)) {
    return reject(HutatsuRecommendationProfileReject.badProfile);
  }
  final yearFrom = map['yearFrom'];
  final yearTo = map['yearTo'];
  if ((yearFrom != null &&
          !_isIntIn(
            yearFrom,
            hutatsuMetadataPluginMinYear,
            hutatsuMetadataPluginMaxYear,
          )) ||
      (yearTo != null &&
          !_isIntIn(
            yearTo,
            hutatsuMetadataPluginMinYear,
            hutatsuMetadataPluginMaxYear,
          )) ||
      (yearFrom is int && yearTo is int && yearFrom > yearTo)) {
    return reject(HutatsuRecommendationProfileReject.badProfile);
  }
  final maxPerGenre = map['maxPerGenre'];
  if (maxPerGenre != null &&
      !_isIntIn(maxPerGenre, 1, hutatsuMetadataPluginMaxRecommendations)) {
    return reject(HutatsuRecommendationProfileReject.badProfile);
  }
  final limit = map['limit'];
  if (!_isIntIn(limit, 1, hutatsuMetadataPluginMaxRecommendations)) {
    return reject(HutatsuRecommendationProfileReject.badProfile);
  }
  // Profil yang tidak mengubah apa pun ditolak: semua
  // bobot nol tanpa aturan/saring adalah dokumen kosong.
  if (weights.total == 0 &&
      boosts.isEmpty &&
      excludes.isEmpty &&
      minRating == 0 &&
      yearFrom == null &&
      yearTo == null &&
      maxPerGenre == null) {
    return reject(HutatsuRecommendationProfileReject.emptyProfile);
  }
  return HutatsuRecommendationProfileResult.ok(
    HutatsuRecommendationProfile(
      pluginId: pluginId,
      pluginVersion: pluginVersion,
      profileId: profileId,
      name: name,
      mediaKinds: kinds,
      adult: adult,
      weights: weights,
      genreBoosts: boosts,
      genreExcludes: excludes,
      minRatingPercent: minRating as int,
      yearFrom: yearFrom as int?,
      yearTo: yearTo as int?,
      maxPerGenre: maxPerGenre as int?,
      limit: limit as int,
    ),
  );
}

/// Kandidat dari katalog host sendiri. Bukan data plugin
/// dan tidak pernah dikirim ke plugin.
class HutatsuRecommendationCandidate {
  HutatsuRecommendationCandidate({
    required this.id,
    required this.title,
    required this.kind,
    this.year,
    List<String> genres = const [],
    this.ratingScore,
    this.popularityPercent,
    this.nsfw = false,
  }) : genres = List.unmodifiable(genres);

  /// Id katalog host (slug), untuk tie-break deterministik.
  final String id;
  final String title;
  final HutatsuMetadataMediaKind kind;
  final int? year;
  final List<String> genres;

  /// 0..10 finite bila ada.
  final double? ratingScore;

  /// 0..100 bila ada.
  final int? popularityPercent;
  final bool nsfw;
}

/// Permintaan peringkat: benih minimal (judul+tahun+genre
/// label aplikasi) + kandidat host. Tanpa riwayat/profil.
class HutatsuRecommendationRankRequest {
  HutatsuRecommendationRankRequest({
    required this.seedTitle,
    this.seedYear,
    List<String> seedGenres = const [],
    required List<HutatsuRecommendationCandidate> candidates,
  })  : seedGenres = List.unmodifiable(seedGenres),
        candidates = List.unmodifiable(candidates);

  final String seedTitle;
  final int? seedYear;
  final List<String> seedGenres;
  final List<HutatsuRecommendationCandidate> candidates;
}

class HutatsuRecommendationRankedItem {
  HutatsuRecommendationRankedItem({
    required this.candidate,
    required this.scoreMilli,
    required List<HutatsuRecommendationReason> reasons,
  }) : reasons = List.unmodifiable(reasons);

  final HutatsuRecommendationCandidate candidate;

  /// Skor deterministik skala milli (1000 = sempurna
  /// terbobot); bisa negatif bila boost negatif dominan.
  final int scoreMilli;
  final List<HutatsuRecommendationReason> reasons;
}

class HutatsuRecommendationRankResult {
  HutatsuRecommendationRankResult({
    required List<HutatsuRecommendationRankedItem> items,
    required this.block,
    required this.pluginId,
    required this.profileId,
  }) : items = List.unmodifiable(items);

  final List<HutatsuRecommendationRankedItem> items;
  final HutatsuRecommendationBlock? block;
  final String? pluginId;
  final String? profileId;
  bool get isBlocked => block != null;
}

class HutatsuRecommendationRegisterResult {
  const HutatsuRecommendationRegisterResult.ok()
      : reject = null,
        gateDecision = null;
  const HutatsuRecommendationRegisterResult.rejected(
    this.reject, {
    this.gateDecision,
  });

  final HutatsuRecommendationRegisterReject? reject;
  final HutatsuPluginGateDecision? gateDecision;
  bool get isOk => reject == null;
}

class _Registration {
  const _Registration({
    required this.manifest,
    required this.profiles,
    required this.priority,
  });

  final HutatsuPluginManifest manifest;
  final List<HutatsuRecommendationProfile> profiles;
  final int priority;
}

/// Registry profil rekomendasi. Urutan deterministik:
/// prioritas menaik lalu id plugin; profil dewasa
/// tersembunyi dari daftar bila toggle 18+ mati.
class HutatsuRecommendationPluginRegistry {
  final Map<String, _Registration> _byId = {};

  int get length => _byId.length;

  bool unregister(String pluginId) => _byId.remove(pluginId) != null;

  void clear() => _byId.clear();

  HutatsuRecommendationRegisterResult register({
    required HutatsuPluginGateContext context,
    required HutatsuPluginGateRequest gateRequest,
    required List<HutatsuRecommendationProfile> profiles,
    int priority = 0,
  }) {
    HutatsuRecommendationRegisterResult reject(
      HutatsuRecommendationRegisterReject reason, {
      HutatsuPluginGateDecision? gateDecision,
    }) =>
        HutatsuRecommendationRegisterResult.rejected(
          reason,
          gateDecision: gateDecision,
        );

    final manifest = gateRequest.manifest;
    if (manifest.kind != HutatsuPluginKind.metadata) {
      return reject(HutatsuRecommendationRegisterReject.notMetadataKind);
    }
    if (gateRequest.action == HutatsuPluginGateAction.install) {
      return reject(
        HutatsuRecommendationRegisterReject.installActionNotActivation,
      );
    }
    if (!manifest.capabilities
        .contains(HutatsuPluginCapability.metadataProvide)) {
      return reject(
        HutatsuRecommendationRegisterReject.profileWithoutCapability,
      );
    }
    if (profiles.isEmpty) {
      return reject(HutatsuRecommendationRegisterReject.noProfiles);
    }
    if (profiles.length > hutatsuRecommendationPluginMaxProfiles) {
      return reject(
        HutatsuRecommendationRegisterReject.tooManyProfiles,
      );
    }
    if (priority < hutatsuMetadataPluginMinPriority ||
        priority > hutatsuMetadataPluginMaxPriority) {
      return reject(HutatsuRecommendationRegisterReject.badPriority);
    }
    final seen = <String>{};
    for (final profile in profiles) {
      if (profile.pluginId != manifest.id ||
          profile.pluginVersion != manifest.version) {
        return reject(
          HutatsuRecommendationRegisterReject.profileIdentityMismatch,
        );
      }
      if (!seen.add(profile.profileId)) {
        return reject(
          HutatsuRecommendationRegisterReject.duplicateProfileId,
        );
      }
      if (profile.adult && !manifest.nsfw) {
        return reject(
          HutatsuRecommendationRegisterReject
              .adultProfileOnNonNsfwPlugin,
        );
      }
    }
    if (_byId.containsKey(manifest.id)) {
      return reject(
        HutatsuRecommendationRegisterReject.duplicatePluginId,
      );
    }
    if (_byId.length >= hutatsuRecommendationPluginMaxPlugins) {
      return reject(HutatsuRecommendationRegisterReject.registryFull);
    }
    final gate = hutatsuPluginGate(context, gateRequest);
    if (!gate.isAllowed) {
      return reject(
        HutatsuRecommendationRegisterReject.gateDenied,
        gateDecision: gate.decision,
      );
    }
    _byId[manifest.id] = _Registration(
      manifest: manifest,
      profiles: List.unmodifiable(profiles),
      priority: priority,
    );
    return const HutatsuRecommendationRegisterResult.ok();
  }

  List<_Registration> _ordered() {
    final list = _byId.values.toList()
      ..sort((a, b) {
        final byPriority = a.priority.compareTo(b.priority);
        if (byPriority != 0) return byPriority;
        return a.manifest.id.compareTo(b.manifest.id);
      });
    return list;
  }

  HutatsuRecommendationBlock? _runtimeBlock(
    HutatsuPluginGateContext context,
  ) {
    if (!context.identityLoaded) {
      return HutatsuRecommendationBlock.identityNotLoaded;
    }
    if (context.isKids) return HutatsuRecommendationBlock.kidsProfile;
    if (context.isIncognito) {
      return HutatsuRecommendationBlock.incognito;
    }
    return null;
  }

  bool _activeInContext(
    _Registration registration,
    HutatsuPluginGateContext context,
  ) {
    if (!identical(_byId[registration.manifest.id], registration)) {
      return false;
    }
    final manifest = registration.manifest;
    final versionCompare = hutatsuPluginCompareSemver(
      context.currentAppVersion,
      manifest.minAppVersion,
    );
    if (versionCompare == null || versionCompare < 0) return false;
    if (manifest.nsfw && !context.adultToggle18) return false;
    return manifest.sensitiveCapabilities
        .every(context.approvedCapabilities.contains);
  }

  /// Profil yang boleh ditawarkan sekarang. Konteks
  /// terblokir = daftar kosong (nama profil dewasa tidak
  /// bocor ke Kids/incognito/toggle mati).
  List<HutatsuRecommendationProfile> listProfiles(
    HutatsuPluginGateContext context,
  ) {
    if (_runtimeBlock(context) != null) return const [];
    final out = <HutatsuRecommendationProfile>[];
    for (final registration in _ordered()) {
      if (!_activeInContext(registration, context)) continue;
      for (final profile in registration.profiles) {
        if (profile.adult && !context.adultToggle18) continue;
        out.add(profile);
      }
    }
    return List.unmodifiable(out);
  }

  /// Peringkatkan kandidat host memakai satu profil.
  /// Konteks dicek SEBELUM kandidat disentuh; input rusak
  /// menolak seluruh permintaan (tanpa hasil parsial).
  HutatsuRecommendationRankResult rank({
    required HutatsuPluginGateContext context,
    required String pluginId,
    required String profileId,
    required HutatsuRecommendationRankRequest request,
  }) {
    HutatsuRecommendationRankResult blocked(
      HutatsuRecommendationBlock block,
    ) =>
        HutatsuRecommendationRankResult(
          items: const [],
          block: block,
          pluginId: null,
          profileId: null,
        );

    final runtimeBlock = _runtimeBlock(context);
    if (runtimeBlock != null) return blocked(runtimeBlock);
    final registration = _byId[pluginId];
    final profile = registration?.profiles
        .where((p) => p.profileId == profileId)
        .firstOrNull;
    if (registration == null || profile == null) {
      return blocked(HutatsuRecommendationBlock.unknownProfile);
    }
    if (!_activeInContext(registration, context) ||
        (profile.adult && !context.adultToggle18)) {
      return blocked(HutatsuRecommendationBlock.profileInactive);
    }
    if (!_validRequest(request)) {
      return blocked(HutatsuRecommendationBlock.invalidInput);
    }

    final seedKey = _titleYearKey(request.seedTitle, request.seedYear);
    final scored = <HutatsuRecommendationRankedItem>[];
    for (final candidate in request.candidates) {
      if (!profile.mediaKinds.contains(candidate.kind)) continue;
      // NSFW hanya lolos profil dewasa + toggle menyala
      // (toggle sudah terbukti untuk profil dewasa;
      // profil biasa tidak pernah meloloskan NSFW).
      if (candidate.nsfw && !profile.adult) continue;
      if (candidate.nsfw && !context.adultToggle18) continue;
      // Genre dewasa pada kandidat adalah sinyal dewasa
      // walau flag nsfw host lupa dipasang: profil biasa
      // tidak pernah meloloskannya (fail-closed).
      if (!profile.adult &&
          candidate.genres.contains(hutatsuRecommendationAdultGenre)) {
        continue;
      }
      if (_titleYearKey(candidate.title, candidate.year) == seedKey) {
        continue;
      }
      if (candidate.genres.any(profile.genreExcludes.contains)) {
        continue;
      }
      if (profile.minRatingPercent > 0) {
        final rating = candidate.ratingScore;
        if (rating == null ||
            rating * 10 < profile.minRatingPercent) {
          continue;
        }
      }
      if (profile.yearFrom != null || profile.yearTo != null) {
        final year = candidate.year;
        if (year == null ||
            (profile.yearFrom != null && year < profile.yearFrom!) ||
            (profile.yearTo != null && year > profile.yearTo!)) {
          continue;
        }
      }
      scored.add(_score(profile, request, candidate));
    }
    scored.sort(_compareRanked);

    final selected = <HutatsuRecommendationRankedItem>[];
    final perGenre = <String, int>{};
    for (final item in scored) {
      if (selected.length >= profile.limit) break;
      final cap = profile.maxPerGenre;
      if (cap != null &&
          item.candidate.genres.any((g) => (perGenre[g] ?? 0) >= cap)) {
        continue;
      }
      selected.add(item);
      for (final genre in item.candidate.genres) {
        perGenre[genre] = (perGenre[genre] ?? 0) + 1;
      }
    }
    return HutatsuRecommendationRankResult(
      items: selected,
      block: null,
      pluginId: pluginId,
      profileId: profileId,
    );
  }

  int _compareRanked(
    HutatsuRecommendationRankedItem a,
    HutatsuRecommendationRankedItem b,
  ) {
    final byScore = b.scoreMilli.compareTo(a.scoreMilli);
    if (byScore != 0) return byScore;
    final byRating = (b.candidate.ratingScore ?? -1)
        .compareTo(a.candidate.ratingScore ?? -1);
    if (byRating != 0) return byRating;
    final byPopularity = (b.candidate.popularityPercent ?? -1)
        .compareTo(a.candidate.popularityPercent ?? -1);
    if (byPopularity != 0) return byPopularity;
    final byTitle =
        a.candidate.title.toLowerCase().compareTo(
              b.candidate.title.toLowerCase(),
            );
    if (byTitle != 0) return byTitle;
    final byYear = (b.candidate.year ?? 0).compareTo(
      a.candidate.year ?? 0,
    );
    if (byYear != 0) return byYear;
    return a.candidate.id.compareTo(b.candidate.id);
  }

  HutatsuRecommendationRankedItem _score(
    HutatsuRecommendationProfile profile,
    HutatsuRecommendationRankRequest request,
    HutatsuRecommendationCandidate candidate,
  ) {
    final weights = profile.weights;
    final reasons = <HutatsuRecommendationReason>[];
    var weightedMilli = 0;

    final matched = candidate.genres
        .where(request.seedGenres.contains)
        .length;
    if (request.seedGenres.isNotEmpty && matched > 0) {
      reasons.add(HutatsuRecommendationReason.genreMatch);
    }
    final affinityMilli = request.seedGenres.isEmpty
        ? 0
        : (matched * 1000) ~/ request.seedGenres.length;
    weightedMilli += weights.genreAffinity * affinityMilli;

    final rating = candidate.ratingScore;
    if (rating != null && rating >= 8) {
      reasons.add(HutatsuRecommendationReason.highRating);
    }
    weightedMilli +=
        weights.rating * ((rating ?? 0) * 100).round();

    final popularity = candidate.popularityPercent;
    if (popularity != null && popularity >= 80) {
      reasons.add(HutatsuRecommendationReason.popular);
    }
    weightedMilli += weights.popularity * (popularity ?? 0) * 10;

    final year = candidate.year;
    if (year != null && year >= 2020) {
      reasons.add(HutatsuRecommendationReason.recent);
    }
    // Jendela kebaruan tetap 1950..2100 (tanpa jam dinding:
    // hasil deterministik dan bisa diuji persis).
    final recencyMilli = year == null
        ? 0
        : (((year - 1950) * 1000) ~/ 150).clamp(0, 1000);
    weightedMilli += weights.recency * recencyMilli;

    var scoreMilli = weights.total == 0
        ? 0
        : weightedMilli ~/ weights.total;
    var boostTotal = 0;
    for (final boost in profile.genreBoosts) {
      if (candidate.genres.contains(boost.genre)) {
        boostTotal += boost.weight;
      }
    }
    if (boostTotal > 0) {
      reasons.add(HutatsuRecommendationReason.genreBoost);
    }
    // Boost genre maks ±50 per genre, diskala ke ±500 milli
    // agar tidak menenggelamkan bobot utama sepenuhnya.
    scoreMilli += (boostTotal * 10).clamp(-500, 500);
    return HutatsuRecommendationRankedItem(
      candidate: candidate,
      scoreMilli: scoreMilli,
      reasons: reasons,
    );
  }

  String _titleYearKey(String title, int? year) =>
      '${title.trim().toLowerCase()}|${year ?? ''}';

  bool _validRequest(HutatsuRecommendationRankRequest request) {
    if (!hutatsuPluginIsValidText(
      request.seedTitle,
      hutatsuMetadataPluginMaxTitleLength,
    )) {
      return false;
    }
    if (request.seedYear != null &&
        (request.seedYear! < hutatsuMetadataPluginMinYear ||
            request.seedYear! > hutatsuMetadataPluginMaxYear)) {
      return false;
    }
    if (request.seedGenres.length > hutatsuMetadataPluginMaxGenres ||
        request.seedGenres.toSet().length !=
            request.seedGenres.length ||
        request.seedGenres.any(
          (g) => !hutatsuRecommendationGenres.contains(g),
        )) {
      return false;
    }
    if (request.candidates.length >
        hutatsuRecommendationPluginMaxCandidates) {
      return false;
    }
    final ids = <String>{};
    final titleYears = <String>{};
    for (final candidate in request.candidates) {
      if (!_slug.hasMatch(candidate.id) ||
          !ids.add(candidate.id) ||
          !hutatsuPluginIsValidText(
            candidate.title,
            hutatsuMetadataPluginMaxTitleLength,
          ) ||
          !titleYears.add(
            _titleYearKey(candidate.title, candidate.year),
          )) {
        return false;
      }
      if (candidate.year != null &&
          (candidate.year! < hutatsuMetadataPluginMinYear ||
              candidate.year! > hutatsuMetadataPluginMaxYear)) {
        return false;
      }
      if (candidate.genres.length > hutatsuMetadataPluginMaxGenres ||
          candidate.genres.toSet().length != candidate.genres.length ||
          candidate.genres.any(
            (g) => !hutatsuRecommendationGenres.contains(g),
          )) {
        return false;
      }
      final rating = candidate.ratingScore;
      if (rating != null &&
          (!rating.isFinite ||
              rating < hutatsuMetadataPluginMinRatingScore ||
              rating > hutatsuMetadataPluginMaxRatingScore)) {
        return false;
      }
      final popularity = candidate.popularityPercent;
      if (popularity != null && (popularity < 0 || popularity > 100)) {
        return false;
      }
    }
    return true;
  }
}
