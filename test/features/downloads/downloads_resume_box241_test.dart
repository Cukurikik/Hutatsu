// Siklus241: tile unduhan membaca listenable box resume; box
// resume_positions bisa terbuka dynamic/Object?/Object jalur
// lain, tipe asing, atau tertutup - Hive.box<Map> polos throw
// HiveError saat build. Asing/tertutup fail-closed zero-write.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/features/downloads/downloads_screen.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _FakeDownloadManager extends ChangeNotifier implements DownloadManager {
  @override
  Map<String, List<DownloadRecord>> get byShow => const {};
  @override
  List<DownloadRecord> get all => const [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DownloadRecord _record() => DownloadRecord(
  id: EntityId('d1'),
  sourceId: SourceId('src'),
  showId: ShowId('show'),
  showTitle: 'Show',
  showUrl: ShowUrl('/show/1'),
  episodeId: EpisodeId('ep1'),
  episodeUrl: EpisodeUrl(''),
  episodeNumber: 3,
  episodeTitle: 'Pilot',
  category: 'sub',
  quality: '1080p',
  status: DownloadStatus.done,
  progress: 1,
  bytesTotal: 120 * 1024 * 1024,
  filePath: '/tmp/ep1.mkv',
  subtitles: const [OfflineSubtitle(lang: 'en', path: '/tmp/ep1.vtt')],
  createdAt: 0,
);

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dl_resume241');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> pumpTile(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DownloadTile(
            record: _record(),
            manager: _FakeDownloadManager(),
            resume: ResumeStore(),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('foreign String resume box does not crash tile', (tester) async {
    await tester.runAsync(() async {
      final box = await Hive.openBox<String>(ResumeStore.boxName);
      await box.put('junk', 'keep');
    });
    await pumpTile(tester);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('1080p'), findsWidgets);
    expect(Hive.box<String>(ResumeStore.boxName).get('junk'), 'keep');
  });

  testWidgets('closed resume box does not crash tile', (tester) async {
    await pumpTile(tester);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('1080p'), findsWidgets);
    expect(Hive.isBoxOpen(ResumeStore.boxName), isFalse);
  });

  testWidgets('dynamic resume box still shows progress', (tester) async {
    await tester.runAsync(() async {
      await Hive.openBox<dynamic>(ResumeStore.boxName);
      await ResumeStore().save(
        SourceId('src'),
        ShowId('/show/1'),
        EpisodeId('ep1'),
        const Duration(minutes: 8, seconds: 32),
        const Duration(minutes: 24, seconds: 10),
      );
    });
    await pumpTile(tester);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('8:32 / 24:10'), findsOneWidget);
  });
}
