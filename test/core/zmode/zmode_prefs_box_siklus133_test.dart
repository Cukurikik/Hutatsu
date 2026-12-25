import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('zmode133');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed box fails closed to defaults, writes no-op', () async {
    final foreign = await Hive.openBox<String>(ZModePrefs.boxName);
    await foreign.put('enabled', 'false');
    await foreign.put('streamKind', 'movie');
    expect(ZModePrefs.enabled, isTrue);
    expect(ZModePrefs.streamKind, StreamKind.anime);
    await ZModePrefs.setEnabled(false);
    await ZModePrefs.setStreamKind(StreamKind.movie);
    expect(foreign.get('enabled'), 'false');
    expect(foreign.get('streamKind'), 'movie');
  });

  test('non-bool/non-string stored values fall back to defaults', () async {
    final box = await Hive.openBox<dynamic>(ZModePrefs.boxName);
    await box.put('enabled', 'yes');
    await box.put('streamKind', 42);
    expect(ZModePrefs.enabled, isTrue);
    expect(ZModePrefs.streamKind, StreamKind.anime);
  });

  test('closed box writes are no-op, reads default', () async {
    expect(ZModePrefs.enabled, isTrue);
    await ZModePrefs.setEnabled(false);
    await ZModePrefs.setStreamKind(StreamKind.movie);
    expect(ZModePrefs.enabled, isTrue);
    expect(ZModePrefs.streamKind, StreamKind.anime);
  });
}
