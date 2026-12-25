// Pin siklus234: ContinueSection listenable Hive.box<Map> polos hanya
// dijaga isBoxOpen — box watch_history/read_history yang terlanjur terbuka
// tipe asing membuat build throw HiveError. Fix: guard Map-saja
// fail-closed shrink, box asing utuh zero-write tanpa reopen.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/mode/content_mode_cubit.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/features/home/continue_section.dart';

class _FakeContentModeCubit extends Cubit<ContentMode>
    implements ContentModeCubit {
  _FakeContentModeCubit(super.initial);
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Widget _host() => MaterialApp(
  home: Scaffold(
    body: CustomScrollView(
      slivers: [
        ContinueSection(
          onResume: (_) {},
          onLongPress: (_) {},
          onSeeAll: () {},
          onResumeReading: (_) {},
          onLongPressReading: (_) {},
        ),
      ],
    ),
  ),
);

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rb6s234');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await sl.reset();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  testWidgets('watch_history box asing String: shrink tanpa throw, '
      'box utuh', (t) async {
    await t.runAsync(() async {
      final box = await Hive.openBox<String>(WatchHistory.boxName);
      await box.put('k', 'v');
    });
    sl.registerSingleton<ContentModeCubit>(
      _FakeContentModeCubit(ContentMode.anime),
    );
    await t.pumpWidget(_host());
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.byType(ContinueWatchingRow), findsNothing);
    expect(Hive.box<String>(WatchHistory.boxName).get('k'), 'v');
  });

  testWidgets('read_history box asing int: shrink tanpa throw, '
      'box utuh', (t) async {
    await t.runAsync(() async {
      final box = await Hive.openBox<int>(ReadHistory.boxName);
      await box.put('k', 7);
    });
    sl.registerSingleton<ContentModeCubit>(
      _FakeContentModeCubit(ContentMode.manga),
    );
    await t.pumpWidget(_host());
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.byType(ContinueReadingRow), findsNothing);
    expect(Hive.box<int>(ReadHistory.boxName).get('k'), 7);
  });
}
