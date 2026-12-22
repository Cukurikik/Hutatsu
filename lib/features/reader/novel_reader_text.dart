// Novel HTML-to-spans text helpers.
// Extracted from novel_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'package:flutter/material.dart';
import '../../core/reading/reader_prefs.dart';
import '../tts/novel_html_tokens.dart';


/// Maps the `fontFamily` pref to a [TextStyle.fontFamily]. 'inter' uses the
/// bundled Inter family (same one the rest of the app's UI text uses);
/// 'serif' hands the engine the generic 'serif' name, which the Android
/// engine resolves to a real system serif font — no bundled asset needed;
/// 'system' returns null so the platform's default text font renders
/// untouched.
String? novelFontFamily(String key) {
  // 'custom:<family>' is a font the user imported themselves
  // (AY17, validated by novel_font_import.dart and registered
  // through FontLoader). A blank or control-carrying family can
  // only be a corrupted pref — fall back to Inter rather than
  // handing the engine a name nothing registered.
  if (key.startsWith('custom:')) {
    final family = key.substring('custom:'.length).trim();
    final clean = family.isNotEmpty &&
        family.length <= 64 &&
        !family.runes.any((r) => r < 0x20 || r == 0x7F);
    return clean ? family : 'Inter';
  }
  return switch (key) {
    'serif' => 'serif',
    'system' => null,
    _ => 'Inter',
  };
}

/// HTML → styled spans for the novel body. Pure and top-level so it's
/// unit-testable without pumping a widget.
///
/// `<p>`/`<br>` become paragraph/line breaks, `<b>`/`<strong>` and
/// `<i>`/`<em>` become bold/italic spans, everything else (including
/// `<script>`/`<style>` and their contents) is stripped. A closed `<p>`
/// (not a bare `<br>` line break) additionally gets [paragraphSpacing] of
/// vertical gap via a full-width `WidgetSpan` — the standard way to get a
/// precise pixel gap between blocks inside one `Text.rich` without leaving
/// span-land for a widget-per-paragraph layout. Default 0 reproduces the
/// reader's original spacing exactly (just the `\n`), so every existing
/// caller is unaffected. What the page-flip paginator consumes — the scroll
/// reader renders its HTML directly via `HtmlWidget` instead (see
/// `_buildBody`).
/// Strips a chapter's own inline styling before it's handed to `HtmlWidget`,
/// so the source's baked-in font size / family / line height can't override
/// the reader's settings. Removes `<style>` blocks, `style="…"` attributes,
/// and `<font>` tags (keeping their text). Only the scroll reader's HTML path
/// uses this; the paginator keeps parsing the raw HTML via `novelSpans`.
String cleanNovelHtml(String html) {
  return html
      .replaceAll(
        RegExp(r'<style[^>]*>.*?</style>', dotAll: true, caseSensitive: false),
        '',
      )
      .replaceAll(
        RegExp('''\\sstyle\\s*=\\s*("[^"]*"|'[^']*')''', caseSensitive: false),
        '',
      )
      .replaceAll(RegExp(r'</?font[^>]*>', caseSensitive: false), '');
}

/// Matches characters from RTL scripts (Arabic + its supplement/presentation
/// blocks, plus Hebrew) so [resolveNovelDirection] can auto-detect direction
/// straight from chapter text — no per-source configuration needed.
final RegExp _rtlChar = RegExp(
  r'[\u0590-\u05FF\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
);

/// True if at least a third of a sample of the chapter's letters are from an
/// RTL script. A ratio (not "any match") avoids false positives on chapters
/// that are mostly Latin text with the odd Arabic name or quote embedded.
bool _looksRtl(String html) {
  // Clamp against the stripped text, not the html it came from: each tag
  // collapses to a single space, so `plain` is the shorter of the two, and
  // slicing it to the html's length overran the end on any chapter shorter
  // than the sample size.
  final stripped = html.replaceAll(RegExp(r'<[^>]*>'), ' ');
  final plain = stripped.substring(
    0,
    stripped.length < 4000 ? stripped.length : 4000,
  );
  final letters = plain.replaceAll(RegExp(r'[^\p{L}]', unicode: true), '');
  if (letters.isEmpty) return false;
  final rtlCount = _rtlChar.allMatches(letters).length;
  return rtlCount / letters.length > 0.33;
}

/// Resolves the effective [TextDirection] for a chapter: an explicit user
/// choice in Settings wins outright, otherwise it's auto-detected from the
/// chapter's own text so Arabic (and other RTL) novels default to reading
/// right-to-left without a manual per-source toggle.
TextDirection resolveNovelDirection(ReaderPrefs prefs, String html) {
  switch (prefs.textDirection) {
    case 'rtl':
      return TextDirection.rtl;
    case 'ltr':
      return TextDirection.ltr;
    default:
      return _looksRtl(html) ? TextDirection.rtl : TextDirection.ltr;
  }
}

List<InlineSpan> novelSpans(
  String html,
  TextStyle base, {
  double paragraphSpacing = 0,
}) {
  final spans = <InlineSpan>[];
  for (final t in tokenizeNovelHtml(html)) {
    if (t.isBreak) {
      spans.add(const TextSpan(text: '\n'));
      if (t.paragraphBreak && paragraphSpacing > 0) {
        spans.add(
          WidgetSpan(
            child: SizedBox(height: paragraphSpacing, width: double.infinity),
          ),
        );
      }
      continue;
    }
    spans.add(
      TextSpan(
        text: t.text,
        style: base.copyWith(
          fontWeight: t.bold ? FontWeight.bold : null,
          fontStyle: t.italic ? FontStyle.italic : null,
        ),
      ),
    );
  }
  return spans;
}
