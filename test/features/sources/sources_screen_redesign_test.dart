// Redesign lanjutan (UI-OWNER-DESIGNS §1.6 + §4.4): Sumber — tab pill
// segmented (aktif flat aksen, track surface2), empty state + tombol
// "Jelajahi sumber", dan field cari surface + border hairline.

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/provider/provider_downloader.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/features/sources/hutatsu_sources_screen.dart';
import 'package:hutatsu/features/sources/sources_ui.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// No-op runtime loader — this screen never installs anything in these tests.
class _FakeManager implements ProviderRuntimeLoader {
  @override
  JsProvider? get(EntityId id) => null;

  @override
  Future<void> load({
    required SourceId sourceId,
    required String jsSource,
    RepoUrl originRepoUrl = const RepoUrl(''),
    String displayName = '',
  }) async {}

  @override
  void setSettings(SourceId sourceId, Map<String, dynamic> s) {}

  @override
  void remove(EntityId id) {}
}

/// Stub fetcher — repo providers aren't exercised in these tests.
class _FakeFetcher implements ProviderJsFetcher {
  @override
  Future<CachedProvider> fetch({
    required String name,
    required WebUrl url,
    bool force = false,
  }) async => CachedProvider(
    name: name,
    jsCode: '// $name',
    url: WebUrl(url),
    fetchedAt: DateTime.now(),
  );

  @override
  Future<void> remove(String name) async {}
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sources_redesign');
    Hive.init(tempDir.path);
    await ProviderRegistry.init();
    await ProviderReposRegistry.init();

    final sl = GetIt.instance;
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    sl.registerSingleton<ProviderRegistry>(
      ProviderRegistry(downloader: _FakeFetcher(), manager: _FakeManager()),
    );
    sl.registerSingleton<ProviderReposRegistry>(
      ProviderReposRegistry(dio: Dio()),
    );
  });

  tearDown(() async {
    await GetIt.instance.reset();
    await Hive.deleteFromDisk();
    await tempDir.delete(recursive: true);
  });

  testWidgets('sourcesTabBar: flat-accent active pill on a surface2 track',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DefaultTabController(
          length: 3,
          child: Scaffold(
            appBar: AppBar(
              bottom: sourcesTabBar(['Installed', 'Repositories', 'Updates']),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final tabBar = tester.widget<TabBar>(find.byType(TabBar));
    expect(
      tabBar.indicator,
      BoxDecoration(
        color: AppColors.accent,
        borderRadius: BorderRadius.circular(16),
      ),
    );
    expect(tabBar.labelColor, Colors.white);
    expect(tabBar.unselectedLabelColor, AppColors.textSecondary);
    final track = find.ancestor(
      of: find.byType(TabBar),
      matching: find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color == AppColors.surface2,
      ),
    );
    expect(track, findsOneWidget);
  });

  Future<void> pumpSources(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('id'),
        home: HutatsuSourcesScreen(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('empty Installed tab shows the message + Jelajahi sumber action',
      (tester) async {
    await pumpSources(tester);

    expect(find.text('Terpasang'), findsOneWidget);
    expect(find.text('Repositori'), findsOneWidget);
    expect(find.text('Updates'), findsOneWidget);
    expect(find.text('Belum ada penyedia terpasang.'), findsOneWidget);
    expect(find.text('Jelajahi sumber'), findsOneWidget);
    // Outline pill, not a filled CTA — the tab itself is the primary action.
    final action = find.ancestor(
      of: find.text('Jelajahi sumber'),
      matching: find.byType(OutlinedButton),
    );
    expect(action, findsOneWidget);
  });

  testWidgets('Jelajahi sumber switches to the Repositories tab',
      (tester) async {
    await pumpSources(tester);

    final controller = DefaultTabController.of(
      tester.element(find.byType(TabBar)),
    );
    expect(controller.index, 0);

    await tester.tap(find.text('Jelajahi sumber'));
    await tester.pumpAndSettle();
    expect(controller.index, 1);
    expect(find.text('Belum ada penyedia terpasang.'), findsNothing);
  });

  testWidgets('search field is a surface field with a hairline border',
      (tester) async {
    await pumpSources(tester);

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.decoration?.fillColor, AppColors.surface);
    final enabled = field.decoration?.enabledBorder as OutlineInputBorder?;
    expect(enabled?.borderSide.color, AppColors.hairline);
    expect(enabled?.borderRadius, BorderRadius.circular(16));
    final focused = field.decoration?.focusedBorder as OutlineInputBorder?;
    expect(focused?.borderSide.color, AppColors.accent);
    expect(focused?.borderSide.width, 1.5);
  });
}
