import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// M1 regression: CloudStream plugins flagged NSFW — by repo
// catalog TvTypes or by the loaded source's own types — must be
// enumerable so the detail transparency section can filter
// them while the 18+ toggle is off.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('cs-nsfw-ids');
    Hive.init(dir.path);
    await CloudStreamManager.init();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Map<String, dynamic> api(
    String name,
    String plugin, {
    List<String> types = const ['Movie'],
  }) => {
    'name': name,
    'lang': 'en',
    'hasMainPage': true,
    'types': types,
    'sourcePlugin': plugin,
    'mainUrl': 'https://$name.example',
  };

  test('catalog-flagged and type-flagged NSFW sources are listed', () async {
    final box = Hive.box(CloudStreamManager.boxName);
    await box.put('repos', [
      {
        'url': 'https://repo.example/plugins.json',
        'name': 'Repo',
        'files': ['AdultPlug@1', 'CleanPlug@1'],
        'catalog': [
          {
            'internalName': 'AdultPlug',
            'name': 'AdultPlug',
            'url': 'https://repo.example/AdultPlug.cs3',
            'version': 1,
            'tvTypes': ['NSFW'],
          },
          {
            'internalName': 'CleanPlug',
            'name': 'CleanPlug',
            'url': 'https://repo.example/CleanPlug.cs3',
            'version': 1,
            'tvTypes': ['Movie'],
          },
        ],
      },
    ]);
    final cs = CloudStreamManager();
    await cs.loadInstalled();
    cs.rebuildFromForTest([
      api('AdultSource', 'AdultPlug@1'),
      api('CleanSource', 'CleanPlug@1'),
      api('TypedAdult', 'Typed@1', types: const ['NSFW']),
    ]);
    final ids = cs.nsfwSourceIds();
    expect(ids, contains(SourceId('cs:AdultSource')));
    expect(ids, contains(SourceId('cs:TypedAdult')));
    expect(ids, isNot(contains(SourceId('cs:CleanSource'))));
  });
}
