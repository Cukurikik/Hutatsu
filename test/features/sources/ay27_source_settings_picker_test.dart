// AY27: per-source settings scope frame, busy/failure honesty, retry.
import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/source_pref.dart';
import 'package:hutatsu/core/provider/provider_downloader.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/repository/provider_settings_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/sources/source_prefs_screen.dart';
import 'package:hutatsu/features/sources/source_settings_screen.dart';

class _StubDownloader implements ProviderJsFetcher {
  @override
  Future<CachedProvider> fetch({
    required String name,
    required WebUrl url,
    bool force = false,
  }) => throw UnimplementedError('no fetch in AY27 test');
  @override
  Future<void> remove(String name) async {}
}

const _toggle = SourcePref(
  key: 'pref_dub',
  type: SourcePrefType.switchToggle,
  title: 'Prefer dubbed',
  value: false,
);

void main() {
  testWidgets('prefs screen states its scope honestly', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: SourcePrefsScreen(
          title: 'AnimeWorld',
          prefs: const [_toggle],
          write: (k, v) async => true,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('every profile'), findsOneWidget);
  });

  testWidgets('a throwing write is reported, row does not move', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: SourcePrefsScreen(
          title: 'AnimeWorld',
          prefs: const [_toggle],
          write: (k, v) async => throw StateError('native down'),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byType(Switch));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(t.takeException(), isNull);
    expect(t.widget<Switch>(find.byType(Switch)).value, isFalse);
    // Let the failure toast expire so no timer outlives the test.
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('busy row cannot race a second write', (t) async {
    final gate = Completer<bool>();
    var writes = 0;
    await t.pumpWidget(
      MaterialApp(
        home: SourcePrefsScreen(
          title: 'AnimeWorld',
          prefs: const [_toggle],
          write: (k, v) {
            writes++;
            return gate.future;
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byType(Switch));
    await t.pump();
    await t.tap(find.byType(Switch));
    await t.pump();
    expect(writes, 1);
    gate.complete(true);
    await t.pumpAndSettle();
  });

  group('source settings screen', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ay27_settings');
      Hive.init(dir.path);
      await ProviderRegistry.init();
      await ProviderSettingsRepository.init();
      final manager = ProviderManager(dio: Dio());
      GetIt.instance
        ..registerSingleton<ProviderManager>(manager)
        ..registerSingleton<ProviderRegistry>(
          ProviderRegistry(downloader: _StubDownloader(), manager: manager),
        )
        ..registerSingleton<ProviderSettingsRepository>(
          ProviderSettingsRepository(),
        );
    });
    tearDown(() async {
      await GetIt.instance.reset();
      await Hive.deleteFromDisk();
      if (dir.existsSync()) await dir.delete(recursive: true);
    });

    testWidgets('load failure offers retry with localized text', (t) async {
      await t.pumpWidget(
        const MaterialApp(
          home: SourceSettingsScreen(
            sourceId: SourceId('missing-source'),
            repoUrl: RepoUrl('https://repo.test'),
            displayName: 'Missing',
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('Could not load settings:'), findsNothing);
      expect(find.textContaining("Could not load this source"), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });
  });
}
