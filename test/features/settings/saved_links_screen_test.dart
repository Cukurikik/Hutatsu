import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/share/saved_links_store.dart';
import 'package:hutatsu/features/settings/saved_links_screen.dart';

// P0 RB4 isi ulang 18: delete was fire-and-forget and copy awaited
// the clipboard with no catch/deadline — a hung or throwing store
// left the row in place with no explanation, and a failed copy was
// an unhandled error instead of an honest message.
void main() {
  late Directory dir;
  late SavedLinksStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('saved_links_screen_test');
    Hive.init(dir.path);
    await SavedLinksStore.init();
    store = SavedLinksStore();
    await store.save('https://example.com/article');
    await sl.reset();
    sl.registerSingleton<SavedLinksStore>(store);
  });

  tearDown(() async {
    await sl.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  testWidgets('hung delete hits deadline, error shown, retry removes',
      (tester) async {
    var calls = 0;
    Future<void> seam(String url) {
      calls++;
      if (calls == 1) return Completer<void>().future;
      return store.remove(url);
    }

    await tester.pumpWidget(
      MaterialApp(
        home: SavedLinksScreen(
          removeLink: seam,
          actionTimeout: const Duration(milliseconds: 100),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('example.com'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('example.com'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.byIcon(Icons.delete_outline));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    expect(calls, 2);
    expect(find.text('example.com'), findsNothing);
    expect(store.all(), isEmpty);
  });

  testWidgets('throwing copy shows error, never claims copied',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SavedLinksScreen(
          copyLink: (_) async => throw StateError('clipboard down'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('example.com'));
    await tester.pumpAndSettle();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('Copy'), findsNothing);
  });
}
