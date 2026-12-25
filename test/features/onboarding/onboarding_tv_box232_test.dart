// Siklus232 RB5 plum: onboarding TV app_prefs box asing/tertutup fail-closed.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/features/onboarding/onboarding_screen_tv.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('onbtv232');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close().timeout(
      const Duration(seconds: 5),
      onTimeout: () => <void>[],
    );
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  });

  Future<int> tapLater(WidgetTester tester) async {
    var done = 0;
    await tester.pumpWidget(
      MaterialApp(home: OnboardingScreenTv(onDone: () => done++)),
    );
    await tester.pump();
    await tester.tap(find.text("I'll do it later"));
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    return done;
  }

  testWidgets('foreign String box: onDone fires, box intact', (tester) async {
    late Box<String> box;
    await tester.runAsync(() async {
      box = await Hive.openBox<String>(ActiveSourceCubit.boxName);
      await box.put('onboarded', 'yes');
    });
    final done = await tapLater(tester);
    expect(tester.takeException(), isNull);
    expect(done, 1);
    expect(box.get('onboarded'), 'yes');
    expect(Hive.isBoxOpen(ActiveSourceCubit.boxName), isTrue);
  });

  testWidgets('closed box: onDone fires without reopen', (tester) async {
    final done = await tapLater(tester);
    expect(tester.takeException(), isNull);
    expect(done, 1);
    expect(Hive.isBoxOpen(ActiveSourceCubit.boxName), isFalse);
  });

  testWidgets('Object box: onDone fires and true persists', (tester) async {
    late Box<Object> box;
    await tester.runAsync(() async {
      box = await Hive.openBox<Object>(ActiveSourceCubit.boxName);
      await box.put('onboarded', 'yes');
    });
    final done = await tapLater(tester);
    expect(tester.takeException(), isNull);
    expect(done, 1);
    expect(box.get('onboarded'), isTrue);
  });

  testWidgets('dynamic mistyped overwritten true', (tester) async {
    late Box<dynamic> box;
    await tester.runAsync(() async {
      box = await Hive.openBox<dynamic>(ActiveSourceCubit.boxName);
      await box.put('onboarded', 'yes');
    });
    final done = await tapLater(tester);
    expect(tester.takeException(), isNull);
    expect(done, 1);
    expect(box.get('onboarded'), isTrue);
  });
}
