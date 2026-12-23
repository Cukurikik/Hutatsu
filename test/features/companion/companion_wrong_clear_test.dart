// RB4 siklus55 (jarum review54 #2): pin the companion
// still-loading error BEHAVIOUR in a widget, not only the
// source gate. Harness: phone mode, fake profile store
// whose loaded flag flips, channel mock reporting a
// connected+browsing session so the Search pill renders.
// Phases in one pump (session is an app-wide singleton):
// 1. unloaded + voice -> still-loading error (EN snapshot)
// 2. locale switch to id -> snapshot stays EN (stated
//    behaviour: old locale until re-entry clears it)
// 3. profiles loaded + re-entry -> error cleared
// 4. loaded + voice -> real permission error; re-entry
//    must NOT wrong-clear it (only the captured
//    still-loading string is stale-clearable)

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/theme/app_theme.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/companion/companion_settings_screen.dart';
import 'package:hutatsu/features/companion/remote_prefs.dart';
import 'package:hutatsu/features/companion/remote_session.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

class _FakeProfiles implements ViewerProfileStore {
  bool loaded = false;

  @override
  bool get isLoadedForCurrentUser => loaded;

  @override
  String get ownerKey => 'owner-1';

  @override
  EntityId get activeId => const EntityId('profile-1');

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveDir;
  late _FakeProfiles profiles;

  setUp(() async {
    hiveDir = await Directory.systemTemp.createTemp('companion_wrong_clear');
    Hive.init(hiveDir.path);
    await Hive.openBox(RemotePrefs.boxName);
    profiles = _FakeProfiles();
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    sl.registerSingleton<ViewerProfileStore>(profiles);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(RemoteSession.channel, (call) async {
      switch (call.method) {
        case 'connectionState':
          return {
            'connected': true,
            'companion': true,
            'wifi': true,
            'saved': false,
            'remoteMode': false,
            'name': 'Test TV',
          };
        case 'lastAddress':
          return '';
        default:
          return null;
      }
    });
    // Loaded voice must land on a REAL error deterministically:
    // mic granted at the permission seam, recogniser refuses.
    // (If the permission seam shape differs, the fail-closed
    // catch sets the same permission error instead.)
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (call) async => call.method == 'requestPermissions'
          ? <int, int>{7: 1}
          : 1,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('hutatsu/voice_search'),
      (call) async => throw PlatformException(code: 'voice_permission'),
    );
  });

  tearDown(() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(RemoteSession.channel, null);
    messenger.setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/permissions/methods'),
        null);
    messenger.setMockMethodCallHandler(
        const MethodChannel('hutatsu/voice_search'), null);
    final session = RemoteSession.instance;
    session.connected = false;
    session.companion = false;
    session.wifi = false;
    session.saved = false;
    session.error = null;
    session.playback.value = {};
    await sl.reset();
    await Hive.close();
    try {
      await hiveDir.delete(recursive: true);
    } catch (_) {}
  });

  Widget app(Locale locale) => MaterialApp(
        theme: buildAppTheme(),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const CompanionSettingsScreen(),
      );

  testWidgets(
      'companion still-loading error: snapshot, stale clear, '
      'no wrong-clear of a real error', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(const Locale('en')));
    await tester.pumpAndSettle();
    // Connected + browsing: TV app in foreground, not playing.
    RemoteSession.instance.playback.value = {'appForeground': true};
    await tester.pumpAndSettle();
    expect(find.text('Search'), findsOneWidget,
        reason: 'browsing session renders the Search pill');

    Future<void> openVoice() async {
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      expect(find.text('Voice search on TV'), findsOneWidget,
          reason: 'search chooser opens');
      await tester.tap(find.text('Voice search on TV'));
      await tester.pumpAndSettle();
    }

    // 1. Unloaded identity: voice is rejected with the
    // still-loading snapshot, never silent, no mic spent.
    await openVoice();
    expect(find.byKey(const ValueKey('remote-error')), findsOneWidget);
    expect(
        find.textContaining('Your profile is still loading'),
        findsOneWidget,
        reason: 'unloaded voice shows the still-loading error');
    expect(tester.takeException(), isNull);

    // 2. Locale switch: the snapshot stays in the old
    // locale until re-entry (stated behaviour, siklus48).
    await tester.pumpWidget(app(const Locale('id')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Your profile is still loading'),
        findsOneWidget,
        reason: 'error snapshot keeps its set-time locale');
    expect(find.textContaining('Profilmu masih dimuat'), findsNothing,
        reason: 'snapshot is not re-localized in place');

    // 3. Identity lands; re-entry clears the stale error
    // before the chooser even opens.
    profiles.loaded = true;
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.text('Voice search on TV'), findsOneWidget);
    expect(find.textContaining('Your profile is still loading'),
        findsNothing,
        reason: 'stale still-loading error cleared on re-entry');
    // Voice now reaches the permission gate: the seam
    // grants mic (setUp) and the recogniser refuses
    // with voice_permission, so a REAL permission error
    // replaces the snapshot (fail-closed catch would
    // set the same error if the seam shape differed).
    await tester.tap(find.text('Voice search on TV'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('remote-error')), findsOneWidget);
    expect(find.textContaining('microphone'), findsOneWidget,
        reason: 'loaded voice hits the permission error');
    expect(tester.takeException(), isNull);

    // 4. Re-entry with identity loaded must NOT clear
    // the real error: only the captured still-loading
    // string is stale-clearable (wrong-clear pin).
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.text('Voice search on TV'), findsOneWidget);
    expect(find.textContaining('microphone'), findsOneWidget,
        reason: 'real error survives search re-entry');
    // Dismiss the chooser; the error is still up.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.textContaining('microphone'), findsOneWidget,
        reason: 'real error stays until resolved');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
