import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/streaming_prefs.dart';

// Siklus128 lime: StreamingPrefs used a plain Hive.box call in
// _boxOrNull (region/setRegion) — a foreign-typed open box
// crashed HiveError on the synchronous read path used during
// widget build. Fail closed: region falls back to the device
// region, writes stay inert zero-write, foreign box untouched,
// never reopened.
void main() {
  late Directory dir;
  late int revisionBefore;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('stream128');
    Hive.init(dir.path);
    StreamingPrefs.deviceRegion = () => 'JP';
    revisionBefore = StreamingPrefs.revision.value;
  });
  tearDown(() async {
    StreamingPrefs.resetDeviceRegionForTest();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign-typed box: region defaults, write inert zero-write',
      () async {
    final foreign = await Hive.openBox<int>(StreamingPrefs.boxName);
    await foreign.put('keep', 7);
    expect(StreamingPrefs.region, 'JP');
    await StreamingPrefs.setRegion('id');
    expect(StreamingPrefs.region, 'JP');
    expect(StreamingPrefs.revision.value, revisionBefore);
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 7);
  });

  test('junk value defaults, valid state round-trips', () async {
    final box = await Hive.openBox(StreamingPrefs.boxName);
    await box.put('region', 42);
    expect(StreamingPrefs.region, 'JP');
    await StreamingPrefs.setRegion('id');
    expect(StreamingPrefs.region, 'ID');
    expect(StreamingPrefs.revision.value, revisionBefore + 1);
  });

  test('closed box defaults; init opens safely, setting persists',
      () async {
    expect(StreamingPrefs.region, 'JP');
    await StreamingPrefs.init();
    await StreamingPrefs.setRegion('kr');
    expect(StreamingPrefs.region, 'KR');
  });
}
