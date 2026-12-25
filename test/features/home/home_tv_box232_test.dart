// Siklus232 RB5 box1: TV home watch_history box asing/dynamic fail-closed.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/mode/content_mode_cubit.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/home/cubit/home_cubit.dart';
import 'package:hutatsu/features/home/home_screen_tv.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _StubRepo implements SourceRepository {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;
  @override
  List<({EntityId id, String name})> get pickableSources => const [];
  @override
  Future<List<HomeSection>> home({
    String category = 'sub',
    SourceId? sourceId,
  }) async => [
    HomeSection(
      title: 'Trending Now',
      items: [
        MediaItem(
          id: EntityId('1'),
          title: 'Anime One',
          url: WebUrl('/1'),
          type: ProviderType.anime,
          sourceId: SourceId('test'),
        ),
      ],
    ),
  ];
  @override
  String displayName(SourceId id) => id;
  @override
  SourceId get sourceId => SourceId('test');
  @override
  List<({EntityId id, String name})> get loadedSources => const [];
  @override
  bool hasSource(SourceId id) => false;
}

class _FakeAuthCubit extends Cubit<AuthState> implements AuthCubit {
  _FakeAuthCubit() : super(const AuthState());
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeContentModeCubit extends Cubit<ContentMode>
    implements ContentModeCubit {
  _FakeContentModeCubit() : super(ContentMode.anime);
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

void main() {
  late Directory dir;
  late HomeCubit cubit;
  late _FakeContentModeCubit contentMode;

  setUp(() async {
    contentMode = _FakeContentModeCubit();
    sl.registerSingleton<ContentModeCubit>(contentMode);
    final repo = _StubRepo();
    cubit = HomeCubit(repo);
    if (sl.isRegistered<CatalogueRepository>()) {
      sl.unregister<CatalogueRepository>();
    }
    sl.registerSingleton<CatalogueRepository>(repo);
    if (sl.isRegistered<WatchHistory>()) sl.unregister<WatchHistory>();
    sl.registerSingleton<WatchHistory>(WatchHistory(SupabaseService(), () => null));
    await cubit.load();
  });
  tearDown(() async {
    sl.unregister<ContentModeCubit>();
    sl.unregister<WatchHistory>();
    await contentMode.close();
    await cubit.close();
    await Hive.deleteFromDisk();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<void> open(WidgetTester tester, Future<void> Function() fn) async {
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('hometv232');
      Hive.init(dir.path);
      await fn();
    });
  }

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<HomeCubit>.value(value: cubit),
          BlocProvider<AuthCubit>.value(value: _FakeAuthCubit()),
          BlocProvider<ActiveSourceCubit>.value(
            value: ActiveSourceCubit(),
          ),
        ],
        child: const MaterialApp(home: HomeScreenTv()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('foreign String watch box: builds, box intact', (tester) async {
    late Box<String> box;
    await open(tester, () async {
      box = await Hive.openBox<String>(WatchHistory.boxName);
      await box.put('sentinel', 'keep');
    });
    await pump(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Anime One'), findsWidgets);
    expect(box.get('sentinel'), 'keep');
    expect(Hive.isBoxOpen(WatchHistory.boxName), isTrue);
  });

  testWidgets('dynamic watch box: builds without crash', (tester) async {
    await open(tester, () async {
      final box = await Hive.openBox<dynamic>(WatchHistory.boxName);
      await box.put('sentinel', 'keep');
    });
    await pump(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Anime One'), findsWidgets);
  });

  testWidgets('Map watch box sah: builds', (tester) async {
    await open(tester, () async {
      await Hive.openBox<Map>(WatchHistory.boxName);
    });
    await pump(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Anime One'), findsWidgets);
  });

  testWidgets('closed watch box: builds without reopen', (tester) async {
    await open(tester, () async {});
    await pump(tester);
    expect(tester.takeException(), isNull);
    expect(Hive.isBoxOpen(WatchHistory.boxName), isFalse);
  });
}
