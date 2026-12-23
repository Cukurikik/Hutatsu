import '../identity/profile_scope.dart'
    show stripUnsafeProfileChars;

/// Pure display-label sanitizer for source transparency, extracted
/// from playback/source_transparency.dart into privacy so metadata
/// merging can sanitize labels without importing the playback
/// module (which imports metadata back). Playback re-exports this
/// file, so existing importers are unchanged.

/// Zero-width / format characters (ZWSP, ZWNJ, ZWJ, word
/// joiner, soft hyphen, invisible operators, deprecated format
/// controls). They render as nothing, so `example.\u200Bcom`
/// reads as a host while dodging every textual check; strip
/// them before checking and from the returned label.
final RegExp transparencyFormatChars = RegExp(
  '[\u00AD\u180E\u200B-\u200F\u202A-\u202E\u2060-\u206F\uFEFF]',
);

/// Strip control/bidi characters, collapse whitespace and cap the
/// length. Null when nothing displayable remains, or when the
/// value looks like a URL / carries a query string — a source
/// name, quality or language never legitimately does, and a
/// signed URL must never reach the UI through one of these.
String? sanitizeTransparencyLabel(String? raw, {int maxLength = 80}) {
  if (raw == null) return null;
  var s = stripUnsafeProfileChars(raw)
      .replaceAll(transparencyFormatChars, '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (s.isEmpty || s.length > maxLength) return null;
  final lower = s.toLowerCase();
  if (lower.contains('://') ||
      s.contains('?') ||
      s.contains('=') ||
      s.contains('&') ||
      s.contains('#') ||
      s.contains('@') ||
      s.contains(':') ||
      s.contains('\\') ||
      // Fullwidth / modifier spellings of the same query,
      // userinfo and separator punctuation (example\uFF1A8080,
      // user\uFF20host, a\uFF1Ftoken) are the credential shape
      // in a unicode costume; a display label never needs them.
      RegExp('[\uFF03\uFF05\uFF06\uFF1A\uFF1D\uFF1F\uFF20\uA789\u2236]')
          .hasMatch(s)) {
    return null;
  }
  // Credential vocabulary, plain or leet-spelled (passw0rd,
  // s3cret, t0ken, c00kie): a source/quality/language label
  // never legitimately carries one, and a leaked addon or
  // debrid credential must not reach the UI or storage through
  // a label. Leet folding only feeds this check; the returned
  // label is never rewritten.
  final folded = lower
      .replaceAll('0', 'o')
      .replaceAll('1', 'i')
      .replaceAll('3', 'e')
      .replaceAll('4', 'a')
      .replaceAll('5', 's')
      .replaceAll('7', 't')
      .replaceAll('\$', 's');
  // Spacing/punctuation between the letters is the same
  // credential word loosened ("pass word", "t o k e n",
  // "auth-key", "api.key" without the dot check): compact the
  // folded label to alphanumerics and check that, so no
  // separator spelling dodges the vocabulary.
  final compact = folded.replaceAll(RegExp(r'[^a-z0-9]'), '');
  for (final word in const [
    'token',
    'signature',
    'authorization',
    'password',
    'passwd',
    'passphrase',
    'secret',
    'credential',
    'bearer',
    'cookie',
    'apikey',
    'authkey',
    'privatekey',
    'sessionid',
    'clientid',
  ]) {
    if (compact.contains(word)) return null;
  }
  // Bare credential abbreviations as whole tokens (pwd/otp),
  // plain or letter-spaced ("p w d"); substrings would refuse
  // innocent names containing them.
  for (final token in folded.split(RegExp(r'[^a-z0-9]+'))) {
    if (token == 'pwd' || token == 'otp') return null;
  }
  if (RegExp(r'\bp[\s\-_.]*w[\s\-_.]*d\b').hasMatch(folded) ||
      RegExp(r'\bo[\s\-_.]*t[\s\-_.]*p\b').hasMatch(folded)) {
    return null;
  }
  // Defanged hosts/URLs are hosts/URLs: hxxp(s), bracketed or
  // parenthesised dots and slashes (example[.]com,
  // example(dot)com, example[/]watch), and the spelled-out
  // "example dot museum" form.
  if (RegExp(r'hxxps?').hasMatch(lower) ||
      RegExp(r'[\[({]\s*(\.|dot|/)\s*[\])}]', caseSensitive: false)
          .hasMatch(s) ||
      RegExp(
        r'\b[A-Za-z0-9-]+\s+dot\s+[A-Za-z]{2,}\b',
        caseSensitive: false,
      ).hasMatch(s)) {
    return null;
  }
  // Percent-encoded payloads (%3A%2F%2F… is a URL in a trench
  // coat) never belong in a display label.
  if (RegExp(r'%[0-9A-Fa-f]{2}').hasMatch(s)) return null;
  // Homoglyph dots/slashes (cdn․example․net, example．com／a9f3)
  // are a host/path wearing a unicode costume; a display label
  // never needs them, so refuse outright rather than normalize.
  if (RegExp(
    '[\u2024\uFE52\uFF0E\u3002\uFF61\u2044\uFF0F\u2215\u29F8\uFF3C\u29F5]',
  ).hasMatch(s)) {
    return null;
  }
  // An IP literal is a host, with or without a path/port tail,
  // and with the dots loosened by spaces (192 . 168 . 1 . 1).
  // The hex (0x7f000001) and bare-integer (2130706433)
  // spellings of an IPv4 address are hosts too.
  if (RegExp(r'\b\d{1,3}(\s*\.\s*\d{1,3}){3}\b').hasMatch(s)) return null;
  // Short IPv4 spellings are hosts too: three numeric groups
  // (192.168.1, 127.0.1 — a version number in a display label
  // is refused with them, strictness over cleverness), and
  // two-group forms whose first group is a private/loopback
  // prefix (127.1, 10.1, 192.168, 172.16) or whose packed
  // tail exceeds one octet (127.257). A plain "5.1" / "1.2"
  // version-or-audio label still passes.
  if (RegExp(r'\b\d{1,3}(\s*\.\s*\d{1,3}){2}\b').hasMatch(s)) {
    return null;
  }
  for (final m in RegExp(r'\b(\d{1,3})\s*\.\s*(\d{1,6})\b').allMatches(s)) {
    final a = int.parse(m.group(1)!);
    final b = int.parse(m.group(2)!);
    if (a <= 255 &&
        (b > 255 ||
            a == 127 ||
            a == 10 ||
            (a == 192 && b == 168) ||
            (a == 172 && b >= 16 && b <= 31) ||
            (a == 169 && b == 254))) {
      return null;
    }
  }
  if (RegExp(r'\b0[xX][0-9A-Fa-f]{4,}\b').hasMatch(s)) return null;
  for (final token in s.split(' ')) {
    if (RegExp(r'^\d{8,}$').hasMatch(token)) return null;
  }
  // Domain-shaped token, with or without a path:
  // cdn.example.net, ex.co/a9f3. A dot between letters is the
  // tell; "Mr. Robot" (dot + space) and "5.1" (digits) pass.
  // The spaced spellings "ex .co" / "ex. co" / "example . com"
  // are the same host with the dot loosened; "Dr. Stone"
  // (capitalized word after the dot, no space before it) still
  // passes, while a space on BOTH sides is never an
  // abbreviation, whatever the case after the dot.
  if (RegExp(r'[A-Za-z0-9-]\.[A-Za-z]{2,}').hasMatch(s)) return null;
  // A one-letter or hyphenated TLD is still a domain
  // (example.c, example.c-om, my-host.x-yz); the label before
  // the dot needs two characters so initials (U.S.A) pass.
  if (RegExp(
    r'[A-Za-z0-9-]{2,}\.[A-Za-z]([A-Za-z0-9-]*[A-Za-z0-9])?(\s|/|$)',
  ).hasMatch(s)) {
    return null;
  }
  if (RegExp(r'[A-Za-z0-9]\s+\.[A-Za-z]{2,}').hasMatch(s)) return null;
  if (RegExp(r'[A-Za-z0-9-]\s+\.\s+[A-Za-z]{2,}').hasMatch(s)) {
    return null;
  }
  // Any lowercase TLD length after a loosened dot, not just
  // 2-3: "example. museum" / "example. info" are hosts, while
  // "Dr. Stone" (capitalized) still passes.
  if (RegExp(r'[A-Za-z0-9]\.\s+[a-z]{2,}(\s|/|$)').hasMatch(s)) {
    return null;
  }
  // Underscore-joined host (cdn_example_net, example_com):
  // an underscore segment ending in a known TLD word.
  if (RegExp(
    r'\b[A-Za-z0-9-]+(_[A-Za-z0-9-]+)*_'
    r'(com|net|org|io|co|tv|me|cc|xyz|site|online|info|biz|app|dev|'
    r'cloud|host|live|stream|pro|top|vip|club|fun|icu)\b',
    caseSensitive: false,
  ).hasMatch(s)) {
    return null;
  }
  // Space-joined host words: a known unambiguous TLD word as
  // the last token ("example com"), or any TLD word after a
  // host-ish first word ("www example online"). Legit names
  // ending in an ordinary word ("Anime Online") still pass.
  final words = s.split(' ');
  if (words.length >= 2) {
    const hardTlds = {
      'com', 'net', 'org', 'io', 'xyz', 'info', 'biz', 'icu', 'top', 'vip',
    };
    const softTlds = {
      'co', 'tv', 'me', 'cc', 'site', 'online', 'app', 'dev', 'cloud',
      'host', 'live', 'stream', 'pro', 'club', 'fun',
    };
    const hostHeads = {
      'www', 'cdn', 'api', 'stream', 'embed', 'mirror', 'server', 'host',
    };
    final last = words.last
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9-].*$'), '');
    final first = words.first
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9-].*$'), '');
    final prevOk = RegExp(r'^[A-Za-z0-9-]{2,}$').hasMatch(words[words.length - 2]);
    if (prevOk &&
        (hardTlds.contains(last) ||
            (softTlds.contains(last) && hostHeads.contains(first)))) {
      return null;
    }
  }
  // A homoglyph TLD or label is still a domain: a non-ASCII
  // letter in the segment right after a dot (example.c\u043Em
  // with a Cyrillic o), or right before one (caf\u00E9.com),
  // is refused. "Portugu\u00EAs (Brasil)" has no dot and passes;
  // a spaced abbreviation ("Dr. \u00C9mile") is not contiguous
  // with the dot and passes too.
  if (RegExp(r'[A-Za-z0-9]\.[A-Za-z]*[^\x00-\x7F]').hasMatch(s)) {
    return null;
  }
  if (RegExp(r'[^\x00-\x7F][A-Za-z]*\.[A-Za-z]{2,}').hasMatch(s)) {
    return null;
  }
  // A middle-dot/bullet-joined host (cdn·example·net,
  // cdn\u2022example\u2022net, cdn\u30FBexample\u30FBnet) is
  // domain-shaped too; a spaced "A · B" separator, or the same
  // dot between non-ASCII words, is not.
  if (RegExp(
    '[A-Za-z0-9][\u00B7\u0387\u16EB\u2022\u2027\u2219\u22C5\u30FB\uFF65][A-Za-z0-9]',
  ).hasMatch(s)) {
    return null;
  }
  // Path-shaped value: a slash whose segments look like a path
  // (dotted segment, known media extension, or a long mixed
  // alphanumeric token segment) is a URL fragment, not a name.
  // A plain "A / B" name still passes.
  if (s.contains('/')) {
    for (final seg in s.split('/')) {
      final t = seg.trim();
      if (t.contains('.')) return null;
      // Short path fragments are still paths: watch/abc123,
      // embed/xyz. A path-word segment, or a short mixed
      // alphanumeric token segment (abc123), is a URL fragment,
      // not a name. "A / B" and "720p/1080p" still pass.
      if (RegExp(
        r'^(watch|embed|stream|streaming|play|player|video|episode|ep|hls|dash|manifest|master|index|file|files|download|api|v\d+)$',
        caseSensitive: false,
      ).hasMatch(t)) {
        return null;
      }
      if (t.length >= 4 &&
          RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(t) &&
          RegExp(r'[0-9]').hasMatch(t) &&
          RegExp(r'[A-Za-z]').hasMatch(t) &&
          !RegExp(r'^\d{3,4}p$', caseSensitive: false).hasMatch(t)) {
        return null;
      }
      if (RegExp(
        r'\.(m3u8|mp4|mkv|webm|ts|vtt|srt|ass|json|html?)$',
        caseSensitive: false,
      ).hasMatch(t)) {
        return null;
      }
      if (t.length >= 8 &&
          RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(t) &&
          RegExp(r'[0-9]').hasMatch(t) &&
          RegExp(r'[A-Za-z]').hasMatch(t) &&
          !RegExp(r'^\d{3,4}p$', caseSensitive: false).hasMatch(t)) {
        return null;
      }
    }
  }
  // A single long mixed alphanumeric token is a hash / signed
  // token fragment, not a name or language.
  for (final token in s.split(' ')) {
    if (token.length >= 20 &&
        RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(token) &&
        RegExp(r'[0-9]').hasMatch(token) &&
        RegExp(r'[A-Za-z]').hasMatch(token)) {
      return null;
    }
  }
  return s;
}
