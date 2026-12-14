import 'dart:convert';

import '../ireader/ireader_html.dart';

/// Chapter text handling for Shosetsu (ronde 56), following the
/// Tsundoku/IReader novel pattern: host-side sanitisation plus
/// an absolute 4 MiB cap, oversize an error — never a silent
/// truncation. The sanitizer itself is the IReader one, reused
/// rather than forked into a third drifting variant.
const int kShosetsuChapterCap = 4 * 1024 * 1024;

String sanitizeShosetsuChapterHtml(String html) {
  if (utf8.encode(html).length > kShosetsuChapterCap) {
    throw const FormatException('chapter text too large');
  }
  return sanitizeIReaderChapterHtml(html);
}

/// `ChapterType.STRING` passages are plain text: escaped and
/// wrapped in paragraphs, never injected as HTML.
String shosetsuPlainTextToHtml(String text) {
  if (utf8.encode(text).length > kShosetsuChapterCap) {
    throw const FormatException('chapter text too large');
  }
  String escape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
  final paragraphs = text
      .split(RegExp(r'\n\s*\n'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .map((p) => '<p>${escape(p).replaceAll('\n', '<br>')}</p>')
      .join('\n');
  return paragraphs;
}
