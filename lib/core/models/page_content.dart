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
    // Mistyped/legacy header entries fail closed per-entry
    // (siklus199): only String keys with String values are
    // kept, mirroring the url guard above, instead of
    // stringifying null/List/Map/num/bool into garbage
    // headers for the page image loader. Valid maps pass
    // through exactly; absent/non-Map stays null.
    return PageImage(
      url: WebUrl(url),
      headers: h is Map
          ? {
              for (final e in h.entries)
                if (e.key is String && e.value is String)
                  e.key as String: e.value as String,
            }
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

  // Mistyped/legacy html/title fail closed (siklus200):
  // only String values are kept exactly, mirroring
  // PageImage above, instead of stringifying
  // int/bool/List/Map into garbage chapter text/title
  // for the novel reader. A mistyped html falls back to
  // a valid text; absent/non-String stays ''/null.
  factory ChapterText.fromJson(Map j) => ChapterText(
        html: j['html'] is String
            ? j['html'] as String
            : j['text'] is String
                ? j['text'] as String
                : '',
        title: j['title'] is String ? j['title'] as String : null,
      );
}
