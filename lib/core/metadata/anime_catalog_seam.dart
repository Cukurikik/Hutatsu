import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:jikan_api/jikan_api.dart' as jk;
import 'package:kitsumon/kitsumon.dart' as km;

/// Seam katalog anime pub.dev ronde 6: `kitsumon` 0.3.0 (MIT) +
/// `jikan_api` 3.0.0 (MIT), keduanya dipin exact.
///
/// Batas yang disengaja:
/// - Kitsu hanya lewat Dio milik seam ini: host dipaksa
///   `https://kitsu.io/api`, timeout 10 detik, respons dibatasi
///   [maxResponseBytes], header Authorization selalu dibuang, dan
///   tidak ada token/OAuth yang diteruskan ke paket. Pencarian hanya
///   berjalan atas panggilan eksplisit pemanggil; tidak ada egress
///   judul/query otomatis.
/// - Klien network `jikan_api` (`Jikan`) TIDAK dipakai: versi 3.0.0
///   mengulang request tanpa batas pada HTTP 429/500, tanpa timeout
///   dan tanpa cap respons, ke host Tenrai. Yang dipakai hanya model
///   parsingnya atas JSON yang sudah diambil pemanggil secara
///   berbatas; wiring fetch Jikan menunggu jalur fetch aplikasi yang
///   menghormati rate limit.
/// - Gate fail-closed sebelum network maupun metadata: identitas
///   belum termuat, mode Kids, atau incognito menutup semuanya.
///   Item dewasa (atau rating tidak diketahui) hanya lolos bila
///   toggle 18+ pengguna menyala.
class HutatsuCatalogGate {
  const HutatsuCatalogGate({
    required this.identityLoaded,
    required this.kidsMode,
    required this.incognito,
    required this.adultContentEnabled,
  });

  final bool identityLoaded;
  final bool kidsMode;
  final bool incognito;
  final bool adultContentEnabled;

  bool get allowsCatalog => identityLoaded && !kidsMode && !incognito;
  bool get allowsAdult => allowsCatalog && adultContentEnabled;
}

enum HutatsuCatalogStatus {
  ok,
  blockedByGate,
  invalidInput,
  rateLimited,
  failed,
}

class HutatsuCatalogAnime {
  const HutatsuCatalogAnime({
    required this.source,
    required this.id,
    required this.title,
    required this.isAdult,
    this.synopsis,
    this.score,
    this.episodeCount,
    this.year,
  });

  /// `kitsu` atau `jikan`.
  final String source;
  final int id;
  final String title;
  final bool isAdult;
  final String? synopsis;
  final double? score;
  final int? episodeCount;
  final int? year;
}

class HutatsuCatalogOutcome {
  HutatsuCatalogOutcome(this.status, List<HutatsuCatalogAnime> items)
      : items = List.unmodifiable(items);

  final HutatsuCatalogStatus status;
  final List<HutatsuCatalogAnime> items;
}

class HutatsuAnimeCatalogSeam {
  HutatsuAnimeCatalogSeam({Dio? dio}) : _dio = dio ?? Dio() {
    _dio.options.baseUrl = 'https://kitsu.io/api';
    _dio.options.connectTimeout = const Duration(seconds: 10);
    _dio.options.receiveTimeout = const Duration(seconds: 10);
    _dio.options.sendTimeout = const Duration(seconds: 10);
    _dio.options.followRedirects = false;
    _dio.options.headers.remove('Authorization');
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          options.headers.remove('Authorization');
          handler.next(options);
        },
        onResponse: (response, handler) {
          final declared =
              int.tryParse(response.headers.value('content-length') ?? '');
          if ((declared != null && declared > maxResponseBytes) ||
              _encodedSize(response.data) > maxResponseBytes) {
            handler.reject(
              DioException(
                requestOptions: response.requestOptions,
                type: DioExceptionType.badResponse,
                message: 'catalog response exceeds size cap',
              ),
            );
            return;
          }
          handler.next(response);
        },
      ),
    );
  }

  static const int maxResponseBytes = 1024 * 1024;
  static const int maxQueryChars = 120;
  static const int maxItems = 25;

  final Dio _dio;

  static int _encodedSize(Object? data) {
    if (data == null) return 0;
    if (data is String) return utf8.encode(data).length;
    try {
      return utf8.encode(jsonEncode(data)).length;
    } catch (_) {
      return maxResponseBytes + 1;
    }
  }

  /// Pencarian katalog Kitsu atas query eksplisit pengguna.
  Future<HutatsuCatalogOutcome> searchKitsu({
    required HutatsuCatalogGate gate,
    required String query,
    int limit = 10,
  }) async {
    if (!gate.allowsCatalog) {
      return HutatsuCatalogOutcome(
          HutatsuCatalogStatus.blockedByGate, const []);
    }
    final trimmed = query.trim();
    if (trimmed.isEmpty || trimmed.length > maxQueryChars) {
      return HutatsuCatalogOutcome(
          HutatsuCatalogStatus.invalidInput, const []);
    }
    final cappedLimit = limit.clamp(1, 20);
    try {
      final kitsumon = km.Kitsumon(
        kitsu: km.Kitsu.withClient(km.KitsuClient(dio: _dio)),
      );
      final results = await kitsumon.media.anime.fetchCollection(
        text: trimmed,
        ageRatings:
            gate.allowsAdult ? null : const [km.AgeRating.G, km.AgeRating.PG],
        pagination: km.Pagination(limit: cappedLimit),
      );
      final items = <HutatsuCatalogAnime>[];
      for (final anime in results.data ?? const <km.Anime>[]) {
        final mapped = _mapKitsu(anime, gate);
        if (mapped != null) items.add(mapped);
        if (items.length >= maxItems) break;
      }
      return HutatsuCatalogOutcome(HutatsuCatalogStatus.ok, items);
    } on DioException catch (error) {
      if (error.response?.statusCode == 429) {
        return HutatsuCatalogOutcome(
            HutatsuCatalogStatus.rateLimited, const []);
      }
      return HutatsuCatalogOutcome(HutatsuCatalogStatus.failed, const []);
    } catch (_) {
      return HutatsuCatalogOutcome(HutatsuCatalogStatus.failed, const []);
    }
  }

  HutatsuCatalogAnime? _mapKitsu(km.Anime anime, HutatsuCatalogGate gate) {
    final attributes = anime.attributes;
    final id = anime.id;
    final title = attributes?.canonicalTitle ??
        attributes?.title?.english ??
        attributes?.title?.japaneseRomaji;
    if (id == null || title == null || title.trim().isEmpty) return null;
    final rating = attributes?.ageRating;
    final isAdult = attributes?.nsfw == true ||
        rating == km.AgeRating.R ||
        rating == km.AgeRating.R18;
    final unknownRating = rating == null && attributes?.nsfw == null;
    if ((isAdult || unknownRating) && !gate.allowsAdult) return null;
    return HutatsuCatalogAnime(
      source: 'kitsu',
      id: id,
      title: title.trim(),
      isAdult: isAdult,
      synopsis: attributes?.synopsis,
      score: _kitsuScore(attributes?.averageRating),
      episodeCount: attributes?.episodeCount,
      year: int.tryParse((attributes?.startDate ?? '').split('-').first),
    );
  }

  /// Parsing satu entri anime Jikan/Tenrai dari JSON berbatas yang
  /// sudah diambil pemanggil. Tidak melakukan network apa pun.
  HutatsuCatalogOutcome parseJikanAnime({
    required HutatsuCatalogGate gate,
    required Map<String, dynamic> json,
  }) {
    if (!gate.allowsCatalog) {
      return HutatsuCatalogOutcome(
          HutatsuCatalogStatus.blockedByGate, const []);
    }
    if (_encodedSize(json) > maxResponseBytes) {
      return HutatsuCatalogOutcome(
          HutatsuCatalogStatus.invalidInput, const []);
    }
    // Model jikan_api mengindeks nested map ini tanpa null-check dan
    // memutasi map masukan; validasi bentuk + salin dalam dulu.
    final copy = _deepCopy(json);
    if (!_normalizeJikanShape(copy)) {
      return HutatsuCatalogOutcome(
          HutatsuCatalogStatus.invalidInput, const []);
    }
    try {
      final anime = jk.Anime.fromJson(copy);
      final rating = (anime.rating ?? '').trim();
      final isAdult = anime.explicitGenres.isNotEmpty ||
          rating.startsWith('Rx') ||
          rating.startsWith('R+');
      if ((isAdult || rating.isEmpty) && !gate.allowsAdult) {
        return HutatsuCatalogOutcome(
            HutatsuCatalogStatus.blockedByGate, const []);
      }
      if (anime.title.trim().isEmpty) {
        return HutatsuCatalogOutcome(
            HutatsuCatalogStatus.invalidInput, const []);
      }
      return HutatsuCatalogOutcome(HutatsuCatalogStatus.ok, [
        HutatsuCatalogAnime(
          source: 'jikan',
          id: anime.malId,
          title: anime.title.trim(),
          isAdult: isAdult,
          synopsis: anime.synopsis,
          score: anime.score,
          episodeCount: anime.episodes,
          year: anime.year,
        ),
      ]);
    } catch (_) {
      return HutatsuCatalogOutcome(HutatsuCatalogStatus.failed, const []);
    }
  }

  /// Skor Kitsu berskala 0-100; dinormalisasi ke 0-10 seperti Jikan.
  double? _kitsuScore(String? raw) {
    final value = double.tryParse(raw ?? '');
    if (value == null) return null;
    return value > 10 ? value / 10 : value;
  }

  /// Model jikan_api mengindeks `images.jpg`, `trailer`, `aired`, dan
  /// `broadcast` tanpa null-check; nested map yang hilang diisi nilai
  /// kosong jujur di salinan, bukan mengarang metadata.
  bool _normalizeJikanShape(Map<String, dynamic> json) {
    if (json['mal_id'] is! int) return false;
    if (json['title'] is! String &&
        !(json['titles'] is List && (json['titles'] as List).isNotEmpty)) {
      return false;
    }
    final images = json['images'];
    final jpg = images is Map ? images['jpg'] : null;
    if (jpg is! Map || jpg['large_image_url'] is! String) {
      json['images'] = {
        'jpg': {'large_image_url': ''},
      };
    }
    if (json['trailer'] is! Map) json['trailer'] = {'url': null};
    if (json['aired'] is! Map) json['aired'] = {'string': null};
    if (json['broadcast'] is! Map) json['broadcast'] = {'string': null};
    return true;
  }

  Map<String, dynamic> _deepCopy(Map<String, dynamic> json) {
    return jsonDecode(jsonEncode(json)) as Map<String, dynamic>;
  }
}
