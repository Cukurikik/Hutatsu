import 'dart:convert';
import 'dart:io';

import 'echo_track.dart';

/// Built-in LibriVox audiobooks (P0 RB5 isi ulang 4): a second
/// zero-input audio source beside Radio Browser, so a fresh
/// install can listen to real long-form audio with no
/// extension repo added. Verified live from plum 2026-12-21
/// against librivox.org (public API, no account/key):
/// catalog `/api/feed/audiobooks/?format=json&limit=3` 200,
/// title search `/api/feed/audiobooks/title/^pride` 200
/// (Pride and Prejudice; a bare `?title=` query 404s, and a
/// no-match title search also 404s with an error body),
/// `extended=1` sections carry direct https `listen_url`
/// MP3s on archive.org (Count of Monte Cristo ch.1:
/// 206 audio/mpeg, 8192 range bytes read). Extension
/// catalogs remain untouched in their own shelves.
const String builtinLibrivoxExtensionKey = 'builtin@librivox';

bool isBuiltinLibrivoxTrack(EchoTrack track) =>
    track.extensionKey == builtinLibrivoxExtensionKey;

/// Direct chapter MP3 carried by a LibriVox track, or null
/// when missing/not https. Playback must never open a
/// cleartext or malformed URL from a payload.
String? builtinLibrivoxStreamUrl(EchoTrack track) {
  final raw = track.trackJson['streamUrl'];
  if (raw is! String) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
    return null;
  }
  return raw;
}

/// Downloaded chapter file carried by an offline LibriVox track
/// (echo_audio_download.dart), or null. Only an absolute local
/// MP3 path counts; anything else is not an offline track.
String? builtinLibrivoxOfflineFile(EchoTrack track) {
  final raw = track.trackJson['offlineFile'];
  if (raw is! String || !raw.startsWith('/') || !raw.endsWith('.mp3')) {
    return null;
  }
  return raw;
}

/// LibriVox book id carried by a book track (used to fetch
/// its chapter queue at play time), or null.
String? builtinLibrivoxBookId(EchoTrack track) {
  final raw = track.trackJson['bookId'];
  return raw is String && raw.isNotEmpty ? raw : null;
}

String _authorLine(Object? authors) {
  if (authors is! List) return '';
  final names = <String>[];
  for (final author in authors) {
    if (author is! Map) continue;
    final name = '${author['first_name'] ?? ''} '
            '${author['last_name'] ?? ''}'
        .trim();
    if (name.isNotEmpty) names.add(name);
  }
  return names.join(', ');
}

int? _secondsMs(Object? raw) {
  final secs = raw is num ? raw : num.tryParse('${raw ?? ''}');
  if (secs == null || secs <= 0) return null;
  return (secs * 1000).toInt();
}

String? _httpsUrl(Object? raw) {
  if (raw is! String) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
    return null;
  }
  return raw;
}

/// Parses a LibriVox audiobooks payload into one track per
/// book. With `extended=1` the first section's MP3 rides
/// along so the book plays even if the chapter fetch later
/// fails; without it the track still carries the book id
/// and chapters resolve at play time. Pure and total:
/// malformed entries never throw.
List<EchoTrack> parseBuiltinLibrivoxBooks(Object? decoded) {
  if (decoded is! Map) return const [];
  final books = decoded['books'];
  if (books is! List) return const [];
  final tracks = <EchoTrack>[];
  final seen = <String>{};
  for (final entry in books) {
    if (entry is! Map) continue;
    final id = '${entry['id'] ?? ''}'.trim();
    final title = '${entry['title'] ?? ''}'.trim();
    if (id.isEmpty || title.isEmpty || !seen.add(id)) continue;
    String? firstChapter;
    final sections = entry['sections'];
    if (sections is List) {
      for (final section in sections) {
        if (section is Map) {
          firstChapter = _httpsUrl(section['listen_url']);
          if (firstChapter != null) break;
        }
      }
    }
    final author = _authorLine(entry['authors']);
    tracks.add(
      EchoTrack(
        extensionKey: builtinLibrivoxExtensionKey,
        id: 'book:$id',
        title: title,
        artists: [if (author.isNotEmpty) author],
        album: 'LibriVox',
        durationMs: _secondsMs(entry['totaltimesecs']),
        trackJson: {
          'bookId': id,
          'streamUrl': ?firstChapter,
        },
      ),
    );
    if (tracks.length >= 30) break;
  }
  return tracks;
}

/// Parses an `extended=1` single-book payload into its
/// chapter queue, in section order. Chapters without an
/// https MP3 are dropped, never queued as dead rows.
List<EchoTrack> parseBuiltinLibrivoxSections(Object? decoded) {
  if (decoded is! Map) return const [];
  final books = decoded['books'];
  if (books is! List || books.isEmpty) return const [];
  final book = books.first;
  if (book is! Map) return const [];
  final bookTitle = '${book['title'] ?? ''}'.trim();
  final author = _authorLine(book['authors']);
  final sections = book['sections'];
  if (sections is! List) return const [];
  final tracks = <EchoTrack>[];
  for (final section in sections) {
    if (section is! Map) continue;
    final url = _httpsUrl(section['listen_url']);
    if (url == null) continue;
    final number = '${section['section_number'] ?? ''}'.trim();
    final title = '${section['title'] ?? ''}'.trim();
    tracks.add(
      EchoTrack(
        extensionKey: builtinLibrivoxExtensionKey,
        id: 'section:${section['id'] ?? url}',
        title: title.isEmpty
            ? 'Chapter $number'
            : (number.isEmpty ? title : '$number. $title'),
        artists: [if (author.isNotEmpty) author],
        album: bookTitle.isEmpty ? 'LibriVox' : bookTitle,
        durationMs: _secondsMs(section['playtime']),
        trackJson: {
          'bookId': '${book['id'] ?? ''}',
          'streamUrl': url,
        },
      ),
    );
  }
  return tracks;
}

/// Books per catalog page. A full page means another page
/// may exist; a short or empty page is the end of the shelf.
const int builtinLibrivoxPageSize = 12;

/// Books per title-search page. A full page means another
/// page may exist; a short or empty page ends the results.
const int builtinLibrivoxSearchPageSize = 20;

/// Catalog endpoint: newest public-domain audiobooks with
/// chapters inline (`extended=1`). Paging verified live
/// from plum 2026-12-21: `limit=3&offset=3` returns the
/// next three titles (Penguin Island first, no overlap
/// with page one) and an offset past the end is HTTP 404.
Uri builtinLibrivoxCatalogUri({int offset = 0}) => Uri.https(
  'librivox.org',
  '/api/feed/audiobooks/',
  {
    'format': 'json',
    'limit': '$builtinLibrivoxPageSize',
    'extended': '1',
    if (offset > 0) 'offset': '$offset',
  },
);

/// Appends a fetched catalog page, dropping books already
/// on the shelf (the catalog shifts as new books land, so
/// pages can overlap). Order is shelf order, then page
/// order.
List<EchoTrack> mergeBuiltinLibrivoxBooks(
  List<EchoTrack> shelf,
  List<EchoTrack> page,
) {
  final seen = {for (final book in shelf) book.id};
  return [
    ...shelf,
    for (final book in page)
      if (seen.add(book.id)) book,
  ];
}

/// Title search endpoint. LibriVox matches a title prefix
/// after a literal `^` (verified live: `title/^pride`
/// finds Pride and Prejudice, `?title=pride` 404s). Search
/// paging verified live from plum 2026-12-21: `title/^the`
/// and `title/^adventures` at offset 0/20/40 return 20
/// books each with zero id overlap, and an offset past the
/// end is HTTP 404 (empty page, like a no-match search).
Uri builtinLibrivoxSearchUri(String query, {int offset = 0}) =>
    Uri.https(
      'librivox.org',
      '/api/feed/audiobooks/title/^${query.trim()}',
      {
        'format': 'json',
        'limit': '$builtinLibrivoxSearchPageSize',
        if (offset > 0) 'offset': '$offset',
      },
    );

/// Single-book endpoint with its chapter list.
Uri builtinLibrivoxBookUri(String bookId) => Uri.https(
  'librivox.org',
  '/api/feed/audiobooks/id/$bookId',
  {'format': 'json', 'extended': '1'},
);

/// Local filter over already-loaded books: title, author
/// and album, case-insensitive. An empty query keeps the
/// whole shelf, so typing filters instantly before any
/// network search runs.
List<EchoTrack> filterBuiltinLibrivoxBooks(
  List<EchoTrack> books,
  String query,
) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return books;
  return [
    for (final book in books)
      if (book.title.toLowerCase().contains(q) ||
          book.artistLine.toLowerCase().contains(q) ||
          (book.album ?? '').toLowerCase().contains(q))
        book,
  ];
}

/// Fetches the fresh-install audiobook shelf. Throws on
/// network/HTTP failure so the dashboard shows an honest
/// error with retry instead of a silent empty shelf.
Future<List<EchoTrack>> fetchBuiltinLibrivoxBooks({
  int offset = 0,
  HttpClient? client,
  Duration timeout = const Duration(seconds: 20),
}) => _fetchBuiltinLibrivox(
  builtinLibrivoxCatalogUri(offset: offset),
  parseBuiltinLibrivoxBooks,
  client: client,
  timeout: timeout,
  // Past the end the API 404s (verified live); that is an
  // empty page, not a failure. Page one stays strict so a
  // broken catalog still shows an honest error + retry.
  allowEmpty: offset > 0,
  notFoundIsEmpty: offset > 0,
);

/// Searches LibriVox by title prefix. A no-match search is
/// HTTP 404 on this API (verified live), which is an empty
/// result, not a failure; other failures throw.
Future<List<EchoTrack>> searchBuiltinLibrivoxBooks(
  String query, {
  int offset = 0,
  HttpClient? client,
  Duration timeout = const Duration(seconds: 20),
}) {
  if (query.trim().isEmpty) return Future.value(const []);
  return _fetchBuiltinLibrivox(
    builtinLibrivoxSearchUri(query, offset: offset),
    parseBuiltinLibrivoxBooks,
    client: client,
    timeout: timeout,
    allowEmpty: true,
    notFoundIsEmpty: true,
  );
}

/// Fetches one book's chapter queue for playback.
Future<List<EchoTrack>> fetchBuiltinLibrivoxSections(
  String bookId, {
  HttpClient? client,
  Duration timeout = const Duration(seconds: 20),
}) => _fetchBuiltinLibrivox(
  builtinLibrivoxBookUri(bookId),
  parseBuiltinLibrivoxSections,
  client: client,
  timeout: timeout,
);

Future<List<EchoTrack>> _fetchBuiltinLibrivox(
  Uri uri,
  List<EchoTrack> Function(Object?) parse, {
  HttpClient? client,
  Duration timeout = const Duration(seconds: 20),
  bool allowEmpty = false,
  bool notFoundIsEmpty = false,
}) async {
  final http = client ?? HttpClient();
  final ownsClient = client == null;
  try {
    final request = await http.getUrl(uri).timeout(timeout);
    request.headers.set(HttpHeaders.userAgentHeader, 'Hutatsu/2.3.7');
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close().timeout(timeout);
    if (response.statusCode == 404 && notFoundIsEmpty) {
      await response.drain<void>().timeout(timeout);
      return const [];
    }
    if (response.statusCode != 200) {
      throw HttpException('LibriVox HTTP ${response.statusCode}');
    }
    final body = await response
        .transform(utf8.decoder)
        .join()
        .timeout(timeout);
    final tracks = parse(jsonDecode(body));
    if (tracks.isEmpty && !allowEmpty) {
      throw const HttpException('LibriVox returned no audiobooks');
    }
    return tracks;
  } finally {
    if (ownsClient) http.close(force: true);
  }
}
