import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/features/downloads/download_location_screen.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _DownloadManager extends Fake implements DownloadManager {
  @override
  Future<List<({String path, String label, bool removable})>>
  listDownloadVolumes() async => const [];
}

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    Hive.init(dir.path);
    await Hive.openBox(DownloadPrefs.boxName);
    GetIt.instance.registerSingleton<DownloadPrefs>(DownloadPrefs());
    GetIt.instance.registerSingleton<DownloadManager>(_DownloadManager());
  });

  tearDown(() async {
    await GetIt.instance.reset();
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  testWidgets('renders Choose folder tile and default current-location label',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: DownloadLocationScreen()),
    );
    await tester.pump();

    expect(find.text('Choose folder…'), findsOneWidget);
    expect(find.text('Downloads › Hutatsu'), findsOneWidget);
  });

  group('folderLabelFromUri', () {
    Uri tree(EntityId docId) => Uri.parse(
        'content://com.android.externalstorage.documents/tree/$docId');

    test('internal storage folder', () {
      expect(folderLabelFromUri(tree(EntityId('primary%3AMovies'))),
          'Internal storage › Movies');
    });
    test('nested internal folder', () {
      expect(folderLabelFromUri(tree(EntityId('primary%3AMovies%2FAnime'))),
          'Internal storage › Movies › Anime');
    });
    test('SD card folder', () {
      expect(folderLabelFromUri(tree(EntityId('1A2B-3C4D%3ADownloads'))),
          'SD card › Downloads');
    });
    test('falls back to Folder when unparseable', () {
      expect(folderLabelFromUri(Uri.parse('content://x/tree/')), 'Folder');
    });
  });
}
