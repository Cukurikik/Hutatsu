import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/network/network_client.dart';
import 'package:hutatsu/core/search/title_suggestion_service.dart';

const _desktopUa =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
    'AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/122.0.0.0 Safari/537.36';

/// Effective options each profile must reproduce from the ad-hoc `Dio(...)`
/// construction it replaced (ronde 31 inventory).
typedef _Expected = ({
  int? connect,
  int? receive,
  int? send,
  ResponseType responseType,
  String? userAgent,
});

const Map<NetworkClientProfile, _Expected> _expected = {
  NetworkClientProfile.sharedProvider: (
    connect: 8,
    receive: 8,
    send: null,
    responseType: ResponseType.json,
    userAgent: 'Mozilla/5.0 (WATCH_APP) Chrome/120.0',
  ),
  NetworkClientProfile.unbounded: (
    connect: null,
    receive: null,
    send: null,
    responseType: ResponseType.json,
    userAgent: null,
  ),
  NetworkClientProfile.klipySearch: (
    connect: 8,
    receive: 8,
    send: null,
    responseType: ResponseType.json,
    userAgent: null,
  ),
  NetworkClientProfile.filler: (
    connect: 10,
    receive: 10,
    send: null,
    responseType: ResponseType.json,
    userAgent: null,
  ),
  NetworkClientProfile.subtitleDownload: (
    connect: 12,
    receive: 12,
    send: null,
    responseType: ResponseType.json,
    userAgent: null,
  ),
  NetworkClientProfile.subtitleSearch: (
    connect: 12,
    receive: 20,
    send: null,
    responseType: ResponseType.json,
    userAgent: null,
  ),
  NetworkClientProfile.plainTextTranslation: (
    connect: 12,
    receive: 12,
    send: null,
    responseType: ResponseType.plain,
    userAgent: null,
  ),
  NetworkClientProfile.mangaTranslation: (
    connect: 12,
    receive: 30,
    send: 12,
    responseType: ResponseType.json,
    userAgent: null,
  ),
  NetworkClientProfile.subtitleSkew: (
    connect: 15,
    receive: 20,
    send: null,
    responseType: ResponseType.plain,
    userAgent: _desktopUa,
  ),
  NetworkClientProfile.episodeDownload: (
    connect: 20,
    receive: 60,
    send: null,
    responseType: ResponseType.json,
    userAgent: 'Mozilla/5.0 (Zangetsu) Chrome/120.0',
  ),
  NetworkClientProfile.chapterDownload: (
    connect: 20,
    receive: 60,
    send: null,
    responseType: ResponseType.json,
    userAgent: null,
  ),
  NetworkClientProfile.longFetch: (
    connect: 20,
    receive: 30,
    send: null,
    responseType: ResponseType.json,
    userAgent: null,
  ),
  NetworkClientProfile.cdnSubtitleFetch: (
    connect: 20,
    receive: 30,
    send: null,
    responseType: ResponseType.plain,
    userAgent: _desktopUa,
  ),
  NetworkClientProfile.cdnText: (
    connect: 12,
    receive: 15,
    send: null,
    responseType: ResponseType.plain,
    userAgent: _desktopUa,
  ),
  NetworkClientProfile.cdnTextLenient: (
    connect: 12,
    receive: 15,
    send: null,
    responseType: ResponseType.plain,
    userAgent: _desktopUa,
  ),
  NetworkClientProfile.cdnBytes: (
    connect: 12,
    receive: 15,
    send: null,
    responseType: ResponseType.bytes,
    userAgent: _desktopUa,
  ),
  NetworkClientProfile.suggestedRepoHealth: (
    connect: 8,
    receive: 10,
    send: null,
    responseType: ResponseType.bytes,
    userAgent: _desktopUa,
  ),
  NetworkClientProfile.lrclibLyrics: (
    connect: 8,
    receive: 10,
    send: null,
    responseType: ResponseType.stream,
    userAgent: 'Hutatsu (https://github.com/Cukurikik/Hutatsu)',
  ),
};

void main() {
  group('NetworkClientProfile effective options', () {
    test('every profile is pinned in the inventory table', () {
      expect(_expected.keys.toSet(), NetworkClientProfile.values.toSet());
    });

    for (final entry in _expected.entries) {
      test('${entry.key.name} reproduces its original site values', () {
        final dio = entry.key.create();
        final o = dio.options;
        final e = entry.value;
        expect(
          o.connectTimeout,
          e.connect == null ? null : Duration(seconds: e.connect!),
        );
        expect(
          o.receiveTimeout,
          e.receive == null ? null : Duration(seconds: e.receive!),
        );
        expect(o.sendTimeout, e.send == null ? null : Duration(seconds: e.send!));
        expect(o.responseType, e.responseType);
        expect(o.headers['User-Agent'], e.userAgent);
        expect(o.baseUrl, '');
        // Profiles add no interceptors beyond Dio's own default; the
        // shared client's extra three are the injector's, as before.
        expect(
          dio.interceptors.map((i) => i.runtimeType).toList(),
          Dio().interceptors.map((i) => i.runtimeType).toList(),
        );
        expect(o.followRedirects, isTrue);
        expect(o.maxRedirects, 5);
        expect(o.persistentConnection, isTrue);
      });
    }

    test('unbounded matches a bare Dio() default for default', () {
      final profile = NetworkClientProfile.unbounded.create().options;
      final bare = Dio().options;
      expect(profile.connectTimeout, bare.connectTimeout);
      expect(profile.receiveTimeout, bare.receiveTimeout);
      expect(profile.sendTimeout, bare.sendTimeout);
      expect(profile.responseType, bare.responseType);
      expect(profile.headers, bare.headers);
      expect(profile.validateStatus(200), bare.validateStatus(200));
      expect(profile.validateStatus(404), bare.validateStatus(404));
      expect(profile.validateStatus(null), bare.validateStatus(null));
    });

    test('default status validation stays 2xx-only where it was', () {
      for (final p in [
        NetworkClientProfile.sharedProvider,
        NetworkClientProfile.cdnText,
        NetworkClientProfile.longFetch,
      ]) {
        final validate = p.create().options.validateStatus;
        expect(validate(200), isTrue, reason: p.name);
        expect(validate(302), isFalse, reason: p.name);
        expect(validate(404), isFalse, reason: p.name);
        expect(validate(null), isFalse, reason: p.name);
      }
    });

    test('lenient text profile accepts below 500 only', () {
      final validate =
          NetworkClientProfile.cdnTextLenient.create().options.validateStatus;
      expect(validate(200), isTrue);
      expect(validate(404), isTrue);
      expect(validate(499), isTrue);
      expect(validate(500), isFalse);
      expect(validate(null), isFalse);
    });

    test('byte probe profile accepts 200..399 only', () {
      final validate =
          NetworkClientProfile.cdnBytes.create().options.validateStatus;
      expect(validate(200), isTrue);
      expect(validate(302), isTrue);
      expect(validate(399), isTrue);
      expect(validate(400), isFalse);
      expect(validate(199), isFalse);
      expect(validate(null), isFalse);
    });

    test('extra headers merge over the profile User-Agent', () {
      final dio = NetworkClientProfile.cdnBytes.create(
        extraHeaders: const {
          'Range': 'bytes=0-1048575',
          'User-Agent': 'source-ua',
          'Referer': 'https://example.invalid/',
        },
      );
      expect(dio.options.headers['User-Agent'], 'source-ua');
      expect(dio.options.headers['Range'], 'bytes=0-1048575');
      expect(dio.options.headers['Referer'], 'https://example.invalid/');
    });

    test('extra headers without a profile User-Agent are kept as-is', () {
      final dio = NetworkClientProfile.subtitleSkew.create();
      expect(dio.options.headers['User-Agent'], _desktopUa);
      final bare = NetworkClientProfile.unbounded.create(
        extraHeaders: const {'X-Test': '1'},
      );
      expect(bare.options.headers['X-Test'], '1');
      expect(bare.options.headers['User-Agent'], isNull);
    });

    test('each create returns an independent client', () {
      final a = NetworkClientProfile.longFetch.create();
      final b = NetworkClientProfile.longFetch.create();
      expect(identical(a, b), isFalse);
      a.options.headers['X-Only-A'] = '1';
      expect(b.options.headers['X-Only-A'], isNull);
    });
  });

  group('cancellation', () {
    test('cancelling an in-flight request yields a cancel error', () async {
      final adapter = _HangingAdapter();
      final dio = NetworkClientProfile.klipySearch.create()
        ..httpClientAdapter = adapter;
      final token = CancelToken();
      final future = dio.get<dynamic>(
        'https://example.invalid/search',
        cancelToken: token,
      );
      await adapter.started.future;
      token.cancel();
      await expectLater(
        future,
        throwsA(
          predicate<Object>(
            (e) => isNetworkCancel(e),
            'a Dio cancel error',
          ),
        ),
      );
      expect(token.isCancelled, isTrue);
    });

    test('isNetworkCancel only matches Dio cancel errors', () {
      expect(isNetworkCancel(StateError('x')), isFalse);
      expect(
        isNetworkCancel(
          DioException(
            requestOptions: RequestOptions(path: '/'),
            type: DioExceptionType.connectionTimeout,
          ),
        ),
        isFalse,
      );
      expect(
        isNetworkCancel(
          DioException(
            requestOptions: RequestOptions(path: '/'),
            type: DioExceptionType.cancel,
          ),
        ),
        isTrue,
      );
    });

    test(
      'superseded title suggestion cancels quietly, does not retry or cache',
      () async {
        final adapter = _SuggestionAdapter();
        final service = TitleSuggestionService(
          Dio()..httpClientAdapter = adapter,
        );
        final token = CancelToken();
        final pending = service.suggest('naruto', cancelToken: token);
        await adapter.bothStarted.future;
        token.cancel();
        // No error leaks to the caller: a superseded query is just empty.
        expect(await pending, isEmpty);
        expect(adapter.requests, 2);
        // The TMDB one-retry must not fire for a cancelled query.
        await Future<void>.delayed(const Duration(milliseconds: 700));
        expect(adapter.requests, 2);
        // The empty cancelled result was not cached: asking again fetches.
        adapter.hang = false;
        final titles = await service.suggest('naruto');
        expect(titles, contains('Naruto'));
        expect(adapter.requests, 4);
      },
    );
  });
}

/// Adapter whose response never arrives (until the request is cancelled).
class _HangingAdapter implements HttpClientAdapter {
  final Completer<void> started = Completer<void>();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    if (!started.isCompleted) started.complete();
    return Completer<ResponseBody>().future;
  }

  @override
  void close({bool force = false}) {}
}

/// AniList + TMDB suggestion endpoints; hangs while [hang] is true.
class _SuggestionAdapter implements HttpClientAdapter {
  bool hang = true;
  int requests = 0;
  final Completer<void> bothStarted = Completer<void>();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests++;
    if (requests == 2 && !bothStarted.isCompleted) bothStarted.complete();
    if (hang) return Completer<ResponseBody>().future;
    final body = options.uri.host.contains('anilist')
        ? {
            'data': {
              'Page': {
                'media': [
                  {
                    'title': {'english': 'Naruto', 'romaji': 'Naruto'},
                  },
                ],
              },
            },
          }
        : {
            'results': [
              {'title': 'Naruto Movie'},
            ],
          };
    return Future.value(
      ResponseBody.fromString(
        jsonEncode(body),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      ),
    );
  }

  @override
  void close({bool force = false}) {}
}
