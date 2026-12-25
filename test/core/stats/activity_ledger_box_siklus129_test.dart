// Siklus129: box activity_ledger terbuka tipe lain jalur lain
// tidak boleh abort ActivityLedger; tipe asing fail-closed
// utuh, Box<dynamic> junk dilewati.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/stats/activity_ledger.dart';
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('siklus129 activity_ledger box String fail-closed utuh', () async {
    final dir = await Directory.systemTemp.createTemp('al129s');
    Hive.init(dir.path);
    final foreign = await Hive.openBox<String>(ActivityLedger.boxName);
    await foreign.put('asing', 'tetap');
    final ledger = ActivityLedger();
    expect(ledger.recordingStartedAt(), isNull);
    expect(await ledger.ensureRecordingStarted(), isNull);
    await ledger.purgeProfile(kDefaultProfileId);
    expect(foreign.get('asing'), 'tetap');
    expect(foreign.length, 1);
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('siklus129 activity_ledger box dynamic junk dilewati', () async {
    final dir = await Directory.systemTemp.createTemp('al129d');
    Hive.init(dir.path);
    final dyn = await Hive.openBox<dynamic>(ActivityLedger.boxName);
    await dyn.put('junk', 'bukan-map');
    final ledger = ActivityLedger();
    final started = await ledger.ensureRecordingStarted(const ProfileId('p129'));
    expect(started, isNotNull);
    expect(ledger.recordingStartedAt(const ProfileId('p129')), isNotNull);
    expect(dyn.get('junk'), 'bukan-map');
    await Hive.close();
    await dir.delete(recursive: true);
  });
}
