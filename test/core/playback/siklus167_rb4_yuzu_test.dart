import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/filler_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test(
    'a mistyped mal_id row drops alone, valid rows and pages kept exact',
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
                          {'mal_id': '57', 'filler': true},
                          {'mal_id': 58.9, 'filler': true},
                          {'mal_id': true, 'filler': true},
                          {'mal_id': 59, 'filler': true},
                        ]
                      : [
                          {'mal_id': 271, 'filler': true},
                        ],
                  'pagination': {'last_visible_page': 2},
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

  test('int and integral double mal_id are kept exact', () async {
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          handler.resolve(
            Response(
              requestOptions: request,
              data: {
                'data': [
                  {'mal_id': 57, 'filler': true},
                  {'mal_id': 271.0, 'filler': true},
                  {'mal_id': 0, 'filler': true},
                  {'mal_id': -3, 'filler': true},
                ],
                'pagination': {'last_visible_page': 1},
              },
            ),
          );
        },
      ),
    );
    final service = FillerService.withClient(dio);

    expect(await service.fillerEpisodes(MalId(20)), {57, 271});
  });
}
