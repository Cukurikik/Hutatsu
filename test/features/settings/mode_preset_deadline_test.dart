import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/settings/mode_preset.dart';
import 'package:hutatsu/features/settings/mode_preset_header.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

// P0 RB4 isi ulang 22: ModePresetHeader awaited applyModePreset
// (seven sequential prefs writes) with no catch/deadline/busy — a
// hung or throwing apply was silent or unhandled, and the chips
// stayed tappable racing another apply, with no honest error path
// before the "applied" claim.
void main() {
  late Directory dir;
  late PlaybackPrefs prefs;
  late ViewerProfileStore profiles;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mode_preset22');
    Hive.init(dir.path);
    await Hive.openBox<dynamic>(PlaybackPrefs.boxName);
    await Hive.openBox<dynamic>(ViewerProfileStore.boxName);
    prefs = PlaybackPrefs();
    profiles = ViewerProfileStore();
    await profiles.loadForUser(attemptRemote: false);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> pumpHeader(
    WidgetTester tester,
    Future<ModePresetBlock?> Function(ModePreset) apply,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ModePresetHeader(
            profileStore: profiles,
            playback: prefs,
            actionTimeout: const Duration(milliseconds: 500),
            applyPreset: apply,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> tapCinemaAndApply(WidgetTester tester) async {
    await tester.tap(find.text('Cinema'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    // Let the dialog exit animation finish (deadline is 500ms).
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
  }

  testWidgets('apply hang hits deadline, error shown, retry applies',
      (tester) async {
    var calls = 0;
    Future<ModePresetBlock?> apply(ModePreset preset) {
      calls++;
      if (calls == 1) return Completer<ModePresetBlock?>().future;
      return Future<ModePresetBlock?>.value(null);
    }

    await pumpHeader(tester, apply);
    await tapCinemaAndApply(tester);
    expect(calls, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    // Busy: chips are disabled, a second tap must not race the apply.
    await tester.tap(find.text('Saver'), warnIfMissed: false);
    await tester.pump();
    expect(calls, 1);

    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('Mode Cinema applied'), findsNothing);

    await tapCinemaAndApply(tester);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(calls, 2);
    expect(find.text('Mode Cinema applied'), findsOneWidget);
  });

  testWidgets('apply throw shows error, no false applied claim, retry lands',
      (tester) async {
    var calls = 0;
    Future<ModePresetBlock?> apply(ModePreset preset) async {
      calls++;
      if (calls == 1) throw StateError('prefs gone');
      return null;
    }

    await pumpHeader(tester, apply);
    await tapCinemaAndApply(tester);
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('Mode Cinema applied'), findsNothing);

    await tapCinemaAndApply(tester);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(calls, 2);
    expect(find.text('Mode Cinema applied'), findsOneWidget);
  });
}
