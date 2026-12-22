import 'dart:convert';

import 'package:dio/dio.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/subtitle_download_service.dart';
import 'package:hutatsu/core/playback/subtitle_search_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/settings/danmaku_toggle_row.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);
  final Future<ResponseBody> Function(RequestOptions options) handler;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body) => ResponseBody.fromString(
  jsonEncode(body),
  200,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

Dio _dio(_FakeAdapter adapter) => Dio()..httpClientAdapter = adapter;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('ay29_sub');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir.path,
    );
  });
  group('AY29 SubtitleDownloadService identity + SSRF', () {
    test('series without season/episode never falls back to movie', () async {
      final adapter = _FakeAdapter((_) async => _json({'subtitles': []}));
      final service = SubtitleDownloadService(dio: _dio(adapter));
      final out = await service.find(
        imdbId: ImdbId('tt1234567'),
        isTv: true,
        iso2: 'eng',
      );
      expect(out, isEmpty);
      expect(adapter.requests, isEmpty);
    });

    test('malformed imdb id never reaches the provider path', () async {
      final adapter = _FakeAdapter((_) async => _json({'subtitles': []}));
      final service = SubtitleDownloadService(dio: _dio(adapter));
      final out = await service.find(
        imdbId: ImdbId('tt123/../../etc'),
        iso2: 'eng',
      );
      expect(out, isEmpty);
      expect(adapter.requests, isEmpty);
    });

    test('provider urls are public-http only', () async {
      final adapter = _FakeAdapter(
        (_) async => _json({
          'subtitles': [
            {'lang': 'eng', 'url': 'http://127.0.0.1:8080/en.srt'},
            {'lang': 'eng', 'url': 'file:///etc/passwd'},
            {'lang': 'eng', 'url': 'https://subs.example.com/en.srt'},
          ],
        }),
      );
      final service = SubtitleDownloadService(dio: _dio(adapter));
      final out = await service.find(
        imdbId: ImdbId('tt1234567'),
        isTv: true,
        season: 2,
        episode: 3,
        iso2: 'eng',
      );
      expect(out.map((r) => r.url), ['https://subs.example.com/en.srt']);
      expect(
        adapter.requests.single.uri.path,
        '/subtitles/series/tt1234567:2:3.json',
      );
    });
  });

  group('AY29 SubtitleSearchService identity + fetch guard', () {
    SubtitleSearchService service(_FakeAdapter adapter) =>
        SubtitleSearchService(dio: _dio(adapter), apiKey: 'test-key');

    test('season/episode are sent and mismatched results dropped', () async {
      final adapter = _FakeAdapter(
        (_) async => _json({
          'data': [
            {
              'id': '1',
              'attributes': {
                'language': 'en',
                'release': 'Show S02E03',
                'format': 'srt',
                'files': [
                  {'file_id': 11, 'file_name': 'a.srt'},
                ],
                'feature_details': {'season_number': 2, 'episode_number': 3},
              },
            },
            {
              'id': '2',
              'attributes': {
                'language': 'en',
                'release': 'Show S02E04',
                'format': 'srt',
                'files': [
                  {'file_id': 22, 'file_name': 'b.srt'},
                ],
                'feature_details': {'season_number': 2, 'episode_number': 4},
              },
            },
          ],
        }),
      );
      final out = await service(
        adapter,
      ).search('Show', imdbId: ImdbId('tt1234567'), season: 2, episode: 3);
      expect(out.map((r) => r.fileId), [FileId(11)]);
      final params = adapter.requests.single.queryParameters;
      expect(params['season_number'], 2);
      expect(params['episode_number'], 3);
    });

    test('private download link is refused before any fetch', () async {
      final adapter = _FakeAdapter((options) async {
        if (options.path.endsWith('/download')) {
          return _json({'link': 'http://169.254.169.254/latest/meta-data'});
        }
        return ResponseBody.fromBytes([1, 2, 3], 200);
      });
      final svc = service(adapter);
      await expectLater(
        svc.download(
          const SubtitleSearchResult(
            id: EntityId('1'),
            name: 'x',
            language: 'en',
            fileId: FileId(11),
            format: 'srt',
          ),
        ),
        throwsA(isA<SubtitleSearchException>()),
      );
      expect(adapter.requests, hasLength(1));
    });

    test('quota remaining from download response is surfaced', () async {
      final adapter = _FakeAdapter((options) async {
        if (options.path.endsWith('/download')) {
          return _json({
            'link': 'https://dl.example.com/sub.srt',
            'remaining': 7,
          });
        }
        return ResponseBody.fromBytes(utf8.encode('1\n00:00 --> 00:01\nx'), 200);
      });
      final svc = service(adapter);
      final path = await svc.download(
        const SubtitleSearchResult(
          id: EntityId('1'),
          name: 'x',
          language: 'en',
          fileId: FileId(11),
          format: '../../evil',
        ),
      );
      expect(path, endsWith('os_sub_11.srt'));
      expect(svc.lastRemainingDownloads, 7);
    });
  });

  group('AY29 danmaku honesty', () {
    testWidgets('no source declared, cannot enable, can still turn off', (
      tester,
    ) async {
      var toggles = 0;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: DanmakuToggleRow(
              value: false,
              canEnable: true,
              sourceAvailable: false,
              onChanged: (_) => toggles++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No comment source'),
        findsOneWidget,
      );
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(toggles, 0);
    });
  });
}
