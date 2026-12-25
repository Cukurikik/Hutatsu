import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// AniZip base (4 episodes, no stills) + TMDB seasons payload under test.
class _Adapter implements HttpClientAdapter {
  final requests = <String>[];
  final List<Map<String, Object?>> seasons;
  _Adapter(this.seasons);

  @override
  Future<ResponseBody> fetch(RequestOptions options, _, _) async {
    requests.add(options.uri.path);
    final Object body;
    if (options.uri.host.contains('ani.zip')) {
      body = {
        'mappings': {'themoviedb_id': 30201},
        'episodes': {
          for (var i = 1; i <= 4; i++)
            '$i': {'episodeNumber': i, 'title': {'en': 'Ep $i'}},
        },
      };
    } else if (options.uri.path == '/3/tv/30201') {
      body = {'seasons': seasons};
    } else {
      final s = options.uri.path.split('/').last;
      body = {
        'episodes': [
          {'episode_number': 1, 'name': 'S$s E1', 'still_path': '/s${s}e1.jpg'},
          {'episode_number': 2, 'name': 'S$s E2', 'still_path': '/s${s}e2.jpg'},
        ],
      };
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ep_meta_s302');
    Hive.init(temp.path);
  });

  tearDown(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });

  test('siklus302 unordered duplicate seasonInfos never swap or shift', () async {
    final adapter = _Adapter([
      {'season_number': 2, 'episode_count': 2},
      {'season_number': 1, 'episode_count': 2},
      {'season_number': 1, 'episode_count': 2},
    ]);
    final service =
        EpisodeMetadataService(Dio()..httpClientAdapter = adapter);
    final meta = await service.animeEpisodeMeta(MalId(30201));
    // Sorted by season_number, duplicate season 1 dropped: stills land on
    // their true absolute slots, never swapped or shifted to ghost 5-6.
    expect(meta.keys.where((k) => k > 4), isEmpty);
    expect(meta[1]?.image, endsWith('/s1e1.jpg'));
    expect(meta[2]?.image, endsWith('/s1e2.jpg'));
    expect(meta[3]?.image, endsWith('/s2e1.jpg'));
    expect(meta[4]?.image, endsWith('/s2e2.jpg'));
  });

  test('siklus302 ordered unique seasons stay exact', () async {
    final adapter = _Adapter([
      {'season_number': 1, 'episode_count': 2},
      {'season_number': 2, 'episode_count': 2},
    ]);
    final service =
        EpisodeMetadataService(Dio()..httpClientAdapter = adapter);
    final meta = await service.animeEpisodeMeta(MalId(30202));
    expect(meta[1]?.image, endsWith('/s1e1.jpg'));
    expect(meta[2]?.image, endsWith('/s1e2.jpg'));
    expect(meta[3]?.image, endsWith('/s2e1.jpg'));
    expect(meta[4]?.image, endsWith('/s2e2.jpg'));
    expect(meta.keys.where((k) => k > 4), isEmpty);
  });
}
