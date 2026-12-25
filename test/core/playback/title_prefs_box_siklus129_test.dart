// Siklus129: box title_prefs terbuka tipe lain jalur lain
// tidak boleh abort TitlePrefsStore; tipe asing fail-closed
// utuh, Box<dynamic> junk dilewati.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/title_prefs.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const src = SourceId('js:m');
  const show = ShowUrl('https://example.invalid/show1');
  test('siklus129 title_prefs box String fail-closed utuh', () async {
    final dir = await Directory.systemTemp.createTemp('tp129s');
    Hive.init(dir.path);
    final foreign = await Hive.openBox<String>(TitlePrefsStore.boxName);
    await foreign.put('asing', 'tetap');
    final store = TitlePrefsStore();
    expect(store.category(src, show), isNull);
    expect(store.quality(src, show), isNull);
    expect(store.speed(src, show), isNull);
    expect(store.isFavorite(src, show), isFalse);
    expect(store.subtitleChoice(src, show), isNull);
    await store.setCategory(src, show, 'sub');
    await store.setQuality(src, show, '1080p');
    expect(await store.toggleFavorite(src, show), isFalse);
    expect(await store.purgeProfile(kDefaultProfileId), 0);
    expect(foreign.get('asing'), 'tetap');
    expect(foreign.length, 1);
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('siklus129 title_prefs box dynamic junk dilewati', () async {
    final dir = await Directory.systemTemp.createTemp('tp129d');
    Hive.init(dir.path);
    final dyn = await Hive.openBox<dynamic>(TitlePrefsStore.boxName);
    await dyn.put('junk', 'bukan-map');
    final store = TitlePrefsStore();
    await store.setCategory(src, show, 'dub');
    expect(store.category(src, show), 'dub');
    expect(dyn.get('junk'), 'bukan-map');
    await Hive.close();
    await dir.delete(recursive: true);
  });
}
