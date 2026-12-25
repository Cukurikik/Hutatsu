// Siklus237 RB5 plum: viewer_profiles box tipe asing inert di picker
// (cermin box1 siklus231, belum ada di lineage plum).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/features/profiles/viewer_profiles_screen.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('vprof237');
    Hive.init(dir.path);
    await GetIt.instance.reset();
    GetIt.instance.registerSingleton<ViewerProfileStore>(ViewerProfileStore());
  });
  tearDown(() async {
    await GetIt.instance.reset();
    await Hive.deleteFromDisk();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<void> pumpPicker(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: ViewerProfilesScreen(selectionOnly: true)),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }

  testWidgets('foreign String box: picker builds, box intact', (tester) async {
    final box = await tester.runAsync(() async {
      final b = await Hive.openBox<String>(ViewerProfileStore.boxName);
      await b.put('profile_picker_artwork_last_url', 'x');
      return b;
    });
    await pumpPicker(tester);
    expect(box!.get('profile_picker_artwork_last_url'), 'x');
    expect(Hive.isBoxOpen(ViewerProfileStore.boxName), isTrue);
  });

  testWidgets('Object box: picker builds', (tester) async {
    await tester.runAsync(() async {
      final b = await Hive.openBox<Object>(ViewerProfileStore.boxName);
      await b.put('profile_picker_artwork_last_url', 'x');
    });
    await pumpPicker(tester);
  });

  testWidgets('Object? box: picker builds', (tester) async {
    await tester.runAsync(() async {
      final b = await Hive.openBox<Object?>(ViewerProfileStore.boxName);
      await b.put('profile_picker_artwork_last_url', 'x');
    });
    await pumpPicker(tester);
  });

  testWidgets('closed box: picker builds without reopen', (tester) async {
    await pumpPicker(tester);
    expect(Hive.isBoxOpen(ViewerProfileStore.boxName), isFalse);
  });
}
