import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/backup/backup_service.dart';
import 'package:hutatsu/core/backup/library_backup.dart';
import 'package:hutatsu/core/backup/settings_backup.dart';
import 'package:hutatsu/core/backup/sources_backup.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/backup/backup_screen.dart';
import 'package:hutatsu/l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// ── Stubs ─────────────────────────────────────────────────────────────────────

class _StubRegistry implements ProviderRegistry {
  @override
  List<ProviderRegistryEntry> getAll() => const [];
  @override
  ProviderRegistryEntry? entryFor(SourceId sourceId) => null;
  @override
  Set<SourceId> nsfwSourceIds() => const {};
  @override
  Stream<BoxEvent> watch() => const Stream.empty();
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _StubReposRegistry implements ProviderReposRegistry {
  @override
  List<ProviderRepo> getAll() => const [];
  @override
  Stream<BoxEvent> watch() => const Stream.empty();
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

// ── Helpers ───────────────────────────────────────────────────────────────────

// A REAL temp dir path_provider is mocked to. Must exist on disk: the Appwrite
// Client creates a `cookies` subdir under the app-documents dir, so a fake path
// (the old hardcoded '/tmp/test') threw PathNotFoundException.
late Directory _appDir;

void _mockPathProvider(WidgetTester tester) {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    channel,
    (call) async => _appDir.path,
  );
}

// ── Tests ─────────────────────────────────────────────────────────────────────

void main() {
  setUp(() {
    _appDir = Directory.systemTemp.createTempSync('backup_test');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => _appDir.path);
    sl
      ..registerSingleton<AppMode>(const AppMode(isTv: false))
      ..registerSingleton<BackupService>(
        BackupService(
          SourcesBackup(_StubReposRegistry(), _StubRegistry(), null),
          LibraryBackup(),
          SettingsBackup(),
        ),
      );
  });

  tearDown(() {
    sl.reset();
    if (_appDir.existsSync()) _appDir.deleteSync(recursive: true);
  });

  testWidgets(
    'BackupScreen renders three bundle checkboxes and four action buttons',
    (tester) async {
      _mockPathProvider(tester);
      // Tall surface so the lazy ListView builds every tile (the screen is
      // longer than the default 800px test viewport).
      await tester.binding.setSurfaceSize(const Size(1000, 2200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final auth = AuthCubit(SupabaseService());
      addTearDown(auth.close);

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<AuthCubit>.value(
            value: auth,
            child: const BackupScreen(),
          ),
        ),
      );
      await tester.pump();

      // Three bundle checkboxes (all checked by default).
      expect(find.text('Sources & repos'), findsOneWidget);
      expect(find.text('Library'), findsOneWidget);
      expect(find.text('App settings'), findsOneWidget);

      // Four action buttons (SettingsTile labels).
      expect(find.text('Back up to cloud'), findsOneWidget);
      final l10n = lookupAppLocalizations(const Locale('en'));
      expect(find.text(l10n.saveEncryptedBackupFile), findsOneWidget);
      expect(find.text(l10n.saveLegacyPlaintextFile), findsOneWidget);
      expect(find.text('Restore from cloud'), findsOneWidget);
      expect(find.text('Restore from a file'), findsOneWidget);
    },
  );

  Future<void> pumpBackup(WidgetTester tester) async {
    _mockPathProvider(tester);
    await tester.binding.setSurfaceSize(const Size(1000, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final auth = AuthCubit(SupabaseService());
    addTearDown(auth.close);
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<AuthCubit>.value(
          value: auth,
          child: const BackupScreen(),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('golden: backup & restore settings screen', (tester) async {
    await pumpBackup(tester);
    await expectLater(
      find.byType(BackupScreen),
      matchesGoldenFile('../../goldens/backup_restore_settings.png'),
    );
  });

  testWidgets('TV: backup rows are wrapped in TvFocusable', (tester) async {
    sl.unregister<AppMode>();
    sl.registerSingleton<AppMode>(const AppMode(isTv: true));
    await pumpBackup(tester);
    // 4 action tiles + 3 bundle checkbox rows → at least 4 focusable rows.
    expect(
      tester.widgetList<TvFocusable>(find.byType(TvFocusable)).length,
      greaterThanOrEqualTo(4),
    );
  });

  testWidgets('phone: BackupScreen adds no TvFocusable (unchanged)', (
    tester,
  ) async {
    // setUp registered AppMode(isTv: false) — phone path.
    await pumpBackup(tester);
    expect(find.byType(TvFocusable), findsNothing);
  });

  testWidgets(
    'foreign import tile is honest fail-closed without a loaded profile',
    (tester) async {
      // No ViewerProfileStore/PlaybackPrefs registered in setUp:
      // the tile must say import is unavailable, never promise it.
      await pumpBackup(tester);
      expect(find.text('Import from another app'), findsOneWidget);
      expect(
        find.text(
          'Unavailable until a profile is loaded; '
          'guest profiles cannot import',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'foreign import tile follows the existing 18+ toggles live',
    (tester) async {
      // Real Hive IO must run outside the widget test's fake
      // async zone or it never completes.
      late Directory dir;
      late PlaybackPrefs prefs;
      await tester.runAsync(() async {
        dir = await Directory.systemTemp.createTemp('backup_gate');
        Hive.init(dir.path);
        await ViewerProfileStore.init();
        await PlaybackPrefs.init();
        final store = ViewerProfileStore();
        await store.loadForUser(displayName: 'Home');
        prefs = PlaybackPrefs();
        sl
          ..registerSingleton<ViewerProfileStore>(store)
          ..registerSingleton<PlaybackPrefs>(prefs);
      });
      try {
        await pumpBackup(tester);
        // Adult profile loaded, both 18+ toggles off by default.
        expect(
          find.text(
            'Preview first; adult or unrated entries stay '
            'blocked until an 18+ toggle is on in Privacy',
          ),
          findsOneWidget,
        );

        // NSFW sources toggle on: the tile updates live via the
        // prefs change notifier, no screen reopen needed.
        await tester.runAsync(() => prefs.setNsfwSources(true));
        await tester.pump();
        expect(
          find.text(
            'Preview first; adult entries can be added because '
            'an 18+ toggle is on',
          ),
          findsOneWidget,
        );

        // Adult catalogue toggle alone also counts (read fresh on
        // rebuild; it has no notifier of its own).
        await tester.runAsync(() async {
          await prefs.setNsfwSources(false);
          await prefs.setAdultMetadata(true);
        });
        await pumpBackup(tester);
        expect(
          find.text(
            'Preview first; adult entries can be added because '
            'an 18+ toggle is on',
          ),
          findsOneWidget,
        );
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(() async {
          await Hive.deleteFromDisk();
          await Hive.close();
          if (dir.existsSync()) dir.deleteSync(recursive: true);
        });
      }
    },
  );
}
