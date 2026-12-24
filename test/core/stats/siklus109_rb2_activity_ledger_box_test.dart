import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/stats/activity_ledger.dart';

// Siklus109 RB2 lime: a foreign-typed open 'activity_ledger' box
// must fail closed (empty reads, inert writes, box untouched)
// instead of crashing with a HiveError from Hive.box<Map>.
void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ledger109_test');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('foreign-typed open box: reads empty/null, no crash', () async {
    await Hive.openBox<int>(ActivityLedger.boxName);
    final ledger = ActivityLedger();
    final result = ledger.entriesFor(kDefaultProfileId);
    expect(result.entries, isEmpty);
    expect(result.invalidEntries, 0);
    expect(ledger.recordingStartedAt(), isNull);
  });

  test('foreign-typed open box: ensure/purge/flush inert, untouched',
      () async {
    final foreign = await Hive.openBox<int>(ActivityLedger.boxName);
    await foreign.put('keep', 7);
    final ledger = ActivityLedger();
    expect(await ledger.ensureRecordingStarted(), isNull);
    await ledger.flush();
    await ledger.purgeProfile(kDefaultProfileId);
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(Hive.isBoxOpen(ActivityLedger.boxName), isTrue);
  });

  test('closed box: reads empty/null, ensure inert, no reopen', () async {
    final ledger = ActivityLedger();
    expect(ledger.entriesFor(kDefaultProfileId).entries, isEmpty);
    expect(ledger.recordingStartedAt(), isNull);
    expect(await ledger.ensureRecordingStarted(), isNull);
    expect(Hive.isBoxOpen(ActivityLedger.boxName), isFalse);
  });

  test('normal box: ensure + recording round-trip still works', () async {
    await ActivityLedger.init();
    final ledger = ActivityLedger();
    final started = await ledger.ensureRecordingStarted();
    expect(started, isNotNull);
    expect(ledger.recordingStartedAt()?.millisecondsSinceEpoch,
        started!.millisecondsSinceEpoch);
    expect((await ledger.ensureRecordingStarted())?.millisecondsSinceEpoch,
        started.millisecondsSinceEpoch);
  });
}
