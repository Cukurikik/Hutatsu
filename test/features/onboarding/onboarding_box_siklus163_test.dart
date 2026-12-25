import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/features/onboarding/onboarding_screen.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('onboarded163');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign String app_prefs: not onboarded, box untouched', () async {
    final foreign = await Hive.openBox<String>(ActiveSourceCubit.boxName);
    await foreign.put('k', 'v');
    expect(isOnboarded(), isFalse);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('foreign int app_prefs: not onboarded, box untouched', () async {
    final foreign = await Hive.openBox<int>(ActiveSourceCubit.boxName);
    await foreign.put('onboarded', 1);
    expect(isOnboarded(), isFalse);
    expect(foreign.get('onboarded'), 1);
  });
  test('closed app_prefs: not onboarded', () async {
    expect(isOnboarded(), isFalse);
  });
  test('dynamic true/false/mistyped', () async {
    final box = await Hive.openBox<dynamic>(ActiveSourceCubit.boxName);
    await box.put('onboarded', true);
    expect(isOnboarded(), isTrue);
    await box.put('onboarded', false);
    expect(isOnboarded(), isFalse);
    await box.put('onboarded', 'yes');
    expect(isOnboarded(), isFalse);
  });
  test('Object true reads back', () async {
    final box = await Hive.openBox<Object>(ActiveSourceCubit.boxName);
    await box.put('onboarded', true);
    expect(isOnboarded(), isTrue);
  });
  test('Object? true reads back', () async {
    final box = await Hive.openBox<Object?>(ActiveSourceCubit.boxName);
    await box.put('onboarded', true);
    expect(isOnboarded(), isTrue);
  });
}
