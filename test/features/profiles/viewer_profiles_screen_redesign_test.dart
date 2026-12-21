// Redesign lanjutan (UI-OWNER-DESIGNS §1.8): Profiles sebagai sub-layar
// Settings — kartu profil aktif (dot hijau + centang aksen), tombol Switch
// profile (aksen flat) + Edit profile (surface2), dan toggle Ask on launch.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/features/profiles/viewer_profiles_screen.dart';
import 'package:hutatsu/l10n/l10n.dart';

void main() {
  late Directory directory;
  late ViewerProfileStore profiles;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('profiles_redesign');
    Hive.init(directory.path);
    await ViewerProfileStore.init();
    profiles = ViewerProfileStore();
    await profiles.loadForUser();
    await GetIt.instance.reset();
    GetIt.instance.registerSingleton<ViewerProfileStore>(profiles);
  });

  tearDown(() async {
    await GetIt.instance.reset();
    await Hive.deleteFromDisk();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  Future<void> pumpManager(
    WidgetTester tester, {
    VoidCallback? onSwitchProfile,
    Locale? locale,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ViewerProfilesScreen(onSwitchProfile: onSwitchProfile ?? () {}),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('manager shows Switch/Edit, current-profile mark and Ask on launch',
      (tester) async {
    await pumpManager(tester);

    expect(find.text('Profiles'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Current profile'), findsOneWidget);
    expect(find.text('Switch profile'), findsOneWidget);
    expect(find.text('Edit profile'), findsOneWidget);
    expect(find.text('Add profile'), findsOneWidget);
    expect(find.text('Ask on launch'), findsOneWidget);
    expect(
      find.text('Show the profile picker when the app opens.'),
      findsOneWidget,
    );
    // Section header is uppercased by SettingsSectionLabel.
    expect(find.text('MANAGE PROFILES'), findsOneWidget);
    // The "current" check is the accent, not a plain grey tick.
    final check = tester.widget<Icon>(
      find.byIcon(Icons.check_circle_rounded),
    );
    expect(check.color, AppColors.accent);
  });

  testWidgets('active profile carries the green success dot', (tester) async {
    await pumpManager(tester);

    final dot = find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).color == AppColors.success &&
          (w.decoration as BoxDecoration).shape == BoxShape.circle,
    );
    expect(dot, findsOneWidget);
  });

  testWidgets('Switch profile invokes the callback', (tester) async {
    var switched = false;
    await pumpManager(tester, onSwitchProfile: () => switched = true);

    await tester.tap(find.text('Switch profile'));
    await tester.pumpAndSettle();
    expect(switched, isTrue);
  });

  testWidgets('Ask on launch toggle turns on without a dialog',
      (tester) async {
    await tester.runAsync(() => profiles.setAskOnLaunch(false));
    await pumpManager(tester);

    expect(profiles.askOnLaunch, isFalse);
    final toggle = tester.widget<Switch>(find.byType(Switch));
    expect(toggle.value, isFalse);

    // The toggle persists through Hive (real async I/O): drive the tap
    // inside runAsync and let the write land before asserting. Without
    // this, the box.put future never completes in the fake-async test
    // zone, askOnLaunch stays false — and the pending write then blocks
    // Hive.deleteFromDisk() in tearDown until the 10-minute test timeout
    // (CI run #17: Expected true / Actual false, then TimeoutException
    // after 0:10:00 on this test).
    await tester.runAsync(() async {
      await tester.tap(find.byType(Switch));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(profiles.askOnLaunch, isTrue);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
  });

  testWidgets('turning Ask on launch off asks for confirmation first',
      (tester) async {
    await pumpManager(tester);

    expect(profiles.askOnLaunch, isTrue);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.text("Turn off Who's watching?"), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(profiles.askOnLaunch, isTrue);
  });

  testWidgets('profile dialogs follow the app locale (id)', (tester) async {
    await pumpManager(tester, locale: const Locale('id'));

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.text('Matikan "Siapa yang menonton?"'), findsOneWidget);
    expect(find.text("Turn off Who's watching?"), findsNothing);
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(profiles.askOnLaunch, isTrue);
  });

  testWidgets('Edit profile opens the editor', (tester) async {
    await pumpManager(tester);

    await tester.tap(find.text('Edit profile'));
    await tester.pumpAndSettle();
    // The editor opened — the name field only exists on the editor page.
    // 'Delete profile' is absent on purpose here: the active profile is
    // the default one, and _edit only passes onDelete for non-default
    // profiles (the editor renders the button only when onDelete != null).
    expect(find.byKey(const ValueKey('profile-editor-name')), findsOneWidget);
    expect(find.text('Delete profile'), findsNothing);
  });

  testWidgets('profile manager follows the app locale (id)', (tester) async {
    await pumpManager(tester, locale: const Locale('id'));

    expect(find.text('Profil'), findsOneWidget);
    expect(find.text('Profil saat ini'), findsOneWidget);
    expect(find.text('Ganti profil'), findsOneWidget);
    expect(find.text('Edit profil'), findsOneWidget);
    expect(find.text('Tambah profil'), findsOneWidget);
    expect(find.text('Tanya saat aplikasi dibuka'), findsOneWidget);
    expect(find.text('KELOLA PROFIL'), findsOneWidget);
    expect(find.text('Switch profile'), findsNothing);
    expect(find.text('Ask on launch'), findsNothing);
  });
}
