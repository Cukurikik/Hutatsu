import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/settings_backup.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  var active = kDefaultProfileId;
  SettingsBackup backup() =>
      SettingsBackup(currentProfileId: () => active);

  setUp(() async {
    active = kDefaultProfileId;
    dir = await Directory.systemTemp.createTemp();
    Hive.init(dir.path);
    await Hive.openBox<Map>('title_prefs');
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test('export carries only the active profile title_prefs rows', () async {
    final box = Hive.box<Map>('title_prefs');
    await box.put('src::legacy', {'quality': '720p'});
    await box.put('p:profile-b::src::b', {'quality': '1080p'});

    var data = backup().build();
    expect(data['title_prefs'], {
      'src::legacy': {'quality': '720p'},
    });

    active = ProfileId('profile-b');
    data = backup().build();
    expect(data['title_prefs'], {
      'p:profile-b::src::b': {'quality': '1080p'},
    });
  });

  test('import refuses other-profile and legacy rows while scoped',
      () async {
    active = ProfileId('profile-b');
    await backup().merge({
      'title_prefs': {
        'p:profile-b::src::mine': {'quality': '1080p'},
        'p:profile-c::src::theirs': {'quality': '4K'},
        'src::legacy': {'quality': '720p'},
      },
    });
    final box = Hive.box<Map>('title_prefs');
    expect(box.get('p:profile-b::src::mine'), {'quality': '1080p'});
    expect(box.containsKey('p:profile-c::src::theirs'), isFalse);
    expect(box.containsKey('src::legacy'), isFalse);
  });

  test('import as default accepts legacy, refuses scoped rows', () async {
    await backup().merge({
      'title_prefs': {
        'src::legacy': {'quality': '720p'},
        'p:profile-b::src::b': {'quality': '1080p'},
      },
    });
    final box = Hive.box<Map>('title_prefs');
    expect(box.get('src::legacy'), {'quality': '720p'});
    expect(box.containsKey('p:profile-b::src::b'), isFalse);
  });
}
