import '../models/media_item.dart';
import '../models/provider_info.dart';
import '../playback/watch_history.dart';
import '../types/id_url_types.dart';

/// MB2 fallback lokal katalog global.
///
/// Algolia adalah jalur utama bila terkonfigurasi; FTS server
/// (BE12) masih gerbang migrasi BE1. Sampai keduanya live,
/// pencarian semua-sumber tidak boleh kehilangan grup katalog
/// begitu saja: judul yang sudah ada di perangkat (riwayat/
/// perpustakaan) dicocokkan lokal, nol jaringan, nol egress —
/// aman juga saat incognito karena tidak ada yang keluar.
/// Hasil diberi label jujur "di perangkat ini" oleh UI, bukan
/// menyamar katalog global.
List<MediaItem> localCatalogFallback(
  String query,
  Iterable<MediaItem> localItems, {
  int limit = 20,
}) {
  final tokens = _tokens(query);
  if (tokens.isEmpty || limit <= 0) return const [];
  final scored = <(int, int, MediaItem)>[];
  final seen = <String>{};
  var order = 0;
  for (final item in localItems) {
    order++;
    final dedupeKey = '${item.sourceId}\u0000${item.id}';
    if (!seen.add(dedupeKey)) continue;
    final title = _normalize(item.title);
    final english = _normalize(item.englishTitle ?? '');
    final genres = item.genres.map(_normalize).join(' ');
    var score = 0;
    var matchedAll = true;
    for (final token in tokens) {
      if (title == token) {
        score += 100;
      } else if (title.startsWith(token)) {
        score += 60;
      } else if (title.contains(token)) {
        score += 40;
      } else if (english.contains(token)) {
        score += 30;
      } else if (genres.contains(token)) {
        score += 10;
      } else {
        matchedAll = false;
        break;
      }
    }
    if (matchedAll) scored.add((score, order, item));
  }
  scored.sort((a, b) {
    final byScore = b.$1.compareTo(a.$1);
    return byScore != 0 ? byScore : a.$2.compareTo(b.$2);
  });
  return [for (final entry in scored.take(limit)) entry.$3];
}

List<String> _tokens(String query) => _normalize(query)
    .split(' ')
    .where((token) => token.length >= 2)
    .toList();

String _normalize(String value) => value
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
    .trim()
    .replaceAll(RegExp(r'\s+'), ' ');

/// MB2: judul riwayat di perangkat sebagai item fallback katalog
/// lokal. Dipindah dari search_screen (god file) ke pemilik
/// fallback-nya; pemetaan persis sama.
List<MediaItem> localFallbackItemsFromHistory(
  Iterable<HistoryEntry> entries,
) => <MediaItem>[
  for (final e in entries)
    MediaItem(
      id: EntityId(e.showId),
      title: e.showTitle,
      cover: e.cover,
      coverHeaders: e.coverHeaders,
      url: WebUrl(e.showUrl),
      type: ProviderType.anime,
      sourceId: e.sourceId,
    ),
];
