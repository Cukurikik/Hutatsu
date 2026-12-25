// Siklus231 RB5 plum: app_prefs box tipe asing/tertutup fail-closed.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/features/onboarding/onboarding_screen.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('onb231');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('foreign String box: false, no throw, box intact', () async {
    final box = await Hive.openBox<String>(ActiveSourceCubit.boxName);
    await box.put('onboarded', 'yes');
    expect(isOnboarded(), isFalse);
    expect(box.get('onboarded'), 'yes');
    expect(Hive.isBoxOpen(ActiveSourceCubit.boxName), isTrue);
  });

  test('foreign int box: false, no throw, box intact', () async {
    final box = await Hive.openBox<int>(ActiveSourceCubit.boxName);
    await box.put('onboarded', 1);
    expect(isOnboarded(), isFalse);
    expect(box.get('onboarded'), 1);
  });

  test('Object box with true reads true', () async {
    final box = await Hive.openBox<Object>(ActiveSourceCubit.boxName);
    await box.put('onboarded', true);
    expect(isOnboarded(), isTrue);
  });

  test('Object? box mistyped reads false', () async {
    final box = await Hive.openBox<Object?>(ActiveSourceCubit.boxName);
    await box.put('onboarded', 'yes');
    expect(isOnboarded(), isFalse);
  });

  test('dynamic mistyped false then overwritten true persists', () async {
    final box = await Hive.openBox<dynamic>(ActiveSourceCubit.boxName);
    await box.put('onboarded', 'yes');
    expect(isOnboarded(), isFalse);
    await box.put('onboarded', true);
    expect(isOnboarded(), isTrue);
  });

  test('closed box: false without reopen', () async {
    expect(isOnboarded(), isFalse);
    expect(Hive.isBoxOpen(ActiveSourceCubit.boxName), isFalse);
  });
}
