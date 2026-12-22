import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/seanime/seanime_manager.dart';

/// AY23: sapuan enabledByProfile Seanime — profil terhapus tidak
/// meninggalkan sakelar/config/store/master yang bisa resurrect
/// bila id dipakai ulang (cermin EchoManager.forgetProfile).
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('seanime-ay23');
    Hive.init(dir.path);
    await Hive.openBox<dynamic>(SeanimeManager.boxName);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('AY23 forgetProfile menyapu enabledByProfile Seanime', () async {
    final box = Hive.box<dynamic>(SeanimeManager.boxName);
    await box.put('repo1', {
      'url': 'https://example.test/marketplace.json',
      'name': 'Fixture',
      'extensions': <dynamic>[],
      'filteredCounts': <String, int>{},
      'enabledByProfile': {
        'p2': {'alpha': true},
        'default': {'alpha': false},
      },
      'singleManifest': false,
      'code': <String, dynamic>{},
      'configByProfile': {
        'p2': {'token': 'x'},
        'default': {'token': 'y'},
      },
      'storeByProfile': {
        'p2': {'k': 'v'},
      },
    });
    await box.put('__master_enabled:p2', false);
    await box.put('__master_enabled:default', true);

    final manager = SeanimeManager(dio: Dio());
    await manager.forgetProfile('p2');

    final repo = manager.allRepos.single;
    expect(repo.enabledByProfile.keys, ['default']);
    expect(repo.enabledByProfile['default'], {'alpha': false});
    final raw = box.get('repo1') as Map;
    expect((raw['configByProfile'] as Map).keys, ['default']);
    expect((raw['storeByProfile'] as Map).keys, isEmpty);
    expect(box.containsKey('__master_enabled:p2'), isFalse);
    expect(box.get('__master_enabled:default'), isTrue);
  });
}
