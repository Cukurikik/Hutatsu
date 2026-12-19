// T9: per-profile search history + local-only suggestions.
// History is device-only; typing suggestions come from this profile's
// past searches alone (no server query). Incognito and Kids/unknown
// identity seal the store: nothing recorded, nothing shown, explicit
// deletion still works.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/search_history.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  var profile = const ProfileId('default');
  var kids = false;

  SearchHistory store() => SearchHistory(
    currentProfileId: () => profile,
    kidsIdentity: () => kids,
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('search_history_t9');
    Hive.init(dir.path);
    await SearchHistory.init();
    await IncognitoMode.init();
    profile = const ProfileId('default');
    kids = false;
  });

  tearDown(() async {
    IncognitoMode.notifier.value = false;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('default profile keeps the legacy queries key', () async {
    await store().add('Naruto');
    final box = Hive.box(SearchHistory.boxName);
    expect(box.get('queries'), ['Naruto']);
    expect(store().recent(), ['Naruto']);
  });

  test('history is isolated per profile', () async {
    await store().add('Naruto');
    profile = const ProfileId('profile-b');
    expect(store().recent(), isEmpty);
    await store().add('One Piece');
    expect(store().recent(), ['One Piece']);
    profile = const ProfileId('default');
    expect(store().recent(), ['Naruto']);
  });

  test('clear deletes only the active profile bucket', () async {
    await store().add('Naruto');
    profile = const ProfileId('profile-b');
    await store().add('One Piece');
    await store().clear();
    expect(store().recent(), isEmpty);
    profile = const ProfileId('default');
    expect(store().recent(), ['Naruto']);
  });

  test('suggestions are local: prefix first, exact excluded', () async {
    final s = store();
    await s.add('the naruto movie');
    await s.add('Naruto Shippuden');
    await s.add('Boruto');
    await s.add('naruto');
    expect(s.suggestionsFor('naruto'), [
      'Naruto Shippuden',
      'the naruto movie',
    ]);
    expect(s.suggestionsFor('  '), isEmpty);
    expect(s.suggestionsFor('zzz'), isEmpty);
  });

  test('incognito records nothing and hides stored history', () async {
    await store().add('Naruto');
    IncognitoMode.notifier.value = true;
    await store().add('Secret Query');
    expect(store().recent(), isEmpty);
    expect(store().suggestionsFor('nar'), isEmpty);
    IncognitoMode.notifier.value = false;
    expect(store().recent(), ['Naruto']);
  });

  test('kids identity seals recording and display, deletion works',
      () async {
    await store().add('Naruto');
    kids = true;
    await store().add('Kids Query');
    expect(store().recent(), isEmpty);
    expect(store().suggestionsFor('nar'), isEmpty);
    // Explicit deletion is always allowed, even while sealed.
    await store().clear();
    kids = false;
    expect(store().recent(), isEmpty);
  });

  test('remove on empty history does not throw', () async {
    await store().remove('nothing');
    expect(store().recent(), isEmpty);
  });

  test('dedupe is case-insensitive and newest-first, capped at 12',
      () async {
    final s = store();
    for (var i = 0; i < 15; i++) {
      await s.add('query $i');
    }
    await s.add('QUERY 14');
    final recent = s.recent();
    expect(recent.length, 12);
    expect(recent.first, 'QUERY 14');
    expect(recent.where((e) => e.toLowerCase() == 'query 14').length, 1);
  });
}
