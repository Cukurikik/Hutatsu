import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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
import 'package:hutatsu/features/sources/hutatsu_sources_screen.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Ronde 45 reversed the old no-recommendations stance on owner order: the
// Hutatsu (JS-provider) "Add repo" dialog offers a curated one-tap
// suggestion above the manual URL field. Nothing is fetched or added by
// opening the dialog; tapping the tile goes through the same
// SourcesBloc.addRepo path as a pasted URL. PHONE view only (isTv: false).

/// No-op runtime loader — no source is actually installed in these tests.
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

/// Stub fetcher — installing sources isn't exercised in these tests.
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

/// Fake HTTP transport for [ProviderReposRegistry.fetchAndCache] — returns a
/// canned manifest for ANY request so adding the recommended repo never
/// touches the network.
class _FakeManifestAdapter implements HttpClientAdapter {
  final List<Uri> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    final body = jsonEncode({
      'name': "Spyou's Sozo Providers",
      'description': 'Default manga + novel sources for Sozo Read.',
      'sources': [
        {
          'id': 'mangapill',
          'name': 'Mangapill',
          'version': '1.0.0',
          'type': 'manga',
          'lang': 'en',
          'file': 'mangapill.js',
        },
      ],
    });
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory tempDir;
  late _FakeManifestAdapter adapter;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('hutatsu_add_repo_test');
    Hive.init(tempDir.path);
    await ProviderRegistry.init();
    await ProviderReposRegistry.init();

    final sl = GetIt.instance;
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    sl.registerSingleton<ProviderRegistry>(
      ProviderRegistry(downloader: _FakeFetcher(), manager: _FakeManager()),
    );
    adapter = _FakeManifestAdapter();
    sl.registerSingleton<ProviderReposRegistry>(
      ProviderReposRegistry(dio: Dio()..httpClientAdapter = adapter),
    );
  });

  tearDown(() async {
    await GetIt.instance.reset();
    await Hive.deleteFromDisk();
    await tempDir.delete(recursive: true);
  });

  // Fixed pumps rather than pumpAndSettle(): the dialog's manifest-URL
  // TextField is autofocus:true, and its blinking cursor keeps scheduling
  // frames for as long as it's focused — pumpAndSettle() would wait for
  // that to stop, which it never does, and hang until its own internal
  // timeout. A couple of pumps is plenty for the AlertDialog's enter
  // transition.
  Future<void> openAddRepoDialog(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: HutatsuSourcesScreen()));
    await tester.pump();
    await tester.tap(find.text('Add Hutatsu repo'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets(
    'add-repo dialog renders the suggestion; tap adds via addRepo path',
    (tester) async {
      await openAddRepoDialog(tester);

      expect(find.text('Add repo'), findsOneWidget);
      expect(find.text('SUGGESTED REPOSITORIES'), findsOneWidget);
      expect(find.text('Hutatsu JS providers'), findsOneWidget);
      // The dialog's own two fields (name + manifest URL) still render.
      // Scoped to the AlertDialog itself since the screen underneath has
      // its own search TextField in the tree too.
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        findsNWidgets(2),
      );
      // Opening the dialog fetched and added nothing.
      expect(adapter.requests, isEmpty);
      expect(GetIt.instance<ProviderReposRegistry>().getAll(), isEmpty);

      // addRepo writes Hive, which needs the real async zone.
      await tester.runAsync(() async {
        await tester.tap(find.text('Hutatsu JS providers'));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Exactly one manifest fetch, to the suggested URL exactly
      // (ronde 55 removed the cache-buster query so ETag/304 can
      // work), and the repo is tracked like a manual add.
      expect(adapter.requests, hasLength(1));
      expect(
        adapter.requests.single.toString(),
        'https://raw.githubusercontent.com/Spyou/zangetsu-providers/main/index.json',
      );
      final repos = GetIt.instance<ProviderReposRegistry>().getAll();
      expect(repos, hasLength(1));
      expect(
        repos.single.url,
        'https://raw.githubusercontent.com/Spyou/zangetsu-providers/main/index.json',
      );
      // No extension was installed by adding the repo.
      expect(GetIt.instance<ProviderRegistry>().getAll(), isEmpty);
    },
  );
}
