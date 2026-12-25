import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/skip_service.dart';

SkipService _service(List<Map<String, Object?>> results) {
  final dio = Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final isAnilist = options.uri.host.contains('anilist');
          handler.resolve(
            Response(
              requestOptions: options,
              data: isAnilist
                  ? {
                      'data': {
                        'Media': {'idMal': 123},
                      },
                    }
                  : {'found': true, 'results': results},
            ),
          );
        },
      ),
    );
  return SkipService(dio);
}

Map<String, Object?> _row(Object start, Object end, String type) => {
      'interval': {'startTime': start, 'endTime': end},
      'skipType': type,
    };

void main() {
  group('siklus157 AniSkip rows are bounded like IntroDB rows', () {
    test('negative start and end past duration drop, valid row kept exact',
        () async {
      final skips = await _service([
        _row(-30.0, 60.0, 'op'),
        _row(0.0, 90.0, 'recap'),
        _row(1300.0, 1500.0, 'ed'),
      ]).skipTimes(
        title: 'Anything',
        episode: 1,
        duration: const Duration(minutes: 24),
      );
      expect(skips, hasLength(1));
      expect(skips.single.type, 'recap');
      expect(skips.single.start, Duration.zero);
      expect(skips.single.end, const Duration(seconds: 90));
    });

    test('non-finite row drops without losing the valid rows', () async {
      final skips = await _service([
        _row(double.nan, 90.0, 'op'),
        _row(60.0, double.infinity, 'recap'),
        _row(1300.0, 1390.0, 'ed'),
      ]).skipTimes(
        title: 'Anything',
        episode: 1,
        duration: const Duration(minutes: 24),
      );
      expect(skips.map((s) => s.type), ['ed']);
      expect(skips.single.start, const Duration(seconds: 1300));
      expect(skips.single.end, const Duration(seconds: 1390));
    });

    test('end exactly at duration kept; zero duration still tolerated',
        () async {
      final bounded = await _service([
        _row(1350.0, 1440.0, 'ed'),
      ]).skipTimes(
        title: 'Anything',
        episode: 1,
        duration: const Duration(minutes: 24),
      );
      expect(bounded.single.end, const Duration(minutes: 24));

      final unknownDuration = await _service([
        _row(1300.0, 1500.0, 'ed'),
      ]).skipTimes(
        title: 'Anything',
        episode: 1,
        duration: Duration.zero,
      );
      expect(unknownDuration.single.end, const Duration(seconds: 1500));
    });
  });
}
