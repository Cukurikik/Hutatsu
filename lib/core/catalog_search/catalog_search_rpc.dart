/// BE12 seam klien untuk RPC `search_catalog` (full-text search
/// katalog Postgres). Murni Dart: nol import Flutter/Supabase, jadi
/// validasi dan parsing bisa diuji tanpa jaringan.
///
/// Gerbang BE1: migrasi `20261220010000_catalog_full_text_search`
/// BELUM di-apply ke produksi. Seam ini fail-closed secara bawaan —
/// [CatalogSearchGate] tertutup sampai apply terkonfirmasi lewat
/// gerbang BE1 + persetujuan owner, dan permintaan yang dibangun
/// saat gerbang tertutup ditolak, bukan dikirim. Fondasi tokenisasi/
/// tsquery BE12 memasok string tsquery; seam ini memvalidasi ulang
/// charset-nya sebelum jadi parameter RPC (pertahanan berlapis,
/// RPC di server memvalidasi sekali lagi).
library;

/// Nama RPC dan id migrasi persis seperti di `supabase/migrations/`,
/// untuk pengikatan sidik jari rencana gerbang BE1.
abstract final class CatalogSearchBackend {
  static const String rpcName = 'search_catalog';
  static const String migrationId =
      '20261220010000_catalog_full_text_search';
  static const int maxPageSize = 50;
  static const int maxGenres = 5;
  static const int maxTsqueryLength = 500;
  static const Set<String> kinds = {
    'anime',
    'manga',
    'light_novel',
    'movie',
    'tv',
  };
}

/// Gerbang aktivasi: tertutup bawaan. Hanya dibuka sesudah migrasi
/// ter-apply terkonfirmasi (gerbang BE1), bukan oleh kode ini.
class CatalogSearchGate {
  const CatalogSearchGate({this.migrationApplied = false});

  final bool migrationApplied;

  bool get isOpen => migrationApplied;
}

enum CatalogSearchBlock {
  gateClosed,
  invalidTsquery,
  invalidKind,
  invalidGenres,
  invalidYearRange,
  invalidLimit,
  invalidCursor,
}

class CatalogSearchCursor {
  const CatalogSearchCursor({
    required this.score,
    required this.popularity,
    required this.id,
  });

  final double score;
  final double popularity;
  final String id;
}

class CatalogSearchRequest {
  const CatalogSearchRequest({
    required this.tsquery,
    this.kind,
    this.genres = const [],
    this.yearMin,
    this.yearMax,
    this.limit = 20,
    this.cursor,
  });

  /// Tsquery yang sudah dibangun fondasi BE12 dari token tervalidasi.
  final String tsquery;
  final String? kind;
  final List<String> genres;
  final int? yearMin;
  final int? yearMax;
  final int limit;
  final CatalogSearchCursor? cursor;

  static final RegExp _tsqueryCharset =
      RegExp(r"^[a-z0-9_ '&|:<>\-*]+$");
  static final RegExp _hasToken = RegExp(r'[a-z0-9]');
  static final RegExp _genreSlug = RegExp(r'^[a-z0-9][a-z0-9-]{0,63}$');

  /// Alasan blokir pertama, atau null bila permintaan layak kirim.
  CatalogSearchBlock? validate(CatalogSearchGate gate) {
    if (!gate.isOpen) return CatalogSearchBlock.gateClosed;
    if (tsquery.isEmpty ||
        tsquery.length > CatalogSearchBackend.maxTsqueryLength ||
        !_tsqueryCharset.hasMatch(tsquery) ||
        !_hasToken.hasMatch(tsquery)) {
      return CatalogSearchBlock.invalidTsquery;
    }
    if (kind != null && !CatalogSearchBackend.kinds.contains(kind)) {
      return CatalogSearchBlock.invalidKind;
    }
    if (genres.length > CatalogSearchBackend.maxGenres ||
        genres.any((g) => !_genreSlug.hasMatch(g)) ||
        genres.toSet().length != genres.length) {
      return CatalogSearchBlock.invalidGenres;
    }
    bool yearOk(int? y) => y == null || (y >= 1900 && y <= 2100);
    if (!yearOk(yearMin) ||
        !yearOk(yearMax) ||
        (yearMin != null && yearMax != null && yearMin! > yearMax!)) {
      return CatalogSearchBlock.invalidYearRange;
    }
    if (limit < 1 || limit > CatalogSearchBackend.maxPageSize) {
      return CatalogSearchBlock.invalidLimit;
    }
    final c = cursor;
    if (c != null &&
        (!c.score.isFinite ||
            !c.popularity.isFinite ||
            c.score < 0 ||
            c.popularity < 0 ||
            c.id.isEmpty ||
            c.id.length > 256)) {
      return CatalogSearchBlock.invalidCursor;
    }
    return null;
  }

  /// Parameter RPC persis nama argumen `search_catalog`. Melempar
  /// [StateError] bila terblokir — pemanggil tidak boleh mengirim
  /// permintaan yang belum lolos [validate].
  Map<String, Object?> toRpcParams(CatalogSearchGate gate) {
    final block = validate(gate);
    if (block != null) {
      throw StateError('catalog search blocked: ${block.name}');
    }
    return {
      'p_tsquery': tsquery,
      'p_kind': kind,
      'p_genres': genres.isEmpty ? null : List<String>.of(genres),
      'p_year_min': yearMin,
      'p_year_max': yearMax,
      'p_limit': limit,
      'p_cursor_score': cursor?.score,
      'p_cursor_popularity': cursor?.popularity,
      'p_cursor_id': cursor?.id,
    };
  }
}

class CatalogSearchHit {
  const CatalogSearchHit({
    required this.id,
    required this.kind,
    required this.title,
    required this.year,
    required this.genres,
    required this.popularity,
    required this.score,
  });

  final String id;
  final String kind;
  final String title;
  final int? year;
  final List<String> genres;
  final double popularity;
  final double score;

  CatalogSearchCursor get cursor =>
      CatalogSearchCursor(score: score, popularity: popularity, id: id);

  /// Parsing ketat satu baris RPC; null bila bentuknya menyimpang.
  static CatalogSearchHit? fromRow(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final kind = row['kind'];
    final title = row['title'];
    final year = row['year'];
    final genres = row['genres'];
    final popularity = row['popularity'];
    final score = row['score'];
    if (id is! String || id.isEmpty || id.length > 256) return null;
    if (kind is! String || !CatalogSearchBackend.kinds.contains(kind)) {
      return null;
    }
    if (title is! String || title.isEmpty) return null;
    if (year != null && (year is! int || year < 1900 || year > 2100)) {
      return null;
    }
    if (genres is! List || genres.any((g) => g is! String)) return null;
    if (popularity is! num || !popularity.isFinite || popularity < 0) {
      return null;
    }
    if (score is! num || !score.isFinite || score < 0) return null;
    return CatalogSearchHit(
      id: id,
      kind: kind,
      title: title,
      year: year as int?,
      genres: List<String>.from(genres),
      popularity: popularity.toDouble(),
      score: score.toDouble(),
    );
  }
}

/// Parsing respons RPC utuh: bukan list, baris rusak, atau id ganda
/// = null (gagal tertutup), bukan hasil sebagian.
List<CatalogSearchHit>? parseCatalogSearchResponse(Object? response) {
  if (response is! List) return null;
  if (response.length > CatalogSearchBackend.maxPageSize) return null;
  final hits = <CatalogSearchHit>[];
  final seen = <String>{};
  for (final row in response) {
    final hit = CatalogSearchHit.fromRow(row);
    if (hit == null || !seen.add(hit.id)) return null;
    hits.add(hit);
  }
  return hits;
}
