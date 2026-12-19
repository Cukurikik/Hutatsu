import 'share_inbox.dart';

/// Android share target (`ACTION_SEND`, `text/plain` only).
///
/// The manifest claims exactly one inbound share shape — plain
/// text — and MainActivity forwards only `EXTRA_TEXT` /
/// `EXTRA_SUBJECT` plus two refusal flags over the
/// `hutatsu/share_target` channel. It never reads `EXTRA_STREAM`
/// (a file/URI grant is refused whole, not opened), never logs
/// the payload, and caps what crosses the channel. Everything
/// here re-validates anyway: native caps are not trusted, the
/// same rule the iOS Share Extension inbox follows.
///
/// Classification reuses [classifyShareItem] and its [ShareGate]
/// so Android and iOS cannot drift apart on Kids / incognito /
/// identity / opt-out:
/// * A Hutatsu title link (`hutatsu://open?…` or the site
///   `/open/` URL) opens Detail through the existing gate.
/// * Any other plain http/https URL is saved canonical-only
///   (never fetched), exactly like an iOS "save" item.
/// * Plain text becomes a sanitized search query — the one
///   action incognito may still do, because nothing persists.
/// Kids and opt-out discard everything; an unloaded identity is
/// handled by the caller parking the payload in memory until
/// identity lands, never by guessing a profile.
///
/// Android gives no search/save choice in the share sheet, so
/// the shape of the payload decides: a URL in the text wins over
/// the surrounding words (the browser-share shape: title, blank
/// line, URL), and `EXTRA_SUBJECT` is only used when there is
/// no text at all — a subject is usually a page title and must
/// not be searched or saved as if the user typed it.
class AndroidSharePayload {
  const AndroidSharePayload({this.text, this.subject});

  final String? text;
  final String? subject;

  /// Raw caps at the channel boundary. The tighter semantic
  /// caps (URL 2048, search text 500) live in [ShareInboxItem]
  /// and are re-applied during classification.
  static const int maxRawTextLength = 8192;
  static const int maxSubjectLength = 500;

  String get combined {
    final t = text?.trim() ?? '';
    return t.isNotEmpty ? t : (subject?.trim() ?? '');
  }
}

/// Parses one raw channel payload, or null when it must be
/// refused whole: not a map, a mime type other than
/// `text/plain` (parameters such as a charset are tolerated,
/// `text/html` and friends are not), a stream/file extra was
/// attached, native flagged it oversize, a field has the wrong
/// type, a cap is exceeded, or there is nothing to act on.
/// Refusal is total — a payload with a stream attached is not
/// partially honoured for its text, because the sender's intent
/// was the file.
AndroidSharePayload? parseAndroidSharePayload(Object? raw) {
  if (raw is! Map) return null;
  final mime = raw['mime'];
  if (mime is! String) return null;
  final baseMime = mime.split(';').first.trim().toLowerCase();
  if (baseMime != 'text/plain') return null;
  // Refusal flags must be explicit booleans when present; a
  // truthy non-bool is malformed, not "probably fine".
  for (final flag in const ['hasStream', 'oversize']) {
    final value = raw[flag];
    if (value != null && value is! bool) return null;
    if (value == true) return null;
  }
  final text = raw['text'];
  final subject = raw['subject'];
  if (text != null && text is! String) return null;
  if (subject != null && subject is! String) return null;
  final textValue = text as String?;
  final subjectValue = subject as String?;
  if ((textValue?.length ?? 0) > AndroidSharePayload.maxRawTextLength) {
    return null;
  }
  if ((subjectValue?.length ?? 0) > AndroidSharePayload.maxSubjectLength) {
    return null;
  }
  if ((textValue?.contains('\u0000') ?? false) ||
      (subjectValue?.contains('\u0000') ?? false)) {
    return null;
  }
  final payload = AndroidSharePayload(text: textValue, subject: subjectValue);
  if (payload.combined.isEmpty) return null;
  return payload;
}

/// Schemes that must never be reinterpreted as a search query
/// or a saved link, wherever they appear in the shared text.
/// (`content:`/`file:` are file grants by another name.)
final RegExp _blockedScheme = RegExp(
  r'(?:^|[\s<("\x27])'
  r'(?:javascript|data|file|content|intent|blob|vbscript|ftp|'
  r'market|tel|sms|mailto|about|chrome):',
  caseSensitive: false,
);

final RegExp _urlInText = RegExp(
  r'''(?:https?://|hutatsu://)[^\s<>"']+''',
  caseSensitive: false,
);

/// Bidi overrides / zero-width characters: display-spoofing in
/// a search field or a saved title, stripped before use.
final RegExp _invisible = RegExp(
  '[\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]',
);

String _trimUrlTail(String url) {
  var out = url;
  while (out.isNotEmpty && '.,;:!?'.contains(out[out.length - 1])) {
    out = out.substring(0, out.length - 1);
  }
  // Drop a closing bracket only when it has no opener inside
  // the URL (the "(see https://…)" shape); a balanced pair is
  // part of the path.
  for (final pair in const [('(', ')'), ('[', ']'), ('{', '}')]) {
    while (out.endsWith(pair.$2) &&
        pair.$2.allMatches(out).length > pair.$1.allMatches(out).length) {
      out = out.substring(0, out.length - 1);
    }
  }
  return out;
}

/// True for hosts that name this device or a private network.
/// A saved link is never fetched by Hutatsu, but it is shown,
/// copied and tapped later; a share that points at loopback or
/// a LAN address is refused rather than persisted as if it were
/// a public page. A dotless host is a local name by definition.
bool isLocalOrPrivateShareHost(String host) {
  final h = host.toLowerCase();
  if (h.isEmpty || h.contains('_')) return true;
  if (h == 'localhost' ||
      h.endsWith('.localhost') ||
      h.endsWith('.local') ||
      h.endsWith('.internal') ||
      h.endsWith('.home.arpa')) {
    return true;
  }
  if (h.contains(':')) {
    // IPv6 literal (Uri.host strips the brackets).
    return h == '::' ||
        h == '::1' ||
        h.startsWith('fe8') ||
        h.startsWith('fe9') ||
        h.startsWith('fea') ||
        h.startsWith('feb') ||
        h.startsWith('fc') ||
        h.startsWith('fd');
  }
  final parts = h.split('.');
  // Numeric-looking hosts are IP attempts, including the
  // octal/hex spellings browsers still honour (0177.0.0.1 and
  // 0x7f.0.0.1 are both loopback there). Only canonical
  // dotted decimal may pass to the range check below; every
  // other numeric form is refused rather than reinterpreted.
  final numericPart = RegExp(r'^(0x[0-9a-f]+|[0-9]+)$');
  if (parts.length == 4 && parts.every(numericPart.hasMatch)) {
    final canonical = parts.every(
      (p) => p == '0' || (!p.startsWith('0') && int.tryParse(p) != null),
    );
    if (!canonical) return true;
    final a = int.parse(parts[0]);
    final b = int.parse(parts[1]);
    if (parts.any((p) => int.parse(p) > 255)) return true;
    return a == 0 ||
        a == 10 ||
        a == 127 ||
        (a == 100 && b >= 64 && b <= 127) ||
        (a == 169 && b == 254) ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168) ||
        (a == 198 && (b == 18 || b == 19)) ||
        a >= 240;
  }
  return !h.contains('.');
}

/// Classifies one validated Android share under [gate]. Pure:
/// navigation and persistence happen in the caller, fetching
/// never happens, and nothing here logs the payload.
ShareDecision classifyAndroidShare(
  AndroidSharePayload payload,
  ShareGate gate,
) {
  final combined = payload.combined;
  if (_blockedScheme.hasMatch(combined)) return const ShareDiscard();

  final urlMatch = _urlInText.firstMatch(combined);
  if (urlMatch != null) {
    final candidate = _trimUrlTail(urlMatch.group(0)!);
    // An oversize URL is refused, never truncated: a truncated
    // URL is a different page than the one that was shared.
    if (candidate.length > ShareInboxItem.maxUrlLength) {
      return const ShareDiscard();
    }
    final uri = Uri.tryParse(candidate);
    if (uri == null) return const ShareDiscard();
    if (uri.scheme == 'hutatsu') {
      // Only the title link may arrive by share. Pair/room/
      // search/continue hosts keep their own entry points; a
      // pairing code smuggled through the share sheet must not
      // auto-pair anything.
      if (uri.host != 'open' || uri.userInfo.isNotEmpty || uri.hasPort) {
        return const ShareDiscard();
      }
    } else {
      // http/https (the regex admits nothing else). Embedded
      // credentials are refused whole rather than stripped and
      // saved: the sender shared a secret-bearing URL, and the
      // honest answer is to keep none of it.
      if (uri.userInfo.isNotEmpty || isLocalOrPrivateShareHost(uri.host)) {
        return const ShareDiscard();
      }
    }
    return classifyShareItem(
      ShareInboxItem(
        id: 'android-share',
        value: candidate,
        action: ShareAction.save,
        createdAtMs: 0,
      ),
      gate,
    );
  }

  // Plain text: search, sanitized downstream. Only the head is
  // used — a long shared article still searches its opening
  // words instead of being refused for length alone.
  final text = combined.replaceAll(_invisible, '');
  final head = text.length <= ShareInboxItem.maxTextLength
      ? text
      : text.substring(0, ShareInboxItem.maxTextLength);
  return classifyShareItem(
    ShareInboxItem(
      id: 'android-share',
      value: head,
      action: ShareAction.search,
      createdAtMs: 0,
    ),
    gate,
  );
}
