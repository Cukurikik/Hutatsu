import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../theme/app_colors.dart';
import '../theme/app_text.dart';

/// Safe markdown rendering seam (pub.dev `flutter_markdown_plus` 1.1.0).
///
/// Markdown in Hutatsu comes from untrusted places: extension metadata,
/// tracker bios, release notes, plugin documents. This seam is the only
/// place that should hand such text to the markdown renderer, and it
/// fails closed:
///
/// - an unloaded identity renders nothing but a placeholder;
/// - NSFW-flagged content renders only for a loaded, non-Kids,
///   non-incognito profile that explicitly allows NSFW;
/// - Kids and incognito still see the (non-NSFW) text, but links are
///   demoted to plain labels and images to their alt text, so nothing
///   can navigate away or leak a network request (image loads reveal
///   the device IP to whoever authored the markdown);
/// - raw HTML is stripped before parsing, and only `https` link/image
///   destinations survive sanitisation. `javascript:`, `data:`,
///   `file:`, plain `http:` and scheme-relative destinations are
///   demoted to their label/alt text. The tap and image builders
///   re-validate at render time, so a parser quirk cannot resurrect a
///   destination the sanitiser removed.
///
/// The gate is a plain snapshot value: callers read the profile /
/// incognito / NSFW state they already own and pass it in. This file
/// never reads global state itself, so a stale or missing snapshot
/// defaults to blocked, not open.
class HutatsuMarkdownGate {
  const HutatsuMarkdownGate({
    this.identityLoaded = false,
    this.isKids = false,
    this.incognito = false,
    this.contentNsfw = false,
    this.nsfwAllowed = false,
  });

  /// False until the active profile is known. Unknown identity blocks
  /// rendering entirely (fail-closed), matching the share/echo gates.
  final bool identityLoaded;

  /// Active profile is a Kids profile.
  final bool isKids;

  /// Incognito mode is on.
  final bool incognito;

  /// The content itself is flagged NSFW/adult by its source. Absence
  /// of a flag proves nothing about other content; this only ever
  /// tightens the gate.
  final bool contentNsfw;

  /// The profile's explicit NSFW opt-in. Never inferred.
  final bool nsfwAllowed;

  /// The content must not render at all.
  bool get contentBlocked =>
      !identityLoaded ||
      (contentNsfw && (isKids || incognito || !nsfwAllowed));

  /// Links may stay tappable. Kids/incognito never navigate out of
  /// untrusted markdown.
  bool get linksAllowed =>
      identityLoaded && !isKids && !incognito && !contentBlocked;

  /// Remote images may load. Same rule as links: an image fetch is a
  /// network request to an author-chosen host.
  bool get imagesAllowed => linksAllowed;

  /// First-party app text (release notes) with a known identity:
  /// links may navigate, still https-only after sanitising.
  static const HutatsuMarkdownGate allowed =
      HutatsuMarkdownGate(identityLoaded: true);

  /// Fail-closed default: identity unknown, nothing renders.
  static const HutatsuMarkdownGate blocked = HutatsuMarkdownGate();
}

/// Hard cap on untrusted markdown handed to the parser. Longer input
/// is truncated, never parsed whole, so a hostile document cannot
/// stall the UI isolate with a multi-megabyte parse.
const int hutatsuMarkdownMaxChars = 100000;

final RegExp _scriptOrStyle = RegExp(
  r'<(script|style)\b[^>]*>.*?</\1\s*>',
  caseSensitive: false,
  dotAll: true,
);
final RegExp _autolink = RegExp(r'<((?:https)://[^>\s]+)>');
final RegExp _htmlTag = RegExp(r'</?[A-Za-z][^>]*>');
// Destination may be angle-wrapped and the optional title may use
// double quotes, single quotes, or parentheses; all three forms must
// be recognised or a Kids/incognito link could stay tappable.
const String _destination = r'(?:<([^\s>]+)>|([^\s)]+))';
const String _title = r'''(?:\s+(?:"[^"]*"|'[^']*'|\([^)]*\)))?''';
final RegExp _image = RegExp(
  '!\\[([^\\]]*)\\]\\(\\s*$_destination$_title\\s*\\)',
);
final RegExp _link = RegExp(
  '(?<!!)\\[([^\\]]+)\\]\\(\\s*$_destination$_title\\s*\\)',
);
final RegExp _referenceLink = RegExp(r'(?<!!)\[([^\]]+)\]\[[^\]]*\]');
final RegExp _referenceDefinition = RegExp(
  r'^[ \t]{0,3}\[[^\]]+\]:[ \t]*\S+.*$',
  multiLine: true,
);
final RegExp _bareUrl = RegExp(r'https://[^\s<>()\[\]]+');

/// True only for an absolute `https` URI with a host and no userinfo.
/// Userinfo (`https://trusted@evil/`) is a classic host-spoof, so it
/// is rejected even though the scheme is right.
bool hutatsuMarkdownUriAllowed(Uri? uri) {
  if (uri == null) return false;
  return uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;
}

/// Sanitises untrusted [data] for [gate] before it reaches the
/// renderer. Pure and total: any input produces renderable markdown
/// whose only destinations are gate-approved `https` URIs.
String sanitizeHutatsuMarkdown(String data, HutatsuMarkdownGate gate) {
  var text = data.length > hutatsuMarkdownMaxChars
      ? data.substring(0, hutatsuMarkdownMaxChars)
      : data;
  // Script/style bodies go first. Links/images are processed before
  // autolinks and tag stripping, because an angle-wrapped destination
  // (`[x](<https://...>)`) otherwise looks like an autolink or a tag
  // and gets mangled instead of gate-checked.
  text = text.replaceAll(_scriptOrStyle, '');
  // Reference definitions can hide a destination far from its label;
  // drop the definitions and demote reference links to labels.
  text = text.replaceAll(_referenceDefinition, '');
  text = text.replaceAllMapped(_referenceLink, (m) => m[1]!);
  text = text.replaceAllMapped(_image, (m) {
    final alt = m[1]!.trim();
    final dest = m[2] ?? m[3]!;
    final uri = Uri.tryParse(dest);
    if (gate.imagesAllowed && hutatsuMarkdownUriAllowed(uri)) {
      return '![${m[1]}]($dest)';
    }
    return alt.isEmpty ? '' : alt;
  });
  text = text.replaceAllMapped(_link, (m) {
    final dest = m[2] ?? m[3]!;
    final uri = Uri.tryParse(dest);
    if (gate.linksAllowed && hutatsuMarkdownUriAllowed(uri)) {
      return '[${m[1]}]($dest)';
    }
    return m[1]!;
  });
  // Standalone https autolinks become normal links for profiles that
  // may navigate, plain text (code-spanned below) for those that may
  // not. Raw HTML tags never reach the parser.
  text = text.replaceAllMapped(
    _autolink,
    (m) => gate.linksAllowed ? '[${m[1]}](${m[1]})' : m[1]!,
  );
  text = text.replaceAll(_htmlTag, '');
  if (!gate.linksAllowed) {
    // The GitHub extension set autolinks bare URLs; code-span them so
    // Kids/incognito text shows the address without a tappable link.
    text = text.replaceAllMapped(_bareUrl, (m) => '`${m[0]}`');
  }
  return text;
}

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

    // Script/style bodies never survive, then HTML comments, then
    // raw HTML tags (inner text of ordinary tags survives).
    text = text.replaceAll(
      RegExp(r'<(script|style)\b[^>]*>.*?</\1\s*>',
          caseSensitive: false),
      '',
    );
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

/// The only markdown renderer Hutatsu uses (one seam, one dependency).
///
/// Two caller shapes share this widget and the same fail-closed
/// [HutatsuMarkdownGate]:
///
/// - [source]: first-party app text (release notes). Sanitised by
///   [HutatsuMarkdownSanitizer] — images collapse to alt text and are
///   never fetched, only `https` links survive — and rendered with the
///   app type/colour scale unless [styleSheet] overrides it.
/// - [data]: profile/session-bound untrusted markdown. Sanitised by
///   [sanitizeHutatsuMarkdown] for the gate: Kids/incognito get plain
///   labels/alt text and code-spanned bare URLs, a loaded adult
///   profile may keep https links and images.
///
/// Either way a blocked gate renders only the placeholder (the source
/// is never parsed), and the tap callback ([onTapHttpsLink], alias
/// [onLinkTap]) only ever receives gate-approved https URIs,
/// re-validated at tap time.
class HutatsuMarkdown extends StatelessWidget {
  const HutatsuMarkdown({
    super.key,
    this.source,
    this.data,
    required this.gate,
    this.onTapHttpsLink,
    this.onLinkTap,
    this.styleSheet,
    this.selectable = false,
  }) : assert(
          source != null || data != null,
          'HutatsuMarkdown needs source (first-party) or data (gated)',
        );

  /// First-party markdown; never fetches images. See class doc.
  final String? source;

  /// Profile/session-bound untrusted markdown. See class doc.
  final String? data;

  final HutatsuMarkdownGate gate;
  final ValueChanged<Uri>? onTapHttpsLink;

  /// Alias of [onTapHttpsLink] for gated-[data] callers.
  final void Function(Uri uri)? onLinkTap;
  final MarkdownStyleSheet? styleSheet;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    if (gate.contentBlocked) {
      return Semantics(
        label: 'Content hidden',
        child: const Text('Content hidden'),
      );
    }
    final firstParty = source != null;
    final text = source ?? data!;
    // First-party text for a profile that may navigate keeps the
    // never-fetch sanitiser; every other combination goes through the
    // gate-aware sanitiser so Kids/incognito links/images demote.
    final sanitised = (firstParty && gate.linksAllowed)
        ? HutatsuMarkdownSanitizer.sanitize(text)
        : sanitizeHutatsuMarkdown(text, gate);
    final onTap = onTapHttpsLink ?? onLinkTap;
    final base = AppText.body.copyWith(
      color: AppColors.textSecondary,
      height: 1.4,
    );
    final heading = base.copyWith(
      color: Colors.white,
      fontWeight: FontWeight.w700,
    );
    final appSheet = MarkdownStyleSheet(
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
      a: onTap == null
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
    );
    return MarkdownBody(
      data: sanitised,
      selectable: selectable,
      styleSheet: styleSheet ?? (firstParty ? appSheet : null),
      onTapLink: (text, href, title) {
        // Re-checked at tap time even though the sanitiser already ran:
        // a bare autolinked URL in prose must not become a way out.
        if (onTap == null || !gate.linksAllowed) return;
        if (!HutatsuMarkdownSanitizer.isSafeHttpsUrl(href)) return;
        onTap(Uri.parse(href!.trim()));
      },
      imageBuilder: (uri, title, alt) {
        // First-party source never fetches; gated data loads only
        // gate-approved https images, everything else is alt text.
        if (firstParty ||
            !gate.imagesAllowed ||
            !hutatsuMarkdownUriAllowed(uri)) {
          final label = (alt ?? '').trim();
          if (label.isEmpty) return const SizedBox.shrink();
          return firstParty ? Text(label, style: base) : Text(label);
        }
        return Image.network(
          uri.toString(),
          semanticLabel: alt,
          errorBuilder: (context, error, stackTrace) =>
              const SizedBox.shrink(),
        );
      },
    );
  }
}
