import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_service.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/discord/discord_rpc.dart';
import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/playback/search_prefs.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/reading/manga_translation/manga_page_translation_models.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
import 'package:hutatsu/core/torrent/torrent_prefs.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/locale/locale_controller.dart';
import 'package:hutatsu/core/mode/content_mode_cubit.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';
import 'package:hutatsu/core/ui/settings_widgets.dart';
import 'package:hutatsu/core/tracker/mal_service.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/profiles/viewer_profile_home_screen.dart';
import 'package:hutatsu/features/settings/settings_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _SignedOutAuthCubit extends AuthCubit {
  _SignedOutAuthCubit() : super(SupabaseService()) {
    emit(const AuthState(status: AuthStatus.unauthenticated));
  }
}

// ── Minimal stubs (mirrors settings_screen_tv_test.dart / AppMode wiring) ────

class _StubSearchPrefs extends SearchPrefs {
  @override
  SearchLayout get layout => SearchLayout.vertical;
}

class _StubProviderRegistry implements ProviderRegistry {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  List<ProviderRegistryEntry> getAll() => const [];

  @override
  ProviderRegistryEntry? entryFor(SourceId sourceId) => null;

  @override
  Set<SourceId> nsfwSourceIds() => const {};
}

class _StubAniList implements AniListService {
  @override
  bool get isConnected => false;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _StubMal implements MalService {
  @override
  bool get isConnected => false;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _StubSimkl implements SimklService {
  @override
  bool get isConnected => false;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _MangaTranslationReaderPrefs extends ReaderPrefs {
  String sourceLanguage = 'ja';
  String targetLanguage = 'en';
  MangaTranslationEngine engine = MangaTranslationEngine.online;
  MangaOnlineTranslationProvider provider =
      MangaOnlineTranslationProvider.google;

  @override
  String get mangaTranslationSourceLanguage => sourceLanguage;

  @override
  Future<void> setMangaTranslationSourceLanguage(String value) async {
    sourceLanguage = value;
  }

  @override
  String get mangaTranslationTargetLanguage => targetLanguage;

  @override
  Future<void> setMangaTranslationTargetLanguage(String value) async {
    targetLanguage = value;
  }

  @override
  MangaTranslationEngine get mangaTranslationEngine => engine;

  @override
  Future<void> setMangaTranslationEngine(MangaTranslationEngine value) async {
    engine = value;
  }

  @override
  MangaOnlineTranslationProvider get mangaOnlineTranslationProvider => provider;

  @override
  Future<void> setMangaOnlineTranslationProvider(
    MangaOnlineTranslationProvider value,
  ) async {
    provider = value;
  }
}

void _mockPathProvider(WidgetTester tester) {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    channel,
    (call) async => '/tmp/test',
  );
}

void main() {
  late ActiveSourceCubit activeCubit;
  late ContentModeCubit modeCubit;
  late Directory hiveDir;

  setUp(() async {
    hiveDir = await Directory.systemTemp.createTemp();
    Hive.init(hiveDir.path);
    await Hive.openBox(DownloadPrefs.boxName);
    await Hive.openBox(TorrentPrefs.boxName);
    await Hive.openBox(ThemeController.boxName);
    await Hive.openBox(LocaleController.boxName);
    await LocaleController.init();
    await Hive.openBox(PlaybackPrefs.boxName);
    await ReaderPrefs.init();
    await ViewerProfileStore.init();
    final sl = GetIt.instance;
    sl
      ..registerSingleton<AppMode>(AppMode(isTv: false))
      ..registerSingleton<SearchPrefs>(_StubSearchPrefs())
      ..registerSingleton<ProviderRegistry>(_StubProviderRegistry())
      ..registerSingleton<AniListService>(_StubAniList())
      ..registerSingleton<MalService>(_StubMal())
      ..registerSingleton<SimklService>(_StubSimkl())
      ..registerSingleton<PlaybackPrefs>(PlaybackPrefs())
      ..registerSingleton<DownloadPrefs>(DownloadPrefs())
      ..registerSingleton<TorrentPrefs>(TorrentPrefs())
      ..registerSingleton<ReaderPrefs>(ReaderPrefs());
    sl.registerSingleton<ViewerProfileStore>(ViewerProfileStore());
    activeCubit = ActiveSourceCubit();
    // SettingsScreen reads the content mode straight from GetIt
    // (_buildSettingsEntries gates the "choose link first" row on anime mode,
    // and the metadata row reads it on tap) — the injector registers this in
    // production, so the test setup must too.
    modeCubit = await ContentModeCubit.create(activeCubit);
    sl.registerSingleton<ContentModeCubit>(modeCubit);
  });

  tearDown(() async {
    await modeCubit.close();
    await activeCubit.close();
    await GetIt.instance.reset();
    await Hive.deleteFromDisk();
    if (hiveDir.existsSync()) await hiveDir.delete(recursive: true);
  });

  Future<void> pumpSettings(
    WidgetTester tester, {
    bool showBackButton = false,
    bool openFromProfile = false,
    Duration actionTimeout = const Duration(seconds: 30),
    Future<void> Function(Future<void> Function() write)? writeOverride,
  }) async {
    _mockPathProvider(tester);
    await tester.binding.setSurfaceSize(const Size(1000, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final authCubit = _SignedOutAuthCubit();
    addTearDown(authCubit.close);
    GetIt.instance.registerSingleton<AuthCubit>(authCubit);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthCubit>.value(value: authCubit),
          BlocProvider<ActiveSourceCubit>.value(value: activeCubit),
        ],
        child: MaterialApp(onGenerateRoute: AppRoutes.onGenerateRoute,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: openFromProfile
              ? const ViewerProfileHomeScreen()
              : SettingsScreen(
                  showBackButton: showBackButton,
                  actionTimeout: actionTimeout,
                  writeOverride: writeOverride,
                ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'top level shows separate profile and account rows and one row per section',
    (tester) async {
      await pumpSettings(tester);

      // Each section is now a single drill-down row.
      for (final section in const [
        'Connected services',
        'Sources',
        'Playback',
        'Downloads',
        'Interface',
        'Advanced',
        'About',
      ]) {
        expect(
          find.text(section),
          findsOneWidget,
          reason: 'category: $section',
        );
      }
      // Profile and login are two separate rows.
      expect(find.text('Watching as Home'), findsOneWidget);
      expect(find.text('Hutatsu account'), findsOneWidget);
      expect(find.text('Sign in to sync'), findsOneWidget);
      expect(find.text('Profiles'), findsOneWidget);
      // Notifications is Android-only (its sole entry), so its category is absent
      // on the non-Android test host.
      expect(find.text('Notifications'), findsNothing);
      // The individual settings live INSIDE their section now, not up top.
      expect(find.text('Providers'), findsNothing);
      expect(find.text('Storage'), findsNothing);
      expect(find.text('Backup & Restore'), findsNothing);
    },
  );

  testWidgets('route-pushed Settings shows a visible back button', (
    tester,
  ) async {
    GetIt.instance.registerSingleton<DiscordRpc>(DiscordRpc(Dio()));
    await pumpSettings(tester, openFromProfile: true);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    expect(find.byType(AppBar), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Settings.'), findsNothing);

    await tester.tap(find.text('Connected services'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsNothing);
    expect(find.text('Connected services'), findsOneWidget);
    expect(find.text('WATCH TRACKING'), findsOneWidget);
    expect(find.text('AniList'), findsOneWidget);
    expect(find.text('Not connected'), findsNWidgets(3));
    expect(find.text('ACTIVITY SHARING'), findsOneWidget);
    expect(find.text('Discord'), findsOneWidget);
    expect(find.text('Off'), findsOneWidget);
    expect(find.text('Connections'), findsNothing);
    expect(find.text('Backup & Restore'), findsNothing);
    expect(find.text('Sync library to cloud'), findsNothing);
  });

  testWidgets(
    'profile row opens the viewer manager, Account row keeps sign-in available',
    (tester) async {
      await pumpSettings(tester);

      await tester.tap(find.text('Profiles'));
      await tester.pumpAndSettle();

      expect(find.text('Profiles'), findsOneWidget);
      expect(find.text('Ask on launch'), findsOneWidget);
      expect(find.text('Current profile'), findsOneWidget);
      expect(find.text('Edit profile'), findsOneWidget);
      expect(find.text('Switch profile'), findsOneWidget);
      // Login no longer lives on the Profiles screen.
      expect(find.text('Sign in'), findsNothing);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hutatsu account'));
      await tester.pumpAndSettle();

      expect(find.text('Not signed in'), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.text('Backup & Restore'), findsOneWidget);
      expect(find.text('Sync library to cloud'), findsNothing);
    },
  );

  testWidgets('switching from Profiles reuses the viewer picker', (
    tester,
  ) async {
    final profiles = GetIt.instance<ViewerProfileStore>();
    final leo = await tester.runAsync(() async {
      await profiles.loadForUser();
      return profiles.create('Leo', isKids: true);
    });
    await pumpSettings(tester);

    await tester.tap(find.text('Profiles'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Switch profile'));
    await tester.pumpAndSettle();

    expect(find.text("Who's watching?"), findsOneWidget);
    await tester.runAsync(() async {
      final switched = Completer<void>();
      void onRevision() => switched.complete();
      profiles.revision.addListener(onRevision);
      try {
        await tester.tap(find.text('Leo').first);
        await switched.future.timeout(const Duration(seconds: 3));
      } finally {
        profiles.revision.removeListener(onRevision);
      }
    });
    await tester.pumpAndSettle();

    expect(profiles.activeId, leo!.id);
    expect(find.text('Current profile'), findsOneWidget);
    expect(find.byTooltip('Edit Home'), findsOneWidget);
    expect(find.byIcon(Icons.more_horiz_rounded), findsNothing);
    expect(find.text('Switch profile'), findsOneWidget);
    await tester.tap(find.text('Edit profile'));
    await tester.pumpAndSettle();
    expect(find.text('Delete profile'), findsOneWidget);
    await tester.tap(find.text('Delete profile'));
    await tester.pumpAndSettle();
    expect(find.text('Delete profile?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel').last);
    await tester.pumpAndSettle();
    expect(profiles.activeId, leo.id);
  });

  testWidgets('tapping a category drills into its settings', (tester) async {
    await pumpSettings(tester);

    await tester.tap(find.text('Sources'));
    await tester.pumpAndSettle();

    // The Sources section's tiles are now on screen.
    for (final t in const ['Providers', 'Source health']) {
      expect(find.text(t), findsOneWidget, reason: 'tile: $t');
    }
    expect(find.text('Active source'), findsNothing);
    // Other sections' rows are gone (we're on the Sources sub-page).
    expect(find.text('Downloads'), findsNothing);
    expect(find.text('About'), findsNothing);
  });

  test('Android Player uses its shipping label', () {
    final l10n = lookupAppLocalizations(const Locale('en'));

    expect(l10n.androidPlayer, 'Android Player');
  });

  testWidgets('Reading section has a Reader entry that opens reader defaults', (
    tester,
  ) async {
    await pumpSettings(tester);

    await tester.tap(find.text('Reading'));
    await tester.pumpAndSettle();
    expect(find.text('Reader'), findsOneWidget);

    await tester.tap(find.text('Reader'));
    await tester.pumpAndSettle();

    expect(find.text('MANGA'), findsOneWidget);
    expect(find.text('NOVEL'), findsOneWidget);
  });

  testWidgets('Manga page translation is configurable in Reader settings', (
    tester,
  ) async {
    final translationPrefs = _MangaTranslationReaderPrefs();
    GetIt.instance
      ..unregister<ReaderPrefs>()
      ..registerSingleton<ReaderPrefs>(translationPrefs);

    const translationChannel = MethodChannel('hutatsu/manga_translation');
    final methodCalls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      translationChannel,
      (call) async {
        methodCalls.add(call.method);
        return switch (call.method) {
          'supportedOcrLanguages' ||
          'supportedOfflineLanguages' => ['ja', 'en', 'hi'],
          _ => null,
        };
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        translationChannel,
        null,
      ),
    );

    await pumpSettings(tester);

    await tester.tap(find.text('Reading'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reader'));
    await tester.pumpAndSettle();

    expect(find.text('Manga page translation'), findsOneWidget);
    await tester.tap(find.text('Manga page translation'));
    await tester.pumpAndSettle();

    expect(find.text('Translate page'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('manga-translation-source')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('manga-translation-target')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('manga-translation-submit')),
      findsNothing,
    );

    await tester.tap(find.byKey(const ValueKey('manga-translation-source')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('manga-language-hi')));
    await tester.pumpAndSettle();
    Navigator.of(
      tester.element(find.byKey(const ValueKey('manga-translation-source'))),
    ).pop();
    await tester.pumpAndSettle();

    expect(translationPrefs.mangaTranslationSourceLanguage, 'hi');
    expect(methodCalls, ['supportedOcrLanguages', 'supportedOfflineLanguages']);
    expect(methodCalls, isNot(contains('recognize')));
    expect(methodCalls, isNot(contains('translateTexts')));
    expect(methodCalls, isNot(contains('downloadModels')));
  });

  testWidgets('Manga translation appearance opens from Reader settings', (
    tester,
  ) async {
    await pumpSettings(tester);

    await tester.tap(find.text('Reading'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reader'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manga translation appearance'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('manga-translation-appearance-preview')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('manga-translation-appearance-size')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('manga-translation-appearance-opacity')),
      findsOneWidget,
    );
  });

  testWidgets('a leaf opens, scrolls to the match, and highlights it', (
    tester,
  ) async {
    await pumpSettings(tester);
    await tester.binding.setSurfaceSize(const Size(390, 740));
    await tester.pumpAndSettle();
    final prefs = GetIt.instance<PlaybackPrefs>();
    final original = prefs.autoSkipEd;

    await tester.enterText(find.byType(TextField), 'auto skip ending');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Auto-skip ending'));
    await tester.pumpAndSettle();

    final target = find.byKey(const ValueKey('settings-search-highlight'));
    expect(target, findsOneWidget);
    expect(tester.getRect(target).bottom, lessThanOrEqualTo(740));
    expect(tester.getRect(target).top, greaterThan(56));
    final decoration =
        tester.widget<AnimatedContainer>(target).foregroundDecoration
            as BoxDecoration;
    expect(decoration.color, isNot(Colors.transparent));
    expect(prefs.autoSkipEd, original);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(
      (tester.widget<AnimatedContainer>(target).foregroundDecoration
              as BoxDecoration)
          .color,
      Colors.transparent,
    );
  });

  testWidgets('search cuts across every section (flat filtered list)', (
    tester,
  ) async {
    await pumpSettings(tester);

    await tester.enterText(find.byType(TextField), 'backup');
    await tester.pumpAndSettle();

    expect(find.text('Backup & Restore'), findsNothing);
    expect(find.text('Providers'), findsNothing);
    expect(find.text('Sources'), findsNothing);

    await tester.tap(find.text('Hutatsu account'));
    await tester.pumpAndSettle();
    expect(find.text('Backup & Restore'), findsOneWidget);
  });

  // Redesign lanjutan (UI-OWNER-DESIGNS §1.10/§4.5/§4.9): header seksi di
  // Settings memakai textSecondary (bukan aksen), dan toggle memakai track
  // aksen dengan knob putih.
  testWidgets('drill-down section headers are grey, not accent',
      (tester) async {
    await pumpSettings(tester);

    // 'Advanced' carries no groups, so it renders no section labels at all
    // by design (_groupedRows: ungrouped rows render as one plain card).
    // 'Interface' has Look/Layout/Language groups, so its drill-down is
    // where the grey group headers can actually be checked.
    await tester.tap(find.text('Interface'));
    await tester.pumpAndSettle();

    final labels = find.byType(SettingsSectionLabel);
    expect(labels, findsWidgets);
    for (final label in tester.widgetList<SettingsSectionLabel>(labels)) {
      expect(label.color, AppColors.textSecondary);
    }
  });

  testWidgets('toggles use the accent track with a white knob',
      (tester) async {
    await pumpSettings(tester);

    await tester.tap(find.text('Advanced'));
    await tester.pumpAndSettle();

    final switches = find.byType(Switch);
    expect(switches, findsWidgets);
    for (final toggle in tester.widgetList<Switch>(switches)) {
      expect(toggle.activeTrackColor, AppColors.accent);
      expect(toggle.activeThumbColor, AppColors.textPrimary);
      expect(toggle.inactiveTrackColor, AppColors.surface2);
      expect(toggle.inactiveThumbColor, AppColors.textSecondary);
    }

    final prefs = GetIt.instance<PlaybackPrefs>();
    expect(prefs.chooseLinkFirst, isFalse);
    // The Switch is the tile's trailing (a sibling of the title text, not
    // an ancestor), so find it as a descendant of the tile.
    final chooseLinkTile = find.ancestor(
      of: find.text('Choose link before playing'),
      matching: find.byType(SettingsTile),
    );
    final chooseLink = find.descendant(
      of: chooseLinkTile,
      matching: find.byType(Switch),
    );
    await tester.ensureVisible(chooseLink);
    // The toggle persists through Hive (real async I/O): drive the tap
    // inside runAsync and let the write land — pumpAndSettle alone cannot
    // complete it inside the fake-async test zone (same hazard as the
    // Ask-on-launch toggle in viewer_profiles_screen_redesign_test.dart).
    await tester.runAsync(() async {
      await tester.tap(chooseLink);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(prefs.chooseLinkFirst, isTrue);
    expect(tester.widget<Switch>(chooseLink).value, isTrue);
  });

  // P0 RB4 isi ulang 26: main-screen picker writes are deadline +
  // busy + honest-error guarded; a hung/throwing write must not be
  // silent, unhandled, or leave the next picker racing it.
  Future<void> openSearchLayoutPicker(WidgetTester tester) async {
    await tester.tap(find.text('Search layout').first);
    await tester.pumpAndSettle();
    expect(find.text('Horizontal (rows)'), findsOneWidget);
  }

  testWidgets('search-layout write hang -> deadline error, retry lands',
      (tester) async {
    var calls = 0;
    await pumpSettings(
      tester,
      actionTimeout: const Duration(milliseconds: 300),
      writeOverride: (write) {
        calls++;
        // First write hangs past the deadline; the retry completes.
        // The seam simulates the write (the stub prefs box is not
        // open in this harness), like the isi ulang 23-25 seams.
        return calls == 1
            ? Completer<void>().future
            : Future<void>.value();
      },
    );
    await tester.tap(find.text('Interface'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Search layout').first);
    await openSearchLayoutPicker(tester);
    await tester.tap(find.text('Horizontal (rows)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(calls, 1);
    // While the write hangs, another picker refuses to open.
    await tester.tap(find.text('Search layout').first);
    await tester.pumpAndSettle();
    expect(find.text('Horizontal (rows)'), findsNothing);
    // Deadline passes: honest error, entry usable again.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    await openSearchLayoutPicker(tester);
    await tester.runAsync(() async {
      await tester.tap(find.text('Horizontal (rows)'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(calls, 2);
  });

  testWidgets('search-layout write throw -> error snackbar, retry lands',
      (tester) async {
    var calls = 0;
    await pumpSettings(
      tester,
      writeOverride: (write) async {
        calls++;
        if (calls == 1) throw StateError('write failed');
        // Seam simulates the landed retry write (see hang test).
      },
    );
    await tester.tap(find.text('Interface'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Search layout').first);
    await openSearchLayoutPicker(tester);
    await tester.tap(find.text('Horizontal (rows)'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('Something went wrong'), findsOneWidget);
    await openSearchLayoutPicker(tester);
    await tester.runAsync(() async {
      await tester.tap(find.text('Horizontal (rows)'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(calls, 2);
  });

}
