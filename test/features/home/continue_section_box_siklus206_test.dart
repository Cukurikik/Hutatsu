import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/mode/content_mode_cubit.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/features/home/continue_section.dart';

class _FakeContentModeCubit extends Cubit<ContentMode>
    implements ContentModeCubit {
  _FakeContentModeCubit(super.initial);
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeWatchHistory implements WatchHistory {
  @override
  List<HistoryEntry> recent({int limit = 20}) => const [];
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeReadHistory implements ReadHistory {
  @override
  List<ReadEntry> recent({int limit = 20, ProviderType? type}) => const [];
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late Directory dir;

  setUp(() async {
    await sl.reset();
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    sl.registerSingleton<WatchHistory>(_FakeWatchHistory());
    sl.registerSingleton<ReadHistory>(_FakeReadHistory());
  });
  tearDown(() async {
    await sl.reset();
  });

  Future<void> pumpSection(WidgetTester tester, ContentMode mode) async {
    sl.registerSingleton<ContentModeCubit>(_FakeContentModeCubit(mode));
    await tester.pumpWidget(
      MaterialApp(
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
      ),
    );
    await tester.pump();
  }

  Future<void> openBox(
    WidgetTester tester,
    Future<void> Function() open,
  ) async {
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('continue206');
      Hive.init(dir.path);
      await open();
    });
  }

  Future<void> cleanup(WidgetTester tester) async {
    await tester.runAsync(() async {
      await Hive.close();
      if (await dir.exists()) await dir.delete(recursive: true);
    });
  }

  testWidgets('foreign watch box fail-closed, sentinel untouched', (
    tester,
  ) async {
    late Box<String> foreign;
    await openBox(tester, () async {
      foreign = await Hive.openBox<String>(WatchHistory.boxName);
      await foreign.put('sentinel', 'keep');
    });
    await pumpSection(tester, ContentMode.anime);
    final exception = tester.takeException();
    final rowFound = find.byType(ContinueWatchingRow, skipOffstage: false).evaluate().isNotEmpty;
    final length = foreign.length;
    final sentinel = foreign.get('sentinel');
    await cleanup(tester);
    expect(exception, isNull);
    expect(rowFound, isFalse);
    expect(length, 1);
    expect(sentinel, 'keep');
  });

  testWidgets('foreign read box fail-closed in reading mode', (tester) async {
    late Box<String> foreign;
    await openBox(tester, () async {
      foreign = await Hive.openBox<String>(ReadHistory.boxName);
      await foreign.put('sentinel', 'keep');
    });
    await pumpSection(tester, ContentMode.novel);
    final exception = tester.takeException();
    final rowFound = find.byType(ContinueReadingRow, skipOffstage: false).evaluate().isNotEmpty;
    final sentinel = foreign.get('sentinel');
    await cleanup(tester);
    expect(exception, isNull);
    expect(rowFound, isFalse);
    expect(sentinel, 'keep');
  });

  for (final entry in <String, Future<void> Function()>{
    'Map': () async => Hive.openBox<Map>(WatchHistory.boxName),
    'dynamic': () async => Hive.openBox<dynamic>(WatchHistory.boxName),
    'Object?': () async => Hive.openBox<Object?>(WatchHistory.boxName),
    'Object': () async => Hive.openBox<Object>(WatchHistory.boxName),
  }.entries) {
    testWidgets('${entry.key} watch box listenable renders row', (
      tester,
    ) async {
      await openBox(tester, entry.value);
      await pumpSection(tester, ContentMode.anime);
      final exception = tester.takeException();
      final rowCount = find.byType(ContinueWatchingRow, skipOffstage: false).evaluate().length;
      await cleanup(tester);
      expect(exception, isNull);
      expect(rowCount, 1);
    });
  }
}
