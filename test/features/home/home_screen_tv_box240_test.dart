import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/home/cubit/home_cubit.dart';
import 'package:hutatsu/features/home/home_screen_tv.dart';

// Siklus240 pin: box watch_history terbuka dynamic/Object?/
// Object jalur lain atau tipe asing membuat Hive.box<Map>
// polos di body HomeScreenTv throw HiveError saat build.
// Whitelist Map/dynamic/Object?/Object; asing/tertutup
// historyBody kosong fail-closed, box asing utuh zero-write.
class _StubSourceRepository implements SourceRepository {
  const _StubSourceRepository(this._sections);
  final List<HomeSection> _sections;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;
  @override
  List<({EntityId id, String name})> get pickableSources => loadedSources;
  @override
  Future<List<HomeSection>> home({
    String category = 'sub',
    SourceId? sourceId,
  }) async => _sections;
  @override
  String displayName(SourceId id) => id;
  @override
  SourceId get sourceId => const SourceId('test');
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
  const sections = [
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

  late Directory dir;
  late HomeCubit cubit;
  late _FakeContentModeCubit contentMode;

  Future<void> setup(Future<void> Function() open) async {
    await sl.reset();
    try {
      await Hive.close();
    } catch (_) {}
    dir = await Directory.systemTemp.createTemp('tv240');
    Hive.init(dir.path);
    await open();
    contentMode = _FakeContentModeCubit();
    sl.registerSingleton<ContentModeCubit>(contentMode);
    const repo = _StubSourceRepository(sections);
    sl.registerSingleton<CatalogueRepository>(repo);
    sl.registerSingleton<WatchHistory>(
      WatchHistory(SupabaseService(), () => null),
    );
    cubit = HomeCubit(repo);
    await cubit.load();
  }

  Future<void> cleanup() async {
    await cubit.close();
    await contentMode.close();
    await sl.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  }

  Future<void> pumpHome(WidgetTester tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir.path,
    );
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<HomeCubit>.value(value: cubit),
          BlocProvider<AuthCubit>.value(value: _FakeAuthCubit()),
          BlocProvider<ActiveSourceCubit>.value(value: ActiveSourceCubit()),
        ],
        child: const MaterialApp(home: HomeScreenTv()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.text('Anime One'), findsWidgets);
  }

  testWidgets('kontrol box Map sah render', (tester) async {
    await tester.runAsync(() => setup(() => Hive.openBox<Map>(WatchHistory.boxName)));
    await pumpHome(tester);
    await tester.runAsync(cleanup);
  });

  testWidgets('box dynamic render tanpa throw', (tester) async {
    await tester.runAsync(() => setup(() => Hive.openBox<dynamic>(WatchHistory.boxName)));
    await pumpHome(tester);
    await tester.runAsync(cleanup);
  });

  testWidgets('box Object? render tanpa throw', (tester) async {
    await tester.runAsync(() => setup(() => Hive.openBox<Object?>(WatchHistory.boxName)));
    await pumpHome(tester);
    await tester.runAsync(cleanup);
  });

  testWidgets('box Object render tanpa throw', (tester) async {
    await tester.runAsync(() => setup(() => Hive.openBox<Object>(WatchHistory.boxName)));
    await pumpHome(tester);
    await tester.runAsync(cleanup);
  });

  testWidgets('box asing String fail-closed utuh zero-write', (tester) async {
    await tester.runAsync(
      () => setup(() async {
        final box = await Hive.openBox<String>(WatchHistory.boxName);
        await box.put('asing', 'tetap');
      }),
    );
    await pumpHome(tester);
    expect(Hive.box<String>(WatchHistory.boxName).get('asing'), 'tetap');
    expect(Hive.box<String>(WatchHistory.boxName).length, 1);
    await tester.runAsync(cleanup);
  });

  testWidgets('box tertutup render tanpa reopen', (tester) async {
    await tester.runAsync(() => setup(() async {}));
    await pumpHome(tester);
    expect(Hive.isBoxOpen(WatchHistory.boxName), isFalse);
    await tester.runAsync(cleanup);
  });
}
