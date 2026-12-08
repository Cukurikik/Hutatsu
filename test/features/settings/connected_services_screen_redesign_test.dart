// Redesign lanjutan (UI-OWNER-DESIGNS §1.7): Connected services — pill
// status Discord (Tidak aktif = aksen, Aktif = hijau semantik) dan logo
// brand yang tidak diwarnai ulang.

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:watch_app/core/anilist/anilist_service.dart';
import 'package:watch_app/core/di/injector.dart';
import 'package:watch_app/core/discord/discord_rpc.dart';
import 'package:watch_app/core/theme/app_colors.dart';
import 'package:watch_app/core/tracker/mal_service.dart';
import 'package:watch_app/core/tracker/simkl_service.dart';
import 'package:watch_app/features/settings/connected_services_screen.dart';
import 'package:watch_app/features/settings/discord_settings_screen.dart';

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

/// DiscordRpc with controllable login/enabled state; the real class reads
/// its token from prefs, which this test must not touch.
class _Discord extends DiscordRpc {
  _Discord() : super(Dio());
  bool connected = false;
  bool active = false;

  @override
  bool get loggedIn => connected;
  @override
  bool get enabled => active;
}

Finder _statusPill(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byWidgetPredicate(
    (w) =>
        w is Container &&
        w.decoration is BoxDecoration &&
        (w.decoration as BoxDecoration).borderRadius ==
            BorderRadius.circular(999),
  ),
);

void main() {
  late _Discord rpc;
  late Directory hiveDir;

  setUp(() async {
    // DiscordSettingsScreen reads presence prefs straight from the
    // 'discord' Hive box while building (_preview → _rpc.nameSrc /
    // detailsSrc / stateSrc / presenceStatus, account row → username /
    // displayName / avatarUrl). Without the box open, Hive.box throws
    // "Box not found. Did you forget to call Hive.openBox()?". The box is
    // empty, so every getter falls back to its defaultValue.
    hiveDir = await Directory.systemTemp.createTemp('connected_services');
    Hive.init(hiveDir.path);
    await Hive.openBox(DiscordRpc.boxName);

    await sl.reset();
    sl.registerSingleton<AniListService>(_StubAniList());
    sl.registerSingleton<MalService>(_StubMal());
    sl.registerSingleton<SimklService>(_StubSimkl());
    rpc = _Discord();
    sl.registerSingleton<DiscordRpc>(rpc);
  });

  tearDown(() async {
    await sl.reset();
    // Build only reads the box here, so no pending write can hang close()
    // the way home_rows_screen_test documents.
    await Hive.close();
    try {
      await hiveDir.delete(recursive: true);
    } catch (_) {}
  });

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: ConnectedServicesScreen(isTv: false)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('tracker rows show Not connected; Discord shows an Off pill',
      (tester) async {
    await pumpScreen(tester);

    expect(find.text('Connected services'), findsOneWidget);
    expect(find.text('WATCH TRACKING'), findsOneWidget);
    for (final name in ['AniList', 'MyAnimeList', 'Simkl']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('Not connected'), findsNWidgets(3));
    expect(find.text('ACTIVITY SHARING'), findsOneWidget);
    expect(find.text('Discord'), findsOneWidget);
    expect(
      find.text('Show what you’re watching on Discord'),
      findsOneWidget,
    );
    expect(find.text('Off'), findsOneWidget);
    // Inactive pill: accent tint background, accent label.
    expect(_statusPill('Off'), findsOneWidget);
    final pill = tester.widget<Container>(_statusPill('Off'));
    expect(
      (pill.decoration as BoxDecoration).color,
      AppColors.accentSoft,
    );
    final label = tester.widget<Text>(find.text('Off'));
    expect(label.style?.color, AppColors.accent);
  });

  testWidgets('Discord pill turns green once logged in and enabled',
      (tester) async {
    rpc.connected = true;
    rpc.active = true;
    await pumpScreen(tester);

    expect(find.text('On'), findsOneWidget);
    expect(_statusPill('On'), findsOneWidget);
    final pill = tester.widget<Container>(_statusPill('On'));
    expect(
      (pill.decoration as BoxDecoration).color,
      AppColors.successSoft,
    );
    final label = tester.widget<Text>(find.text('On'));
    expect(label.style?.color, AppColors.success);
  });

  testWidgets('Discord brand tile keeps its blurple background',
      (tester) async {
    await pumpScreen(tester);

    final tile = find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).color == const Color(0xFF5865F2),
    );
    expect(tile, findsOneWidget);
  });

  testWidgets('tapping Discord opens its settings screen', (tester) async {
    await pumpScreen(tester);

    await tester.tap(find.text('Discord'));
    await tester.pumpAndSettle();
    expect(find.byType(DiscordSettingsScreen), findsOneWidget);
  });
}
