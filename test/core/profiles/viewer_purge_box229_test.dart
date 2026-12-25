import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  late ViewerProfileStore store;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    Hive.init(dir.path);
    await ViewerProfileStore.init();
    store = ViewerProfileStore();
    await store.loadForUser(displayName: 'Account');
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test('pin229 purge reaches Object? and Object boxes', () async {
    final profile = (await store.create('Private'))!;
    final pid = ProfileId(profile.id);
    final cats = await Hive.openBox<Object?>('list_categories');
    await cats.put(profileScopedKey(pid, 'cat1'), 'mine');
    await cats.put('cat-default', 'keep');
    final prefs = await Hive.openBox<Object>('title_prefs');
    await prefs.put(profileScopedKey(pid, 't1'), 'mine');
    await prefs.put('t-default', 'keep');
    expect(await store.delete(pid), isTrue);
    expect(cats.get(profileScopedKey(pid, 'cat1')), isNull);
    expect(cats.get('cat-default'), 'keep');
    expect(prefs.get(profileScopedKey(pid, 't1')), isNull);
    expect(prefs.get('t-default'), 'keep');
    expect(Hive.isBoxOpen('saved_searches'), isFalse);
  });

  test('pin229 foreign int box inert during purge', () async {
    final profile = (await store.create('Private'))!;
    final pid = ProfileId(profile.id);
    final ui = await Hive.openBox<int>('ui_prefs');
    await ui.put(profileScopedKey(pid, 'x'), 7);
    expect(await store.delete(pid), isTrue);
    expect(ui.get(profileScopedKey(pid, 'x')), 7);
  });
}
