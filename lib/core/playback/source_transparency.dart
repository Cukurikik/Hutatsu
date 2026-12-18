/// Detail source transparency: what each source reports for one
/// episode — availability, quality and subtitle languages — plus
/// the last source that returned playable links for the title.
///
/// Fail-closed by construction, following the plugin/Echo gate
/// pattern: an unloaded identity, a Kids profile, the isolated
/// guest bucket, incognito, or an adult title without the 18+
/// source toggle all mean NO probe and NO rows. NSFW sources are
/// filtered out of the candidate list itself, so they are never
/// probed and never named while the toggle is off.
///
/// Probing is rate-limited here, not by callers: results are
/// cached per profile/title/episode for [SourceProbeGate.ttl],
/// one check per key runs at a time (single-flight), at most
/// [SourceProbeGate.maxConcurrent] checks run app-wide, failures
/// back off exponentially, and a 429 cools the offending source
/// down for at least [SourceProbeGate.rateLimitCooldown]
/// (longer when the server sent Retry-After).
///
/// Nothing secret is ever kept: rows hold a source id, a display
/// name, sanitized quality/subtitle labels and timestamps. Stream
/// URLs, headers and provider labels never enter a row, the cache
/// or the persisted last-successful record, and the title key is
/// a hash, so a signed show URL cannot leak into storage either.
/// Unknown stays unknown: a quality or subtitle list that was
/// never resolved is null, never an invented label.
library;

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:hive/hive.dart';

import '../hive/hive_key.dart';
import '../hive/safe_box.dart';
import '../models/video_source.dart';
import '../profiles/profile_scope.dart';
import '../time/clock.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// One source's reported state for the episode being shown.
enum SourceTransparencyHealth {
  /// Never checked (or the check never reached it).
  unknown,

  /// A check is asking it right now.
  checking,

  /// It lists the episode and returned playable links.
  available,

  /// It answered a search/probe recently; episode not confirmed.
  responding,

  /// It answered, but slowly.
  slow,

  /// It does not list the episode, or returned no playable links.
  unavailable,

  /// Not asked: blocked/unhealthy/over budget, by design.
  skipped,

  /// It rate-limited us; cooling down, not being probed.
  rateLimited,
}

/// Why the whole section is refused. Null means allowed.
enum SourceTransparencyBlock {
  unknownContext,
  kids,
  guest,
  incognito,
  adultTitle,
}

/// The privacy context a check runs under, captured live at the
/// moment of the check and re-read before anything is shown or
/// recorded. [identityKey] binds a result to one viewer
/// (owner + data profile); a change mid-check discards it.
class SourceTransparencyContext {
  const SourceTransparencyContext({
    required this.identityLoaded,
    required this.isKids,
    required this.isGuest,
    required this.isIncognito,
    required this.adultToggle18,
    required this.titleAdult,
    required this.profileId,
    required this.identityKey,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool isGuest;
  final bool isIncognito;

  /// The explicit 18+ source toggle.
  final bool adultToggle18;

  /// The title itself is adult-marked (flag or adult genre).
  final bool titleAdult;

  /// Data profile the result belongs to; null when unknown.
  final ProfileId? profileId;

  /// Owner + data profile, for change detection. Never persisted.
  final String identityKey;

  SourceTransparencyBlock? get block {
    if (!identityLoaded || profileId == null || identityKey.isEmpty) {
      return SourceTransparencyBlock.unknownContext;
    }
    if (isKids) return SourceTransparencyBlock.kids;
    if (isGuest || profileId == kGuestProfileId) {
      return SourceTransparencyBlock.guest;
    }
    if (isIncognito) return SourceTransparencyBlock.incognito;
    if (titleAdult && !adultToggle18) {
      return SourceTransparencyBlock.adultTitle;
    }
    return null;
  }

  bool get allowed => block == null;

  SourceTransparencyContext copyWith({bool? titleAdult}) =>
      SourceTransparencyContext(
        identityLoaded: identityLoaded,
        isKids: isKids,
        isGuest: isGuest,
        isIncognito: isIncognito,
        adultToggle18: adultToggle18,
        titleAdult: titleAdult ?? this.titleAdult,
        profileId: profileId,
        identityKey: identityKey,
      );
}

/// Zero-width / format characters (ZWSP, ZWNJ, ZWJ, word
/// joiner, soft hyphen, invisible operators, deprecated format
/// controls). They render as nothing, so `example.\u200Bcom`
/// reads as a host while dodging every textual check; strip
/// them before checking and from the returned label.
final RegExp _formatChars = RegExp(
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
      .replaceAll(_formatChars, '')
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

final RegExp _qualityChars = RegExp(r'^[A-Za-z0-9 .+\-/()]+$');
final RegExp _qualityToken = RegExp(
  r'(\d{3,4}\s?p|4k|8k|uhd|fhd|hd|sd|cam|web-?dl|bluray|hdtv)',
  caseSensitive: false,
);

/// A provider-reported quality, or null when it is missing or not
/// recognizably a quality. Never invents a resolution. The same
/// strict label rules apply, so a quality smuggling a host/path
/// ("1080p ex.co/a9f3") is refused here and therefore never
/// persisted either — record/read route through this too.
String? sanitizeQualityLabel(String? raw) {
  final s = sanitizeTransparencyLabel(raw, maxLength: 24);
  if (s == null || !_qualityChars.hasMatch(s)) return null;
  if (!_qualityToken.hasMatch(s)) return null;
  // A slash is only a quality separator ("720p/1080p"): every
  // side must itself carry a quality token.
  if (s.contains('/')) {
    for (final part in s.split('/')) {
      if (!_qualityToken.hasMatch(part.trim())) return null;
    }
  }
  // Every word must BE quality vocabulary, not a stray
  // host/token fragment riding along: "1080p abc123",
  // "1080p example-com" and "1080p cdn1" are refused, while
  // "2160p Dolby Vision" / "1080p WEB-DL" / "4K HDR" pass.
  // Alphanumeric and hyphenated words get no free pass.
  for (final word in s.split(RegExp(r'[ /]+'))) {
    final w = word.replaceAll(RegExp(r'[()+]'), '');
    if (w.isEmpty) continue;
    if (!RegExp(
      r'^(\d{3,4}p\d{0,3}|\d{3,4}|4k|8k|uhd|fhd|hd|sd|cam|hdr10|hdr|hlg|sdr|dv|dolby|vision|atmos|hevc|avc|x264|x265|h264|h265|remux|proper|repack|internal|limited|extended|uncut|web|dl|web-dl|webrip|bluray|blu-ray|hdtv|dvdrip|bdrip|brrip|hdrip|dts|aac|ac3|eac3|flac|opus|10bit|8bit|imax|multi|dual|audio|sub|subs|hardsub|softsub)$',
      caseSensitive: false,
    ).hasMatch(w)) {
      return null;
    }
  }
  return s;
}

int _qualityRank(String q) {
  final m = RegExp(r'(\d{3,4})\s?p', caseSensitive: false).firstMatch(q);
  if (m != null) return int.parse(m.group(1)!);
  final lower = q.toLowerCase();
  if (lower.contains('8k')) return 4320;
  if (lower.contains('4k') || lower.contains('uhd')) return 2160;
  if (lower.contains('fhd')) return 1080;
  if (lower.contains('hd')) return 720;
  if (lower.contains('sd')) return 480;
  return 0;
}

/// Distinct reported qualities, best first. Empty when the
/// provider reported none — the caller shows "unknown", because
/// links existing says nothing about their resolution.
List<String> summarizeQualities(List<VideoSource> streams) {
  final seen = <String, String>{};
  for (final s in streams) {
    final q = sanitizeQualityLabel(s.quality);
    if (q != null) seen.putIfAbsent(q.toLowerCase(), () => q);
  }
  final out = seen.values.toList()
    ..sort((a, b) {
      final byRank = _qualityRank(b).compareTo(_qualityRank(a));
      return byRank != 0 ? byRank : a.compareTo(b);
    });
  return List.unmodifiable(out.take(8));
}

/// Distinct subtitle languages across [streams], in first-seen
/// order. Empty means none were reported with the links.
List<String> summarizeSubtitleLanguages(List<VideoSource> streams) {
  final seen = <String, String>{};
  for (final s in streams) {
    for (final sub in s.subtitles) {
      final lang = sanitizeTransparencyLabel(
        sub.label ?? sub.lang,
        maxLength: 40,
      );
      if (lang != null) seen.putIfAbsent(lang.toLowerCase(), () => lang);
    }
  }
  return List.unmodifiable(seen.values.take(12));
}

/// One row of the transparency list. [qualities] and
/// [subtitleLanguages] are null while unknown; an empty list is
/// a checked answer ("none reported"), which is different.
class SourceTransparencyRow {
  const SourceTransparencyRow({
    required this.sourceId,
    required this.name,
    this.health = SourceTransparencyHealth.unknown,
    this.qualities,
    this.subtitleLanguages,
    this.checkedAt,
    this.isLastSuccessful = false,
  });

  final EntityId sourceId;
  final String name;
  final SourceTransparencyHealth health;
  final List<String>? qualities;
  final List<String>? subtitleLanguages;
  final DateTime? checkedAt;
  final bool isLastSuccessful;

  // Clear flags so a verdict can CLEAR stale quality/subtitles
  // (null in copyWith means "keep", as usual).
  SourceTransparencyRow copyWith({
    SourceTransparencyHealth? health,
    List<String>? qualities,
    List<String>? subtitleLanguages,
    DateTime? checkedAt,
    bool? isLastSuccessful,
    bool clearQualities = false,
    bool clearSubtitleLanguages = false,
  }) => SourceTransparencyRow(
    sourceId: sourceId,
    name: name,
    health: health ?? this.health,
    qualities: clearQualities ? null : (qualities ?? this.qualities),
    subtitleLanguages: clearSubtitleLanguages
        ? null
        : (subtitleLanguages ?? this.subtitleLanguages),
    checkedAt: checkedAt ?? this.checkedAt,
    isLastSuccessful: isLastSuccessful ?? this.isLastSuccessful,
  );
}

/// A finished (or partial) check, as cached.
class SourceTransparencySnapshot {
  const SourceTransparencySnapshot({
    required this.rows,
    required this.checkedAt,
    required this.complete,
  });

  final List<SourceTransparencyRow> rows;
  final DateTime checkedAt;

  /// True when every visible candidate was asked. An auto-check
  /// of just the current source is partial, and the check button
  /// always re-runs past it.
  final bool complete;
}

/// The last source that returned playable links for a title.
/// Name/id, quality and time only — never a stream URL.
class LastSuccessfulSource {
  const LastSuccessfulSource({
    required this.sourceId,
    required this.name,
    this.quality,
    this.at,
  });

  final EntityId sourceId;
  final String name;
  final String? quality;

  /// Null when only the source is remembered (legacy winner
  /// record without a usable timestamp).
  final DateTime? at;
}

/// Hash key for one title under one source. Hashing always —
/// not only when long — keeps a signed show URL out of storage
/// keys and cache keys alike.
String sourceTransparencyTitleKey(SourceId sourceId, ShowUrl showUrl) =>
    sha256.convert(utf8.encode('$sourceId::$showUrl')).toString();

/// Hash binding a cache/store key to ONE owner + data profile.
/// Profile ids alone collide across accounts (every account has
/// a `default`), so keying by profileId let account B read
/// account A's cached rows and last-successful record. The
/// identity key itself is never persisted — only this hash.
String sourceTransparencyIdentityHash(
  String identityKey,
  ProfileId profileId,
) => sha256.convert(utf8.encode('$identityKey|$profileId')).toString();

/// Hash of the visible candidate id set, in order. Part of the
/// check cache key: when candidates or their NSFW flags change
/// (install, uninstall, flag learned late, toggle), the key
/// changes with them, so a snapshot cached for the old set can
/// never suppress the auto-check — or resurrect rows — for the
/// new one. Hashed because an id can be host-shaped.
String sourceTransparencyCandidatesHash(List<EntityId> ids) =>
    sha256.convert(utf8.encode(ids.join('|'))).toString();

/// Whether [id] may be persisted as a source id. An id is an
/// identifier (cs:Name, ani:123, hayase:tag/ext), never a host
/// or path: cdn.example.net/path, example.com and a bare IP are
/// refused, in record() and read() alike, so a smuggled or
/// corrupt record cannot name a host back to the UI.
bool _isStorableSourceId(String id) {
  if (id.isEmpty || id.length > 200) return false;
  if (id.contains(RegExp(r'[\s?&=#@\\]')) || id.contains('://')) {
    return false;
  }
  // An id is stored verbatim, so it cannot be cleaned the way
  // a label is: a zero-width/format character anywhere in it
  // (cs:example.\u200Bcom) refuses the whole id.
  if (_formatChars.hasMatch(id)) return false;
  // One ecosystem prefix (cs:, ani:, …) may precede the id
  // proper; what follows must itself sanitize as a label, which
  // refuses domain/path/IP shapes. A second colon does not
  // sanitize, so it is refused too.
  final rest = id.contains(':') ? id.substring(id.indexOf(':') + 1) : id;
  if (rest.isEmpty) return false;
  return sanitizeTransparencyLabel(rest, maxLength: 200) != null;
}

/// Per-owner+profile persistence for [LastSuccessfulSource].
/// Records written by the old profile-only key are deliberately
/// NOT read back: their owner cannot be proven, so they stay
/// orphaned rather than leak across accounts.
class LastSuccessfulSourceStore {
  LastSuccessfulSourceStore({Clock? clock})
    : _clock = clock ?? const SystemClock();

  final Clock _clock;

  static const String boxName = 'detail_source_transparency';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  Box? get _box => Hive.isBoxOpen(boxName) ? Hive.box(boxName) : null;

  String _key(String identityKey, ProfileId profileId, String titleKey) =>
      hiveKey(
        'last2::${sourceTransparencyIdentityHash(identityKey, profileId)}'
        '::$titleKey',
      );

  LastSuccessfulSource? read(
    String identityKey,
    ProfileId profileId,
    String titleKey,
  ) {
    if (profileId == kGuestProfileId || identityKey.isEmpty) return null;
    final raw = _box?.get(_key(identityKey, profileId, titleKey));
    if (raw is! Map) return null;
    final Map<String, dynamic> m;
    try {
      m = Map<String, dynamic>.from(raw);
    } catch (_) {
      return null; // corrupt record: unknown, never a crash
    }
    final id = m['sourceId'];
    final nameRaw = m['name'];
    final name = sanitizeTransparencyLabel(
      nameRaw is String ? nameRaw : null,
    );
    if (id is! String || !_isStorableSourceId(id) || name == null) {
      return null;
    }
    final atRaw = m['atMs'];
    // A non-finite or out-of-DateTime-range timestamp is a
    // corrupt record: read back null, never throw converting it.
    if (atRaw != null &&
        (atRaw is! num ||
            !atRaw.isFinite ||
            atRaw.abs() > 8640000000000000)) {
      return null;
    }
    final atMs = atRaw is num ? atRaw.toInt() : null;
    final at = atMs == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(atMs);
    // A timestamp far in the future is corrupt, not evidence.
    if (at != null &&
        at.isAfter(_clock.now().add(const Duration(days: 1)))) {
      return null;
    }
    return LastSuccessfulSource(
      sourceId: EntityId(id),
      name: name,
      quality: sanitizeQualityLabel(
        m['quality'] is String ? m['quality'] as String : null,
      ),
      at: at,
    );
  }

  /// Record a success. Refuses the guest bucket and anything
  /// that does not sanitize — the record can only ever hold
  /// id, name, quality and time.
  Future<void> record(
    String identityKey,
    ProfileId profileId,
    String titleKey,
    LastSuccessfulSource value,
  ) async {
    final box = _box;
    if (box == null || profileId == kGuestProfileId || identityKey.isEmpty) {
      return;
    }
    final name = sanitizeTransparencyLabel(value.name);
    // Bound + refuse host/path-shaped ids (same rule read()
    // applies): an id is an identifier, never a stream URL.
    if (name == null || !_isStorableSourceId(value.sourceId)) {
      return;
    }
    await box.put(_key(identityKey, profileId, titleKey), {
      'sourceId': value.sourceId,
      'name': name,
      'quality': sanitizeQualityLabel(value.quality),
      'atMs': (value.at ?? _clock.now()).millisecondsSinceEpoch,
    });
  }
}

/// Retry-After carried by [error], when it is a rate limit at
/// all. Null means "not a rate limit we can recognize".
/// Recognizes the app's own `rate_limited:<seconds>` spelling,
/// a bare 429 status in a provider/Dio error string, and a
/// `retry-after: <seconds>` fragment when one is present.
Duration? sourceProbeRateLimitRetryAfter(Object error) {
  final text = error.toString();
  Duration capped(String digits) {
    // A digit run past int64 must not throw: anything that big
    // is simply "cool down for the maximum".
    final seconds = digits.length > 9 ? null : int.tryParse(digits);
    if (seconds == null) return SourceProbeGate.maxRateLimitCooldown;
    final d = Duration(seconds: seconds);
    return d > SourceProbeGate.maxRateLimitCooldown
        ? SourceProbeGate.maxRateLimitCooldown
        : d;
  }

  final own = RegExp(r'rate_limited:(\d+)').firstMatch(text);
  if (own != null) return capped(own.group(1)!);
  final lower = text.toLowerCase();
  final retry = RegExp(
    r'retry[- ]after[:=]?\s*(\d+)',
    caseSensitive: false,
  ).firstMatch(text);
  // A bare "429" anywhere (episode 429, id 429, 429p, the slug
  // http429) is NOT a rate limit. Require reliable status
  // context: a status phrase with a real separator, an HTTP
  // status line (HTTP/1.1 429), a JSON status/code field, the
  // standard phrase — or a Retry-After header on its own, which
  // only a throttling response carries. The header's value is
  // honored (the gate applies the 15m floor / 24h cap).
  final is429 =
      RegExp(
        r'(status\s*code|statuscode|response\s*code)(\s+of)?\s*[:=]?\s*429\b',
        caseSensitive: false,
      ).hasMatch(text) ||
      RegExp(r'\bhttp\s*[:=]\s*429\b', caseSensitive: false)
          .hasMatch(text) ||
      RegExp(r'\bhttp\s+429\b', caseSensitive: false).hasMatch(text) ||
      RegExp(r'\bhttp/\d(?:\.\d)?\s+429\b', caseSensitive: false)
          .hasMatch(text) ||
      RegExp(r'\b429\s+too many requests', caseSensitive: false)
          .hasMatch(text) ||
      RegExp(
        r'''["'](status|statuscode|status_code|code|httpstatus|http_status)["']\s*:\s*429\b''',
        caseSensitive: false,
      ).hasMatch(text) ||
      lower.contains('rate limit') ||
      lower.contains('rate-limit') ||
      lower.contains('too many requests') ||
      retry != null;
  if (!is429) return null;
  return retry == null ? Duration.zero : capped(retry.group(1)!);
}

/// Cache + single-flight + concurrency + backoff + 429 cooldown
/// for transparency checks. One shared instance in production;
/// tests build their own with a fake clock.
class SourceProbeGate {
  SourceProbeGate({
    Clock? clock,
    this.ttl = const Duration(minutes: 10),
    this.maxConcurrent = 2,
    this.maxCacheEntries = 64,
    this.minSweepInterval = const Duration(seconds: 30),
  }) : _clock = clock ?? const SystemClock();

  final Clock _clock;

  /// How long a finished check is reused instead of re-probing.
  final Duration ttl;

  /// Checks running at once, app-wide. A detail page opening
  /// while two others check shows cached/unknown rows and the
  /// button, rather than queueing a third sweep.
  final int maxConcurrent;

  /// Hard bound on cached snapshots (oldest evicted first), so a
  /// long browsing session cannot grow the cache without limit.
  final int maxCacheEntries;

  /// Minimum gap between forced full sweeps of the same key.
  /// The check button must not become a hammer: repeated taps
  /// inside this window probe nothing.
  final Duration minSweepInterval;

  /// Minimum cooldown after a 429, whatever Retry-After said.
  static const Duration rateLimitCooldown = Duration(minutes: 15);

  /// Longest cooldown honored from a Retry-After.
  static const Duration maxRateLimitCooldown = Duration(hours: 24);

  final _cache = <String, SourceTransparencySnapshot>{};
  final _inFlight = <String>{};
  final _cooldownUntil = <String, DateTime>{};
  final _failures = <String, int>{};
  final _nextAllowed = <String, DateTime>{};
  final _lastSweepBegin = <String, DateTime>{};
  var _active = 0;

  void _prune() {
    final t = now();
    _cache.removeWhere((_, v) => t.difference(v.checkedAt) >= ttl);
    _cooldownUntil.removeWhere((_, v) => !v.isAfter(t));
    _nextAllowed.removeWhere((_, v) => !v.isAfter(t));
    _lastSweepBegin.removeWhere(
      (_, v) => t.difference(v) >= minSweepInterval,
    );
    // Bound the bookkeeping maps too. Expired entries went
    // first (above); past the bound, evict the entry expiring
    // soonest — never an active 429 cooldown while an expired
    // or shorter one could go instead, and _nextAllowed /
    // _lastSweepBegin are bounded like the rest.
    while (_cache.length > maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    _boundByExpiry(_cooldownUntil, 256);
    _boundByExpiry(_nextAllowed, 256);
    _boundByExpiry(_lastSweepBegin, 256);
    while (_failures.length > 256) {
      _failures.remove(_failures.keys.first);
    }
  }

  static void _boundByExpiry(Map<String, DateTime> map, int max) {
    while (map.length > max) {
      var soonest = map.keys.first;
      for (final e in map.entries) {
        if (e.value.isBefore(map[soonest]!)) soonest = e.key;
      }
      map.remove(soonest);
    }
  }

  DateTime now() => _clock.now();

  /// A fresh cached snapshot for [key], or null.
  SourceTransparencySnapshot? cached(String key) {
    _prune();
    final hit = _cache[key];
    if (hit == null) return null;
    if (now().difference(hit.checkedAt) >= ttl) return null;
    return hit;
  }

  /// When [sourceId] may be probed again after a 429, or null
  /// when it is not cooling down.
  DateTime? cooldownUntil(EntityId sourceId) {
    final until = _cooldownUntil[sourceId];
    if (until == null || !until.isAfter(now())) return null;
    return until;
  }

  bool isCoolingDown(EntityId sourceId) => cooldownUntil(sourceId) != null;

  /// Record a 429 against [sourceId]: no probe of it until the
  /// cooldown ends, however the check was triggered.
  void noteRateLimited(EntityId sourceId, {Duration? retryAfter}) {
    var cooldown = retryAfter ?? Duration.zero;
    if (cooldown < rateLimitCooldown) cooldown = rateLimitCooldown;
    if (cooldown > maxRateLimitCooldown) cooldown = maxRateLimitCooldown;
    final until = now().add(cooldown);
    final existing = _cooldownUntil[sourceId];
    if (existing == null || until.isAfter(existing)) {
      _cooldownUntil[sourceId] = until;
    }
    _prune();
  }

  /// When a failed check for [key] may run again, or null.
  DateTime? backoffUntil(String key) {
    final until = _nextAllowed[key];
    if (until == null || !until.isAfter(now())) return null;
    return until;
  }

  /// When the next forced sweep of [key] may begin, or null.
  DateTime? nextSweepAt(String key) {
    final last = _lastSweepBegin[key];
    if (last == null) return null;
    final at = last.add(minSweepInterval);
    return at.isAfter(now()) ? at : null;
  }

  /// Begin a check for [key], or null when one is already
  /// running for it, the concurrency cap is full, a fresh cache
  /// entry exists (unless [force]), or failure backoff applies.
  /// [force] (the check button) bypasses the cache only — never
  /// single-flight, the cap, backoff or a 429 cooldown. A
  /// forced [sweep] additionally honors [minSweepInterval]
  /// since the last sweep of the same key began.
  SourceProbeLease? tryBegin(
    String key, {
    bool force = false,
    bool sweep = false,
  }) {
    _prune();
    if (_inFlight.contains(key)) return null;
    if (_active >= maxConcurrent) return null;
    if (!force && cached(key) != null) return null;
    if (backoffUntil(key) != null) return null;
    if (sweep && nextSweepAt(key) != null) return null;
    if (sweep) _lastSweepBegin[key] = now();
    _inFlight.add(key);
    _active++;
    return SourceProbeLease._(this, key);
  }

  void _end(String key) {
    _inFlight.remove(key);
    if (_active > 0) _active--;
  }

  void _finish(String key, SourceTransparencySnapshot snapshot) {
    _cache.remove(key); // refresh insertion order for eviction
    _cache[key] = snapshot;
    _prune();
    _failures.remove(key);
    _nextAllowed.remove(key);
    _end(key);
  }

  void _fail(String key) {
    final failures = (_failures[key] ?? 0) + 1;
    _failures[key] = failures;
    // 30s, 60s, 120s … capped at 10 minutes.
    var seconds = 30 << (failures - 1);
    if (seconds > 600) seconds = 600;
    _nextAllowed[key] = now().add(Duration(seconds: seconds));
    _end(key);
  }
}

/// One running check. Exactly one of [finish], [fail] or
/// [release] takes effect; later calls are no-ops, so a
/// cancelled check racing its own completion cannot cache or
/// back off twice.
class SourceProbeLease {
  SourceProbeLease._(this._gate, this._key);

  final SourceProbeGate _gate;
  final String _key;
  var _done = false;

  void finish(SourceTransparencySnapshot snapshot) {
    if (_done) return;
    _done = true;
    _gate._finish(_key, snapshot);
  }

  void fail() {
    if (_done) return;
    _done = true;
    _gate._fail(_key);
  }

  /// Cancelled: no cache write, no backoff.
  void release() {
    if (_done) return;
    _done = true;
    _gate._end(_key);
  }
}

/// One candidate's probe verdict, as the runner consumes it.
/// [checking] rows are progress only; a verdict has it false.
typedef SourceProbeEvent = ({
  EntityId id,
  bool checking,
  bool skipped,
  bool hasEpisode,

  /// The probe itself was rate-limited (429). The runner records
  /// the cooldown in the gate; [retryAfter] is the server's ask.
  bool rateLimited,
  Duration? retryAfter,
});

/// Orchestrates one transparency check over injected seams, so
/// the rate-limit/cancellation rules are testable without the
/// resolver or the network.
class SourceTransparencyRunner {
  SourceTransparencyRunner({
    required this.gate,
    this.maxStreamResolves = 3,
    this.streamTimeout = const Duration(seconds: 12),
    this.probeTimeout = const Duration(seconds: 25),
  });

  final SourceProbeGate gate;

  /// Stream resolves per full check. Resolving links is the
  /// expensive half; quality/subtitles for the first few
  /// available sources answer the question without asking every
  /// mirror host. The rest stay honestly unknown.
  final int maxStreamResolves;
  final Duration streamTimeout;
  final Duration probeTimeout;

  /// Run a check. Returns the snapshot to show, or null when
  /// the gate refused (already running / capped / backing off /
  /// fresh cache without [force]) or the check was cancelled.
  ///
  /// [probeStream] is the candidate sweep (null for a direct
  /// source, where resolving links is the whole check).
  /// [autoSourceId] limits a non-[full] check to that one source
  /// — the matched/current one — so merely opening Detail never
  /// sweeps every installed source; the full sweep is the check
  /// button's job. [cancelled] is polled between every step and
  /// before [onSuccess] records anything.
  Future<SourceTransparencySnapshot?> run({
    required String key,
    required List<SourceTransparencyRow> initialRows,
    required Future<List<VideoSource>> Function(EntityId id) resolveStreams,
    Stream<SourceProbeEvent> Function()? probeStream,
    EntityId? autoSourceId,
    bool full = false,
    bool force = false,
    required bool Function() cancelled,
    void Function(List<SourceTransparencyRow> rows)? onUpdate,
    void Function(SourceTransparencyRow row)? onSuccess,
  }) async {
    final lease = gate.tryBegin(key, force: force, sweep: full && force);
    if (lease == null) return null;
    final rows = <EntityId, SourceTransparencyRow>{
      for (final r in initialRows) r.sourceId: r,
    };
    final order = [for (final r in initialRows) r.sourceId];
    void publish() {
      if (cancelled()) return;
      onUpdate?.call(
        List.unmodifiable([for (final id in order) rows[id]!]),
      );
    }

    var anySuccess = false;
    var anyFailure = false;
    // A sweep that timed out or errored never asked everyone:
    // its snapshot is partial, however full the request was.
    var probeIncomplete = false;
    try {
      final available = <EntityId>[];
      // Cooling-down sources are never probed: mark them up
      // front, and ignore any probe verdict for them below
      // (the caller's skip set is the first line, this is the
      // second, so a stale candidate list cannot re-ask them).
      for (final id in order) {
        if (gate.isCoolingDown(id)) {
          rows[id] = rows[id]!.copyWith(
            health: SourceTransparencyHealth.rateLimited,
            clearQualities: true,
            clearSubtitleLanguages: true,
            checkedAt: gate.now(),
          );
        }
      }
      if (full && probeStream != null) {
        final done = Completer<void>();
        StreamSubscription<SourceProbeEvent>? sub;
        // Cancellation must cancel the sweep subscription
        // itself, not just ignore its events: the underlying
        // probeEach keeps scraping sources until its stream
        // is cancelled (its onCancel stops the walk), so a
        // viewer who left Detail — or a context that turned
        // Kids/incognito/adult mid-sweep — would otherwise
        // keep probing every candidate to the timeout.
        Timer? cancelWatch;
        void stopSweep() {
          cancelWatch?.cancel();
          if (!done.isCompleted) done.complete();
        }

        cancelWatch = Timer.periodic(
          const Duration(milliseconds: 50),
          (_) {
            // A throwing cancelled() must not leak the watch:
            // stop the sweep instead of erroring every tick.
            try {
              if (cancelled()) stopSweep();
            } catch (_) {
              stopSweep();
            }
          },
        );
        // probeStream() itself (or listen) may throw
        // synchronously: the watch timer and any subscription
        // must still be torn down, never left ticking.
        try {
          sub = probeStream().listen(
            (event) {
              if (cancelled()) {
                stopSweep();
                return;
              }
              final row = rows[event.id];
              if (row == null) return;
              if (event.rateLimited) {
                gate.noteRateLimited(event.id, retryAfter: event.retryAfter);
                rows[event.id] = row.copyWith(
                  health: SourceTransparencyHealth.rateLimited,
                  clearQualities: true,
                  clearSubtitleLanguages: true,
                  checkedAt: gate.now(),
                );
              } else if (gate.isCoolingDown(event.id)) {
                rows[event.id] = row.copyWith(
                  health: SourceTransparencyHealth.rateLimited,
                  clearQualities: true,
                  clearSubtitleLanguages: true,
                  checkedAt: gate.now(),
                );
              } else if (event.checking) {
                // Being re-asked: last check's quality/subtitles
                // are stale evidence, not this check's answer.
                rows[event.id] = row.copyWith(
                  health: SourceTransparencyHealth.checking,
                  clearQualities: true,
                  clearSubtitleLanguages: true,
                );
              } else if (event.skipped) {
                rows[event.id] = row.copyWith(
                  health: SourceTransparencyHealth.skipped,
                  clearQualities: true,
                  clearSubtitleLanguages: true,
                  checkedAt: gate.now(),
                );
              } else if (event.hasEpisode) {
                // Available, but quality/subtitles are unknown
                // until links resolve — and past the resolve cap
                // they stay unknown, never last check's labels
                // under a fresh checkedAt.
                rows[event.id] = row.copyWith(
                  health: SourceTransparencyHealth.available,
                  clearQualities: true,
                  clearSubtitleLanguages: true,
                  checkedAt: gate.now(),
                );
                if (!available.contains(event.id)) available.add(event.id);
              } else {
                rows[event.id] = row.copyWith(
                  health: SourceTransparencyHealth.unavailable,
                  clearQualities: true,
                  clearSubtitleLanguages: true,
                  checkedAt: gate.now(),
                );
              }
              publish();
            },
            onError: (_) {
              probeIncomplete = true;
              stopSweep();
            },
            onDone: stopSweep,
          );
          await done.future.timeout(probeTimeout);
        } on TimeoutException {
          probeIncomplete = true;
          // Remaining candidates stay unknown, not unavailable:
          // the sweep ran out of budget, they never answered.
        } finally {
          cancelWatch.cancel();
          // Null when probeStream() threw before listen
          // returned: nothing was ever subscribed.
          await sub?.cancel();
        }
        if (cancelled()) {
          lease.release();
          return null;
        }
        // Checking rows that never got a verdict revert to
        // unknown — "being asked" is not an answer.
        for (final id in order) {
          if (rows[id]!.health == SourceTransparencyHealth.checking) {
            rows[id] = rows[id]!.copyWith(
              health: SourceTransparencyHealth.unknown,
            );
          }
        }
        publish();
        // Candidate order decides which available sources get
        // their links resolved, not answer order.
        available.sort(
          (a, b) => order.indexOf(a).compareTo(order.indexOf(b)),
        );
      } else if (autoSourceId != null && rows.containsKey(autoSourceId)) {
        available.add(autoSourceId);
      } else if (full) {
        available.addAll(order);
      }

      final resolveCap = full ? maxStreamResolves : 1;
      var resolved = 0;
      for (final id in available) {
        if (cancelled()) {
          lease.release();
          return null;
        }
        if (resolved >= resolveCap) break;
        final row = rows[id]!;
        if (gate.isCoolingDown(id)) {
          rows[id] = row.copyWith(
            health: SourceTransparencyHealth.rateLimited,
            clearQualities: true,
            clearSubtitleLanguages: true,
            checkedAt: gate.now(),
          );
          publish();
          continue;
        }
        resolved++;
        rows[id] = row.copyWith(
          health: SourceTransparencyHealth.checking,
          clearQualities: true,
          clearSubtitleLanguages: true,
        );
        publish();
        try {
          final streams = await resolveStreams(id).timeout(streamTimeout);
          if (cancelled()) {
            lease.release();
            return null;
          }
          if (streams.isEmpty) {
            anyFailure = true;
            rows[id] = row.copyWith(
              health: SourceTransparencyHealth.unavailable,
              qualities: const [],
              subtitleLanguages: const [],
              checkedAt: gate.now(),
            );
          } else {
            final doneRow = row.copyWith(
              health: SourceTransparencyHealth.available,
              qualities: summarizeQualities(streams),
              subtitleLanguages: summarizeSubtitleLanguages(streams),
              checkedAt: gate.now(),
            );
            rows[id] = doneRow;
            if (!anySuccess) {
              anySuccess = true;
              onSuccess?.call(doneRow);
            }
          }
        } catch (e) {
          if (cancelled()) {
            lease.release();
            return null;
          }
          anyFailure = true;
          final retryAfter = sourceProbeRateLimitRetryAfter(e);
          if (retryAfter != null) {
            gate.noteRateLimited(id, retryAfter: retryAfter);
            rows[id] = row.copyWith(
              health: SourceTransparencyHealth.rateLimited,
              clearQualities: true,
              clearSubtitleLanguages: true,
              checkedAt: gate.now(),
            );
          } else {
            rows[id] = row.copyWith(
              health: SourceTransparencyHealth.unavailable,
              clearQualities: true,
              clearSubtitleLanguages: true,
              checkedAt: gate.now(),
            );
          }
        }
        publish();
      }

      if (cancelled()) {
        lease.release();
        return null;
      }
      final snapshot = SourceTransparencySnapshot(
        rows: List.unmodifiable([for (final id in order) rows[id]!]),
        checkedAt: gate.now(),
        complete: (full && !probeIncomplete) || order.length <= 1,
      );
      // A check where everything asked failed backs off instead
      // of caching the failure as a fresh answer.
      if (anyFailure && !anySuccess && available.isNotEmpty) {
        lease.fail();
      } else {
        lease.finish(snapshot);
      }
      return snapshot;
    } catch (_) {
      lease.release();
      return null;
    }
  }
}
