import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Siklus80 RB2 lime: stamp huge finite di record kesehatan
/// fail-closed. fromMap hanya memeriksa isFinite, jadi
/// checkedAtMs 1e300 lolos lalu toInt() saturasi int64 maks dan
/// getter checkedAt (DateTime.fromMillisecondsSinceEpoch) melempar
/// di pemanggil dashboard/heal/statusOf. Cap 4102444800000
/// (2100-01-01, pola index_retry/next_episode transport).
void main() {
  const cap = 4102444800000;

  test('checkedAtMs huge finite jadi null, tidak melempar', () {
    for (final junk in <num>[1e300, cap + 1, 8640000000000001]) {
      expect(
        SourceHealthRecord.fromMap(
            {'status': 'dead', 'checkedAtMs': junk}),
        isNull,
        reason: 'checkedAtMs=$junk',
      );
    }
  });

  test('checkedAtMs tepat cap sah dan checkedAt tidak melempar', () {
    final r = SourceHealthRecord.fromMap(
        {'status': 'dead', 'checkedAtMs': cap});
    expect(r, isNotNull);
    expect(r!.checkedAtMs, cap);
    expect(r.checkedAt.millisecondsSinceEpoch, cap);
  });

  test('future sah +1 tahun AY23 dipertahankan persis', () {
    final future =
        DateTime.now().millisecondsSinceEpoch + 365 * 24 * 3600 * 1000;
    final r = SourceHealthRecord.fromMap(
        {'status': 'dead', 'checkedAtMs': future});
    expect(r!.checkedAtMs, future);
  });

  test('responseMs huge jadi null, record tetap sah', () {
    for (final junk in <num>[1e300, cap + 1]) {
      final r = SourceHealthRecord.fromMap({
        'status': 'ok',
        'checkedAtMs': 1700000000000,
        'responseMs': junk,
      });
      expect(r, isNotNull);
      expect(r!.responseMs, isNull, reason: 'responseMs=$junk');
    }
  });

  test('responseMs sah dipertahankan persis', () {
    final r = SourceHealthRecord.fromMap({
      'status': 'ok',
      'checkedAtMs': 1700000000000,
      'responseMs': 42,
    });
    expect(r!.responseMs, 42);
  });

  group('store dengan record racun huge di box', () {
    late Directory tmp;
    late SourceHealthStore store;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('health_huge80');
      Hive.init(tmp.path);
      await SourceHealthStore.init();
      store = SourceHealthStore();
    });

    tearDown(() async {
      await Hive.deleteFromDisk();
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    test('statusOf/isSkippable fail-closed unknown tanpa crash',
        () async {
      final box = Hive.box(SourceHealthStore.boxName);
      await box.put('x', {'status': 'dead', 'checkedAtMs': 1e300});
      expect(store.recordOf(EntityId('x')), isNull);
      expect(store.statusOf(EntityId('x')), SourceHealth.ok);
      expect(store.isSkippable(EntityId('x')), isFalse);
    });
  });
}
