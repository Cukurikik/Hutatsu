/// Credential + privacy redaction for every log sink (talker round).
///
/// `talker_flutter` 5.3.0 was audited and deliberately NOT adopted: Hutatsu
/// already has a capped ring-buffer log with file export/share
/// (AppLogger), a single error facade, Crashlytics reporting and an
/// allowlist-only breadcrumb module, so Talker's history screen and route
/// observer would duplicate those sinks while storing raw, unredacted
/// messages in memory and on screen. What was actually missing was
/// redaction depth: the old rule covered emails, `standard_` keys, JWTs
/// and a short keyword list, but leaked `Authorization: Basic ...`
/// credentials (only the scheme word was eaten), `access_token=` /
/// `client_secret=` pairs (the underscore defeats a `\btoken\b` match),
/// whole `Cookie:` headers, URL userinfo, signed-URL query parameters
/// and keyed `title="..."` values.
///
/// This module is the single redaction rule. AppLogger.redact delegates
/// here, so the log file, the share/upload egress and Crashlytics all
/// inherit it. It is pure Dart with no state except the privacy mode the
/// logger owns; nothing here adds a credential, a network call or a
/// dependency.
library;

/// Who the log is currently allowed to describe.
///
/// [kids] and [incognito] are fail-closed: a log line keeps only its
/// static `[tag]` prefix (if any) and the body is dropped, so a title,
/// a search query or a source URL from a Kids or incognito session can
/// never reach the log file, the share sheet, the log-intake upload or
/// Crashlytics. [normal] keeps the existing behaviour, with credential
/// and keyed-title redaction still applied.
enum LogPrivacyMode { normal, kids, incognito }

abstract final class LogRedaction {
  /// Placeholder that replaces a dropped private log body.
  static const String privatePlaceholder = '<private>';

  static final RegExp _email =
      RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}');
  static final RegExp _standardKey = RegExp(r'\bstandard_[A-Fa-f0-9]{16,}\b');
  static final RegExp _jwt =
      RegExp(r'\bey[A-Za-z0-9_-]{6,}\.[A-Za-z0-9_-]{6,}\.[A-Za-z0-9_-]{4,}');
  static final RegExp _knownTokenPrefix = RegExp(
    r'\b(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|'
    r'sk-[A-Za-z0-9_-]{16,}|sbp_[A-Za-z0-9]{16,})',
  );

  /// `https://user:password@host` — the whole userinfo goes.
  static final RegExp _urlUserinfo =
      RegExp(r'\b(https?://)[^/@\s]+@', caseSensitive: false);

  /// A cookie header is one line and every pair in it is a credential,
  /// whatever the cookie is named (`cf_clearance`, `PHPSESSID`, ...).
  static final RegExp _cookieHeader =
      RegExp(r'\b(set-cookie|cookie)(\s*:\s*)[^\n]*', caseSensitive: false);

  /// `Authorization: Basic <base64>` / `Bearer <token>` / bare token.
  /// The scheme word and the credential are one secret; eating only the
  /// first word (the old rule) left the credential in the log.
  static final RegExp _authorization = RegExp(
    r'\b(authorization)(["\x27]?\s*[:=]\s*["\x27]?)'
    r'(?:(?:basic|bearer|token|digest)\s+)?[^\s"\x27,;}\]]+',
    caseSensitive: false,
  );

  /// Key/value secrets in headers, JSON, form bodies and log lines.
  /// Longer key names come first so `access_token` wins over `token`.
  /// The PKCE pair rides the same rule: `code_verifier` is the secret
  /// itself in token-exchange form bodies, and `code_challenge` under
  /// the MAL `plain` method is the verifier verbatim.
  /// `oauthState:` is the Discord box key holding the same nonce, and
  /// `codeVerifier:` is the Discord/MAL box key holding the PKCE
  /// verifier itself (64/96 chars; under MAL `plain` it is also the
  /// challenge verbatim), so a logged box/map dump must not carry it.
  /// The camelCase map keys the tracker stores use (`accessToken:` /
  /// `refreshToken:`) ride the same rule: `\btoken` cannot reach
  /// inside them, so an opaque non-JWT token in a logged map dump
  /// would otherwise survive whole. The TV pairing payload keys
  /// ride it too: `appSecret:` is the minted one-time token hash
  /// exchanged for a real session and `trackerBlob:` is the
  /// encrypted tracker-credential blob, beside the covered
  /// `tvSecret:`/`tv_secret:`/`device_name:` pairing keys;
  /// neighbour keys `app:`/`status:` stay untouched. The companion
  /// pairing saved/wire keys ride it too: `qr:` is the 256-bit
  /// pairing credential, `pin:` its numeric fallback, and
  /// `clientId:`/`receiverId:` the random secret ids minted beside
  /// the covered `token:`/`deviceId:`; neighbour `mode: qr` (the
  /// mode name, not the credential) stays untouched. `tokenHash:` rides it too: the SHA-256 of the email-auth /
  /// shared-collection token, beyond the bare `token` rule.
  /// The bare value stops at `&`, quotes and JSON punctuation so a
  /// neighbouring field survives.
  static final RegExp _keyValueSecret = RegExp(
    r'\b(access_token|refresh_token|accessToken|refreshToken|tokenHash|appSecret|trackerBlob|clientId|receiverId|qr|pin|id_token|'
    r'code_verifier|code_challenge|codeVerifier|oauthState|'
    r'client_secret|api[_-]?key|x-api-key|set-cookie|cookie|password|'
    r'passwd|secret|session|bearer|token|auth)'
    r'(["\x27]?\s*[:=]\s*["\x27]?)'
    r'("[^"]*"|\x27[^\x27]*\x27|[^\s&"\x27,;}\]]+)',
    caseSensitive: false,
  );

  /// Bare `code:` in a map/JSON dump is the OAuth authorization code
  /// itself in the tracker/Discord token-exchange form bodies
  /// (`'code': code` beside the covered `code_verifier:`), the TV
  /// pairing code beside the covered `tv_secret:`, and the
  /// watch-together room code beside the covered `hostName:`.
  /// Only the colon map shape is eaten: the equals pins
  /// (`code=200` boot status, `code=net` playback error kind)
  /// survive, and a pure-numeric map value (version/status code)
  /// survives too. Neighbouring fields survive.
  static final RegExp _keyedCodeMap = RegExp(
    r'((?:^|[{,])\s*["\x27]?code["\x27]?\s*:\s*)'
    r'(?!"?\d+"?\s*[,}])'
    r'("[^"]*"|\x27[^\x27]*\x27|[^\s,;}\]]+)',
    caseSensitive: false,
  );

  /// Bare `code=` with no `?`/`&` in front of it is the same OAuth
  /// authorization code in a form-encoded token-exchange body
  /// (`code=...&code_verifier=...`, the tracker/Discord shape),
  /// which [_querySecret] cannot reach. Only a long
  /// credential-shaped value (16+ chars carrying a digit) is
  /// eaten: the boot/playback pins (`code=200`, `code=net`) and
  /// short enum codes (`code=preview_stale`) survive, and the
  /// neighbouring `&`/space field survives with them. A long
  /// mixed-case value with no digit is the same authorization
  /// code in alphabetic dress, so it is eaten too; a long
  /// lowercase snake_case enum
  /// (`code=preview_stale_longer_enum_value`) still survives. A long
  /// single-case letters-only value with no separator at all is the
  /// same code in alphabetic dress too; the negative lookahead keeps
  /// separated enums (`code=SERVICE_UNAVAILABLE_LONGER`, dotted or
  /// hyphenated values) whole.
  static final RegExp _keyedCodeEqualsLong = RegExp(
    r'\b([Cc][Oo][Dd][Ee]=)(?:(?:(?=[A-Za-z0-9._~-]*[0-9])|'
    r'(?=[A-Za-z0-9._~-]*[A-Z])(?=[A-Za-z0-9._~-]*[a-z]))'
    r'[A-Za-z0-9._~-]{16,}={0,2}|'
    r'(?:[a-z]{16,}|[A-Z]{16,})(?![A-Za-z0-9._~-])={0,2})',
  );

  /// Space-separated secrets (`token abc123xyz`, `Bearer <token>`).
  /// The value must look like a credential (length + a digit or
  /// punctuation) so prose like "session expired" or "Bearer and"
  /// survives untouched.
  static final RegExp _spaceSecret = RegExp(
    r'\b(bearer|token|password|passwd|secret|session|api[_-]?key)'
    r'(\s+)(?=[A-Za-z0-9._~-]*[0-9._~-])[A-Za-z0-9._~-]{6,}={0,2}',
    caseSensitive: false,
  );

  /// Sensitive URL query parameters, including the generic names that
  /// are only safe to treat as secrets inside a query string (`key=`,
  /// `sig=`, OAuth `code=`). The same names in a fragment (`#code=`)
  /// or a `;jsessionid=` path parameter are equally credential-bearing,
  /// as are the CloudFront signed-URL `Policy=` / `Key-Pair-Id=` pair.
  /// The content search parameters (`?q=` / `?query=`, the tracker
  /// search and `hutatsu://search` shapes) ride the same rule: a
  /// logged search URL must not carry the title or query text.
  /// Neighbouring parameters survive.
  static final RegExp _querySecret = RegExp(
    r'([?&#;])(access_token|refresh_token|id_token|client_secret|'
    r'code_verifier|code_challenge|'
    r'api[_-]?key|apikey|token|secret|x-amz-signature|x-goog-signature|'
    r'signature|sig|awsaccesskeyid|auth|code|password|session|query|q|'
    r'key-pair-id|policy|jsessionid|key)'
    r'=[^&?;#\s"\x27]*',
    caseSensitive: false,
  );

  /// OAuth `state` CSRF nonce in an authorize/callback URL. Every
  /// producer mints a 32-char `Random.secure` value (Discord, MAL,
  /// BetaSeries, MangaBaka, Simkl), so only a long credential-shaped
  /// value is eaten: a short `state=xyz` and the bare `state:` watch
  /// status in map dumps are indistinguishable from prose/enums and
  /// survive untouched.
  static final RegExp _queryStateNonce = RegExp(
    r'([?&#;]state=)(?=[A-Za-z0-9._~-]*[0-9._~-])'
    r'[A-Za-z0-9._~-]{16,}={0,2}',
    caseSensitive: false,
  );

  /// Keyed content titles / search text. Redaction cannot tell an adult
  /// title from a normal one, so a quoted `title="..."` (the shape the
  /// tracker and matcher logs use) never reaches a sink. An unquoted
  /// multi-word value (`title=Judul Saya eps=12`, the TV home shape)
  /// is eaten up to the next `key=` neighbour or `->`/`·`/`|`
  /// separator. The colon forms (JSON / Dart map dumps) are
  /// covered too; bare enum-like single values (`title=none`) are left
  /// alone because they are indistinguishable from a one-word title.
  /// The same rule covers the synonymous content keys the presence
  /// and search logs use (`searchQuery=`, `subtitle=`, and the
  /// Discord presence `name="..."` / `details=...` pair and the
  /// TV dialog `show=<title>` key (single-token `show=tv/123`
  /// kind/id survives like `title=none`) and the
  /// camelCase field keys map dumps use (`showTitle:` /
  /// `episodeTitle:` / `chapterTitle:`), which
  /// carry the same title/episode text under another key name.
  /// The title-variant field keys ride it too (englishTitle: /
  /// nativeTitle: in MediaItem/MediaDetail toJson, metaTitle:
  /// the Episode field) beside the free-text synopsis: field
  /// (schedule/detail models); single-token values
  /// (englishTitle=none) survive like title=none.
  /// The same free text under its other production keys rides
  /// it too: description: (MediaDetail toJson / the Episode
  /// per-episode synopsis field), overview: (the EpisodeMeta
  /// field the schedule synopsis is built from), and the Echo
  /// album: title key (music library toJson); single-token
  /// values (description=none) survive like title=none.
  static final RegExp _keyedTitle = RegExp(
    r'\b(searchQuery|englishTitle|nativeTitle|metaTitle|synopsis|description|overview|album|showTitle|episodeTitle|chapterTitle|show|title|query|'
    r'search|subtitle|name|details)(["\x27]?\s*[:=]\s*)'
    r'("[^"]*"|\x27[^\x27]*\x27|'
    r'[^\s=,;)\]}|]+'
    r'(?:\s+(?![A-Za-z][\w-]*[:=]|->|·|\|)[^\s=,;)\]}|]+)+)',
    caseSensitive: false,
  );

  /// Watch-together `roomCode:` is the six-char join
  /// credential `generateRoomCode` mints (the `hutatsu://room/`
  /// deep-link code) in `WatchPartySyncEvent.toMap`, beside the
  /// covered `sessionId:`; `\bcode` cannot reach inside it, and
  /// the `actorId:`/`hostId:`/`userId:` neighbours survive.
  /// Community comment identity keys (`authorId:` /
  /// `reporterId:` in ModeratedComment.toJson, beside the
  /// covered `displayName:`/`body:`; the reporter identity
  /// is retaliation-sensitive, and bare `author:`/`reporter:`
  /// neighbours plus the `userId:`/`hostId:` pins survive),
  /// + the identity box keys the trackers/Discord store (`viewerName:` /
  /// `username:` / Discord profile `displayName:` / avatar URL
  /// `avatarUrl:` + tracker `viewerAvatar:`, whose CDN path
  /// carries the account id, + AniList viewerId numeric account id
  /// + Supabase `avatarPath:`/`avatar_path:` storage object path,
  /// whose first segment is the account uid, + the snake_case
  /// identity keys of the same profiles row / provider
  /// user_metadata (`display_name:` / `full_name:` / `user_name:` /
  /// `preferred_username:`), which the camelCase forms cannot reach,
  /// + the OIDC/tracker identity keys MangaBaka and MAL actually
  /// read (`given_name:` / `nickname:` / avatar `picture:`, whose
  /// CDN path carries the account id; `picture` cannot reach
  /// inside the content cover key `main_picture:`), + the viewer
  /// profile sync payload keys (`user_key:` account id /
  /// `profile_id:` / free-text `bio:` / profile `photo_url:` /
  /// `cover_url:` CDN paths carrying the account id; `cover_url`
  /// cannot reach inside the content cover key
  /// `large_cover_url:`), + the profile lease/lock keys a logged
  /// sync mutation or RPC parameter dump carries
  /// (`lease_profile_id:` / `p_profile_id:` / `p_device_id:` /
  /// `p_fencing_token:` / the profile-lock `p_pin:` /
  /// `p_new_pin:` / `p_secret:`, whose `p_` prefix puts them
  /// beyond the bare `profile_id`/`secret`/`token` rules), + the bare device/fencing keys of the same lease + detail handoff (`device_id:` storage key / `origin_device_id:` payload / `fencing_token:` RPC response, whose prefixes put them beyond the bare `token` rule), + the prefixed credential/device keys of the profile lock + TV pairing + Discord store (`device_token:`/`grant_token:` RPC results / `tv_secret:` + `device_name:` pairing payload / `discord_user_token:` storage key, whose prefixes likewise put them beyond the bare `token`/`secret`/`name` rules; neighbour keys `device:`/`grant_type:` stay untouched), + the
  /// remaining snake_case identity keys of the same profiles
  /// (`family_name:` OIDC claim beside the covered `given_name:` /
  /// Discord `global_name:` beside `username:` / snake_case
  /// `avatar_url:` beside camelCase `avatarUrl:`, whose CDN path
  /// carries the account id; neighbour keys `family:`/`global:`/
  /// `avatar:` stay untouched), + the camelCase identity keys of
  /// the same profile payload (`photoUrl:` + `coverUrl:` beside
  /// snake_case `photo_url:`/`cover_url:`, whose CDN paths carry
  /// the account id; neighbour keys `photo:`/`cover:` stay
  /// untouched), + the camelCase lease/pairing/payload keys of
  /// the same stores (`profileId:` / `deviceId:` payload keys
  /// beside `profile_id:`/`device_id:`, the TV pairing poll
  /// payload `tvSecret:` beside `tv_secret:`, and the lease
  /// toString `fencingToken:` beside `fencing_token:`; neighbour
  /// keys `profile:`/`device:` stay untouched, and `userId:`
  /// deliberately survives per the siklus211 pin), + the camelCase
  /// session/lease keys of the same stores (the voice-search and
  /// native-play payload `sessionId:` beside the covered bare
  /// `session:`, the detail-handoff field `originDeviceId:` beside
  /// `origin_device_id:`, the sync lease `leaseProfileId:` beside
  /// `lease_profile_id:`, and the backup/history `userKey:` beside
  /// `user_key:`; neighbour keys `origin:`/`lease:` stay
  /// untouched), + camelCase cast/transfer `deviceName:` beside
  /// snake_case `device_name:` (local hostname); neighbour
  /// `device:`/`name:` stay untouched, + watch-together room
  /// `hostName:`/`hostAvatar:` beside covered
  /// `displayName:`/`avatarUrl:` (host identity + avatar CDN
  /// path); neighbour `host:`/`avatar:` stay untouched and
  /// `hostId:` survives like `userId:`.
  /// The user free-text keys of the same surfaces ride it too:
  /// watch-together chat `text:` beside the covered `avatar:`
  /// URL and community comment `body:` beside the covered
  /// `displayName:`, like the free-text `bio:` above; neighbour
  /// keys `context:`/`status:`/`mode:` stay untouched, + the
  /// personal title free-text `note:` beside the covered
  /// `rating:`/`tags:` neighbours (PersonalTitleEntry.toMap),
  /// like the free-text `bio:` above; neighbour keys
  /// `rating:`/`tags:`/`mode:` stay untouched.
  /// `\bname` in
  /// [_keyedTitle] cannot reach inside
  /// them, and unlike a title a one-word account name is the common
  /// case, so single-token values are eaten too (quoted, map dump
  /// and `key=` shapes); a neighbouring `key=` field survives.
  static final RegExp _keyedIdentity = RegExp(
    r'\b(roomCode|authorId|reporterId|viewerName|username|displayName|avatarUrl|viewerAvatar|viewerId|avatarPath|avatar_path|display_name|full_name|user_name|preferred_username|given_name|nickname|picture|photo_url|cover_url|bio|user_key|profile_id|lease_profile_id|p_profile_id|p_pin|p_new_pin|p_secret|p_device_id|p_fencing_token|device_id|origin_device_id|fencing_token|device_token|grant_token|tv_secret|device_name|discord_user_token|family_name|global_name|avatar_url|photoUrl|coverUrl|profileId|deviceId|tvSecret|fencingToken|sessionId|originDeviceId|leaseProfileId|userKey|deviceName|hostName|hostAvatar|text|body|note)(["\x27]?\s*[:=]\s*)'
    r'("[^"]*"|\x27[^\x27]*\x27|'
    r'[^\s=,;)\]}|]+'
    r'(?:\s+(?![A-Za-z][\w-]*[:=]|->|·|\|)[^\s=,;)\]}|]+)*)',
    caseSensitive: false,
  );

  /// Personal per-episode free-text maps (`episodeNotes:` /
  /// `episodeLabels:` in PersonalTitleEntry.toMap, beside the
  /// covered `note:`). The value is a whole one-level map, so the
  /// commas between entries must not stop the match the way they
  /// stop [_keyedIdentity]; a quoted or bare value is eaten too.
  /// Count keys (`episodeNotesCount:`) survive: the separator
  /// must follow the key itself.
  static final RegExp _keyedEpisodeMap = RegExp(
    r'\b(episodeNotes|episodeLabels)(["\x27]?\s*[:=]\s*)'
    r'(\{[^{}]*\}|"[^"]*"|\x27[^\x27]*\x27|[^\s,;)\]}|]+)',
    caseSensitive: false,
  );

  /// Personal free-text tag list (`tags:` in
  /// PersonalTitleEntry.toMap, beside the covered `note:` /
  /// `episodeNotes:`) and the content name lists under their
  /// production map keys (`artists:` in the Echo music library
  /// toJson, `genres:`/`studios:`/`cast:` in MediaDetail toJson,
  /// `cast:` in the TV native-play payload, and `keywords:` in
  /// the Spotlight item toMap, whose list carries the same
  /// genres plus the English title). The value is a
  /// whole list, so the commas between entries must not stop
  /// the match the way they stop [_keyedIdentity]. Only the
  /// list shape is eaten: an empty list, the one-letter
  /// single-entry pin (`tags: [a]`) and non-list values
  /// (`cast: true`, `genres: none`) survive, like the bare
  /// `avatar:` placeholders.
  static final RegExp _keyedFreeTextList = RegExp(
    r'\b(tags|artists|genres|studios|cast|keywords)(["\x27]?\s*[:=]\s*)'
    r'(\[(?![A-Za-z]\]|\])[^\]]*\])',
    caseSensitive: false,
  );

  /// Bare `avatar:` keys (watch-together participant/message maps
  /// and the viewer-profile sync payload) carry the same avatar
  /// CDN URL as the covered `avatarUrl:`/`hostAvatar:` keys, whose
  /// path carries the account id. Only URL-shaped values are
  /// eaten: non-URL placeholders (`avatar: placeholder`,
  /// `avatar: lobby`) deliberately survive per the siklus226/233
  /// pins, so the bare key cannot join [_keyedIdentity] outright.
  static final RegExp _keyedAvatarUrl = RegExp(
    r'\b(avatar)(["\x27]?\s*[:=]\s*["\x27]?)'
    r'https?://[^\s"\x27,;)\]}|]+',
    caseSensitive: false,
  );

  /// Bare quoted titles / queries with no key at all — the matcher
  /// logs `results for "<title>"`, `trying "<alias>"`,
  /// `MATCHED "<title>" -> "<found>"` and
  /// `REJECTED "<title>" (best was: <title>)`. The verb (or the
  /// MATCHED arrow) is the only marker, so it anchors the rule;
  /// `(best was: none)` is an enum-like absence and survives.
  static final RegExp _bareQuotedTitle = RegExp(
    r'\b(for|trying|MATCHED|REJECTED)(\s+)"[^"]*"',
  );
  static final RegExp _arrowQuotedTitle = RegExp(r'(->\s*)"[^"]*"');
  static final RegExp _bestWasTitle =
      RegExp(r'(\(best was: )(?!none\))[^)]+(?=\))');

  /// Discord gateway identity / queued presence with no key at all:
  /// `gateway READY as <username> — pushing presence` and
  /// `presence queued until READY: type=<n> <activity name>`. The
  /// static anchors are the only marker; the `clear` queued shape
  /// (no `type=`) and the sending shape (`name="..." details=...`,
  /// already keyed) survive untouched.
  static final RegExp _readyAsName =
      RegExp(r'\b(READY as ).+?(?= — pushing presence)');
  static final RegExp _queuedPresenceName =
      RegExp(r'\b(presence queued until READY: type=\d+ ).+');

  static final RegExp _staticTag =
      RegExp(r'^\[([A-Za-z0-9][A-Za-z0-9 _/-]{0,39})\]');

  /// Strip secrets so a shared log never leaks a session/token/key/email
  /// or a keyed content title. Order matters: whole-header and URL
  /// shapes first, then generic key/value pairs.
  static String redact(String s) {
    var out = s;
    // Userinfo first: the email rule would otherwise eat
    // `password@host` out of `https://user:password@host` and leave
    // the username behind.
    out = out.replaceAllMapped(
      _urlUserinfo,
      (m) => '${m[1]}<redacted>@',
    );
    out = out.replaceAll(_email, '<email>');
    out = out.replaceAll(_standardKey, '<key>');
    out = out.replaceAll(_jwt, '<jwt>');
    out = out.replaceAll(_knownTokenPrefix, '<token>');
    out = out.replaceAllMapped(
      _cookieHeader,
      (m) => '${m[1]}${m[2]}<redacted>',
    );
    out = out.replaceAllMapped(
      _authorization,
      (m) => '${m[1]}${m[2]}<redacted>',
    );
    out = out.replaceAllMapped(
      _querySecret,
      (m) => '${m[1]}${m[2]}=<redacted>',
    );
    out = out.replaceAllMapped(
      _queryStateNonce,
      (m) => '${m[1]}<redacted>',
    );
    out = out.replaceAllMapped(
      _keyValueSecret,
      (m) => '${m[1]}${m[2]}<redacted>',
    );
    out = out.replaceAllMapped(
      _spaceSecret,
      (m) => '${m[1]}${m[2]}<redacted>',
    );
    out = out.replaceAllMapped(
      _keyedCodeMap,
      (m) => '${m[1]}<redacted>',
    );
    out = out.replaceAllMapped(
      _keyedCodeEqualsLong,
      (m) => '${m[1]}<redacted>',
    );
    out = out.replaceAllMapped(
      _keyedEpisodeMap,
      (m) => '${m[1]}${m[2]}<redacted>',
    );
    out = out.replaceAllMapped(
      _keyedFreeTextList,
      (m) => '${m[1]}${m[2]}<redacted>',
    );
    out = out.replaceAllMapped(
      _keyedIdentity,
      (m) => '${m[1]}${m[2]}<redacted>',
    );
    out = out.replaceAllMapped(
      _keyedAvatarUrl,
      (m) => '${m[1]}${m[2]}<redacted>',
    );
    out = out.replaceAllMapped(
      _keyedTitle,
      (m) => '${m[1]}${m[2]}<redacted>',
    );
    out = out.replaceAllMapped(
      _bareQuotedTitle,
      (m) => '${m[1]}${m[2]}"<redacted>"',
    );
    out = out.replaceAllMapped(
      _arrowQuotedTitle,
      (m) => '${m[1]}"<redacted>"',
    );
    out = out.replaceAllMapped(
      _bestWasTitle,
      (m) => '${m[1]}<redacted>',
    );
    out = out.replaceAllMapped(
      _readyAsName,
      (m) => '${m[1]}<redacted>',
    );
    out = out.replaceAllMapped(
      _queuedPresenceName,
      (m) => '${m[1]}<redacted>',
    );
    return out;
  }

  /// Apply the privacy gate to one log message.
  ///
  /// In [LogPrivacyMode.kids] / [LogPrivacyMode.incognito] the body is
  /// dropped entirely; only a static `[tag]` prefix survives so the
  /// trail still shows which subsystem spoke. Anything that does not
  /// look like a static tag is treated as body and dropped with it.
  static String applyPrivacy(String message, LogPrivacyMode mode) {
    if (mode == LogPrivacyMode.normal) return redact(message);
    final tag = _staticTag.firstMatch(message.trimLeft())?[1];
    return tag == null ? privatePlaceholder : '[$tag] $privatePlaceholder';
  }
}
