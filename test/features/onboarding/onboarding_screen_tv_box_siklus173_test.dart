import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/features/onboarding/onboarding_screen_tv.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('tv173'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close().timeout(const Duration(seconds: 5), onTimeout: () => <void>[]); try { await dir.delete(recursive: true); } catch (_) {} });
  Future<bool> tapLater(WidgetTester tester) async {
    var done = false;
    await tester.pumpWidget(MaterialApp(home: OnboardingScreenTv(onDone: () => done = true)));
    await tester.pump();
    await tester.tap(find.text("I'll do it later"));
    await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    return done;
  }
  testWidgets('foreign int app prefs box still finishes zero-write', (tester) async {
    late Box<int> foreign;
    await tester.runAsync(() async { foreign = await Hive.openBox<int>(ActiveSourceCubit.boxName); await foreign.put('k', 7); });
    expect(await tapLater(tester), isTrue);
    expect(foreign.length, 1); expect(foreign.get('k'), 7);
  });
  testWidgets('closed app prefs box still finishes', (tester) async {
    expect(await tapLater(tester), isTrue);
  });
  testWidgets('Object app prefs box stores onboarded', (tester) async {
    late Box<Object> box;
    await tester.runAsync(() async { box = await Hive.openBox<Object>(ActiveSourceCubit.boxName); });
    expect(await tapLater(tester), isTrue);
    expect(box.get('onboarded'), isTrue);
  });
  testWidgets('Object? app prefs box stores onboarded', (tester) async {
    late Box<Object?> box;
    await tester.runAsync(() async { box = await Hive.openBox<Object?>(ActiveSourceCubit.boxName); });
    expect(await tapLater(tester), isTrue);
    expect(box.get('onboarded'), isTrue);
  });
  testWidgets('dynamic app prefs box stores onboarded', (tester) async {
    late Box<dynamic> box;
    await tester.runAsync(() async { box = await Hive.openBox<dynamic>(ActiveSourceCubit.boxName); });
    expect(await tapLater(tester), isTrue);
    expect(box.get('onboarded'), isTrue);
  });
}
