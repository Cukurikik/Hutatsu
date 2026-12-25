import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/skip_service.dart';

SkipInterval _iv(int startS, int endS, String type) => SkipInterval(
  start: Duration(seconds: startS),
  end: Duration(seconds: endS),
  type: type,
);

void main() {
  group('siklus153 unknown skip types fail closed', () {
    test('unknown types never ride the opening toggle or label', () {
      for (final type in ['preview', 'credits', '', '   ', 'opening']) {
        final iv = _iv(60, 150, type);
        expect(
          autoSkipAt([iv], const Duration(seconds: 70),
              op: true, ed: true, recap: true, fired: {}),
          isNull,
          reason: 'unknown type "$type" must not auto-skip',
        );
        expect(skipLabel(type), 'Skip');
        expect(isEndingSkip(type), isFalse);
        expect(isRecapSkip(type), isFalse);
      }
    });

    test('case and padding variants route to their real side', () {
      final ed = _iv(1300, 1390, ' ED ');
      final recap = _iv(0, 42, 'Recap');
      final op = _iv(60, 150, 'Mixed-Op');
      expect(isEndingSkip(' ED '), isTrue);
      expect(isEndingSkip('Mixed-Ed'), isTrue);
      expect(isRecapSkip('Recap'), isTrue);
      expect(skipLabel(' ED '), 'Skip Ending');
      expect(skipLabel('Recap'), 'Skip Recap');
      expect(skipLabel('Mixed-Op'), 'Skip Opening');
      expect(
        autoSkipAt([ed], const Duration(seconds: 1320),
            op: true, ed: false, recap: true, fired: {}),
        isNull,
      );
      expect(
        autoSkipAt([ed], const Duration(seconds: 1320),
            op: false, ed: true, recap: false, fired: {}),
        same(ed),
      );
      expect(
        autoSkipAt([recap], const Duration(seconds: 10),
            op: true, ed: true, recap: false, fired: {}),
        isNull,
      );
      expect(
        autoSkipAt([op], const Duration(seconds: 70),
            op: true, ed: false, recap: false, fired: {}),
        same(op),
      );
    });

    test('known exact types keep their exact behaviour', () {
      expect(skipLabel('op'), 'Skip Opening');
      expect(skipLabel('mixed-op'), 'Skip Opening');
      expect(skipLabel('ed'), 'Skip Ending');
      expect(skipLabel('mixed-ed'), 'Skip Ending');
      expect(skipLabel('recap'), 'Skip Recap');
      final op = _iv(60, 150, 'op');
      expect(
        autoSkipAt([op], const Duration(seconds: 70),
            op: true, ed: false, recap: false, fired: {}),
        same(op),
      );
    });

    test('AniSkip rows with unknown or missing type are dropped, '
        'known rows normalised', () async {
      final dio = Dio();
      addTearDown(dio.close);
      dio.interceptors.add(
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
                    : {
                        'found': true,
                        'results': [
                          {
                            'interval': {'startTime': 60.0, 'endTime': 150.0},
                            'skipType': ' OP ',
                          },
                          {
                            'interval': {'startTime': 200.0, 'endTime': 240.0},
                            'skipType': 'preview',
                          },
                          {
                            'interval': {'startTime': 300.0, 'endTime': 340.0},
                          },
                          {
                            'interval': {
                              'startTime': 1300.0,
                              'endTime': 1390.0,
                            },
                            'skipType': 'ed',
                          },
                        ],
                      },
              ),
            );
          },
        ),
      );
      final skips = await SkipService(dio).skipTimes(
        title: 'Anything',
        episode: 1,
        duration: const Duration(minutes: 24),
      );
      expect(skips.map((s) => s.type), ['op', 'ed']);
    });
  });
}
