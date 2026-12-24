import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Siklus82 RB2 lime: kunci bukti playback kosong/whitespace
/// fail-closed. Siklus79 menutup kunci non-string; kunci String
/// blank masih terhitung judul berbeda sehingga 6 varian
/// whitespace junk memvonis playback mati palsu.
void main() {
  late Directory tmp;
  late SourceHealthStore store;
  late Box box;
  final now = DateTime.now().millisecondsSinceEpoch;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('playback_blank82');
    Hive.init(tmp.path);
    await SourceHealthStore.init();
    store = SourceHealthStore();
    box = Hive.box(SourceHealthStore.boxName);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('kunci blank di box tidak terhitung, strike sah utuh', () async {
    await box.put('play::ani:1', {
      '': now,
      ' ': now,
      '  ': now,
      '\t': now,
      '\n': now,
      ' \t\n ': now,
      'show-a': now,
    });
    expect(store.playbackFailures(EntityId('ani:1')), 1);
    expect(store.playbackLooksDead(EntityId('ani:1')), isFalse);
  });

  test('recordPlayback gagal berkunci blank tidak menulis bukti',
      () async {
    await store.recordPlayback(EntityId('ani:1'), '   ', ok: false);
    await store.recordPlayback(EntityId('ani:1'), '', ok: false);
    expect(store.playbackFailures(EntityId('ani:1')), 0);
    expect(box.get('play::ani:1'), isNull);
  });

  test('sukses berkunci blank tidak menghapus bukti sah', () async {
    await box.put('play::ani:1', {'show-a': now, 'show-b': now});
    await store.recordPlayback(EntityId('ani:1'), ' \t', ok: true);
    expect(store.playbackFailures(EntityId('ani:1')), 2);
  });

  test('kunci sah berpadding tetap terhitung persis (pin sah)',
      () async {
    await box.put('play::ani:1', {' show-a ': now, 'show-b': now});
    expect(store.playbackFailures(EntityId('ani:1')), 2);
    await store.recordPlayback(EntityId('ani:1'), ' show-c ', ok: false);
    expect(store.playbackFailures(EntityId('ani:1')), 3);
    final stored = box.get('play::ani:1') as Map;
    expect(stored.containsKey(' show-c '), isTrue);
  });

  test('junk blank terprune saat record sah, vonis sah tetap jalan',
      () async {
    await box.put('play::ani:1', {
      '': now,
      ' ': now,
      for (var i = 0; i < SourceHealthStore.deadAfterTitles; i++)
        'show-$i': now,
    });
    expect(
      store.playbackFailures(EntityId('ani:1')),
      SourceHealthStore.deadAfterTitles,
    );
    expect(store.playbackLooksDead(EntityId('ani:1')), isTrue);
    await store.recordPlayback(EntityId('ani:1'), 'show-x', ok: false);
    final stored = box.get('play::ani:1') as Map;
    expect(stored.containsKey(''), isFalse);
    expect(stored.containsKey(' '), isFalse);
    await store.recordPlayback(EntityId('ani:1'), 'show-x', ok: true);
    expect(store.playbackFailures(EntityId('ani:1')), 0);
  });
}
