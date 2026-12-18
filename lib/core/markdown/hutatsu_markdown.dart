import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../theme/app_colors.dart';
import '../theme/app_text.dart';

/// Whether markdown content may be shown at all.
///
/// Callers that render profile- or session-bound content must pass
/// [HutatsuMarkdownGate.blocked] for Kids profiles and incognito sessions
/// (fail-closed: the source is never even parsed). First-party app text
/// such as release notes passes [HutatsuMarkdownGate.allowed] explicitly.
enum HutatsuMarkdownGate { allowed, blocked }

/// Sanitises untrusted markdown before it reaches the renderer.
///
/// The source is treated as hostile (release notes, extension metadata,
/// tracker descriptions): raw HTML is stripped, images are reduced to
/// their alt text so nothing is ever fetched over the network, and only
/// `https://` links survive as links — every other scheme
/// (`javascript:`, `data:`, `file:`, `intent:`, relative paths, …)
/// collapses to its plain link text. Fenced code blocks and inline code
/// spans are left untouched, so documentation about HTML still renders.
abstract final class HutatsuMarkdownSanitizer {
  /// Hard cap so a hostile or broken source cannot make the parser chew
  /// unbounded input on the UI thread.
  static const int maxLength = 32768;

  static String sanitize(String source) {
    var text = source.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    if (text.length > maxLength) {
      text = '${text.substring(0, maxLength)}\n\n…';
    }
    final out = <String>[];
    var inFence = false;
    String? fenceMarker;
    for (final line in text.split('\n')) {
      final fence = RegExp(r'^\s*(```|~~~)').firstMatch(line);
      if (fence != null && (!inFence || fence.group(1) == fenceMarker)) {
        inFence = !inFence;
        fenceMarker = inFence ? fence.group(1) : null;
        out.add(line);
        continue;
      }
      out.add(inFence ? line : _sanitizeLine(line));
    }
    return out.join('\n');
  }

  /// True only for an absolute https URL with a host and no embedded
  /// credentials. Used for link survival and again at tap time.
  static bool isSafeHttpsUrl(String? raw) {
    if (raw == null) return false;
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.contains(RegExp(r'[\s\x00-\x1f\x7f]'))) {
      return false;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return false;
    return uri.scheme.toLowerCase() == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty;
  }

  static String _sanitizeLine(String line) {
    // Protect inline code spans: their content is literal text, never
    // markup, and must survive verbatim (e.g. `<div>` in a changelog).
    final codeSpans = <String>[];
    var text = line.replaceAllMapped(RegExp(r'(`+)(.+?)\1'), (m) {
      codeSpans.add(m.group(0)!);
      return '\uE000${codeSpans.length - 1}\uE001';
    });

    // Angle autolinks before HTML stripping (the tag stripper would
    // otherwise eat <https://...> as a tag): keep https, drop the
    // target for anything else so no tappable non-https link exists.
    text = text.replaceAllMapped(
      RegExp(r'<([a-zA-Z][a-zA-Z0-9+.-]*:[^>\s]*)>'),
      (m) {
        final href = m.group(1) ?? '';
        if (!isSafeHttpsUrl(_decodeEntities(href))) return '';
        codeSpans.add('<$href>');
        return '\uE000${codeSpans.length - 1}\uE001';
      },
    );

    // HTML comments first, then raw HTML tags (inner text survives).
    text = text.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
    text = text.replaceAll(RegExp(r'</?[a-zA-Z][^>]*>'), '');

    // Images never load: keep only the alt text.
    text = text.replaceAllMapped(
      RegExp(r'!\[([^\]]*)\]\([^)]*\)'),
      (m) => m.group(1) ?? '',
    );
    text = text.replaceAllMapped(
      RegExp(r'!\[([^\]]*)\]\[[^\]]*\]'),
      (m) => m.group(1) ?? '',
    );

    // Reference definitions: keep only https targets.
    final definition = RegExp(r'^(\s{0,3}\[[^\]]+\]:\s*)(\S+)(.*)$')
        .firstMatch(text);
    if (definition != null) {
      if (!isSafeHttpsUrl(_decodeEntities(definition.group(2)))) {
        return '';
      }
      return _restoreCode(text, codeSpans);
    }

    // Inline links: https survives, everything else becomes plain text.
    text = text.replaceAllMapped(
      RegExp(r'\[([^\]]+)\]\(\s*<?([^)\s>]+)>?(?:\s+"[^"]*")?\s*\)'),
      (m) {
        final label = m.group(1) ?? '';
        final href = m.group(2) ?? '';
        return isSafeHttpsUrl(_decodeEntities(href))
            ? '[$label]($href)'
            : label;
      },
    );

    return _restoreCode(text, codeSpans);
  }

  static String _restoreCode(String text, List<String> codeSpans) {
    return text.replaceAllMapped(RegExp('\uE000(\\d+)\uE001'), (m) {
      final index = int.parse(m.group(1)!);
      return index < codeSpans.length ? codeSpans[index] : '';
    });
  }

  /// Decodes the handful of entities an attacker would use to disguise
  /// a scheme (`&#106;avascript:`, `java&#115;cript:`) before the
  /// https check, so disguised schemes fail closed.
  static String _decodeEntities(String? raw) {
    if (raw == null) return '';
    var text = raw;
    text = text.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);?'), (m) {
      final code = int.tryParse(m.group(1)!, radix: 16);
      return code == null ? '' : String.fromCharCode(code);
    });
    text = text.replaceAllMapped(RegExp(r'&#(\d+);?'), (m) {
      final code = int.tryParse(m.group(1)!);
      return code == null ? '' : String.fromCharCode(code);
    });
    return text
        .replaceAll('&colon;', ':')
        .replaceAll('&sol;', '/')
        .replaceAll('&amp;', '&');
  }
}

/// The only markdown renderer Hutatsu uses.
///
/// Wraps `flutter_markdown_plus` behind [HutatsuMarkdownSanitizer], the
/// app type/colour scale, a never-fetch image builder, and a tap gate
/// that only forwards https links to [onTapHttpsLink] (links are inert
/// when no callback is given, matching the old release-notes renderer).
class HutatsuMarkdown extends StatelessWidget {
  const HutatsuMarkdown({
    super.key,
    required this.source,
    required this.gate,
    this.onTapHttpsLink,
    this.selectable = false,
  });

  final String source;
  final HutatsuMarkdownGate gate;
  final ValueChanged<Uri>? onTapHttpsLink;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    if (gate == HutatsuMarkdownGate.blocked) {
      return const SizedBox.shrink();
    }
    final base = AppText.body.copyWith(
      color: AppColors.textSecondary,
      height: 1.4,
    );
    final heading = base.copyWith(
      color: Colors.white,
      fontWeight: FontWeight.w700,
    );
    return MarkdownBody(
      data: HutatsuMarkdownSanitizer.sanitize(source),
      selectable: selectable,
      styleSheet: MarkdownStyleSheet(
        p: base,
        pPadding: const EdgeInsets.only(bottom: 3),
        h1: heading.copyWith(fontSize: 16),
        h2: heading.copyWith(fontSize: 15),
        h3: heading.copyWith(fontSize: 14),
        h4: heading.copyWith(fontSize: 13),
        h5: heading.copyWith(fontSize: 13),
        h6: heading.copyWith(fontSize: 13),
        h1Padding: const EdgeInsets.only(top: 4, bottom: 2),
        h2Padding: const EdgeInsets.only(top: 4, bottom: 2),
        h3Padding: const EdgeInsets.only(top: 4, bottom: 2),
        strong: base.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
        em: base.copyWith(fontStyle: FontStyle.italic),
        code: base.copyWith(
          fontFamily: 'monospace',
          color: Colors.white,
          backgroundColor: AppColors.surface2,
        ),
        // Accent + underline only when a tap actually does something;
        // inert links must not look tappable.
        a: onTapHttpsLink == null
            ? base
            : base.copyWith(
                color: AppColors.accent,
                decoration: TextDecoration.underline,
                decorationColor: AppColors.accent,
              ),
        blockquote: base.copyWith(fontStyle: FontStyle.italic),
        blockquotePadding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
        blockquoteDecoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: AppColors.textTertiary.withValues(alpha: 0.5),
              width: 3,
            ),
          ),
        ),
        listBullet: base,
        blockSpacing: 8,
        tableHead: base.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
        tableBody: base,
        tableBorder: TableBorder.all(color: AppColors.hairline),
        horizontalRuleDecoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: AppColors.textTertiary.withValues(alpha: 0.3),
            ),
          ),
        ),
      ),
      onTapLink: (text, href, title) {
        // Re-checked at tap time even though the sanitiser already ran:
        // a bare autolinked URL in prose must not become a way out.
        if (onTapHttpsLink == null) return;
        if (!HutatsuMarkdownSanitizer.isSafeHttpsUrl(href)) return;
        onTapHttpsLink!(Uri.parse(href!.trim()));
      },
      // Sanitised source has no images left; this is the belt to that
      // brace — alt text only, never a network fetch.
      imageBuilder: (uri, title, alt) =>
          (alt == null || alt.isEmpty) ? const SizedBox.shrink() : Text(alt, style: base),
    );
  }
}
