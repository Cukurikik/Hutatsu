import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/skip_service.dart';

/// AniList answers are consumed in order as (status, body) pairs;
/// AniSkip always finds one op and its URI is captured, so which MAL
/// identity was actually used is observable from outside _malId.
class _Harness {
  _Harness(this.anilistAnswers);
  final List<(int, Object?)> anilistAnswers;
  int anilistRequests = 0;
  final List<Uri> aniskipUris = [];

  SkipService get service {
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.uri.host.contains('anilist')) {
              final (status, body) = anilistAnswers[anilistRequests++];
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: status,
                  data: body,
                ),
              );
              return;
            }
            aniskipUris.add(options.uri);
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'found': true,
                  'results': [
                    {
                      'interval': {'startTime': 0, 'endTime': 90},
                      'skipType': 'op',
                    },
                  ],
                },
              ),
            );
          },
        ),
      );
    return SkipService(dio);
  }
}

Future<List<SkipInterval>> _times(SkipService service) =>
    service.skipTimes(
      title: 'Anything',
      episode: 1,
      duration: const Duration(minutes: 24),
    );

void main() {
  group('siklus163 a GraphQL errors envelope must not poison the MAL cache',
      () {
    test('200 errors with Media null is retried, not cached', () async {
      final harness = _Harness([
        (
          200,
          {
            'data': {'Media': null},
            'errors': [
              {'message': 'Internal server error'},
            ],
          },
        ),
        (
          200,
          {
            'data': {
              'Media': {'idMal': 123},
            },
          },
        ),
      ]);
      final service = harness.service;
      expect(await _times(service), isEmpty);
      final second = await _times(service);
      expect(second, hasLength(1));
      expect(harness.anilistRequests, 2);
      expect(harness.aniskipUris.single.path, contains('/123/'));
    });

    test('idMal riding along with errors is not used', () async {
      final harness = _Harness([
        (
          200,
          {
            'data': {
              'Media': {'idMal': 999},
            },
            'errors': [
              {'message': 'Internal server error'},
            ],
          },
        ),
        (
          200,
          {
            'data': {
              'Media': {'idMal': 123},
            },
          },
        ),
      ]);
      final service = harness.service;
      expect(await _times(service), isEmpty);
      expect(harness.aniskipUris, isEmpty);
      final second = await _times(service);
      expect(second, hasLength(1));
      expect(harness.aniskipUris.single.path, contains('/123/'));
    });

    test('empty errors list stays a definitive cached not-found', () async {
      final harness = _Harness([
        (
          200,
          {
            'data': {'Media': null},
            'errors': <Object?>[],
          },
        ),
      ]);
      final service = harness.service;
      expect(await _times(service), isEmpty);
      expect(await _times(service), isEmpty);
      expect(harness.anilistRequests, 1);
    });
  });
}
