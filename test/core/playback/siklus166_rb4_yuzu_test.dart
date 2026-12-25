import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/skip_service.dart';

/// Both legs answer in order as (status, body) pairs, so which HTTP
/// verdict each leg honoured (and whether _malId cached it) is
/// observable from outside.
class _Harness {
  _Harness({required this.anilistAnswers, required this.aniskipAnswers});
  final List<(int, Object?)> anilistAnswers;
  final List<(int, Object?)> aniskipAnswers;
  int anilistRequests = 0;
  int aniskipRequests = 0;

  SkipService get service {
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final bool anilist = options.uri.host.contains('anilist');
            final (status, body) = anilist
                ? anilistAnswers[anilistRequests++]
                : aniskipAnswers[aniskipRequests++];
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

Map<String, Object?> _media() => {
      'data': {
        'Media': {'idMal': 123},
      },
    };

Map<String, Object?> _found() => {
      'found': true,
      'results': [
        {
          'interval': {'startTime': 0, 'endTime': 90},
          'skipType': 'op',
        },
      ],
    };

Future<List<SkipInterval>> _times(SkipService service) => service.skipTimes(
      title: 'Anything',
      episode: 1,
      duration: const Duration(minutes: 24),
    );

void main() {
  group('siklus166 a 3xx verdict is not an answer on either leg', () {
    test('302 AniList envelope is neither used nor cached', () async {
      final harness = _Harness(
        anilistAnswers: [(302, _media()), (200, _media())],
        aniskipAnswers: [(200, _found())],
      );
      final service = harness.service;
      expect(await _times(service), isEmpty);
      expect(harness.aniskipRequests, 0);
      final second = await _times(service);
      expect(second, hasLength(1));
      expect(harness.anilistRequests, 2);
    });

    test('304 AniSkip found envelope is empty, next episode retries',
        () async {
      final harness = _Harness(
        anilistAnswers: [(200, _media())],
        aniskipAnswers: [(304, _found()), (200, _found())],
      );
      final service = harness.service;
      expect(await _times(service), isEmpty);
      final second = await _times(service);
      expect(second, hasLength(1));
      expect(harness.aniskipRequests, 2);
    });

    test('200 on both legs still resolves exactly', () async {
      final harness = _Harness(
        anilistAnswers: [(200, _media())],
        aniskipAnswers: [(200, _found())],
      );
      final result = await _times(harness.service);
      expect(result, hasLength(1));
      expect(result.single.start, Duration.zero);
      expect(result.single.end, const Duration(seconds: 90));
    });
  });
}
