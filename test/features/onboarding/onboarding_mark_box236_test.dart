import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/features/onboarding/onboarding_screen.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('onboarded236');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('236 Object? app_prefs mark tersimpan terbaca', () async {
    await Hive.openBox<Object?>(ActiveSourceCubit.boxName);
    await markOnboardedForTest();
    expect(isOnboarded(), isTrue);
  });

  test('236 Object app_prefs mark tersimpan terbaca', () async {
    await Hive.openBox<Object>(ActiveSourceCubit.boxName);
    await markOnboardedForTest();
    expect(isOnboarded(), isTrue);
  });

  test('236 app_prefs asing String inert zero-write utuh tanpa reopen',
      () async {
    final foreign = await Hive.openBox<String>(ActiveSourceCubit.boxName);
    await foreign.put('keep', 'v');
    await markOnboardedForTest();
    expect(isOnboarded(), isFalse);
    expect(foreign.get('keep'), 'v');
    expect(foreign.length, 1);
    expect(Hive.isBoxOpen(ActiveSourceCubit.boxName), isTrue);
  });

  test('236 app_prefs tertutup inert tanpa reopen', () async {
    await markOnboardedForTest();
    expect(isOnboarded(), isFalse);
    expect(Hive.isBoxOpen(ActiveSourceCubit.boxName), isFalse);
  });
}
