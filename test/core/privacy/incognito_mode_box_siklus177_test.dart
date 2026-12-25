import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('incog177');
    Hive.init(dir.path);
    IncognitoMode.resetForTest();
  });
  tearDown(() async {
    IncognitoMode.resetForTest();
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed privacy_prefs init ON zero-write', () async {
    final foreign = await Hive.openBox<String>(IncognitoMode.boxName);
    await foreign.put('k', 'v');
    await IncognitoMode.init();
    expect(IncognitoMode.on, isTrue);
    await IncognitoMode.set(false);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('Object privacy_prefs stored false read, write round-trip',
      () async {
    final box = await Hive.openBox<Object>(IncognitoMode.boxName);
    await box.put('incognito', false);
    await IncognitoMode.init();
    expect(IncognitoMode.on, isFalse);
    await IncognitoMode.set(true);
    expect(box.get('incognito'), isTrue);
    IncognitoMode.resetForTest();
    await IncognitoMode.init();
    expect(IncognitoMode.on, isTrue);
  });
  test('mistyped dynamic fails closed ON, overwrite works', () async {
    final box = await Hive.openBox<dynamic>(IncognitoMode.boxName);
    await box.put('incognito', 'yes');
    await IncognitoMode.init();
    expect(IncognitoMode.on, isTrue);
    await IncognitoMode.set(false);
    expect(box.get('incognito'), isFalse);
  });
}
