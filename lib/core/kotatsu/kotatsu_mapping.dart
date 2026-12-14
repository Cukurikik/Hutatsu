import '../models/episode.dart';
import '../models/media_detail.dart';
import '../models/media_item.dart';
import '../models/page_content.dart';
import '../models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Caps for one Kotatsu bundle answer (ronde 57). A parser that
/// returns more is an error the user sees, never a silent
/// truncation. Locked absolute by mutation test.
const int kotatsuMaxChapters = 5000;
const int kotatsuMaxPages = 2000;
const int kotatsuMaxCatalogItems = 500;

MediaStatus _statusOf(String? state) => switch (state) {
  'ONGOING' => MediaStatus.ongoing,
  'FINISHED' => MediaStatus.completed,
  'ABANDONED' => MediaStatus.cancelled,
  'PAUSED' => MediaStatus.hiatus,
  _ => MediaStatus.unknown,
};

List<String> _strings(Object? raw) => raw is List
    ? raw.map((e) => '$e').where((e) => e.isNotEmpty).toList()
    : const [];

Map<String, String>? _coverHeaders(
  Map<String, String>? headers,
  SourceId sourceId,
) {
  if (headers == null || headers.isEmpty) return null;
  // The marker must be the full channel key minted by the
  // provider; a bare source id cannot resolve a parser, so
  // never fabricate one here.
  return {...headers};
}

/// One manga JSON object from the bridge. `url` is the opaque
/// ref the bridge encodes (id + relative url + public url), so
/// detail/chapter calls can rebuild the parser's Manga exactly;
/// `publicUrl` is the browser page when the parser declares one.
MediaItem kotatsuMediaItem(
  Map<String, dynamic> j, {
  required SourceId sourceId,
  Map<String, String>? headers,
}) {
  final url = (j['url'] as String?) ?? '';
  final state = _statusOf(j['state'] as String?);
  return MediaItem(
    id: EntityId(url),
    title: (j['title'] as String?) ?? '',
    cover: ImageUrl.fromNullable(j['thumbnail_url'] as String?),
    coverHeaders: _coverHeaders(headers, sourceId),
    url: WebUrl(url),
    type: ProviderType.manga,
    sourceId: sourceId,
    genres: _strings(j['genres']),
    status: state == MediaStatus.unknown ? null : state,
  );
}

MediaDetail kotatsuMediaDetail(
  Map<String, dynamic> j,
  List<Episode> chapters, {
  required SourceId sourceId,
  Map<String, String>? headers,
}) {
  final url = (j['url'] as String?) ?? '';
  return MediaDetail(
    id: EntityId(url),
    title: (j['title'] as String?) ?? '',
    cover: ImageUrl.fromNullable(
      (j['large_cover_url'] as String?) ??
          (j['thumbnail_url'] as String?),
    ),
    coverHeaders: _coverHeaders(headers, sourceId),
    url: WebUrl(url),
    description: j['description'] as String?,
    status: _statusOf(j['state'] as String?),
    genres: _strings(j['genres']),
    studios: _strings(j['authors']),
    episodes: chapters,
    type: ProviderType.manga,
    sourceId: sourceId,
  );
}

/// One chapter JSON object. Kotatsu chapters carry number
/// (0 = unknown), volume, scanlator and branch; branch folds
/// into the scanlator slot and into the id, so same-number
/// releases from different branches/translations never merge
/// read progress. Order is the parser's order, preserved.
Episode kotatsuEpisode(Map<String, dynamic> j) {
  final url = (j['url'] as String?) ?? '';
  final rawNum = (j['number'] as num?)?.toDouble();
  final number = (rawNum != null && rawNum > 0) ? rawNum : null;
  final volume = (j['volume'] as num?)?.toInt() ?? 0;
  final scanlator = (j['scanlator'] as String?)?.trim();
  final branch = (j['branch'] as String?)?.trim();
  final group = [
    if (branch != null && branch.isNotEmpty) branch,
    if (scanlator != null && scanlator.isNotEmpty) scanlator,
  ].join(' · ');
  final title = (j['title'] as String?)?.trim();
  final numberedId = number != null
      ? 'ch-${number.toStringAsFixed(1)}'
      : null;
  final id = numberedId == null
      ? url
      : (group.isEmpty ? numberedId : '$numberedId-$group');
  final upload = (j['upload_date'] as num?)?.toInt() ?? 0;
  return Episode(
    id: EntityId(id.isNotEmpty ? id : url),
    title: (title != null && title.isNotEmpty)
        ? title
        : (number != null ? 'Chapter ${number.toStringAsFixed(number % 1 == 0 ? 0 : 1)}' : ''),
    number: number,
    url: WebUrl(url),
    date: upload > 0
        ? DateTime.fromMillisecondsSinceEpoch(upload).toIso8601String()
        : null,
    scanlator: group.isEmpty ? null : group,
    season: volume > 0 ? volume : null,
  );
}

/// Page list JSON: elements with a resolved `imageUrl`; a null
/// imageUrl is a per-page resolution failure and drops only
/// that page. Headers (cookie/UA/referer) ride along, plus the
/// native-image marker.
List<PageImage> kotatsuPagesFromJson(
  Object? raw, {
  required SourceId sourceId,
  String? channelKey,
}) {
  if (raw is! List) return const [];
  if (raw.length > kotatsuMaxPages) {
    throw StateError('Kotatsu chapter has too many pages');
  }
  final pages = <PageImage>[];
  for (final e in raw) {
    if (e is! Map) continue;
    final imageUrl = e['imageUrl'] as String?;
    if (imageUrl == null || imageUrl.isEmpty) continue;
    final headers = <String, String>{
      if (e['headers'] is Map)
        for (final h in (e['headers'] as Map).entries)
          '${h.key}': '${h.value}',
      'x-kota-src':
          channelKey ??
          (sourceId.startsWith('kota:')
              ? sourceId.substring(5)
              : sourceId),
    };
    pages.add(PageImage(url: WebUrl(imageUrl), headers: headers));
  }
  return pages;
}
