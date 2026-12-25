import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/skip_service.dart';

/// AniList always resolves the same MAL identity; AniSkip answers are
/// consumed in order as (status, body) pairs, so which HTTP verdict
/// the AniSkip leg actually honoured is observable from outside.
class _Harness {
  _Harness(this.aniskipAnswers);
  final List<(int, Object?)> aniskipAnswers;
  int aniskipRequests = 0;

  SkipService get service {
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.uri.host.contains('anilist')) {
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'data': {
                      'Media': {'idMal': 123},
                    },
                  },
                ),
              );
              return;
            }
            final (status, body) = aniskipAnswers[aniskipRequests++];
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: status,
                data: body,
              ),
            );
          },
        ),
      );
    return SkipService(dio);
  }
}

Map<String, Object?> _found() => {
      'found': true,
      'results': [
        {
          'interval': {'startTime': 0, 'endTime': 90},
          'skipType': 'op',
        },
      ],
    };

Future<List<SkipInterval>> _times(SkipService service) =>
    service.skipTimes(
      title: 'Anything',
      episode: 1,
      duration: const Duration(minutes: 24),
    );

void main() {
  group('siklus165 a failed AniSkip HTTP verdict must not be used', () {
    test('429 with a found envelope is empty, next episode retries',
        () async {
      final harness = _Harness([(429, _found()), (200, _found())]);
      final service = harness.service;
      expect(await _times(service), isEmpty);
      final second = await _times(service);
      expect(second, hasLength(1));
      expect(harness.aniskipRequests, 2);
    });

    test('404 with a found envelope is not used', () async {
      final harness = _Harness([(404, _found())]);
      expect(await _times(harness.service), isEmpty);
    });

    test('200 found envelope stays exact', () async {
      final harness = _Harness([(200, _found())]);
      final times = await _times(harness.service);
      expect(times, hasLength(1));
      expect(times.single.type, 'op');
      expect(times.single.end, const Duration(seconds: 90));
    });
  });
}
