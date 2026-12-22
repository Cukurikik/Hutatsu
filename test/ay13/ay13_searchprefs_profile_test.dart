// AY13 SearchPrefs per profil — bisa-merah dulu (konstruktor baru).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/search_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('AY13 SearchPrefs per profil', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ay13_prefs');
      Hive.init(dir.path);
      await SearchPrefs.init();
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('filter/sort/genre/scope terpisah per profil, default legacy',
        () async {
      var current = const ProfileId('default');
      final prefs = SearchPrefs(
        currentProfileId: () => current,
        identityLoaded: () => true,
        incognito: () => false,
      );
      await prefs.setGenre('Action');
      await prefs.setSortName('newest');
      await prefs.setCurrentSourceOnly(false);
      // Default profile keeps the legacy keys (no migration).
      expect(Hive.box(SearchPrefs.boxName).get('genre'), 'Action');

      current = const ProfileId('prof-b');
      expect(prefs.genre, isNull);
      expect(prefs.sortName, isNull);
      expect(prefs.currentSourceOnly, isTrue);
      await prefs.setGenre('Horror');
      await prefs.setContentFilterName('manga');

      current = const ProfileId('default');
      expect(prefs.genre, 'Action');
      expect(prefs.contentFilterName, isNull);
      current = const ProfileId('prof-b');
      expect(prefs.genre, 'Horror');
      expect(prefs.contentFilterName, 'manga');
    });

    test('incognito + identitas belum termuat fail-closed', () async {
      var incognito = false;
      var loaded = true;
      final prefs = SearchPrefs(
        currentProfileId: () => const ProfileId('prof-a'),
        identityLoaded: () => loaded,
        incognito: () => incognito,
      );
      await prefs.setGenre('Action');
      incognito = true;
      expect(prefs.genre, isNull, reason: 'incognito tidak melihat profil');
      await prefs.setGenre('Horror');
      await prefs.setSortName('newest');
      incognito = false;
      expect(prefs.genre, 'Action', reason: 'incognito tidak menulis');
      expect(prefs.sortName, isNull);
      loaded = false;
      expect(prefs.genre, isNull);
      await prefs.setGenre('Comedy');
      loaded = true;
      expect(prefs.genre, 'Action');
    });

    test('getter anti-cast-crash nilai corrupt di box', () async {
      final prefs = SearchPrefs(
        currentProfileId: () => const ProfileId('default'),
        identityLoaded: () => true,
        incognito: () => false,
      );
      final box = Hive.box(SearchPrefs.boxName);
      await box.put('genre', 42);
      await box.put('sort', true);
      await box.put('currentSourceOnly', 'yes');
      expect(prefs.genre, isNull);
      expect(prefs.sortName, isNull);
      expect(prefs.currentSourceOnly, isTrue);
    });

    test('layout + tvSearchStyle tetap device-global', () async {
      var current = const ProfileId('default');
      final prefs = SearchPrefs(
        currentProfileId: () => current,
        identityLoaded: () => true,
        incognito: () => true,
      );
      await prefs.setLayout(SearchLayout.horizontal);
      await prefs.setTvSearchStyle('classic');
      current = const ProfileId('prof-b');
      expect(prefs.layout, SearchLayout.horizontal);
      expect(prefs.tvSearchStyle, 'classic');
    });
  });
}
