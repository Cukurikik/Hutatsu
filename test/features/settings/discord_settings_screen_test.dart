import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/discord/discord_rpc.dart';
import 'package:hutatsu/core/ui/settings_widgets.dart';
import 'package:hutatsu/features/settings/discord_settings_screen.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Discord extends DiscordRpc {
  _Discord() : super(Dio());
  bool connected = true;
  bool active = true;
  int connectCalls = 0;
  int setEnabledCalls = 0;
  bool hangSetEnabledOnce = false;
  bool throwPresencePrefOnce = false;
  final preferences = <String, Object>{};

  @override
  bool get loggedIn => connected;
  @override
  bool get enabled => active;
  @override
  String get displayName => 'Andika';
  @override
  String get username => 'andika';
  @override
  ImageUrl get avatarUrl => ImageUrl('');
  @override
  String get nameSrc => 'title';
  @override
  String get detailsSrc => 'episode';
  @override
  String get stateSrc => 'app';
  @override
  String get presenceStatus =>
      preferences['presenceStatus'] as String? ?? 'online';
  @override
  String get largeImageSrc => 'poster';
  @override
  String get smallImageSrc => 'logo';
  @override
  bool get showPresenceButton => true;
  @override
  String get presenceButtonLabel => '';
  @override
  bool get showWhenPaused => preferences['showPaused'] as bool? ?? true;
  @override
  bool get browsingShowsTitle => preferences['browsingTitle'] as bool? ?? true;
  @override
  Future<bool> connect() async {
    connectCalls++;
    return false;
  }

  @override
  Future<void> setEnabled(bool value) {
    setEnabledCalls++;
    if (hangSetEnabledOnce && setEnabledCalls == 1) {
      return Completer<void>().future;
    }
    active = value;
    return Future<void>.value();
  }

  @override
  Future<void> setPresencePref(String key, Object value) {
    if (throwPresencePrefOnce) {
      throwPresencePrefOnce = false;
      return Future<void>.error(StateError('prefs unavailable'));
    }
    preferences[key] = value;
    return Future<void>.value();
  }
}

void main() {
  late _Discord rpc;
  setUp(() async {
    await sl.reset();
    rpc = _Discord();
    sl.registerSingleton<DiscordRpc>(rpc);
  });
  tearDown(() => sl.reset());

  Widget screen() => const MaterialApp(home: DiscordSettingsScreen());

  testWidgets(
    'simple settings retain useful switches and remove advanced rows',
    (tester) async {
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      for (final label in [
        'Large image',
        'Small image',
        'State shows',
        'Name shows',
        'Details show',
        'Activity status',
        'Open button',
        'Button label',
      ]) {
        expect(find.text(label), findsNothing);
      }
      expect(find.byType(Switch), findsNWidgets(3));
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(rpc.enabled, isFalse);
      await tester.tap(find.byType(Switch).at(1));
      await tester.pumpAndSettle();
      expect(rpc.preferences['showPaused'], isFalse);
    },
  );

  testWidgets('Discord status offers four choices and saves the selection', (
    tester,
  ) async {
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discord status'));
    await tester.pumpAndSettle();
    for (final label in ['Online', 'Idle', 'Do not disturb', 'Invisible']) {
      expect(find.text(label), findsWidgets);
    }
    await tester.tap(find.text('Idle').last);
    await tester.pumpAndSettle();
    expect(rpc.presenceStatus, 'idle');
    expect(find.text('Idle'), findsOneWidget);
    await tester.tap(find.text('Discord status'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Invisible').last);
    await tester.pumpAndSettle();
    expect(rpc.presenceStatus, 'invisible');
    expect(find.text('Invisible'), findsOneWidget);
  });

  for (final width in [320.0, 800.0]) {
    testWidgets(
      'status dialog fits width $width with large text and can cancel',
      (tester) async {
        tester.view.physicalSize = Size(width, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: const DiscordSettingsScreen(),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Discord status'));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);
        expect(
          tester.getSize(find.byType(Dialog)).width,
          lessThanOrEqualTo(width),
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(rpc.presenceStatus, 'online');
        expect(rpc.preferences, isEmpty);
      },
    );
  }

  for (final width in [320.0, 800.0]) {
    testWidgets('Bleach preview fits width $width with large text', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: const DiscordSettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Watching BLEACH: Thousand-Year Blood War'),
        250,
      );
      final heading = find.text('Watching BLEACH: Thousand-Year Blood War');
      final episode = find.text('Episode 1 · The Blood Warfare');
      expect(episode, findsOneWidget);
      expect(
        tester.getTopLeft(heading).dy,
        lessThan(tester.getTopLeft(episode).dy),
      );
      expect(find.text('12:00'), findsOneWidget);
      expect(find.text('24:00'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is Image && widget.image is AssetImage,
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('signed-out screen offers connection without account controls', (
    tester,
  ) async {
    rpc.connected = false;
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(find.text('Connect Discord'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
    expect(find.text('Andika'), findsNothing);
    expect(find.text('Discord status'), findsNothing);
  });

  testWidgets(
      'unconfigured build: connect tile disabled, tap launches no login', (
    tester,
  ) async {
    // No DISCORD_APPLICATION_ID dart-define in tests, so
    // DiscordConfig.configured is false: the warning shows and the
    // Connect tile must not be tappable (no client_id=0 login).
    rpc.connected = false;
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(find.text('Not configured'), findsOneWidget);
    final tile = tester.widget<SettingsTile>(
      find.ancestor(
        of: find.text('Connect Discord'),
        matching: find.byType(SettingsTile),
      ),
    );
    expect(tile.onTap, isNull);
    expect(tile.autofocus, isFalse);
    expect(tile.trailing, isNull);
    await tester.tap(find.text('Connect Discord'));
    await tester.pumpAndSettle();
    expect(rpc.connectCalls, 0);
    expect(find.byType(SnackBar), findsNothing);
  });
  // P0 RB4 isi ulang 19: presence writes awaited the RPC layer with
  // no catch/deadline/busy — a hang left the switch dead with no
  // explanation and a throw was unhandled.
  testWidgets('hung setEnabled hits deadline, error shown, retry lands', (
    tester,
  ) async {
    rpc.hangSetEnabledOnce = true;
    await tester.pumpWidget(
      const MaterialApp(
        home: DiscordSettingsScreen(
          actionTimeout: Duration(milliseconds: 100),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(
      tester.widget<Switch>(find.byType(Switch).first).onChanged,
      isNull,
    );
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(rpc.enabled, isTrue);
    expect(
      tester.widget<Switch>(find.byType(Switch).first).onChanged,
      isNotNull,
    );
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(rpc.setEnabledCalls, 2);
    expect(rpc.enabled, isFalse);
  });

  testWidgets('throwing presence pref shows error, retry saves', (
    tester,
  ) async {
    rpc.throwPresencePrefOnce = true;
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).at(1));
    await tester.pumpAndSettle();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(rpc.preferences['showPaused'], isNull);
    await tester.tap(find.byType(Switch).at(1));
    await tester.pumpAndSettle();
    expect(rpc.preferences['showPaused'], isFalse);
  });

}
