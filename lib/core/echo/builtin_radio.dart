import 'dart:convert';
import 'dart:io';

import 'echo_track.dart';

/// Built-in radio catalog (P0 RB5): a fresh install with zero
/// input must still offer playable audio. The Echo extension
/// index the owner supplied lists Radio Browser
/// (radio_browser, https://www.radio-browser.info); its public
/// API needs no account and returns real stations with direct
/// stream URLs, verified live 2026-12-21 (topvote list +
/// audio/mpeg stream bytes). This is the same source the Echo
/// extension wraps, reached directly so the dashboard is not
/// empty while no extension repo has been added/enabled yet.
/// Extension catalogs remain untouched in their own shelves.
const String builtinRadioExtensionKey = 'builtin@radio_browser';

/// Official Radio Browser API mirrors, in try order. Live
/// 2026-12-21: `all.api.radio-browser.info/json/servers`
/// lists exactly de1 + fi1; both answered the jazz search
/// (100 raw, 30/58 https-ok) and fi1's first https stream
/// returned 200 audio/aacp bytes. Legacy nl1 no longer
/// resolves in DNS and at1 serves a stale database, so
/// neither is a fallback. A single hardcoded host meant one
/// mirror outage emptied the fresh-install Echo shelf even
/// though the source itself was up.
const List<String> builtinRadioHosts = [
  'de1.api.radio-browser.info',
  'fi1.api.radio-browser.info',
];

bool isBuiltinRadioTrack(EchoTrack track) =>
    track.extensionKey == builtinRadioExtensionKey;

/// Direct stream URL carried by a built-in radio track, or
/// null when the payload is missing/not https. Playback must
/// never open a cleartext or malformed URL from a payload.
String? builtinRadioStreamUrl(EchoTrack track) {
  final raw = track.trackJson['streamUrl'];
  if (raw is! String) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
    return null;
  }
  return raw;
}

/// Parses one Radio Browser station list payload into tracks.
/// Stations are dropped when: name/stream missing, stream not
/// https, or broken flag set. Tags never drop a station: the
/// age gate is deleted (owner 2026-12-20) and the old adult-tag
/// filter also dropped every mainstream "adult contemporary"
/// station (live 2026-12-21: 42/42 https-ok stations for that
/// tag, streams verified 206 audio).
/// Pure and total: malformed entries never throw.
/// Raw stations requested per top-voted page. Most top-voted
/// stations are cleartext-only (live 2026-12-21: offset 0/100/200
/// of 100 raw yielded 27/22/40 https-ok, overlap 0), so paging
/// must advance by this raw size, never by the https shelf size.
const int builtinRadioRawPageSize = 100;

List<EchoTrack> parseBuiltinRadioStations(
  Object? decoded, {
  int limit = 30,
}) {
  if (decoded is! List) return const [];
  final tracks = <EchoTrack>[];
  final seen = <String>{};
  for (final entry in decoded) {
    if (entry is! Map) continue;
    final name = entry['name'];
    final stream = entry['url_resolved'] ?? entry['url'];
    final uuid = entry['stationuuid'];
    if (name is! String || name.trim().isEmpty) continue;
    if (stream is! String) continue;
    final uri = Uri.tryParse(stream);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      continue;
    }
    if (entry['lastcheckok'] == 0) continue;
    final id = uuid is String && uuid.isNotEmpty ? uuid : stream;
    if (!seen.add(id)) continue;
    final country = '${entry['country'] ?? ''}'.trim();
    final codec = '${entry['codec'] ?? ''}'.trim();
    final bitrate = entry['bitrate'];
    final cover = entry['favicon'];
    tracks.add(
      EchoTrack(
        extensionKey: builtinRadioExtensionKey,
        id: id,
        title: name.trim(),
        artists: [
          if (country.isNotEmpty) country,
          if (codec.isNotEmpty)
            bitrate is num && bitrate > 0
                ? '$codec ${bitrate.toInt()} kbps'
                : codec,
        ],
        album: 'Radio Browser',
        coverUrl: cover is String && cover.startsWith('https://')
            ? cover
            : null,
        trackJson: {'streamUrl': stream},
      ),
    );
    if (tracks.length >= limit) break;
  }
  return tracks;
}

/// Appends a radio page, dropping station ids already on the
/// shelf (votes can shift between pages).
List<EchoTrack> mergeBuiltinRadioStations(
  List<EchoTrack> existing,
  List<EchoTrack> page,
) {
  final seen = {for (final t in existing) t.id};
  return [
    ...existing,
    for (final t in page)
      if (seen.add(t.id)) t,
  ];
}

/// Top-voted page endpoint. The search endpoint is the one
/// that supports `offset`; `topvote/60` had no paging and
/// yielded only 18 https stations live, so the shelf ended
/// there however many stations exist.
Uri builtinRadioTopUri(
  int offset, {
  String host = 'de1.api.radio-browser.info',
}) => Uri.https(host, '/json/stations/search', {
  'hidebroken': 'true',
  'order': 'votes',
  'reverse': 'true',
  'limit': '$builtinRadioRawPageSize',
  'offset': '${offset < 0 ? 0 : offset}',
});

/// Search endpoint for [query]. Radio Browser has no
/// https-only filter and its top-voted matches are often
/// cleartext-only (verified live 2026-12-21: name=jazz
/// limit=5 yielded 0 https stations, limit=100 yielded 30),
/// so search must over-fetch and let the parser drop every
/// non-https stream instead of showing an empty result.
Uri builtinRadioSearchUri(
  String query, {
  int offset = 0,
  String host = 'de1.api.radio-browser.info',
}) => _builtinRadioSearchUri(query, offset: offset, host: host, field: 'name');

/// Tag search endpoint for [query]. Most stations are found
/// by what they play, not by their name: verified live
/// 2026-12-21, name=lofi yielded 22 https stations while
/// tag=lofi yielded 61 (49 of them tag-only, first stream
/// 200 audio/mpeg), and name=anime 25 vs tag=anime 49
/// (39 tag-only). Searching by name alone hid most of the
/// catalog behind a query the user naturally types.
Uri builtinRadioTagSearchUri(
  String query, {
  int offset = 0,
  String host = 'de1.api.radio-browser.info',
}) => _builtinRadioSearchUri(query, offset: offset, host: host, field: 'tag');

Uri _builtinRadioSearchUri(
  String query, {
  required int offset,
  required String host,
  required String field,
}) => Uri.https(
  host,
  '/json/stations/search',
  {
    field: query.trim(),
    'hidebroken': 'true',
    'order': 'votes',
    'reverse': 'true',
    'limit': '$builtinRadioRawPageSize',
    'offset': '${offset < 0 ? 0 : offset}',
  },
);

/// Local filter over already-loaded stations: title, country/
/// codec line and album, case-insensitive. An empty query
/// keeps the whole shelf. Pure, so typing filters instantly
/// before any network search runs.
List<EchoTrack> filterBuiltinRadioStations(
  List<EchoTrack> stations,
  String query,
) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return stations;
  return [
    for (final station in stations)
      if (station.title.toLowerCase().contains(q) ||
          station.artistLine.toLowerCase().contains(q) ||
          (station.album ?? '').toLowerCase().contains(q))
        station,
  ];
}

/// Fetches the current top-voted stations. Throws on network
/// or HTTP failure so the dashboard can show an honest error
/// with retry instead of a silent empty shelf.
Future<List<EchoTrack>> fetchBuiltinRadioStations({
  int offset = 0,
  HttpClient? client,
  Duration timeout = const Duration(seconds: 15),
  List<String> hosts = builtinRadioHosts,
}) => _fetchBuiltinRadio(
  (host) => builtinRadioTopUri(offset, host: host),
  client: client,
  timeout: timeout,
  hosts: hosts,
  // A raw page of 100 can hold more https stations than the
  // search cap; paging must not silently drop the tail.
  parseLimit: builtinRadioRawPageSize,
  allowEmpty: offset > 0,
);

/// Searches Radio Browser by station name AND tag, merged
/// name-first with duplicate station ids dropped (live
/// 2026-12-21: tag-only https stations were 49 of 61 for
/// lofi and 39 of 49 for anime, so name-only search hid
/// most matches). An empty query returns no stations
/// without touching the network. One side failing never
/// hides the other side's real results; both failing
/// throws so the dashboard can say so honestly instead of
/// pretending nothing matched. Pages advance by the raw
/// page size on both endpoints like the top-voted shelf:
/// live 2026-12-21 name=jazz offset 0/100/200 yielded
/// 30/50/58 https stations with zero overlap, so a single
/// page silently hid most matches and the 30 cap would
/// truncate every later page.
Future<List<EchoTrack>> searchBuiltinRadioStations(
  String query, {
  int offset = 0,
  HttpClient? client,
  Duration timeout = const Duration(seconds: 15),
  List<String> hosts = builtinRadioHosts,
}) {
  if (query.trim().isEmpty) return Future.value(const []);
  Future<List<EchoTrack>> page(
    Uri Function(String host) uriForHost,
  ) => _fetchBuiltinRadio(
    uriForHost,
    client: client,
    timeout: timeout,
    hosts: hosts,
    allowEmpty: true,
    parseLimit: builtinRadioRawPageSize,
  );
  return resolveBuiltinRadioSearchPages(
    page((host) => builtinRadioSearchUri(query, offset: offset, host: host)),
    page(
      (host) => builtinRadioTagSearchUri(query, offset: offset, host: host),
    ),
  );
}

/// Merges the name and tag pages of one radio search.
/// Name matches keep their order first, tag-only stations
/// follow, duplicate ids are dropped. A failed page never
/// hides the other page's real stations; only when both
/// pages fail is the last failure rethrown, so the
/// dashboard shows an honest error with retry instead of
/// a silent empty result.
Future<List<EchoTrack>> resolveBuiltinRadioSearchPages(
  Future<List<EchoTrack>> namePage,
  Future<List<EchoTrack>> tagPage,
) async {
  Future<({List<EchoTrack>? page, Object? error, StackTrace? trace})>
  settle(Future<List<EchoTrack>> future) async {
    try {
      return (page: await future, error: null, trace: null);
    } catch (e, st) {
      return (page: null, error: e, trace: st);
    }
  }

  final results = await Future.wait([settle(namePage), settle(tagPage)]);
  final name = results[0];
  final tag = results[1];
  if (name.page == null && tag.page == null) {
    Error.throwWithStackTrace(
      tag.error ?? name.error ?? 'radio',
      tag.trace ?? name.trace ?? StackTrace.current,
    );
  }
  return mergeBuiltinRadioStations(name.page ?? const [], tag.page ?? const []);
}

/// One mirror attempt: fetch and parse [uri], throwing on
/// network/HTTP failure or (when [allowEmpty] is false) an
/// empty shelf, so the caller can try the next mirror.
typedef BuiltinRadioAttempt = Future<List<EchoTrack>> Function(Uri uri);

/// Tries each official mirror in order until one answers.
/// A genuine empty page (search with no match, paging past
/// the end) is returned by the attempt itself and never
/// retried on another mirror, whose database may lag and
/// would resurrect stations the first mirror dropped.
/// When every mirror fails, the last failure is rethrown so
/// the dashboard shows an honest error with retry.
Future<List<EchoTrack>> fetchBuiltinRadioAcrossHosts({
  required Uri Function(String host) uriForHost,
  required BuiltinRadioAttempt attempt,
  List<String> hosts = builtinRadioHosts,
}) async {
  Object? lastError;
  StackTrace? lastTrace;
  for (final host in hosts) {
    try {
      return await attempt(uriForHost(host));
    } catch (e, st) {
      lastError = e;
      lastTrace = st;
    }
  }
  if (lastError != null) {
    Error.throwWithStackTrace(lastError, lastTrace ?? StackTrace.current);
  }
  throw const HttpException('Radio Browser: no mirror configured');
}

Future<List<EchoTrack>> _fetchBuiltinRadio(
  Uri Function(String host) uriForHost, {
  HttpClient? client,
  Duration timeout = const Duration(seconds: 15),
  bool allowEmpty = false,
  int parseLimit = 30,
  List<String> hosts = builtinRadioHosts,
}) => fetchBuiltinRadioAcrossHosts(
  uriForHost: uriForHost,
  hosts: hosts,
  attempt: (uri) => _fetchBuiltinRadioOnce(
    uri,
    client: client,
    timeout: timeout,
    allowEmpty: allowEmpty,
    parseLimit: parseLimit,
  ),
);

Future<List<EchoTrack>> _fetchBuiltinRadioOnce(
  Uri uri, {
  HttpClient? client,
  Duration timeout = const Duration(seconds: 15),
  bool allowEmpty = false,
  int parseLimit = 30,
}) async {
  final http = client ?? HttpClient();
  final ownsClient = client == null;
  try {
    final request = await http.getUrl(uri).timeout(timeout);
    request.headers.set(HttpHeaders.userAgentHeader, 'Hutatsu/2.3.7');
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close().timeout(timeout);
    if (response.statusCode != 200) {
      throw HttpException('Radio Browser HTTP ${response.statusCode}');
    }
    final body = await response
        .transform(utf8.decoder)
        .join()
        .timeout(timeout);
    final tracks = parseBuiltinRadioStations(
      jsonDecode(body),
      limit: parseLimit,
    );
    if (tracks.isEmpty && !allowEmpty) {
      throw const HttpException('Radio Browser returned no stations');
    }
    return tracks;
  } finally {
    if (ownsClient) http.close(force: true);
  }
}
