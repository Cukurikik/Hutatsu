import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/update/update_service.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('upd182');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed updates box beta false zero-write', () async {
    final foreign = await Hive.openBox<String>('updates');
    await foreign.put('k', 'v');
    final svc = UpdateService();
    expect(await svc.betaOptIn(), isFalse);
    await svc.setBetaOptIn(true);
    await svc.skipVersion('9.9.9');
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('Object updates beta read, write round-trip', () async {
    final box = await Hive.openBox<Object>('updates');
    await box.put('betaOptIn', true);
    final svc = UpdateService();
    expect(await svc.betaOptIn(), isTrue);
    await svc.setBetaOptIn(false);
    expect(box.get('betaOptIn'), isFalse);
    await svc.skipVersion('2.0.0');
    expect(box.get('skippedVersion'), '2.0.0');
  });
  test('Object? updates beta write read', () async {
    final box = await Hive.openBox<Object?>('updates');
    final svc = UpdateService();
    await svc.setBetaOptIn(true);
    expect(await svc.betaOptIn(), isTrue);
    expect(box.get('betaOptIn'), isTrue);
  });
  test('mistyped dynamic beta false, overwrite; closed reopens', () async {
    final box = await Hive.openBox<dynamic>('updates');
    await box.put('betaOptIn', 'yes');
    await box.put('skippedVersion', 123);
    final svc = UpdateService();
    expect(await svc.betaOptIn(), isFalse);
    await svc.setBetaOptIn(true);
    expect(await svc.betaOptIn(), isTrue);
    await box.close();
    expect(await svc.betaOptIn(), isTrue);
  });
}
