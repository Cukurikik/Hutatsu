// Siklus85 RB2 lime: leg device-global SearchPrefs fail-closed
// saat box tertutup. tvSearchStyle/layout/setTvSearchStyle/
// setLayout dulu akses _box polos tanpa guard Hive.isBoxOpen
// (leg filter _string/_put sudah guard), sehingga box
// search_view_prefs tertutup crash HiveError di Settings/
// search screen. Baca harus default persis (tv new, layout
// vertical), tulis inert tanpa notify.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/search_prefs.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('search_prefs_s85');
    Hive.init(dir.path);
    await SearchPrefs.init();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('box tertutup: baca default new + vertical, bukan crash',
      () async {
    final prefs = SearchPrefs();
    await prefs.setTvSearchStyle('classic');
    await prefs.setLayout(SearchLayout.horizontal);
    await Hive.box(SearchPrefs.boxName).close();
    expect(prefs.tvSearchStyle, 'new');
    expect(prefs.layout, SearchLayout.vertical);
  });

  test('box tertutup: tulis inert tanpa notify, nilai lama utuh',
      () async {
    final prefs = SearchPrefs();
    await prefs.setTvSearchStyle('classic');
    await prefs.setLayout(SearchLayout.horizontal);
    var notified = 0;
    prefs.addListener(() => notified++);
    await Hive.box(SearchPrefs.boxName).close();
    await prefs.setTvSearchStyle('new');
    await prefs.setLayout(SearchLayout.vertical);
    expect(notified, 0);
    await SearchPrefs.init();
    expect(prefs.tvSearchStyle, 'classic');
    expect(prefs.layout, SearchLayout.horizontal);
  });

  test('nilai sah utuh persis + notify tulis sah', () async {
    final prefs = SearchPrefs();
    expect(prefs.tvSearchStyle, 'new');
    expect(prefs.layout, SearchLayout.vertical);
    var notified = 0;
    prefs.addListener(() => notified++);
    await prefs.setTvSearchStyle('classic');
    await prefs.setLayout(SearchLayout.horizontal);
    expect(prefs.tvSearchStyle, 'classic');
    expect(prefs.layout, SearchLayout.horizontal);
    expect(notified, 2);
    await prefs.setLayout(SearchLayout.horizontal);
    expect(notified, 2, reason: 'layout sama tidak notify');
  });

  test('junk nilai fail-closed, legacy youtubeTvKeyboard utuh',
      () async {
    final prefs = SearchPrefs();
    final box = Hive.box(SearchPrefs.boxName);
    await box.put('youtubeTvKeyboard', false);
    expect(prefs.tvSearchStyle, 'classic');
    await box.put('youtubeTvKeyboard', true);
    expect(prefs.tvSearchStyle, 'new');
    for (final junk in <Object?>[123, true, 'bogus', '']) {
      await box.put('tvSearchStyle', junk);
      // Junk tvSearchStyle -> default new (semantik siklus166),
      // legacy youtubeTvKeyboard hanya saat tvSearchStyle absen.
      expect(prefs.tvSearchStyle, 'new', reason: '$junk');
      await box.put('layout', junk);
      expect(prefs.layout, SearchLayout.vertical, reason: '$junk');
    }
    await box.put('tvSearchStyle', 'new');
    await box.put('layout', 'horizontal');
    expect(prefs.tvSearchStyle, 'new');
    expect(prefs.layout, SearchLayout.horizontal);
  });

  test('setTvSearchStyle gaya tak dikenal jadi classic', () async {
    final prefs = SearchPrefs();
    await prefs.setTvSearchStyle('bogus');
    expect(prefs.tvSearchStyle, 'classic');
    await prefs.setTvSearchStyle('new');
    expect(prefs.tvSearchStyle, 'new');
  });
}
