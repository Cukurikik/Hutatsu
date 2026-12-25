// Siklus127: box activity_ledger terbuka tipe lain jalur
// lain tidak boleh abort ensure/recordingStartedAt/
// entriesFor; tipe asing fail-closed utuh, Box<dynamic>
// junk dilewati.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/stats/activity_ledger.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('siklus127 ledger box String fail-closed utuh', () async {
    final dir = await Directory.systemTemp.createTemp('al127s');
    Hive.init(dir.path);
    final foreign = await Hive.openBox<String>(ActivityLedger.boxName);
    await foreign.put('asing', 'tetap');
    final ledger = ActivityLedger();
    expect(ledger.recordingStartedAt(), isNull);
    expect(await ledger.ensureRecordingStarted(), isNull);
    final result = ledger.entriesFor(kDefaultProfileId);
    expect(result.entries, isEmpty);
    expect(foreign.get('asing'), 'tetap');
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('siklus127 ledger box dynamic junk dilewati', () async {
    final dir = await Directory.systemTemp.createTemp('al127d');
    Hive.init(dir.path);
    final dyn = await Hive.openBox<dynamic>(ActivityLedger.boxName);
    await dyn.put('junk', 'bukan-map');
    final ledger = ActivityLedger();
    expect(ledger.recordingStartedAt(), isNull);
    final result = ledger.entriesFor(kDefaultProfileId);
    expect(result.entries, isEmpty);
    await Hive.close();
    await dir.delete(recursive: true);
  });
}
