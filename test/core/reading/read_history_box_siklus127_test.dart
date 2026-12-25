// Siklus127: box read_history terbuka tipe lain jalur lain
// tidak boleh abort all/recent/remove/listenable; tipe
// asing fail-closed utuh, Box<dynamic> junk dilewati.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('siklus127 read box String fail-closed utuh', () async {
    final dir = await Directory.systemTemp.createTemp('rh127s');
    Hive.init(dir.path);
    final foreign = await Hive.openBox<String>(ReadHistory.boxName);
    await foreign.put('asing', 'tetap');
    final store = ReadHistory(SupabaseService(), () => null);
    expect(store.all(), isEmpty);
    expect(store.recent(), isEmpty);
    expect(store.listenable(), isNull);
    await store.remove(const SourceId('src'), const ShowId('show'));
    await store.clearLocal();
    expect(foreign.get('asing'), 'tetap');
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('siklus127 read box dynamic junk dilewati', () async {
    final dir = await Directory.systemTemp.createTemp('rh127d');
    Hive.init(dir.path);
    final dyn = await Hive.openBox<dynamic>(ReadHistory.boxName);
    await dyn.put('junk', 'bukan-map');
    final store = ReadHistory(SupabaseService(), () => null);
    expect(store.all(), isEmpty);
    expect(store.recent(), isEmpty);
    expect(store.listenable(), isNotNull);
    await Hive.close();
    await dir.delete(recursive: true);
  });
}
