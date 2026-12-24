import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Siklus81 RB2 lime: reason junk/inkonsisten di record
/// kesehatan fail-closed. fromMap menerima reason apa pun
/// lewat toString(), jadi status ok + reason error tampil
/// healthy di dashboard (failed hanya dead/timeout/blocked),
/// dead + reason ok bohong, dan reason hilang pada dead jadi
/// 'dead' di luar set reason terdokumentasi. Kontrak sahnya
/// pemetaan produksi record(): ok->{ok,empty,slow,timeout,
/// blocked}, slow->{slow}, dead->{error}.
void main() {
  const stamp = 1700000000000;

  SourceHealthRecord? rec(String status, Object? reason,
      {bool omitReason = false}) {
    return SourceHealthRecord.fromMap({
      'status': status,
      'checkedAtMs': stamp,
      if (!omitReason) 'reason': reason,
    });
  }

  test('ok + reason error inkonsisten jadi ok, bukan healthy bohong', () {
    final r = rec('ok', 'error');
    expect(r, isNotNull);
    expect(r!.status, SourceHealth.ok);
    expect(r.reason, 'ok');
  });

  test('dead hanya reason error, selain itu fallback error', () {
    for (final junk in ['ok', 'empty', 'slow', 'timeout', 'blocked']) {
      expect(rec('dead', junk)!.reason, 'error', reason: 'reason=$junk');
    }
    expect(rec('dead', null, omitReason: true)!.reason, 'error');
    expect(rec('dead', null)!.reason, 'error');
  });

  test('slow hanya reason slow, selain itu fallback slow', () {
    for (final junk in ['ok', 'empty', 'timeout', 'blocked', 'error']) {
      expect(rec('slow', junk)!.reason, 'slow', reason: 'reason=$junk');
    }
    expect(rec('slow', null, omitReason: true)!.reason, 'slow');
  });

  test('reason junk non-string/asing jadi fallback status', () {
    for (final junk in <Object?>[
      123,
      true,
      {'x': 1},
      ['timeout'],
      'Timeout',
      ' timeout ',
      '',
      'dead',
    ]) {
      expect(rec('ok', junk)!.reason, 'ok', reason: 'reason=$junk');
      expect(rec('dead', junk)!.reason, 'error', reason: 'reason=$junk');
    }
    expect(rec('ok', null, omitReason: true)!.reason, 'ok');
  });

  test('reason sah pemetaan produksi dipertahankan persis', () {
    for (final ok in ['ok', 'empty', 'slow', 'timeout', 'blocked']) {
      expect(rec('ok', ok)!.reason, ok, reason: 'reason=$ok');
    }
    expect(rec('slow', 'slow')!.reason, 'slow');
    expect(rec('dead', 'error')!.reason, 'error');
  });

  group('store dengan record racun reason di box', () {
    late Directory tmp;
    late SourceHealthStore store;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('health_reason81');
      Hive.init(tmp.path);
      await SourceHealthStore.init();
      store = SourceHealthStore();
    });

    tearDown(() async {
      await Hive.deleteFromDisk();
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    test('recordOf menormalkan reason inkonsisten tanpa crash', () async {
      final box = Hive.box(SourceHealthStore.boxName);
      await box.put('x', {
        'status': 'ok',
        'reason': 'error',
        'checkedAtMs': stamp,
      });
      await box.put('y', {
        'status': 'dead',
        'reason': 'ok',
        'checkedAtMs': stamp,
      });
      expect(store.recordOf(EntityId('x'))!.reason, 'ok');
      expect(store.recordOf(EntityId('y'))!.reason, 'error');
      expect(store.statusOf(EntityId('y')), SourceHealth.ok);
    });
  });
}
