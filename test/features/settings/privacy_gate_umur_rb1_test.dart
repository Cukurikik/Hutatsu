// P0 RB1 isi ulang 7: gate umur dihapus total (owner 20 Des) —
// layar Privacy tidak lagi mengunci profil lama berflag Kids.
// Identity termuat + sesi login sehat + incognito mati tetap
// syarat undo opt-out device-wide; toggle 18+ opt-in eksplisit.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_service.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/locale/locale_controller.dart';
import 'package:hutatsu/core/mode/content_mode_cubit.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/playback/search_prefs.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/supabase/auth_user.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';
import 'package:hutatsu/core/torrent/torrent_prefs.dart';
import 'package:hutatsu/core/tracker/mal_service.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';
import 'package:hutatsu/core/ui/settings_widgets.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/settings/settings_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

class _SignedInAuthCubit extends AuthCubit {
  _SignedInAuthCubit() : super(SupabaseService()) {
    emit(
      const AuthState(
        status: AuthStatus.authenticated,
        user: AuthUser(id: EntityId('u1'), name: 'A', email: 'a@b.c'),
      ),
    );
  }
}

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
      ..registerSingleton<ReaderPrefs>(ReaderPrefs())
      ..registerSingleton<ViewerProfileStore>(ViewerProfileStore());
    activeCubit = ActiveSourceCubit();
    modeCubit = await ContentModeCubit.create(activeCubit);
    sl.registerSingleton<ContentModeCubit>(modeCubit);
  });

  tearDown(() async {
    // Cubit/Hive close menggantung di harness ini (layar Privacy
    // membuka box opt-out statis); file test ini satu-satunya di
    // isolate-nya, jadi cukup reset GetIt + hapus dir temp.
    await GetIt.instance.reset();
    if (hiveDir.existsSync()) await hiveDir.delete(recursive: true);
  });

  testWidgets(
    'profil dibuat dengan flag Kids lama: flag dinetralkan model, '
    'undo opt-out analytics + toggle NSFW tidak terkunci',
    (tester) async {
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) async => '/tmp/test',
      );
      await tester.binding.setSurfaceSize(const Size(1000, 2200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final profiles = GetIt.instance<ViewerProfileStore>();
      final prefs = GetIt.instance<PlaybackPrefs>();
      await tester.runAsync(() async {
        await profiles.loadForUser();
        final kid = await profiles.create('Leo', isKids: true);
        await profiles.switchTo(ProfileId(kid!.id));
        // Opt-out device-wide aktif: menyalakan lagi = undo.
        await prefs.setAnalyticsOptOut(true);
      });
      // ViewerProfile.isKids selalu false (gate umur dihapus di model);
      // layar Privacy kini juga tidak membaca flag itu sama sekali.
      expect(profiles.activeProfile.isKids, isFalse);
      expect(prefs.analyticsOptOut, isTrue);

      final authCubit = _SignedInAuthCubit();
      GetIt.instance.registerSingleton<AuthCubit>(authCubit);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>.value(value: authCubit),
            BlocProvider<ActiveSourceCubit>.value(value: activeCubit),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: PrivacySettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch analytics (opt-out aktif, value off) harus enabled:
      // identity termuat + login sehat cukup; tanpa gate umur.
      final analyticsTile = find.ancestor(
        of: find.text('Usage analytics'),
        matching: find.byType(SettingsTile),
      );
      expect(analyticsTile, findsOneWidget);
      final analyticsSwitch = tester.widget<Switch>(
        find.descendant(of: analyticsTile, matching: find.byType(Switch)),
      );
      expect(analyticsSwitch.value, isFalse);
      expect(analyticsSwitch.onChanged, isNotNull);

      await tester.tap(
        find.descendant(of: analyticsTile, matching: find.byType(Switch)),
      );
      await tester.pumpAndSettle();
      expect(prefs.analyticsOptOut, isFalse);

      // Toggle NSFW eksplisit pengguna juga tidak terkunci.
      await tester.scrollUntilVisible(
        find.text('Enable NSFW sources'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      final nsfwTile = find.ancestor(
        of: find.text('Enable NSFW sources'),
        matching: find.byType(SettingsTile),
      );
      final nsfwSwitch = tester.widget<Switch>(
        find.descendant(of: nsfwTile, matching: find.byType(Switch)),
      );
      expect(nsfwSwitch.onChanged, isNotNull);

      await expectLater(
        find.byType(PrivacySettingsScreen),
        matchesGoldenFile('goldens/privacy_gate_umur_rb1.png'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
