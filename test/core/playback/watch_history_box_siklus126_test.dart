// Siklus126: box watch_history terbuka tipe lain jalur lain
// tidak boleh abort recent/remove; tipe asing fail-closed,
// Box<dynamic> berisi Map tetap terbaca, junk dilewati.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('siklus126 watch box String fail-closed utuh', () async {
    final dir = await Directory.systemTemp.createTemp('wh126s');
    Hive.init(dir.path);
    final foreign = await Hive.openBox<String>(WatchHistory.boxName);
    await foreign.put('asing', 'tetap');
    final store = WatchHistory(SupabaseService(), () => null);
    expect(store.recent(), isEmpty);
    expect(store.all(), isEmpty);
    await store.remove(const SourceId('src'), const ShowId('show'));
    expect(foreign.get('asing'), 'tetap');
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('siklus126 watch box dynamic Map terbaca junk dilewati', () async {
    final dir = await Directory.systemTemp.createTemp('wh126d');
    Hive.init(dir.path);
    final dyn = await Hive.openBox<dynamic>(WatchHistory.boxName);
    await dyn.put('junk', 'bukan-map');
    final store = WatchHistory(SupabaseService(), () => null);
    expect(store.recent(), isEmpty);
    await Hive.close();
    await dir.delete(recursive: true);
  });
}
