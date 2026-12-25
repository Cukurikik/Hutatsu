import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/skip_service.dart';

({SkipService service, List<RequestOptions> requests}) _service() {
  final requests = <RequestOptions>[];
  final dio = Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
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
  return (service: SkipService(dio), requests: requests);
}

void main() {
  group('siklus159 blank title never names an anime', () {
    test('empty and whitespace titles fail closed with no request',
        () async {
      for (final blank in ['', '   ', '\t\n']) {
        final s = _service();
        final out = await s.service.skipTimes(
          title: blank,
          episode: 1,
          duration: const Duration(minutes: 24),
        );
        expect(out, isEmpty, reason: 'title=${blank.codeUnits}');
        expect(s.requests, isEmpty, reason: 'title=${blank.codeUnits}');
      }
    });

    test('valid title is searched exact, padding preserved', () async {
      final s = _service();
      final skips = await s.service.skipTimes(
        title: '  Frieren  ',
        episode: 1,
        duration: const Duration(minutes: 24),
      );
      expect(skips.single.type, 'op');
      expect(skips.single.start, Duration.zero);
      expect(skips.single.end, const Duration(seconds: 90));
      final search =
          (s.requests.first.data as Map)['variables']['search'];
      expect(search, '  Frieren  ');
      expect(s.requests.last.uri.path, contains('/123/1'));
    });
  });
}
