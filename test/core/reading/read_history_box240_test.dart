import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus240 pin: box read_history terbuka dynamic/Object?/
// Object jalur lain atau tipe asing/tertutup membuat
// Hive.box<Map> polos throw di save/recent/remove/clearLocal/
// listenable. Whitelist Map/dynamic/Object?/Object; asing/
// tertutup inert zero-write, box asing utuh tanpa reopen.
void main() {
  late Directory dir;
  late ReadHistory history;

  ReadEntry entry() => ReadEntry(
    sourceId: const SourceId('zm'),
    showId: const ShowId('show240'),
    title: 'Judul 240',
    chapterId: const ChapterId('ch1'),
    chapterUrl: const ChapterUrl('zm://manga/show240/ch1'),
    pos: 3,
    total: 20,
    updatedMs: 1700000000000,
    type: ProviderType.manga,
  );

  Future<void> setup(Future<void> Function() open) async {
    dir = await Directory.systemTemp.createTemp('rh240');
    Hive.init(dir.path);
    await open();
    history = ReadHistory(SupabaseService(), () => null);
    IncognitoMode.notifier.value = false;
  }

  tearDown(() async {
    IncognitoMode.notifier.value = false;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> roundTrip() async {
    await history.save(entry());
    expect(history.recent().map((e) => e.title), ['Judul 240']);
    expect(history.all().map((e) => e.title), ['Judul 240']);
    history.listenable()?.addListener(() {});
    await history.remove(const SourceId('zm'), const ShowId('show240'));
    expect(history.recent(), isEmpty);
    await history.save(entry());
    await history.clearLocal();
    expect(history.recent(), isEmpty);
  }

  test('kontrol box Map sah round-trip', () async {
    await setup(() => Hive.openBox<Map>(ReadHistory.boxName));
    await roundTrip();
  });

  test('box dynamic junk non-Map tidak crash, round-trip sah', () async {
    await setup(() async {
      final box = await Hive.openBox<dynamic>(ReadHistory.boxName);
      await box.put('junk240', 'bukan-map');
    });
    await roundTrip();
  });

  test('box Object? round-trip sah', () async {
    await setup(() => Hive.openBox<Object?>(ReadHistory.boxName));
    await roundTrip();
  });

  test('box Object round-trip sah', () async {
    await setup(() => Hive.openBox<Object>(ReadHistory.boxName));
    await roundTrip();
  });

  test('box asing String inert zero-write dan utuh', () async {
    await setup(() async {
      final box = await Hive.openBox<String>(ReadHistory.boxName);
      await box.put('asing', 'tetap');
    });
    await history.save(entry());
    expect(history.recent(), isEmpty);
    history.listenable()?.addListener(() {});
    await history.remove(const SourceId('zm'), const ShowId('show240'));
    await history.clearLocal();
    expect(Hive.box<String>(ReadHistory.boxName).get('asing'), 'tetap');
    expect(Hive.box<String>(ReadHistory.boxName).length, 1);
  });

  test('box tertutup inert tanpa reopen', () async {
    await setup(() async {});
    await history.save(entry());
    expect(history.recent(), isEmpty);
    history.listenable()?.addListener(() {});
    await history.remove(const SourceId('zm'), const ShowId('show240'));
    await history.clearLocal();
    expect(Hive.isBoxOpen(ReadHistory.boxName), isFalse);
  });
}
