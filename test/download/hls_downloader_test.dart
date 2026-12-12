import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/hls_downloader.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Valid TS segment: 4 packets of 188 bytes, 0x47 sync at each boundary, so
/// [hlsStripToTsSync] leaves it unchanged.
Uint8List _tsSegment() {
  final b = Uint8List(188 * 4)..fillRange(0, 188 * 4, 0x11);
  for (var p = 0; p < 4; p++) {
    b[p * 188] = 0x47;
  }
  return b;
}

const _mediaPlaylist = '''
#EXTM3U
#EXT-X-TARGETDURATION:10
#EXTINF:10,
seg0.ts
#EXTINF:10,
seg1.ts
''';

/// Serves the media playlist + both segments; everything else 404s.
Dio _fakeDio() {
  final dio = Dio();
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        final url = options.uri.toString();
        if (url.endsWith('.m3u8')) {
          return handler.resolve(
            Response<String>(
              requestOptions: options,
              statusCode: 200,
              data: _mediaPlaylist,
            ),
          );
        }
        if (url.endsWith('.ts')) {
          return handler.resolve(
            Response<List<int>>(
              requestOptions: options,
              statusCode: 200,
              data: _tsSegment(),
            ),
          );
        }
        return handler.resolve(
          Response<String>(requestOptions: options, statusCode: 404, data: ''),
        );
      },
    ),
  );
  return dio;
}

/// Serves [playlist] for .m3u8 and [files] by URL suffix, recording every
/// requested URL in order; everything else 404s.
Dio _recordingDio({
  required String playlist,
  required Map<String, List<int>> files,
  required List<String> requests,
}) {
  final dio = Dio();
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        final url = options.uri.toString();
        requests.add(url);
        if (url.endsWith('.m3u8')) {
          if (options.responseType == ResponseType.bytes) {
            return handler.resolve(
              Response<List<int>>(
                requestOptions: options,
                statusCode: 200,
                data: playlist.codeUnits,
              ),
            );
          }
          return handler.resolve(
            Response<String>(
              requestOptions: options,
              statusCode: 200,
              data: playlist,
            ),
          );
        }
        for (final entry in files.entries) {
          if (url.endsWith(entry.key)) {
            return handler.resolve(
              Response<List<int>>(
                requestOptions: options,
                statusCode: 200,
                data: entry.value,
              ),
            );
          }
        }
        return handler.resolve(
          Response<String>(requestOptions: options, statusCode: 404, data: ''),
        );
      },
    ),
  );
  return dio;
}

void main() {
  test('a throwing progress callback returns a reason and removes the '
      'partial file instead of throwing', () async {
    final dir = await Directory.systemTemp.createTemp('hls_downloader');
    final out = '${dir.path}/out.ts';
    try {
      final dl = HlsDownloader(_fakeDio());
      final reason = await dl.download(
        url: WebUrl('https://cdn.test/master.m3u8'),
        headers: const {},
        outputPath: out,
        preferredQuality: 'best',
        onProgress: (_) => throw StateError('progress listener broke'),
        canceled: () => false,
      );
      // The documented contract: on failure a short reason string is
      // returned and the partial file is removed. The old code let the
      // worker throw escape through Future.wait instead: the sink was
      // never closed and the partial file was never deleted.
      expect(reason, isNotNull);
      expect(await File(out).exists(), isFalse);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('an output path that cannot be opened returns a reason instead of '
      'throwing (ronde 21)', () async {
    final dir = await Directory.systemTemp.createTemp('hls_downloader');
    try {
      final dl = HlsDownloader(_fakeDio());
      // The output path is an existing directory, so file.openWrite()
      // throws before any segment is fetched — the pre-sink phase the D1
      // fix did not cover. The contract is a reason string, not a throw.
      final reason = await dl.download(
        url: WebUrl('https://cdn.test/master.m3u8'),
        headers: const {},
        outputPath: dir.path,
        preferredQuality: 'best',
        onProgress: (_) {},
        canceled: () => false,
      );
      expect(reason, isNotNull);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('empty KEY/MAP URI attributes fetch neither key nor init segment',
      () async {
    final dir = await Directory.systemTemp.createTemp('hls_downloader');
    final out = '${dir.path}/out.ts';
    final requests = <String>[];
    try {
      final dl = HlsDownloader(
        _recordingDio(
          playlist: '#EXTM3U\r\n'
              '#EXT-X-KEY:METHOD=AES-128,URI=""\r\n'
              '#EXT-X-MAP:URI=""\r\n'
              '#EXTINF:10,\r\n'
              'seg0.ts\r\n',
          files: {'seg0.ts': _tsSegment()},
          requests: requests,
        ),
      );
      final reason = await dl.download(
        url: WebUrl('https://cdn.test/master.m3u8'),
        headers: const {},
        outputPath: out,
        preferredQuality: 'best',
        onProgress: (_) {},
        canceled: () => false,
      );
      expect(reason, isNull);
      expect(requests, [
        'https://cdn.test/master.m3u8',
        'https://cdn.test/seg0.ts',
      ]);
      expect(await File(out).readAsBytes(), _tsSegment());
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('a filled MAP URI is fetched before the segments it initialises',
      () async {
    final dir = await Directory.systemTemp.createTemp('hls_downloader');
    final out = '${dir.path}/out.mp4';
    final requests = <String>[];
    try {
      final dl = HlsDownloader(
        _recordingDio(
          playlist: '#EXTM3U\n'
              '#EXT-X-MAP:URI="init.mp4"\n'
              '#EXTINF:10,\n'
              'seg0.m4s\n',
          files: {
            'init.mp4': [0, 1, 2, 3],
            'seg0.m4s': [4, 5],
          },
          requests: requests,
        ),
      );
      final reason = await dl.download(
        url: WebUrl('https://cdn.test/master.m3u8'),
        headers: const {},
        outputPath: out,
        preferredQuality: 'best',
        onProgress: (_) {},
        canceled: () => false,
      );
      expect(reason, isNull);
      expect(requests, [
        'https://cdn.test/master.m3u8',
        'https://cdn.test/init.mp4',
        'https://cdn.test/seg0.m4s',
      ]);
      expect(await File(out).readAsBytes(), [0, 1, 2, 3, 4, 5]);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
