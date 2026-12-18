import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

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

/// Renders untrusted markdown through the sanitising seam.
///
/// [onLinkTap] receives only gate-approved `https` URIs; it is never
/// called for Kids/incognito or for a rejected destination. Callers
/// still decide how a link opens (browser, in-app route, ignore).
class HutatsuMarkdown extends StatelessWidget {
  const HutatsuMarkdown({
    super.key,
    required this.data,
    required this.gate,
    this.onLinkTap,
    this.styleSheet,
    this.selectable = false,
  });

  final String data;
  final HutatsuMarkdownGate gate;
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
    return MarkdownBody(
      data: sanitizeHutatsuMarkdown(data, gate),
      selectable: selectable,
      styleSheet: styleSheet,
      onTapLink: (text, href, title) {
        if (!gate.linksAllowed) return;
        final uri = href == null ? null : Uri.tryParse(href);
        if (!hutatsuMarkdownUriAllowed(uri)) return;
        onLinkTap?.call(uri!);
      },
      imageBuilder: (uri, title, alt) {
        if (!gate.imagesAllowed || !hutatsuMarkdownUriAllowed(uri)) {
          final label = (alt ?? '').trim();
          return label.isEmpty ? const SizedBox.shrink() : Text(label);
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
