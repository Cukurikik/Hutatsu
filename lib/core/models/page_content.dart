import 'package:hutatsu/core/types/id_url_types.dart';
/// Leaf content for reading sources — the analogue of [VideoSource] for
/// manga (page images) and novels (chapter text).
final class PageImage {
  const PageImage({required this.url, this.headers});

  final WebUrl url;
  final Map<String, String>? headers;

  static PageImage? fromJson(dynamic j) {
    if (j is! Map) return null;
    final url = j['url'];
    if (url is! String || url.isEmpty) return null;
    final h = j['headers'];
    return PageImage(
      url: WebUrl(url),
      headers: h is Map
          ? h.map((k, v) => MapEntry(k.toString(), v.toString()))
          : null,
    );
  }

  static List<PageImage> listFromJson(dynamic j) => j is! List
      ? const []
      : j.map(fromJson).whereType<PageImage>().toList();
}

final class ChapterText {
  const ChapterText({required this.html, this.title, this.folder});

  final String html;
  final String? title;

  /// Absolute path of the folder this HTML was read from — set only for a
  /// downloaded chapter, so the reader can resolve an `<img>`'s relative
  /// `src` against it. Null for anything fetched live from the source.
  final String? folder;

  factory ChapterText.fromJson(Map j) => ChapterText(
        html: (j['html'] ?? j['text'] ?? '').toString(),
        title: j['title']?.toString(),
      );
}
