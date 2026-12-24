// S85 jarum85: cast mentah sisa S84 di anilist_api — mediaByMalId/
// mediaBySearch id `as num` non-null, idMalByTitle idMal, deleteEntry
// mediaListEntry id (+ cast Map Media/DeleteMediaListEntry). Nilai
// non-tipe/non-integral dari GraphQL tidak boleh TypeError atau
// terpotong senyap jadi id lain; fail-closed null/false, data valid
// tidak berubah (pin valid di tiap test).
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/anilist/anilist_api.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _QueueAdapter implements HttpClientAdapter {
  _QueueAdapter(this.queue);
  final List<Object?> queue;
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      ResponseBody.fromString(
        jsonEncode({'data': queue.removeAt(0)}),
        200,
        headers: {
          'content-type': ['application/json'],
        },
      );
}

AniListApi _api(List<Object?> queue) =>
    AniListApi(Dio()..httpClientAdapter = _QueueAdapter(queue), () => 't');

void main() {
  test('S85 mediaByMalId/mediaBySearch id+total rusak fail-closed', () async {
    final api = _api([
      {
        'Media': {'id': '9', 'episodes': 12}
      },
      {
        'Media': {'id': 9, 'episodes': '12'}
      },
      {
        'Media': {'id': 10, 'episodes': 24}
      },
      {
        'Media': {'id': 1.5, 'episodes': 12}
      },
    ]);
    expect(await api.mediaByMalId(MalId(1)), isNull);
    final bySearch = await api.mediaBySearch('x');
    expect(bySearch?.id, 9);
    expect(bySearch?.episodes, isNull);
    final valid = await api.mediaByMalId(MalId(2));
    expect(valid?.id, 10);
    expect(valid?.episodes, 24);
    expect(await api.mediaBySearch('y'), isNull);
  });

  test('S85 idMalByTitle idMal rusak fail-closed', () async {
    final api = _api([
      {
        'Media': {'idMal': '8'}
      },
      {
        'Media': {'idMal': 8}
      },
      {
        'Media': {'idMal': 1.5}
      },
    ]);
    expect(await api.idMalByTitle('Title'), isNull);
    expect(await api.idMalByTitle('Title'), 8);
    expect(await api.idMalByTitle('Title'), isNull);
  });

  test('S85 deleteEntry entry/id/deleted rusak fail-closed', () async {
    final api = _api([
      {'Media': 'x'},
      {
        'Media': {
          'mediaListEntry': {'id': '5'}
        }
      },
      {
        'Media': {'mediaListEntry': null}
      },
      {
        'Media': {
          'mediaListEntry': {'id': 5}
        }
      },
      {
        'DeleteMediaListEntry': {'deleted': true}
      },
      {
        'Media': {
          'mediaListEntry': {'id': 6}
        }
      },
      {'DeleteMediaListEntry': 'x'},
    ]);
    expect(await api.deleteEntry(MediaId(1)), isFalse);
    expect(await api.deleteEntry(MediaId(1)), isFalse);
    expect(await api.deleteEntry(MediaId(1)), isTrue);
    expect(await api.deleteEntry(MediaId(1)), isTrue);
    expect(await api.deleteEntry(MediaId(1)), isFalse);
  });
}
