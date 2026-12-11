import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test(
    'sentence progress coexists with visual progress and manual marks',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'listening-progress',
      );
      Hive.init(directory.path);
      addTearDown(() async {
        await Hive.close();
        await directory.delete(recursive: true);
      });
      await ReadStore.init();
      final store = ReadStore();

      await store.save(SourceId('source'), ShowId('novel'), ChapterId('chapter'), pos: 130, total: 1000);
      expect(store.sentenceIndex(SourceId('source'), ShowId('novel'), ChapterId('chapter')), isNull);
      await store.save(
        SourceId('source'),
        ShowId('novel'),
        ChapterId('chapter'),
        pos: 250,
        total: 1000,
        sentenceIndex: 8,
      );
      await store.setRead(SourceId('source'), ShowId('novel'), ChapterId('chapter'), read: true);
      await store.save(SourceId('source'), ShowId('novel'), ChapterId('chapter'), pos: 300, total: 1000);
      expect(store.sentenceIndex(SourceId('source'), ShowId('novel'), ChapterId('chapter')), 8);
      expect(store.get(SourceId('source'), ShowId('novel'), ChapterId('chapter'))?.pos, 300);
      expect(store.finished(SourceId('source'), ShowId('novel'), ChapterId('chapter')), isTrue);
      await store.setRead(SourceId('source'), ShowId('novel'), ChapterId('chapter'), read: false);
      expect(store.sentenceIndex(SourceId('source'), ShowId('novel'), ChapterId('chapter')), isNull);
    },
  );
}
