import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';
import 'package:hutatsu/core/zmode/zmode_source_prefs.dart';

void main() {
  late Directory dir;
  late ZSourcePrefs prefs;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('zsource176');
    Hive.init(dir.path);
    prefs = await ZSourcePrefs.open();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('jarum176 blank set never clobbers a legit explicit pick', () async {
    await prefs.set(ZKind.anime, SourceId('ani:1'));
    await prefs.set(ZKind.anime, SourceId(''));
    expect(prefs.get(ZKind.anime), 'ani:1');
    await prefs.set(ZKind.movie, SourceId('   '));
    expect(prefs.get(ZKind.tv), 'ani:1');
  });

  test('jarum176 blank rememberLastGood never clobbers last good', () async {
    await prefs.rememberLastGood(ZKind.manga, SourceId('mihon:2'));
    await prefs.rememberLastGood(ZKind.manga, SourceId('  '));
    expect(prefs.lastGood(ZKind.manga), 'mihon:2');
  });

  test('jarum176 legit ids preserved exactly, clear still clears', () async {
    await prefs.set(ZKind.movie, SourceId('cs:4K HDHUB'));
    expect(prefs.get(ZKind.anime), 'cs:4K HDHUB');
    await prefs.rememberLastGood(ZKind.novel, SourceId('lnr:3'));
    expect(prefs.lastGood(ZKind.novel), 'lnr:3');
    await prefs.clear(ZKind.anime);
    expect(prefs.get(ZKind.movie), isNull);
    await prefs.clearLastGood(ZKind.novel);
    expect(prefs.lastGood(ZKind.novel), isNull);
  });
}
