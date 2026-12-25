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

Map<String, Object?> _row(Object? start, Object? end, String type) => {
      'interval': {'startTime': start, 'endTime': end},
      'skipType': type,
    };

void main() {
  group('siklus160 AniSkip mistyped row drops alone', () {
    test('string/bool/list times drop, valid rows kept exact', () async {
      final skips = await _service([
        _row('0', 90.0, 'op'),
        _row(0, 90, 'recap'),
        _row(60.0, true, 'op'),
        _row([1300.0], 1390.0, 'ed'),
        _row(1300.5, 1390.25, 'ed'),
      ]).skipTimes(
        title: 'Anything',
        episode: 1,
        duration: const Duration(minutes: 24),
      );
      expect(skips.map((s) => s.type), ['recap', 'ed']);
      expect(skips.first.start, Duration.zero);
      expect(skips.first.end, const Duration(seconds: 90));
      expect(skips.last.start, const Duration(milliseconds: 1300500));
      expect(skips.last.end, const Duration(milliseconds: 1390250));
    });

    test('null times still drop alone', () async {
      final skips = await _service([
        _row(null, 90.0, 'op'),
        _row(0.0, null, 'recap'),
        _row(1300.0, 1390.0, 'ed'),
      ]).skipTimes(
        title: 'Anything',
        episode: 1,
        duration: const Duration(minutes: 24),
      );
      expect(skips.single.type, 'ed');
    });
  });
}
