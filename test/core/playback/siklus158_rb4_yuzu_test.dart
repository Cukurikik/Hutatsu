import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/skip_service.dart';

({SkipService service, List<Uri> aniskip}) _service(Object? idMal) {
  final aniskip = <Uri>[];
  final dio = Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final isAnilist = options.uri.host.contains('anilist');
          if (!isAnilist) aniskip.add(options.uri);
          handler.resolve(
            Response(
              requestOptions: options,
              data: isAnilist
                  ? {
                      'data': {
                        'Media': {'idMal': idMal},
                      },
                    }
                  : {
                      'found': true,
                      'results': [
                        {
                          'interval': {'startTime': 0.0, 'endTime': 90.0},
                          'skipType': 'op',
                        },
                      ],
                    },
            ),
          );
        },
      ),
    );
  return (service: SkipService(dio), aniskip: aniskip);
}

Future<List<SkipInterval>> _times(Object? idMal, List<Uri> sink) async {
  final s = _service(idMal);
  final out = await s.service.skipTimes(
    title: 'Anything',
    episode: 1,
    duration: const Duration(minutes: 24),
  );
  sink.addAll(s.aniskip);
  return out;
}

void main() {
  group('siklus158 AniList idMal is a strict positive identity', () {
    test('fractional idMal does not truncate into another anime', () async {
      final sink = <Uri>[];
      expect(await _times(123.9, sink), isEmpty);
      expect(sink, isEmpty);
    });

    test('zero and negative idMal never reach AniSkip', () async {
      for (final bad in [0, -5, 0.0, -5.0]) {
        final sink = <Uri>[];
        expect(await _times(bad, sink), isEmpty, reason: '$bad');
        expect(sink, isEmpty, reason: '$bad');
      }
    });

    test('valid int and integral double idMal kept exact', () async {
      for (final good in [123, 123.0]) {
        final sink = <Uri>[];
        final skips = await _times(good, sink);
        expect(skips.single.type, 'op', reason: '$good');
        expect(skips.single.start, Duration.zero);
        expect(skips.single.end, const Duration(seconds: 90));
        expect(sink.single.path, contains('/123/1'), reason: '$good');
      }
    });
  });
}
