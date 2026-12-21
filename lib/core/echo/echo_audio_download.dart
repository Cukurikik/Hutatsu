import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'builtin_librivox.dart';
import 'echo_track.dart';
import '../logging/error_reporting.dart';

/// Echo offline audio downloads (P0 RB5 isi ulang 5).
///
/// Before this, Echo had no download engine at all: the dashboard
/// menu said "download (not active yet)" and the downloads section
/// read a metadata list nothing ever wrote. This store is the real
/// engine for the one built-in source whose chapters are plain
/// public-domain MP3 files: LibriVox (verified live 2026-12-21,
/// chapter MP3s on archive.org, `206 audio/mpeg`). Live radio and
/// extension streams are not downloadable here — a stream URL alone
/// is never treated as permission to download (the honesty rule in
/// echo_offline_download.dart).
///
/// Records persist in `index.json` beside the MP3 files. No stream
/// URL or token is ever stored: a record carries only display
/// metadata plus the local file name, and offline playback opens
/// that file. Deleting a record deletes its file.
class EchoAudioDownload {
  const EchoAudioDownload({
    required this.extensionKey,
    required this.id,
    required this.title,
    required this.fileName,
    required this.bytes,
    required this.savedAtMs,
    this.artists = const [],
    this.album,
    this.durationMs,
    this.bookId,
  });

  final String extensionKey;
  final String id;
  final String title;
  final List<String> artists;
  final String? album;
  final int? durationMs;
  final String? bookId;

  /// Local MP3 file name inside the download directory.
  final String fileName;

  /// Verified byte count of the downloaded file.
  final int bytes;
  final int savedAtMs;

  String get key => '$extensionKey:$id';
  String get artistLine => artists.join(', ');

  /// Playable offline track: the manager resolves [offlineFile]
  /// to a local file stream, no network involved.
  EchoTrack toTrack(String dirPath) => EchoTrack(
    extensionKey: extensionKey,
    id: id,
    title: title,
    artists: artists,
    album: album,
    durationMs: durationMs,
    trackJson: {
      'bookId': ?bookId,
      'offlineFile': '$dirPath/$fileName',
    },
  );

  Map<String, Object?> toJson() => {
    'extensionKey': extensionKey,
    'id': id,
    'title': title,
    'artists': artists,
    if (album != null) 'album': album,
    if (durationMs != null) 'durationMs': durationMs,
    if (bookId != null) 'bookId': bookId,
    'fileName': fileName,
    'bytes': bytes,
    'savedAtMs': savedAtMs,
  };

  static EchoAudioDownload? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final extensionKey = raw['extensionKey'];
    final id = raw['id'];
    final title = raw['title'];
    final fileName = raw['fileName'];
    final bytes = raw['bytes'];
    if (extensionKey is! String || extensionKey.isEmpty) return null;
    if (id is! String || id.isEmpty) return null;
    if (title is! String || title.isEmpty) return null;
    // A record may only ever name a plain MP3 inside the download
    // directory — never a path that escapes it.
    if (fileName is! String ||
        !fileName.endsWith('.mp3') ||
        fileName.contains('/') ||
        fileName.contains(r'\')) {
      return null;
    }
    if (bytes is! num || bytes <= 0) return null;
    final rawArtists = raw['artists'];
    return EchoAudioDownload(
      extensionKey: extensionKey,
      id: id,
      title: title,
      artists: [
        if (rawArtists is List)
          for (final a in rawArtists.take(8))
            if (a is String && a.isNotEmpty) a,
      ],
      album: raw['album'] is String ? raw['album'] as String : null,
      durationMs: raw['durationMs'] is num
          ? (raw['durationMs'] as num).toInt()
          : null,
      bookId: raw['bookId'] is String ? raw['bookId'] as String : null,
      fileName: fileName,
      bytes: bytes.toInt(),
      savedAtMs: raw['savedAtMs'] is num
          ? (raw['savedAtMs'] as num).toInt()
          : 0,
    );
  }
}

/// Fetches one MP3 as a byte stream. Production is [HttpClient]
/// over https; tests inject a fake stream.
typedef EchoAudioFetch = Future<Stream<List<int>>> Function(Uri uri);

Future<Stream<List<int>>> _httpsFetch(Uri uri) async {
  final client = HttpClient();
  final request = await client.getUrl(uri);
  request.headers.set(HttpHeaders.userAgentHeader, 'Hutatsu/2.3.7');
  final response = await request.close();
  if (response.statusCode != 200) {
    await response.drain<void>();
    client.close(force: true);
    throw HttpException('Audio download HTTP ${response.statusCode}');
  }
  return () async* {
    try {
      yield* response;
    } finally {
      client.close();
    }
  }();
}

class EchoAudioDownloadStore extends ChangeNotifier {
  EchoAudioDownloadStore({
    required Future<Directory> Function() rootDir,
    EchoAudioFetch? fetch,
  }) : _rootDir = rootDir,
       _fetch = fetch ?? _httpsFetch;

  final Future<Directory> Function() _rootDir;
  final EchoAudioFetch _fetch;

  List<EchoAudioDownload> _records = const [];
  String? _dirPath;
  final Set<String> _downloading = {};
  var _loaded = false;

  /// Downloaded chapters, newest first. Empty until [load].
  List<EchoAudioDownload> get records => List.unmodifiable(_records);

  /// Directory holding the MP3 files, once [load] ran.
  String? get dirPath => _dirPath;

  bool isDownloading(EchoTrack track) =>
      _downloading.contains('${track.extensionKey}:${track.id}');

  EchoAudioDownload? recordFor(EchoTrack track) {
    for (final record in _records) {
      if (record.key == '${track.extensionKey}:${track.id}') {
        return record;
      }
    }
    return null;
  }

  bool isDownloaded(EchoTrack track) => recordFor(track) != null;

  /// Whether [track] can be downloaded at all: a built-in
  /// LibriVox chapter with a direct https MP3. Books queue their
  /// chapters first (dashboard), radio/extension tracks never.
  static bool canDownload(EchoTrack track) =>
      isBuiltinLibrivoxTrack(track) &&
      builtinLibrivoxStreamUrl(track) != null;

  // File operations are synchronous on purpose: the index is
  // tiny, MP3 chunks arrive from the network a piece at a time,
  // and sync writes keep download/delete deterministic instead
  // of interleaving with UI rebuilds.
  Future<Directory> _dir() async {
    final dir = await _rootDir();
    if (!dir.existsSync()) dir.createSync(recursive: true);
    _dirPath = dir.path;
    return dir;
  }

  File _indexFile(Directory dir) => File('${dir.path}/index.json');

  /// Reads the persisted index. Records whose file is gone are
  /// dropped honestly instead of listed as playable, the index
  /// is rewritten without them, and orphan `.part` files from
  /// an interrupted download are removed so a killed download
  /// never leaks storage forever (P0 RB5 isi ulang 6).
  Future<void> load() async {
    final dir = await _dir();
    final index = _indexFile(dir);
    var records = <EchoAudioDownload>[];
    if (index.existsSync()) {
      try {
        final decoded = jsonDecode(index.readAsStringSync());
        if (decoded is List) {
          records = [
            for (final entry in decoded) ?EchoAudioDownload.fromJson(entry),
          ];
        }
      } catch (_) {
        records = [];
      }
    }
    final alive = <EchoAudioDownload>[];
    for (final record in records) {
      if (File('${dir.path}/${record.fileName}').existsSync()) {
        alive.add(record);
      }
    }
    alive.sort((a, b) => b.savedAtMs.compareTo(a.savedAtMs));
    _records = alive;
    _loaded = true;
    for (final entry in dir.listSync()) {
      if (entry is File && entry.path.endsWith('.mp3.part')) {
        try {
          entry.deleteSync();
        } catch (e) {
          ErrorReporting.warning('swallowed ${e.runtimeType}', context: 'echo');
        }
      }
    }
    if (alive.length != records.length) _writeIndex(dir);
    notifyListeners();
  }

  void _writeIndex(Directory dir) {
    _indexFile(dir).writeAsStringSync(
      jsonEncode([for (final r in _records) r.toJson()]),
      flush: true,
    );
  }

  /// Downloads one LibriVox chapter MP3 to local storage and
  /// records it. Already-downloaded chapters return their record
  /// without refetching. A failed or non-MP3 response leaves no
  /// partial file and no record, and throws.
  Future<EchoAudioDownload> downloadTrack(EchoTrack track) async {
    if (!canDownload(track)) {
      throw const HttpException(
        'Only LibriVox chapters can be downloaded offline.',
      );
    }
    if (!_loaded) await load();
    final existing = recordFor(track);
    if (existing != null) return existing;
    final key = '${track.extensionKey}:${track.id}';
    if (!_downloading.add(key)) {
      throw const HttpException('This chapter is already downloading.');
    }
    notifyListeners();
    try {
      final dir = await _dir();
      final fileName =
          '${sha256.convert(utf8.encode(key)).toString()}.mp3';
      final part = File('${dir.path}/$fileName.part');
      final target = File('${dir.path}/$fileName');
      var bytes = 0;
      final head = <int>[];
      try {
        final streamUrl = builtinLibrivoxStreamUrl(track);
        if (streamUrl == null) {
          throw const HttpException('Chapter has no stream URL.');
        }
        final stream = await _fetch(Uri.parse(streamUrl));
        final sink = part.openSync(mode: FileMode.write);
        try {
          await for (final chunk in stream) {
            if (head.length < 3) head.addAll(chunk.take(3 - head.length));
            bytes += chunk.length;
            sink.writeFromSync(chunk);
          }
        } finally {
          sink.closeSync();
        }
        if (bytes <= 0 || !_looksLikeMp3(head)) {
          throw const HttpException(
            'Downloaded audio is not a valid MP3 file.',
          );
        }
        part.renameSync(target.path);
      } catch (_) {
        if (part.existsSync()) part.deleteSync();
        rethrow;
      }
      final record = EchoAudioDownload(
        extensionKey: track.extensionKey,
        id: track.id,
        title: track.title,
        artists: track.artists,
        album: track.album,
        durationMs: track.durationMs,
        bookId: builtinLibrivoxBookId(track),
        fileName: fileName,
        bytes: bytes,
        savedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      _records = [record, ..._records];
      _writeIndex(dir);
      return record;
    } finally {
      _downloading.remove(key);
      notifyListeners();
    }
  }

  /// MP3 magic: an ID3 tag or an MPEG frame sync (0xFF, top three
  /// bits of the next byte set). An HTML error page fails this.
  static bool _looksLikeMp3(List<int> head) {
    if (head.length < 3) return false;
    if (head[0] == 0x49 && head[1] == 0x44 && head[2] == 0x33) {
      return true; // ID3
    }
    return head[0] == 0xFF && (head[1] & 0xE0) == 0xE0;
  }

  /// Deletes one downloaded chapter: file and record together.
  Future<void> delete(EchoAudioDownload record) async {
    if (!_loaded) await load();
    final dir = await _dir();
    final file = File('${dir.path}/${record.fileName}');
    if (file.existsSync()) file.deleteSync();
    _records = [
      for (final r in _records)
        if (r.key != record.key) r,
    ];
    _writeIndex(dir);
    notifyListeners();
  }
}
