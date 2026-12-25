import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/streaming_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('stream149');
    Hive.init(dir.path);
    StreamingPrefs.deviceRegion = () => 'JP';
  });
  tearDown(() async {
    StreamingPrefs.resetDeviceRegionForTest();
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed streaming_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(StreamingPrefs.boxName);
    await foreign.put('k', 'v');
    final rev = StreamingPrefs.revision.value;
    expect(StreamingPrefs.region, 'JP');
    await StreamingPrefs.setRegion('ID');
    expect(StreamingPrefs.region, 'JP');
    expect(StreamingPrefs.revision.value, rev);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('closed streaming_prefs fails closed', () async {
    final rev = StreamingPrefs.revision.value;
    expect(StreamingPrefs.region, 'JP');
    await StreamingPrefs.setRegion('ID');
    expect(StreamingPrefs.revision.value, rev);
  });
  test('mistyped dynamic streaming_prefs defaults, overwrite works', () async {
    final box = await Hive.openBox<dynamic>(StreamingPrefs.boxName);
    await box.put('region', 123);
    expect(StreamingPrefs.region, 'JP');
    await StreamingPrefs.setRegion('id');
    expect(StreamingPrefs.region, 'ID');
  });
  test('Object streaming_prefs read write', () async {
    await Hive.openBox<Object>(StreamingPrefs.boxName);
    await StreamingPrefs.setRegion('gb');
    expect(StreamingPrefs.region, 'GB');
  });
}
