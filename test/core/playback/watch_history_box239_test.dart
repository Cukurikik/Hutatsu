import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus239 pin: box watch_history terbuka dynamic/Object?/
// Object jalur lain atau tipe asing/tertutup membuat
// Hive.box<Map> polos throw di save/recent/remove/clearLocal.
// Whitelist Map/dynamic/Object?/Object; asing/tertutup inert
// zero-write, box asing utuh tanpa reopen.
void main() {
  late Directory dir;
  late WatchHistory history;

  HistoryEntry entry() => HistoryEntry(
    sourceId: const SourceId('zm'),
    showId: const ShowId('show239'),
    showTitle: 'Judul 239',
    showUrl: const ShowUrl('zm://anime/show239'),
    category: 'anime',
    episodeId: const EpisodeId('ep1'),
    episodeNumber: 1,
    episodeUrl: const EpisodeUrl('zm://anime/show239/ep1'),
    position: const Duration(minutes: 5),
    duration: const Duration(minutes: 24),
    updatedAt: 1700000000000,
  );

  Future<void> setup(Future<void> Function() open) async {
    dir = await Directory.systemTemp.createTemp('wh239');
    Hive.init(dir.path);
    await open();
    history = WatchHistory(SupabaseService(), () => null);
    IncognitoMode.notifier.value = false;
  }

  tearDown(() async {
    IncognitoMode.notifier.value = false;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> roundTrip() async {
    await history.save(entry(), recordActivity: false);
    expect(history.recent().map((e) => e.showTitle), ['Judul 239']);
    await history.remove(const SourceId('zm'), const ShowId('show239'));
    expect(history.recent(), isEmpty);
    await history.save(entry(), recordActivity: false);
    await history.clearLocal();
    expect(history.recent(), isEmpty);
  }

  test('kontrol box Map sah round-trip', () async {
    await setup(() => Hive.openBox<Map>(WatchHistory.boxName));
    await roundTrip();
  });

  test('box dynamic junk non-Map tidak crash, round-trip sah', () async {
    await setup(() async {
      final box = await Hive.openBox<dynamic>(WatchHistory.boxName);
      await box.put('junk239', 'bukan-map');
    });
    await roundTrip();
  });

  test('box Object? round-trip sah', () async {
    await setup(() => Hive.openBox<Object?>(WatchHistory.boxName));
    await roundTrip();
  });

  test('box Object round-trip sah', () async {
    await setup(() => Hive.openBox<Object>(WatchHistory.boxName));
    await roundTrip();
  });

  test('box asing String inert zero-write dan utuh', () async {
    await setup(() async {
      final box = await Hive.openBox<String>(WatchHistory.boxName);
      await box.put('asing', 'tetap');
    });
    await history.save(entry(), recordActivity: false);
    expect(history.recent(), isEmpty);
    await history.remove(const SourceId('zm'), const ShowId('show239'));
    await history.clearLocal();
    expect(Hive.box<String>(WatchHistory.boxName).get('asing'), 'tetap');
    expect(Hive.box<String>(WatchHistory.boxName).length, 1);
  });

  test('box tertutup inert tanpa reopen', () async {
    await setup(() async {});
    await history.save(entry(), recordActivity: false);
    expect(history.recent(), isEmpty);
    await history.remove(const SourceId('zm'), const ShowId('show239'));
    await history.clearLocal();
    expect(Hive.isBoxOpen(WatchHistory.boxName), isFalse);
  });
}
