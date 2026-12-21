import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/features/settings/mode_preset_header.dart';
import 'package:hutatsu/l10n/l10n.dart';

void main() {
  late Directory dir;
  late PlaybackPrefs prefs;
  late ViewerProfileStore profiles;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mode_preset_l10n');
    Hive.init(dir.path);
    await Hive.openBox<dynamic>(PlaybackPrefs.boxName);
    prefs = PlaybackPrefs();
    await ViewerProfileStore.init();
    profiles = ViewerProfileStore();
    await profiles.loadForUser();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  testWidgets('mode preset header + dialog follow the app locale (id)',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('id'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ModePresetHeader(
            profileStore: profiles,
            playback: prefs,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mode preset'), findsOneWidget);
    expect(find.text('Sinema'), findsOneWidget);
    expect(find.text('Hemat'), findsOneWidget);
    expect(find.text('Ringan'), findsOneWidget);
    await tester.tap(find.text('Sinema'));
    await tester.pumpAndSettle();
    expect(find.text('Mode Sinema'), findsOneWidget);
    expect(find.textContaining('Terapkan preset ini'), findsOneWidget);
    expect(find.textContaining('Apply this preset'), findsNothing);
    // Cancel: no preset is written.
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.text('Mode Sinema'), findsNothing);
  });

  test('preset/reset strings resolve in every shipped locale', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      expect(l10n.modePresetCinema, isNotEmpty, reason: '$locale');
      expect(l10n.modePresetApplyTitle('X'), contains('X'), reason: '$locale');
      expect(l10n.modePresetApplied('X'), contains('X'), reason: '$locale');
      expect(l10n.modePresetApplyBody, isNotEmpty, reason: '$locale');
      expect(l10n.settingsResetSection, isNotEmpty, reason: '$locale');
      expect(l10n.settingsResetSectionTitle, isNotEmpty, reason: '$locale');
      expect(l10n.settingsSourceSetupWizard, isNotEmpty, reason: '$locale');
      expect(l10n.settingsSourceHealthDashboard, isNotEmpty,
          reason: '$locale');
    }
  });
}
