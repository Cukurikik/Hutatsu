import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/skip_service.dart';

/// AniList answers are consumed in order; AniSkip always finds one op.
/// [anilistRequests] counts how often AniList was actually hit, which
/// is how cache behaviour is observed from outside _malId.
class _Harness {
  _Harness(this.anilistAnswers);
  final List<Object?> anilistAnswers;
  int anilistRequests = 0;

  SkipService get service {
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.uri.host.contains('anilist')) {
              final answer = anilistAnswers[anilistRequests++];
              if (answer is DioException) {
                handler.reject(answer);
                return;
              }
              handler.resolve(
                Response(requestOptions: options, data: answer),
              );
              return;
            }
            handler.resolve(
              Response(
                requestOptions: options,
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
  group('siklus161 a broken AniList answer must not poison the MAL cache',
      () {
    test('mistyped envelope is retried, valid idMal then kept exact',
        () async {
      final harness = _Harness([
        {'data': 'oops'},
        {
          'data': {
            'Media': {'idMal': 123},
          },
        },
      ]);
      final service = harness.service;
      expect(await _times(service), isEmpty);
      final skips = await _times(service);
      expect(skips.single.type, 'op');
      expect(skips.single.start, Duration.zero);
      expect(skips.single.end, const Duration(seconds: 90));
      expect(harness.anilistRequests, 2);
    });

    test('a failed request is retried on the next episode', () async {
      final harness = _Harness([
        DioException(
          requestOptions: RequestOptions(path: '/'),
          type: DioExceptionType.connectionError,
        ),
        {
          'data': {
            'Media': {'idMal': 123},
          },
        },
      ]);
      final service = harness.service;
      expect(await _times(service), isEmpty);
      expect((await _times(service)).single.type, 'op');
      expect(harness.anilistRequests, 2);
    });

    test('a definitive not-found stays cached', () async {
      final harness = _Harness([
        {
          'data': {'Media': null},
        },
      ]);
      final service = harness.service;
      expect(await _times(service), isEmpty);
      expect(await _times(service), isEmpty);
      expect(harness.anilistRequests, 1);
    });
  });
}
