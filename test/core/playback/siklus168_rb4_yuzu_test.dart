import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/filler_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test(
    'integral double last_visible_page keeps rows, pages and cache exact',
    () async {
      final dio = Dio();
      addTearDown(dio.close);
      final requests = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            final page = request.queryParameters['page'];
            handler.resolve(
              Response(
                requestOptions: request,
                data: {
                  'data': page == 1
                      ? [
                          {'mal_id': 59, 'filler': true},
                        ]
                      : [
                          {'mal_id': 271, 'filler': true},
                        ],
                  'pagination': {'last_visible_page': 2.0},
                },
              ),
            );
          },
        ),
      );
      final service = FillerService.withClient(dio);

      expect(await service.fillerEpisodes(MalId(1735)), {59, 271});
      expect(service.peekCache(MalId(1735)), {59, 271});
      expect(requests.map((r) => r.queryParameters['page']), [1, 2]);
    },
  );

  test('fractional or string last_visible_page stays fail-closed', () async {
    for (final last in <Object>[2.9, '2', -1.0]) {
      final dio = Dio();
      addTearDown(dio.close);
      final requests = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            handler.resolve(
              Response(
                requestOptions: request,
                data: {
                  'data': [
                    {'mal_id': 59, 'filler': true},
                  ],
                  'pagination': {'last_visible_page': last},
                },
              ),
            );
          },
        ),
      );
      final service = FillerService.withClient(dio);

      expect(await service.fillerEpisodes(MalId(20)), isEmpty);
      expect(service.peekCache(MalId(20)), isNull);
      expect(requests.map((r) => r.queryParameters['page']), [1]);
    }
  });
}
