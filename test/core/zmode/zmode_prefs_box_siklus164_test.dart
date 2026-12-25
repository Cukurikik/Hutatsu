import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('zmode164');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign String zmode_prefs: defaults, zero-write', () async {
    final foreign = await Hive.openBox<String>(ZModePrefs.boxName);
    await foreign.put('k', 'v');
    await ZModePrefs.init();
    expect(ZModePrefs.enabled, isTrue);
    expect(ZModePrefs.streamKind, StreamKind.anime);
    final rev = ZModePrefs.revision.value;
    await ZModePrefs.setEnabled(false);
    await ZModePrefs.setStreamKind(StreamKind.movie);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
    expect(ZModePrefs.revision.value, rev);
  });
  test('foreign int zmode_prefs: defaults, zero-write', () async {
    final foreign = await Hive.openBox<int>(ZModePrefs.boxName);
    await foreign.put('k', 7);
    expect(ZModePrefs.enabled, isTrue);
    expect(ZModePrefs.streamKind, StreamKind.anime);
    await ZModePrefs.setEnabled(false);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('closed zmode_prefs: defaults, setters no-throw zero-write',
      () async {
    expect(ZModePrefs.enabled, isTrue);
    expect(ZModePrefs.streamKind, StreamKind.anime);
    final rev = ZModePrefs.revision.value;
    await ZModePrefs.setEnabled(false);
    await ZModePrefs.setStreamKind(StreamKind.movie);
    expect(ZModePrefs.revision.value, rev);
  });
  test('dynamic mistyped values fall back to defaults', () async {
    final box = await Hive.openBox<dynamic>(ZModePrefs.boxName);
    await box.put('enabled', 'yes');
    await box.put('streamKind', 42);
    expect(ZModePrefs.enabled, isTrue);
    expect(ZModePrefs.streamKind, StreamKind.anime);
  });
  test('Object box: stored false cleared by init, kind writable',
      () async {
    final box = await Hive.openBox<Object>(ZModePrefs.boxName);
    await box.put('enabled', false);
    await box.put('streamKind', 'movie');
    expect(ZModePrefs.streamKind, StreamKind.movie);
    await ZModePrefs.init();
    expect(box.containsKey('enabled'), isFalse);
    expect(ZModePrefs.enabled, isTrue);
    await ZModePrefs.setStreamKind(StreamKind.anime);
    expect(box.get('streamKind'), 'anime');
  });
  test('Object? box: enabled readable and writable', () async {
    final box = await Hive.openBox<Object?>(ZModePrefs.boxName);
    await box.put('enabled', false);
    expect(ZModePrefs.enabled, isFalse);
    await ZModePrefs.setEnabled(true);
    expect(box.get('enabled'), isTrue);
  });
}
