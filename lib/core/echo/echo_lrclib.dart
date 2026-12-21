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
/// candidate whose artist does not match is rejected even
/// when the title matches. Instrumental tracks return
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
/// (>2 s when both sides known), artist-mismatched, or
/// unparseable candidates.
EchoLyrics? parseEchoLrclibCandidate(
  Map<String, dynamic> candidate, {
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
  return text.replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
}
