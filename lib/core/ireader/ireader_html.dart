/// Host-side sanitisation for chapter HTML returned by a IReader
/// extension's `fetchPageText` (ronde 53). The extension is third-party
/// DEX code and its HTML is untrusted: the source is asked to strip
/// scripts/ads, but the host never relies on that. Active markup,
/// event handlers and javascript: URLs are removed before the HTML
/// reaches the novel reader / TTS pipeline. This is a conservative
/// stripper for reader markup (paragraphs, emphasis, images, links),
/// not a general HTML sanitizer for arbitrary web content.
library;

/// Hard cap on one chapter's HTML. A novel chapter is tens of KB;
/// anything past this is a broken or hostile source, and feeding it
/// to the paginator/TTS would hang the reader. Oversize is an error
/// the caller surfaces, never a silent truncation.
const int kIReaderChapterHtmlCap = 4 * 1024 * 1024;

final RegExp _activeBlock = RegExp(
  r'<(script|style|iframe|object|embed|form|noscript|template|svg|math)\b[^>]*>.*?</\1\s*>',
  caseSensitive: false,
  dotAll: true,
);
final RegExp _activeTag = RegExp(
  r'</?(script|style|iframe|object|embed|form|link|meta|base|input|button|textarea|select|option|noscript|template|svg|math|video|audio|source|track)\b[^>]*>',
  caseSensitive: false,
);
final RegExp _eventAttr = RegExp(
  r'''\son\w+\s*=\s*("[^"]*"|'[^']*'|[^\s>]+)''',
  caseSensitive: false,
);
final RegExp _dangerousUrlAttr = RegExp(
  r'''\s(href|src|xlink:href|action|formaction)\s*=\s*("|\')\s*(javascript|data|vbscript):[^"\']*\2''',
  caseSensitive: false,
);
final RegExp _dangerousUrlAttrUnquoted = RegExp(
  r'''\s(href|src|xlink:href|action|formaction)\s*=\s*(javascript|data|vbscript):[^\s>]*''',
  caseSensitive: false,
);
final RegExp _styleAttr = RegExp(
  r'''\sstyle\s*=\s*("[^"]*"|'[^']*'|[^\s>]+)''',
  caseSensitive: false,
);

/// Returns sanitised chapter HTML, or throws [FormatException] when
/// [html] exceeds [kIReaderChapterHtmlCap].
String sanitizeIReaderChapterHtml(String html) {
  if (html.length > kIReaderChapterHtmlCap) {
    throw const FormatException('chapter text too large');
  }
  var out = html.replaceAll(_activeBlock, '');
  out = out.replaceAll(_activeTag, '');
  out = out.replaceAll(_eventAttr, '');
  out = out.replaceAll(_dangerousUrlAttr, '');
  out = out.replaceAll(_dangerousUrlAttrUnquoted, '');
  // Inline styles can hide text / overlay reader UI; reader theme wins.
  out = out.replaceAll(_styleAttr, '');
  return out;
}
