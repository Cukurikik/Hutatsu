import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Siklus79 RB2 lime: bukti playback junk di box (kunci non-string,
/// nilai NaN/Infinity/non-num) fail-closed tanpa crash. AY24
/// gelombang-24 menutup junk fromMap search record; leg playback
/// (recordPlayback/playbackFailures) tertinggal dengan
/// Map.from + toInt() tanpa isFinite.
void main() {
  late Directory tmp;
  late SourceHealthStore store;
  late Box box;
  final now = DateTime.now().millisecondsSinceEpoch;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('playback_junk79');
    Hive.init(tmp.path);
    await SourceHealthStore.init();
    store = SourceHealthStore();
    box = Hive.box(SourceHealthStore.boxName);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('kunci non-string diabaikan, strike sah tetap terhitung', () async {
    await box.put('play::ani:1', {1: now, true: now, 'show-a': now});
    expect(store.playbackFailures(EntityId('ani:1')), 1);
    expect(store.playbackLooksDead(EntityId('ani:1')), isFalse);
  });

  test('nilai NaN/Infinity diabaikan tanpa crash', () async {
    await box.put('play::ani:1', {
      'nan': double.nan,
      'inf': double.infinity,
      'neg-inf': double.negativeInfinity,
      'show-a': now,
    });
    expect(store.playbackFailures(EntityId('ani:1')), 1);
  });

  test('nilai non-num diabaikan, strike sah utuh', () async {
    await box.put('play::ani:1', {
      'str': 'x',
      'bool': true,
      'list': [1],
      'map': {'a': 1},
      'show-a': now,
      'show-b': now,
    });
    expect(store.playbackFailures(EntityId('ani:1')), 2);
  });

  test('recordPlayback di atas junk tidak crash, junk terprune',
      () async {
    await box.put('play::ani:1', {
      1: now,
      'nan': double.nan,
      'show-a': now,
    });
    await store.recordPlayback(EntityId('ani:1'), 'show-b', ok: false);
    expect(store.playbackFailures(EntityId('ani:1')), 2);
    final stored = box.get('play::ani:1');
    expect(stored, isA<Map>());
    expect((stored as Map).keys.every((k) => k is String), isTrue);
    expect(stored.containsKey('nan'), isFalse);
  });

  test('huge finite dan negatif tetap tidak terhitung (pin sah)',
      () async {
    await box.put('play::ani:1', {
      'huge': 1e300,
      'neg': -5,
      'show-a': now,
    });
    expect(store.playbackFailures(EntityId('ani:1')), 1);
  });

  test('junk tidak menghalangi vonis sah dan success membersihkan',
      () async {
    await box.put('play::ani:1', {
      1: now,
      'nan': double.nan,
      for (var i = 0; i < SourceHealthStore.deadAfterTitles; i++)
        'show-$i': now,
    });
    expect(
      store.playbackFailures(EntityId('ani:1')),
      SourceHealthStore.deadAfterTitles,
    );
    expect(store.playbackLooksDead(EntityId('ani:1')), isTrue);
    await store.recordPlayback(EntityId('ani:1'), 'anything', ok: true);
    expect(store.playbackFailures(EntityId('ani:1')), 0);
  });
}
