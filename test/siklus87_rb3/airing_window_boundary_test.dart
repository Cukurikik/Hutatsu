import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus87 RB3 luna: batas jendela minggu. Probe
// AniList nyata 23 Des dari luna (header app, event
// pertama minggu ini t=1797977160): airingAt_greater
// ==t TIDAK memuat event t, greater==t-1 memuat;
// airingAt_lesser==t juga tidak memuat, lesser==t+1
// memuat — dua-duanya strict. Jendela lama
// [startSec, endSec] dikirim apa adanya, jadi event
// tepat tengah malam lokal (airingAt == startSec)
// hilang dari minggu ini DAN minggu lalu
// (== endSec minggu lalu). Fix akar: kirim
// startSec-1 (detik bulat => airingAt >= startSec),
// endSec tetap (lesser => airingAt < endSec):
// jendela persis [startSec, endSec), request sama.
class _Adapter implements HttpClientAdapter {
  final variables = <Map>[];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final vars = (options.data as Map)['variables'] as Map;
    variables.add(vars);
    // Event tepat di awal jendela yang diminta
    // pemanggil: startSec = start terkirim + 1 sesudah
    // fix; sebelum fix start terkirim == startSec.
    final body = {
      'data': {
        'Page': {
          'pageInfo': {'hasNextPage': false},
          'airingSchedules': [
            {
              'episode': 1,
              'airingAt': (vars['start'] as int) + 1,
              'media': {
                'idMal': 1,
                'title': {'romaji': 'Midnight Show', 'english': null},
                'coverImage': {'large': null},
                'bannerImage': null,
                'description': null,
                'format': 'TV',
                'isAdult': false,
              },
            },
          ],
        },
      },
    };
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

void main() {
  test('weekAiring: start terkirim startSec-1, end tetap', () async {
    final adapter = _Adapter();
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final now = DateTime(2026, 12, 23, 12);
    final win = weekWindowUtc(now);
    final out = await svc.weekAiring(now: now);
    expect(adapter.variables.length, 1);
    expect(adapter.variables.single['start'], win.startSec - 1);
    expect(adapter.variables.single['end'], win.endSec);
    expect(out.length, 1);
    expect(
      out.single.airsAtLocal.millisecondsSinceEpoch ~/ 1000,
      win.startSec,
    );
    expect(svc.lastFetchPartial, isFalse);
  });

  test('airingForWeek: start terkirim Senin 00:00 - 1 detik', () async {
    final adapter = _Adapter();
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final monday = DateTime(2026, 12, 21);
    final startSec = monday.toUtc().millisecondsSinceEpoch ~/ 1000;
    final endSec =
        DateTime(2026, 12, 28).toUtc().millisecondsSinceEpoch ~/ 1000;
    final out = await svc.airingForWeek(monday);
    expect(adapter.variables.single['start'], startSec - 1);
    expect(adapter.variables.single['end'], endSec);
    expect(out.length, 1);
    expect(svc.lastFetchPartial, isFalse);
  });
}
