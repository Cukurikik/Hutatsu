import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/streaming_prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('streaming160');
    Hive.init(dir.path);
    StreamingPrefs.deviceRegion = () => 'IN';
  });
  tearDown(() async {
    StreamingPrefs.resetDeviceRegionForTest();
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign String streaming fail-closed zero-write', () async {
    final foreign = await Hive.openBox<String>(StreamingPrefs.boxName);
    await foreign.put('k', 'v');
    final before = StreamingPrefs.revision.value;
    expect(StreamingPrefs.region, 'IN');
    await StreamingPrefs.setRegion('US');
    expect(StreamingPrefs.region, 'IN');
    expect(StreamingPrefs.revision.value, before);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('foreign int streaming fail-closed zero-write', () async {
    final foreign = await Hive.openBox<int>(StreamingPrefs.boxName);
    await foreign.put('k', 7);
    expect(StreamingPrefs.region, 'IN');
    await StreamingPrefs.setRegion('US');
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('Object streaming round-trip', () async {
    await Hive.openBox<Object>(StreamingPrefs.boxName);
    await StreamingPrefs.setRegion('us');
    expect(StreamingPrefs.region, 'US');
    await StreamingPrefs.setRegion('GB');
    expect(StreamingPrefs.region, 'GB');
  });
  test('mistyped dynamic defaults; closed no-op', () async {
    final box = await Hive.openBox<dynamic>(StreamingPrefs.boxName);
    await box.put('region', 42);
    expect(StreamingPrefs.region, 'IN');
    await StreamingPrefs.setRegion('US');
    expect(StreamingPrefs.region, 'US');
    await box.close();
    expect(StreamingPrefs.region, 'IN');
    await StreamingPrefs.setRegion('GB');
    expect(StreamingPrefs.region, 'IN');
  });
}
