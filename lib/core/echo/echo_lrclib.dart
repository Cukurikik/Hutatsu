import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'echo_lyrics.dart';
import 'echo_track.dart';

/// LRCLIB automatic synced-lyrics fetch (EA4).
///
/// Privacy: a fetch sends the track title/artist/album/
/// duration to lrclib.net, so it is allowed only when the
/// display gate is open AND incognito is off — incognito
/// must not record what is playing anywhere, including a
/// third-party lyrics service. Callers re-check the gate
/// after the await before showing or caching the result.
///
/// Honesty rules (fetch-lrc skill): synced lyrics are
/// preferred, plain lyrics are the fallback and are never
/// given invented timestamps, a candidate whose declared
/// duration differs from the track by more than 2 s is a
/// different recording and is rejected, and a search
/// candidate whose artist or title does not match is
/// rejected. Instrumental tracks return
/// null rather than someone else's words.
bool echoLyricsFetchAllowed({
  required bool incognito,
  required bool displayAllowed,
}) => !incognito && displayAllowed;

/// Transport seam for tests: returns status + body, or null
/// on transport failure. Production uses a capped stream.
typedef EchoLrclibFetcher =
    Future<({int status, String body})?> Function(Uri uri);

const int echoLrclibMaxBodyBytes = 512 * 1024;
const Duration echoLrclibTimeout = Duration(seconds: 12);

class EchoLrclibClient {
  EchoLrclibClient({EchoLrclibFetcher? fetcher})
    : _fetcher = fetcher ?? _defaultFetch;

  final EchoLrclibFetcher _fetcher;

  static const _base = 'https://lrclib.net/api';

  /// Fetches lyrics for [track], or null when LRCLIB has
  /// no acceptable candidate. Never throws: network and
  /// parse failures are "no lyrics", not a player error.
  Future<EchoLyrics?> fetch(EchoTrack track) async {
    final title = track.title.trim();
    if (title.isEmpty) return null;
    final artist = track.artists
        .map((a) => a.trim())
        .where((a) => a.isNotEmpty)
        .firstOrNull;
    final durationSec = track.durationMs == null
        ? null
        : (track.durationMs! / 1000).round();
    // Without an artist AND without a duration there is no
    // way to tell the right recording from a same-title
    // stranger, so do not guess.
    if (artist == null && durationSec == null) return null;

    if (artist != null) {
      final exact = await _get(
        Uri.parse('$_base/get').replace(
          queryParameters: {
            'track_name': title,
            'artist_name': artist,
            if (track.album != null && track.album!.trim().isNotEmpty)
              'album_name': track.album!.trim(),
            if (durationSec != null) 'duration': '$durationSec',
          },
        ),
      );
      final parsed = exact == null
          ? null
          : parseEchoLrclibCandidate(
              exact,
              trackTitle: title,
              trackArtist: artist,
              trackDurationSec: durationSec,
            );
      if (parsed != null && parsed.isSynced) return parsed;
      // Plain from the exact endpoint is kept only as a
      // fallback if search finds nothing synced.
      final plainFallback = parsed;
      final searched = await _search(title, artist, durationSec);
      return resolveEchoLyrics(primary: searched, fallback: plainFallback);
    }
    return _search(title, null, durationSec);
  }

  Future<EchoLyrics?> _search(
    String title,
    String? artist,
    int? durationSec,
  ) async {
    final body = await _getBody(
      Uri.parse('$_base/search').replace(
        queryParameters: {
          'track_name': title,
          'artist_name': ?artist,
        },
      ),
    );
    if (body == null) return null;
    Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      return null;
    }
    if (decoded is! List) return null;
    EchoLyrics? plain;
    // Bound candidate work: LRCLIB search can return many.
    for (final entry in decoded.take(20)) {
      if (entry is! Map) continue;
      final parsed = parseEchoLrclibCandidate(
        entry.cast<String, dynamic>(),
        trackTitle: title,
        trackArtist: artist,
        trackDurationSec: durationSec,
      );
      if (parsed == null) continue;
      if (parsed.isSynced) return parsed;
      plain ??= parsed;
    }
    return plain;
  }

  Future<Map<String, dynamic>?> _get(Uri uri) async {
    final body = await _getBody(uri);
    if (body == null) return null;
    try {
      final decoded = jsonDecode(body);
      return decoded is Map ? decoded.cast<String, dynamic>() : null;
    } on FormatException {
      return null;
    }
  }

  Future<String?> _getBody(Uri uri) async {
    try {
      final result = await _fetcher(uri).timeout(echoLrclibTimeout);
      if (result == null || result.status != 200) return null;
      if (result.body.length > echoLrclibMaxBodyBytes) return null;
      return result.body;
    } catch (_) {
      return null;
    }
  }

  static Future<({int status, String body})?> _defaultFetch(Uri uri) async {
    final client = http.Client();
    try {
      final request = http.Request('GET', uri)
        ..headers['User-Agent'] = 'Hutatsu (Echo lyrics)'
        ..headers['Accept'] = 'application/json';
      final response = await client
          .send(request)
          .timeout(echoLrclibTimeout);
      final bytes = <int>[];
      await for (final chunk in response.stream.timeout(
        echoLrclibTimeout,
      )) {
        bytes.addAll(chunk);
        if (bytes.length > echoLrclibMaxBodyBytes) return null;
      }
      return (
        status: response.statusCode,
        body: utf8.decode(bytes, allowMalformed: true),
      );
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }
}

/// Validates one LRCLIB candidate object and parses its
/// lyrics through the same sanitising parser as imports.
/// Returns null for instrumental, duration-mismatched
/// (>2 s when both sides known), title- or
/// artist-mismatched, or unparseable candidates. The title
/// check matters most when the track has no artist: live
/// 2026-12-21, search `track_name=Stay` returns
/// `Stay Stay Stay` (Taylor Swift, 205 s, synced) first, so
/// an artist-less 205 s track called "Stay" was handed a
/// different song's lyrics on duration alone.
EchoLyrics? parseEchoLrclibCandidate(
  Map<String, dynamic> candidate, {
  required String trackTitle,
  required String? trackArtist,
  required int? trackDurationSec,
}) {
  if (candidate['instrumental'] == true) return null;
  final duration = candidate['duration'];
  // No artist to check and no declared duration: nothing
  // ties this candidate to the track, so reject it.
  if (trackArtist == null && duration is! num) return null;
  if (trackDurationSec != null && duration is num) {
    if ((duration.round() - trackDurationSec).abs() > 2) return null;
  }
  final trackName = candidate['trackName'];
  if (trackName is! String ||
      !echoLrclibTitleMatches(trackTitle, trackName)) {
    return null;
  }
  if (trackArtist != null) {
    final artistName = candidate['artistName'];
    if (artistName is! String ||
        !echoLrclibArtistMatches(trackArtist, artistName)) {
      return null;
    }
  }
  final synced = candidate['syncedLyrics'];
  if (synced is String && synced.trim().isNotEmpty) {
    final parsed = parseEchoLyrics(synced);
    if (parsed != null && parsed.isSynced) return parsed;
  }
  final plain = candidate['plainLyrics'];
  if (plain is String && plain.trim().isNotEmpty) {
    final parsed = parseEchoLyrics(plain);
    if (parsed != null && !parsed.isSynced) return parsed;
  }
  return null;
}

/// Normalised title comparison: bracketed suffixes
/// (`(Remastered 2011)`, `[Hello, 2015]`, live-verbatim
/// LRCLIB spellings), ` - ` segments (remaster suffix or an
/// `Artist - Title` prefix), case, punctuation and Latin
/// diacritics are ignored, but the remaining core must be
/// EQUAL - containment would still accept `halo-halo` for
/// "Halo" and `Stay Stay Stay` for "Stay" (both live
/// first hits for an artist-less search, 2026-12-21).
bool echoLrclibTitleMatches(String a, String b) {
  // A part/volume/episode/disc/act number discriminates
  // different songs even when the base title is shared:
  // `Alpha - Part 2` and `Alpha - Part 3`, `Alpha - Vol. 2`
  // and `Alpha - Vol. 3`, `Alpha - Part Two` and
  // `Alpha - Part Three` (or the bracketed spellings) are
  // not the same recording, however the cores intersect
  // (review silang 32 probe). One-sided numbers keep
  // matching - LRCLIB often stores the plain title only.
  final partsA = _titlePartNumbers(a);
  final partsB = _titlePartNumbers(b);
  for (final kind in partsA.keys) {
    final other = partsB[kind];
    if (other != null && (partsA[kind] ?? const <String>{}).intersection(other).isEmpty) {
      return false;
    }
  }
  // The discriminator KIND itself discriminates, numbered
  // or not (review silang 35): `Alpha - Opening` matched
  // `Alpha - Ending`, `Opening 1` matched `Ending 1` and
  // `Outtake 1` matched `Take 1`, because only same-kind
  // numbers were compared and the shared core `alpha`
  // carried the match - an opening and an ending of one
  // work are different songs with different lyrics. Both
  // sides naming a discriminator kind with no kind in
  // common is a different recording; one-sided kinds keep
  // matching the plain title LRCLIB usually stores.
  final kindsA = _titleDiscriminatorKinds(a, partsA);
  final kindsB = _titleDiscriminatorKinds(b, partsB);
  if (kindsA.isNotEmpty &&
      kindsB.isNotEmpty &&
      kindsA.intersection(kindsB).isEmpty) {
    return false;
  }
  final coresA = _titleCores(a);
  final coresB = _titleCores(b);
  if (coresA.isEmpty || coresB.isEmpty) return false;
  final shared = coresA.intersection(coresB);
  if (shared.isEmpty) return false;
  // A shared core that is only a generic word proves
  // nothing when either title has a real core besides
  // it: `Alpha - Ed` and `Beta - Ed` share `ed`, and
  // `Alpha - Ed` is not the whole title `Ed` (review
  // silang 36, segmen generik-tunggal). Two titles that
  // are ONLY generic (`Live`/`Live`, `OP`/`OP`) still
  // match themselves through the generic-core fallback.
  bool hasRealCore(Set<String> cores) =>
      cores.any((c) => !_genericTitleWords.contains(c));
  if (shared.every(_genericTitleWords.contains) &&
      (hasRealCore(coresA) || hasRealCore(coresB))) {
    return false;
  }
  return true;
}

const Map<String, int> _romanPartNumbers = {
  'i': 1,
  'ii': 2,
  'iii': 3,
  'iv': 4,
  'v': 5,
  'vi': 6,
  'vii': 7,
  'viii': 8,
  'ix': 9,
  'x': 10,
  'xi': 11,
  'xii': 12,
};

const Map<String, String> _discriminatorKinds = {
  'part': 'part',
  'pt': 'part',
  'chapter': 'part',
  'vol': 'vol',
  'volume': 'vol',
  'episode': 'episode',
  'ep': 'episode',
  'disc': 'disc',
  'disk': 'disc',
  'act': 'act',
  // `Take 1` and `Take 2` are different recordings of the
  // same song (review silang 33); one-sided takes still
  // match the plain title LRCLIB usually stores.
  'take': 'take',
  // Same discriminator family, audit siklus 34:
  // `Session 1`/`Session 2` and `Version 2`/`Version 3`
  // are different recordings of one song.
  'session': 'session',
  'version': 'version',
  // Audit siklus 35, same family: `Outtake 1`/`Outtake 2`
  // (live LRCLIB spelling) and anime `Opening 1`/
  // `Ending 2` are different recordings of one work.
  'outtake': 'outtake',
  'opening': 'opening',
  'ending': 'ending',
  // Anime shorthand for the same two kinds (live LRCLIB
  // 2026-12-21: `DYNAMITE EXPLOSION [OP Theme]`,
  // `Parade [ED Theme]`): `OP 1` is `Opening 1`, never
  // `Ending 1`.
  'op': 'opening',
  'ed': 'ending',
};

const Map<String, int> _wordPartNumbers = {
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
  'eleven': 11,
  'twelve': 12,
};

Map<String, Set<int>> _titlePartNumbers(String raw) {
  final words = raw
      .toLowerCase()
      .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
      .where((w) => w.isNotEmpty)
      .toList();
  final parts = <String, Set<int>>{};
  for (var i = 0; i + 1 < words.length; i++) {
    // `A-Side`/`Side B`: the side letter discriminates
    // like a number (audit siklus 34).
    if ((words[i] == 'a' || words[i] == 'b') &&
        words[i + 1] == 'side') {
      parts.putIfAbsent('side', () => <int>{}).add(
        words[i] == 'a' ? 1 : 2,
      );
      continue;
    }
    if (words[i] == 'side' &&
        (words[i + 1] == 'a' || words[i + 1] == 'b')) {
      parts.putIfAbsent('side', () => <int>{}).add(
        words[i + 1] == 'a' ? 1 : 2,
      );
      continue;
    }
    final kind = _discriminatorKinds[words[i]];
    if (kind == null) continue;
    final n = int.tryParse(words[i + 1]) ??
        _romanPartNumbers[words[i + 1]] ??
        _wordPartNumbers[words[i + 1]];
    if (n != null) parts.putIfAbsent(kind, () => <int>{}).add(n);
  }
  return parts;
}

/// Discriminator kinds a title names, numbered (from
/// [_titlePartNumbers]) or bare: a descriptor segment -
/// after ` - `, bracketed, or leading before another
/// segment - made only of generic/number words that
/// carries a kind word (`Alpha - Opening`, `Alpha
/// (Ending)`, `Opening - Alpha`, `Alpha - Alternate
/// Take`). A subtitle merely containing the word (`Alpha
/// - Part of Your World`) names no kind, and a whole
/// title that IS the kind (`Opening`) is judged by its
/// generic core, not here.
Set<String> _titleDiscriminatorKinds(
  String raw,
  Map<String, Set<int>> parts,
) {
  final kinds = {...parts.keys};
  final bracketed = [
    for (final m in RegExp(r'\(([^)]*)\)|\[([^\]]*)\]|\{([^}]*)\}')
        .allMatches(raw))
      m.group(1) ?? m.group(2) ?? m.group(3) ?? '',
  ];
  final unbracketed = raw
      .replaceAll(RegExp(r'\([^)]*\)'), ' ')
      .replaceAll(RegExp(r'\[[^\]]*\]'), ' ')
      .replaceAll(RegExp(r'\{[^}]*\}'), ' ');
  final segments = unbracketed.split(RegExp(r'\s[-\u2013\u2014]\s'));
  final candidates = <(String, bool)>[
    for (final segment in bracketed) (segment, false),
    for (var i = 0; i < segments.length; i++)
      if (i > 0 || segments.length > 1) (segments[i], i == 0),
  ];
  // Anime descriptor phrases name a kind too: a theme
  // song and an insert song of one work are different
  // songs (`Alpha - Theme Song` matched `Alpha -
  // Insert Song` on the shared core, audit siklus 36).
  const phraseKinds = {
    'character theme song': 'character',
    'theme song': 'theme',
    'main theme': 'theme',
    'insert song': 'insert',
    'character song': 'character',
    'opening theme': 'opening',
    'op theme': 'opening',
    'ending theme': 'ending',
    'ed theme': 'ending',
  };
  for (final (segment, isFirst) in candidates) {
    final words = segment
        .toLowerCase()
        .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) continue;
    final phraseKind = phraseKinds[words.join(' ')];
    if (phraseKind != null) kinds.add(phraseKind);
    // A descriptor segment ENDING in a phrase names
    // that kind too, longest phrase first so
    // `... Character Theme Song` (live LRCLIB
    // 2026-12-22: `Wish You - Lucia: Inverse Crown
    // Character Theme Song`) is character, not theme.
    // The exact suffix `Character Song` itself was
    // NOT proven in that probe (no exact segment in
    // 20 hits); it stays below as a fail-closed
    // family member, not as a proven spelling.
    for (final entry in phraseKinds.entries) {
      final phraseWords = entry.key.split(' ');
      if (words.length > phraseWords.length &&
          words.sublist(words.length - phraseWords.length).join(' ') ==
              entry.key &&
          _isDescriptorTitleSegment(segment, isFirst: false)) {
        kinds.add(entry.value);
        break;
      }
    }
    bool genericWord(String w) =>
        _genericTitleWords.contains(w) || int.tryParse(w) != null;
    if (words.every(genericWord)) {
      for (final w in words) {
        final kind = _discriminatorKinds[w];
        if (kind != null) kinds.add(kind);
      }
      if (words.contains('side')) kinds.add('side');
      continue;
    }
    // A descriptor segment ending in a kind word names
    // that kind even with a name in front (`Taylor's
    // Version` vs `Take 1`, audit siklus 36); a
    // subtitle merely starting with one (`Part of Your
    // World`) does not.
    if (!isFirst && _isDescriptorTitleSegment(segment, isFirst: false)) {
      final kind = _discriminatorKinds[words.last];
      if (kind != null) kinds.add(kind);
    }
  }
  return kinds;
}

Set<String> _titleCores(String raw) {
  final unbracketed = raw
      .replaceAll(RegExp(r'\([^)]*\)'), ' ')
      .replaceAll(RegExp(r'\[[^\]]*\]'), ' ')
      .replaceAll(RegExp(r'\{[^}]*\}'), ' ');
  final segments = unbracketed.split(RegExp(r'\s[-\u2013\u2014]\s'));
  final cores = <String>{};
  final genericCores = <String>{};
  for (var i = 0; i < segments.length; i++) {
    final core = _normaliseArtist(segments[i]);
    if (core.isEmpty) continue;
    // A generic descriptor segment (`Live`, `Remastered 2011`,
    // `Live at Wembley`) is shared by countless different songs,
    // so it must never be the segment that makes two titles
    // match: `Stay - Live` vs `Other Song - Live` intersected
    // on `live` alone (review probe, 2026-12-21). LRCLIB really
    // spells candidates this way (`Stay - Live`, live-verified
    // the same day), so the segment is dropped, not the title.
    if (_isDescriptorTitleSegment(segments[i], isFirst: i == 0)) {
      genericCores.add(core);
    } else {
      cores.add(core);
    }
  }
  if (cores.isNotEmpty) return cores;
  if (genericCores.isNotEmpty) {
    // The title IS only a descriptor (a song actually called
    // "Live"): it can still match itself, nothing else.
    return genericCores;
  }
  // A title that is only a bracket, e.g. "(Intro)":
  // fall back to the whole spelling rather than nothing.
  final whole = _normaliseArtist(raw);
  if (whole.isNotEmpty) cores.add(whole);
  return cores;
}

const Set<String> _genericTitleWords = {
  'live',
  'remaster',
  'remastered',
  'acoustic',
  'instrumental',
  'version',
  'edit',
  'mix',
  'remix',
  'radio',
  'single',
  'album',
  'deluxe',
  'bonus',
  'track',
  'demo',
  'reprise',
  'mono',
  'stereo',
  'explicit',
  'clean',
  'original',
  'extended',
  'karaoke',
  'cover',
  'tribute',
  'sped',
  'up',
  'unplugged',
  'nightcore',
  'recorded',
  'part',
  'pt',
  'chapter',
  'movie',
  'film',
  'soundtrack',
  'slowed',
  'reverb',
  'vol',
  'volume',
  'episode',
  'ep',
  'disc',
  'disk',
  'act',
  'vault',
  'feat',
  'ft',
  'featuring',
  'rework',
  'bootleg',
  // Review silang 33 probe: upload/format descriptors
  // (`8D Audio`, `Bass Boosted`, `Official Audio`,
  // `Visualizer`, `Lyrics`, `Spatial Audio`), recording
  // descriptors (`Alternate Take`, `Hidden Track`,
  // `B-Side`, `Session`) and form descriptors (`Mashup`,
  // `VIP`, `Dub`, `Skit`, `Freestyle`, `Cypher`) were
  // still a shared core across different songs. LRCLIB
  // really spells candidates this way, bracketed and
  // after ` - ` (live 2026-12-21: `(8D Audio)`,
  // `[Bass Boosted]`, `(Official Audio)`,
  // `(Alternate Take)`, `Wasteland - Alternate Take`,
  // `(Hidden Track)`, `(Spatial Audio)`, `- Lyrics`).
  // As a whole title they stay matchable through the
  // generic-core fallback (`VIP`, `B-Side`, `Freestyle`
  // and `Cypher` are also real song titles, same probe).
  '8d',
  'audio',
  'official',
  'visualizer',
  'lyrics',
  'lyric',
  'mashup',
  'vip',
  'dub',
  'skit',
  'freestyle',
  'cypher',
  'session',
  'sessions',
  'take',
  'alternate',
  'hidden',
  'spatial',
  'boosted',
  'bass',
  'side',
  'a',
  'b',
  // Review silang 34 probe: format/upload descriptors
  // (`Music Video`, `Dolby Atmos`, `Hi-Res`, `Lossless`,
  // `Vinyl/CD/Web Rip`, `AI Cover`), arrangement
  // descriptors (`Orchestral`, `Outtake`, `Backing
  // Track`, `Minus One`) and anime-size descriptors
  // (`TV Size`, `Full Size`, `Opening`, `Ending`) were
  // still a shared core across different songs. LRCLIB
  // really spells candidates this way (live 2026-12-21:
  // `(Music Video)`, `(Orchestral)`, `(Outtake)`,
  // `(Dolby Atmos)`, `(Vinyl Rip)`, `Zivot Moj - CD
  // Rip`, `(AI Cover)`, `- backing track`, `(Minus
  // One)`, `- TV Size`, `(Full Size)`); `Outtake`,
  // `Lossless`, `Full Size`, `Opening` and `Ending`
  // are also real whole titles and stay matchable
  // through the generic-core fallback. Short format
  // words (`hi`, `res`, `cd`, `web`, `ai`, `tv`) are
  // generic only, never markers, so a title segment
  // merely containing them (`Say Hi`) keeps its core;
  // `full`/`one` are not generic at all (`Full Moon`,
  // `One More Time` are titles) - `Full Size` drops
  // via the `size` marker, `Minus One` via `minus`.
  'music',
  'video',
  'orchestral',
  'outtake',
  'outtakes',
  'dolby',
  'atmos',
  'hi',
  'res',
  'hires',
  'lossless',
  'vinyl',
  'cd',
  'web',
  'rip',
  'ai',
  'backing',
  'minus',
  'tv',
  'opening',
  'ending',
  // Review silang 35 family, probe live LRCLIB
  // 2026-12-21 before coding: `Clear Mind (Insert
  // Song)`, `DYNAMITE EXPLOSION [OP Theme]`, `Parade
  // [ED Theme]`, `BURNING (432Hz)`, `Daisy (speed up)`,
  // `(Phonk)`, `295 LoFi - LoFi`, `Despacito (Piano
  // Cover)`, `Stay (Guitar Cover)`, `Prisoner (Vocal
  // Cover)`, `Proud (String Quartet)`, `2U - Symphonic`,
  // `Poppin' - Acappella`, `(Off Vocal)`, `Favorite
  // Band - voice memo`, `Colocao - Tiny Desk`, `so
  // bitter - daycore`, `Holes (Anniversary Edition)`,
  // `Blackbird (Special Edition)`, `Drown (Synthwave)`,
  // `(Earrape)`, `09 - Muffled`, `HIP (Inst.)`,
  // Short/common words
  // (`op`, `ed`, `theme`, `piano`, `guitar`,
  // `vocal`, `off`, `inst`, `hz`, `lo`, `fi`) are
  // generic only, never markers, so a segment merely
  // containing them keeps its core; `OP`/`Ed`/`Theme
  // Song`/`Piano`-family words are also whole titles
  // and stay matchable through the generic-core
  // fallback. `song` is deliberately NOT generic: it
  // ate the first segment of `Song A - Re-recorded`
  // vs `Song B - Re-recorded` (existing test) - `Theme
  // Song`/`Insert Song` drop via their markers.
  // Multiword phrases whose words are common
  // title words (`Tiny Desk`, `Voice Memo`, `Speed
  // Up`, `String Quartet`, `Drama CD`) are matched as
  // phrases below, not by genericising `tiny`/`voice`/
  // `speed`/`string`/`drama`. Unproven as suffixes in
  // the probe and deliberately NOT added: `Dance
  // Cover`, `Chipmunk`,
  // `Soundcheck`, `Surround`, `Vaporwave`, `Rain
  // Sounds`, `Limited/Collector Edition`, instrument
  // words beyond piano/guitar (`Violin`, `Cello`,
  // `Flute`... whole titles only), `Underwater`,
  // `Dirty`, `HQ`/`HD`.
  'op',
  'ed',
  'theme',
  'insert',
  'edition',
  'piano',
  'guitar',
  'vocal',
  'off',
  'inst',
  'hz',
  '432hz',
  'lo',
  'fi',
  'lofi',
  'symphonic',
  'acappella',
  'cappella',
  'rehearsal',
  'daycore',
  'synthwave',
  'earrape',
  'muffled',
  'phonk',
  'choir',
  'quartet',
  'intro',
  'outro',
  'interlude',
  'at',
  'the',
  'in',
  'on',
  'of',
  'and',
};

/// Strong descriptor markers: a non-first segment carrying one
/// of these anywhere describes the recording/version, not the
/// song - `Taylor's Version`, `DJ Snake Remix`, `From The
/// Movie`, `Part 2`. Left as cores they intersect across
/// different songs (`Love Story - Taylor's Version` matched
/// `You Belong With Me - Taylor's Version`, review probe
/// 2026-12-21). LRCLIB itself stores these bracketed
/// (`Love Story (Taylor's Version)`, live-verified the same
/// day); track metadata spells them after ` - `, so dropping
/// the segment keeps the same-song match and kills the
/// cross-song one.
const Set<String> _descriptorMarkers = {
  'version',
  'remix',
  'unplugged',
  'nightcore',
  'recorded',
  'movie',
  'film',
  'soundtrack',
  // Review silang 32 probe: these suffixes were still a
  // shared core across different songs (`Alpha - DJ Snake
  // Edit` matched `Beta - DJ Snake Edit`, `Teeth - Live
  // From The Vault` and `Easier - Live From The Vault`
  // are both real LRCLIB spellings, live-verified
  // 2026-12-21, as are bracketed `(Club Mix)` and
  // `(feat. ...)` suffixes).
  'edit',
  'mix',
  'tribute',
  'vault',
  'feat',
  'ft',
  'featuring',
  'rework',
  'bootleg',
  // Review silang 33, same family: a non-first segment
  // carrying one of these anywhere (`DJ Snake Mashup`,
  // `Studio Take`, `Official Visualizer`) describes the
  // upload/recording, not the song.
  '8d',
  'audio',
  'official',
  'visualizer',
  'lyrics',
  'lyric',
  'mashup',
  'vip',
  'dub',
  'skit',
  'freestyle',
  'cypher',
  'session',
  'sessions',
  'take',
  'alternate',
  'hidden',
  'spatial',
  'boosted',
  'bass',
  'side',
  // Review silang 34, same family: a non-first segment
  // carrying one of these anywhere (`Official Music
  // Video`, `Studio Outtake`, `Papa Roach AI Cover`
  // via `cover`+`ai` generic) describes the upload/
  // arrangement, not the song.
  'music',
  'video',
  'orchestral',
  'outtake',
  'outtakes',
  'dolby',
  'atmos',
  'hires',
  'lossless',
  'vinyl',
  'rip',
  'backing',
  'minus',
  'size',
  'opening',
  'ending',
  // Review silang 35, same family: `cover` was generic
  // only, so `Alpha - Piano Cover` kept a shared core
  // (the siklus 35 comment claiming otherwise was
  // wrong); `edition`/`theme`/`insert` likewise carry
  // the descriptor wherever they sit in the segment
  // (`Anniversary Edition`, `Main Theme`, `Insert
  // Song`), as do the strong single-word descriptors
  // probed live above.
  'cover',
  'edition',
  'theme',
  'insert',
  '432hz',
  'lofi',
  'symphonic',
  'acappella',
  'cappella',
  'rehearsal',
  'daycore',
  'synthwave',
  'earrape',
  'muffled',
  'phonk',
  'choir',
  'quartet',
};

/// Descriptor phrases whose words are common title words
/// on their own: a non-first segment that is the phrase,
/// or the phrase plus generic/number words (`Tiny Desk
/// 2`, `Voice Memo Version`), describes the recording.
/// As a whole title (`Tiny Desk`, `Voice Memo`, `Speed
/// Up` are real LRCLIB titles) the phrase keeps its
/// core and matches itself.
// `character song` is the one fail-closed exception
// to proven-only: probe live 2026-12-22 found no
// exact `Character Song` segment, only the family
// spelling `... Character Theme Song` (above), so
// the phrase is kept solely so two different songs
// cannot share a `charactersong` core and a
// character song cannot borrow insert/theme
// lyrics; it still matches its own plain title and
// itself as a whole title. The siklus 36 comment
// claiming it was not added was wrong (review
// silang 36).
const Set<String> _descriptorPhrases = {
  'character theme song',
  'tiny desk',
  'voice memo',
  'speed up',
  'string quartet',
  'drama cd',
  'off vocal',
  'theme song',
  'insert song',
  'character song',
  'opening theme',
  'ending theme',
  'main theme',
  'op theme',
  'ed theme',
};

/// Generic words whose SINGLE-word segment was not
/// proven a descriptor suffix live (probe LRCLIB
/// 2026-12-22: `OP`/`Ed`/`Piano`/`Guitar`/`Vocal`
/// appear as whole titles or artist prefixes -
/// `Ed Sheeran - Perfect` - never as a lone suffix
/// segment; `Theme` and `Inst` singles ARE proven:
/// `Knight Rider - Theme`, `HIP (Inst.)`, a title
/// ending `- Inst.`). A lone segment of one of
/// these words is therefore a subtitle/name core,
/// not a dropped descriptor: `Alpha - Ed` keeps
/// `ed` beside `alpha`, and the shared-generic-core
/// guard in [echoLrclibTitleMatches] stops
/// `Alpha - Ed` matching `Beta - Ed` or the whole
/// title `Ed`. Proven multiword forms still drop
/// (`OP Theme`, `Piano Cover`, `Off Vocal` via
/// phrase/marker).
const Set<String> _unprovenGenericSingles = {
  'op',
  'ed',
  'piano',
  'guitar',
  'vocal',
  'off',
  'hz',
  'lo',
  'fi',
};

bool _isDescriptorTitleSegment(String segment, {required bool isFirst}) {
  final words = segment
      .toLowerCase()
      .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return false;
  bool genericWord(String w) =>
      _genericTitleWords.contains(w) || int.tryParse(w) != null;
  if (!isFirst &&
      words.length == 1 &&
      _unprovenGenericSingles.contains(words.single)) {
    return false;
  }
  if (words.every(genericWord)) return true;
  if (isFirst) return false;
  // Descriptor phrase (`Tiny Desk`, `Voice Memo`,
  // `Speed Up`) alone or with generic/number words
  // after it; a longer title segment starting with the
  // phrase words (`Tiny Desk Concert` is a segment
  // title of its own) keeps its core unless a marker
  // below catches it.
  for (final phrase in _descriptorPhrases) {
    final phraseWords = phrase.split(' ');
    if (words.length >= phraseWords.length &&
        words.take(phraseWords.length).join(' ') == phrase &&
        words.skip(phraseWords.length).every(genericWord)) {
      return true;
    }
  }
  // A suffix segment opening with a descriptor describes the
  // recording, not the song (`Live at Wembley`, `Acoustic
  // Sessions`); a first segment keeps its words (`Live
  // Forever` is a title, not a descriptor).
  if (genericWord(words.first)) return true;
  if (words.any(_descriptorMarkers.contains)) return true;
  // `Part 2` / `Pt. II` / `Vol. 2` / `Episode 2` /
  // `Disc 2` / `Act 2` / `Part Two` as a suffix segment.
  if (words.length >= 2 &&
      _discriminatorKinds.containsKey(words.first) &&
      (int.tryParse(words[1]) != null ||
          _romanPartNumbers.containsKey(words[1]) ||
          _wordPartNumbers.containsKey(words[1]))) {
    return true;
  }
  return false;
}

/// Normalised artist comparison: case/punctuation/feature
/// suffixes ignored, containment either way counts (e.g.
/// "Artist" vs "Artist feat. Guest"). Letters and numbers
/// of EVERY script are kept: the old [^a-z0-9] strip erased
/// a Japanese/Korean/Cyrillic artist name entirely, so it
/// normalised to empty and never matched - LRCLIB holds
/// synced lyrics for e.g. the exact Japanese artist
/// (verified live 2026-12-21, search + get both 200 with
/// synced lyrics) yet the sheet rejected every candidate
/// and showed no lyrics. Same Unicode classes the player
/// lyrics source already uses.
bool echoLrclibArtistMatches(String a, String b) {
  final na = _normaliseArtist(a);
  final nb = _normaliseArtist(b);
  if (na.isEmpty || nb.isEmpty) return false;
  if (na == nb) return true;
  // Containment with a 1-char name matches almost anyone.
  if (na.length < 2 || nb.length < 2) return false;
  return na.contains(nb) || nb.contains(na);
}

String _normaliseArtist(String raw) {
  var text = raw.toLowerCase();
  for (final marker in [' feat.', ' feat ', ' ft.', ' ft ', ' featuring ']) {
    final at = text.indexOf(marker);
    if (at > 0) text = text.substring(0, at);
  }
  // Fold Latin diacritics to their base letters: track
  // metadata very often spells the artist in plain ASCII
  // ("Beyonce", "Bjork", "Motorhead") while LRCLIB stores
  // the accented spelling ("Beyoncé", "Björk", "Motörhead")
  // - verified live 2026-12-21, search and get for the ASCII
  // spelling both return the accented candidate WITH synced
  // lyrics, yet the comparison kept é/ö distinct from e/o,
  // containment failed, and every candidate was rejected.
  // Combining marks are dropped too, so a decomposed (NFD)
  // spelling from file metadata matches the precomposed
  // one LRCLIB returns. Non-Latin scripts are untouched:
  // only the Latin letters below fold, everything else
  // keeps its identity (isi ulang 25).
  final folded = StringBuffer();
  for (final rune in text.runes) {
    if (rune >= 0x0300 && rune <= 0x036F) continue;
    folded.write(_latinFold[String.fromCharCode(rune)] ??
        String.fromCharCode(rune));
  }
  return folded
      .toString()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
}

/// Latin letters with diacritics (already lower-cased) ->
/// base spelling, for artist comparison only.
const Map<String, String> _latinFold = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a',
  'ā': 'a', 'ă': 'a', 'ą': 'a', 'ǎ': 'a', 'ȁ': 'a', 'ȃ': 'a',
  'ạ': 'a', 'ả': 'a', 'ấ': 'a', 'ầ': 'a', 'ẩ': 'a', 'ẫ': 'a',
  'ậ': 'a', 'ắ': 'a', 'ằ': 'a', 'ẳ': 'a', 'ẵ': 'a', 'ặ': 'a',
  'æ': 'ae', 'ǽ': 'ae',
  'ç': 'c', 'ć': 'c', 'ĉ': 'c', 'ċ': 'c', 'č': 'c',
  'ď': 'd', 'đ': 'd', 'ð': 'd',
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ĕ': 'e',
  'ė': 'e', 'ę': 'e', 'ě': 'e', 'ȅ': 'e', 'ȇ': 'e', 'ẹ': 'e',
  'ẻ': 'e', 'ẽ': 'e', 'ế': 'e', 'ề': 'e', 'ể': 'e', 'ễ': 'e',
  'ệ': 'e',
  'ĝ': 'g', 'ğ': 'g', 'ġ': 'g', 'ģ': 'g', 'ǧ': 'g',
  'ĥ': 'h', 'ħ': 'h', 'ȟ': 'h', 'ḥ': 'h',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ĩ': 'i', 'ī': 'i',
  'ĭ': 'i', 'į': 'i', 'ı': 'i', 'ị': 'i', 'ỉ': 'i',
  'ĳ': 'ij',
  'ĵ': 'j', 'ǰ': 'j',
  'ķ': 'k', 'ǩ': 'k',
  'ĺ': 'l', 'ļ': 'l', 'ľ': 'l', 'ŀ': 'l', 'ł': 'l',
  'ñ': 'n', 'ń': 'n', 'ņ': 'n', 'ň': 'n', 'ŋ': 'n', 'ṇ': 'n',
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o',
  'ō': 'o', 'ŏ': 'o', 'ő': 'o', 'ǒ': 'o', 'ȍ': 'o', 'ȏ': 'o',
  'ọ': 'o', 'ỏ': 'o', 'ố': 'o', 'ồ': 'o', 'ổ': 'o', 'ỗ': 'o',
  'ộ': 'o', 'ớ': 'o', 'ờ': 'o', 'ở': 'o', 'ỡ': 'o', 'ợ': 'o',
  'œ': 'oe',
  'ŕ': 'r', 'ŗ': 'r', 'ř': 'r', 'ȑ': 'r', 'ȓ': 'r',
  'ś': 's', 'ŝ': 's', 'ş': 's', 'š': 's', 'ș': 's', 'ṣ': 's',
  'ß': 'ss',
  'ţ': 't', 'ť': 't', 'ŧ': 't', 'ț': 't', 'ṭ': 't',
  'þ': 'th',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ũ': 'u', 'ū': 'u',
  'ŭ': 'u', 'ů': 'u', 'ű': 'u', 'ų': 'u', 'ǔ': 'u', 'ȕ': 'u',
  'ȗ': 'u', 'ụ': 'u', 'ủ': 'u', 'ứ': 'u', 'ừ': 'u', 'ử': 'u',
  'ữ': 'u', 'ự': 'u',
  'ŵ': 'w',
  'ý': 'y', 'ÿ': 'y', 'ŷ': 'y', 'ỳ': 'y', 'ỵ': 'y', 'ỷ': 'y',
  'ỹ': 'y',
  'ź': 'z', 'ż': 'z', 'ž': 'z',
};
