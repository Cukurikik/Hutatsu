// Ronde 40: PlatformInfo capability seam — getter table, system-vs-host,
// fake-driven gates at migrated sites, and the locked sweep counts.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_provider.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_source_info.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/logging/log_report_service.dart';
import 'package:hutatsu/core/notify/notification_service.dart';
import 'package:hutatsu/core/notify/push_service.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/playback/external_player.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/provider/cs_dns.dart';
import 'package:hutatsu/core/provider/js_engine.dart';
import 'package:hutatsu/core/reading/reader_image_budget.dart';
import 'package:hutatsu/core/reading/tiles/tile_decoder.dart';
import 'package:hutatsu/core/reading/volume_keys.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/update/extension_auto_updater.dart';
import 'package:hutatsu/core/widget/continue_widget_service.dart';

const _android = PlatformInfo.android();
const _ios = PlatformInfo.ios();
const _other = PlatformInfo.other();

class _CountingManager extends CloudStreamManager {
  int repoGroupsReads = 0;

  @override
  List<CsRepoGroup> get repoGroups {
    repoGroupsReads++;
    return const [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  group('getters', () {
    test('per-OS const constructors answer exactly', () {
      const table = <(PlatformInfo, bool, bool, bool)>[
        (PlatformInfo.android(), true, false, true),
        (PlatformInfo.ios(), false, true, true),
        (PlatformInfo.macos(), false, false, false),
        (PlatformInfo.windows(), false, false, false),
        (PlatformInfo.linux(), false, false, false),
        (PlatformInfo.other(), false, false, false),
      ];
      for (final (info, isAndroid, isIos, isMobile) in table) {
        expect(info.isAndroid, isAndroid, reason: '$info');
        expect(info.isIos, isIos, reason: '$info');
        expect(info.isMobile, isMobile, reason: '$info');
      }
    });

    test('value equality is by OS', () {
      expect(const PlatformInfo(PlatformOs.android), _android);
      expect(
        const PlatformInfo(PlatformOs.android).hashCode,
        _android.hashCode,
      );
      expect(_android, isNot(_ios));
      expect(_other.os, PlatformOs.other);
    });
  });

  group('system', () {
    test('matches the host process facts, exactly one OS', () {
      final system = PlatformInfo.system();
      expect(system.isAndroid, Platform.isAndroid);
      expect(system.isIos, Platform.isIOS);
      expect(system.os == PlatformOs.macos, Platform.isMacOS);
      expect(system.os == PlatformOs.windows, Platform.isWindows);
      expect(system.os == PlatformOs.linux, Platform.isLinux);
      final known = [
        Platform.isAndroid,
        Platform.isIOS,
        Platform.isMacOS,
        Platform.isWindows,
        Platform.isLinux,
      ].where((v) => v).length;
      expect(system.os == PlatformOs.other, known == 0);
    });

    test('is cached: repeated calls return the same instance', () {
      expect(identical(PlatformInfo.system(), PlatformInfo.system()), isTrue);
    });

    test('does not follow debugDefaultTargetPlatformOverride', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        // The target-platform override is a different source of truth:
        // system() keeps answering the process OS fact.
        expect(PlatformInfo.system().isAndroid, Platform.isAndroid);
        expect(PlatformInfo.system().isIos, Platform.isIOS);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });

  group('migrated gates under fakes', () {
    test('aniyomi provider returns empty off Android, calls native on it',
        () async {
      const info = AniyomiSourceInfo(
        id: EntityNumericId(1),
        name: 'Fake',
        lang: 'en',
        baseUrl: BaseUrl('https://example.com'),
        pkg: 'com.example.fake',
        nsfw: false,
      );
      var calls = 0;
      const channel = MethodChannel('hutatsu/aniyomi');
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls++;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final off = AniyomiProvider(info: info, platform: _other);
      expect(await off.getHome(), isNull);
      expect(await off.popular(), isEmpty);
      expect(await off.search('x', 1), isEmpty);
      expect(calls, 0);

      final on = AniyomiProvider(info: info, platform: _android);
      expect(await on.popular(), isEmpty);
      expect(calls, greaterThan(0));
    });

    test('cloudstream provider + plugin helpers gate on the fake', () async {
      var calls = 0;
      const channel = MethodChannel('hutatsu/cloudstream');
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls++;
        return switch (call.method) {
          'hasPluginSettings' => true,
          'getDns' => CsDns.cloudflare,
          _ => const <dynamic>[],
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      expect(await csPluginHasSettings('Fake', platform: _other), isFalse);
      expect(await CsDns.get(platform: _other), CsDns.off);
      final off = CloudStreamProvider(
        name: 'Fake',
        lang: 'en',
        types: const ['Movie'],
        platform: _other,
      );
      expect(await off.browseMainPage(const CategoryId('x'), 1), isEmpty);
      expect((await off.searchWithStatus('x')).items, isEmpty);
      expect(calls, 0);

      expect(await csPluginHasSettings('Fake', platform: _android), isTrue);
      expect(await CsDns.get(platform: _android), CsDns.cloudflare);
      final on = CloudStreamProvider(
        name: 'Fake',
        lang: 'en',
        types: const ['Movie'],
        platform: _android,
      );
      expect(await on.browseMainPage(const CategoryId('x'), 1), isEmpty);
      expect(calls, greaterThan(0));
    });

    test('extension auto-updater short-circuits DI off Android', () async {
      await sl.reset();
      addTearDown(() => sl.reset());
      final manager = _CountingManager();
      sl.registerSingleton<CloudStreamManager>(manager);

      expect(await ExtensionAutoUpdater.run(platform: _other), 0);
      // The registration operand is never reached off Android, so the
      // registered manager is untouched.
      expect(manager.repoGroupsReads, 0);

      expect(await ExtensionAutoUpdater.run(platform: _android), 0);
      expect(manager.repoGroupsReads, 1);
    });

    test('notify/push/widget singletons no-op off mobile', () async {
      final notifications = NotificationService.withPlatform(_other);
      await notifications.init();
      expect(await notifications.canShowAlerts, isFalse);
      expect(
        await NotificationService.withPlatform(_ios).canShowAlerts,
        isFalse,
      );

      // Push (F4) is gate-owned: an unsupported platform syncs
      // to unsupported and never touches the SDK.
      final push = PushService(
        gate: () => const PushGate(
          supported: false,
          firebaseReady: false,
          identityLoaded: false,
          signedInHealthy: false,
          isKids: false,
          incognito: false,
          optedOut: false,
        ),
      );
      await push.sync();
      expect(push.status.value, PushStatus.unsupported);

      await sl.reset();
      addTearDown(() => sl.reset());
      // AppMode is unregistered: the DI operand must stay unreached
      // off Android (short-circuit order preserved).
      await ContinueWidgetService.withPlatform(_other).init();
    });

    test('tile decoder availability follows the fake', () {
      expect(TileDecoder(platform: _android).available, isTrue);
      expect(TileDecoder(platform: _ios).available, isFalse);
      expect(TileDecoder(platform: _other).available, isFalse);
      expect(TileDecoder().available, Platform.isAndroid);
    });

    test('external player + volume keys gate on the fake', () async {
      var playerCalls = 0;
      const playerChannel = MethodChannel('hutatsu/external_player');
      messenger.setMockMethodCallHandler(playerChannel, (call) async {
        playerCalls++;
        return [
          {'package': 'com.example.player', 'label': 'Player', 'known': '1'},
        ];
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(playerChannel, null),
      );
      expect(await ExternalPlayer(platform: _other).installed(), isEmpty);
      expect(playerCalls, 0);
      final installed = await ExternalPlayer(platform: _android).installed();
      expect(installed.single.package, 'com.example.player');
      expect(playerCalls, 1);

      var keyCalls = 0;
      const keyChannel = MethodChannel('hutatsu/volume_keys');
      messenger.setMockMethodCallHandler(keyChannel, (call) async {
        keyCalls++;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(keyChannel, null));
      await VolumeKeys.enable((_) {}, platform: _other);
      await VolumeKeys.disable(platform: _other);
      expect(keyCalls, 0);
      await VolumeKeys.enable((_) {}, platform: _android);
      await VolumeKeys.disable(platform: _android);
      expect(keyCalls, 2);
    });

    test('reader image budget acquire is a no-op off Android', () async {
      addTearDown(ReaderImageBudget.debugReset);
      await ReaderImageBudget.acquire(platform: _other);
      ReaderImageBudget.release();
    });

    test('log device label falls through to OS strings off mobile',
        () async {
      final label = await LogReportService.deviceLabel(platform: _other);
      expect(label, contains(Platform.operatingSystem));
    });

    test('theme materialYou short-circuits before the Hive box', () {
      // On a non-Android host the getter must answer false without
      // touching the (unopened) theme box.
      if (!Platform.isAndroid) {
        expect(ThemeController.materialYou, isFalse);
      }
    });

    test('js engine override wins over the platform default both ways', () {
      addTearDown(() => JsEngine.debugRunsOffUiIsolateOverride = null);
      JsEngine.debugRunsOffUiIsolateOverride = null;
      expect(JsEngine.runsOffUiIsolate, Platform.isAndroid);
      JsEngine.debugRunsOffUiIsolateOverride = true;
      expect(JsEngine.runsOffUiIsolate, isTrue);
      JsEngine.debugRunsOffUiIsolateOverride = false;
      expect(JsEngine.runsOffUiIsolate, isFalse);
    });
  });

  group('sweep', () {
    const migrated = [
      'lib/core/aniyomi/aniyomi_provider.dart',
      'lib/core/app_icon/app_icon_service.dart',
      'lib/core/boot/app_sync_controller.dart',
      'lib/core/download/download_manager.dart',
      'lib/core/logging/log_report_service.dart',
      'lib/core/mangayomi/mangayomi_cloudflare.dart',
      'lib/core/notify/cs_notify.dart',
      'lib/core/notify/notification_service.dart',
      'lib/core/notify/push_service.dart',
      'lib/core/playback/external_player.dart',
      'lib/core/provider/cloudstream_channel.dart',
      'lib/core/provider/cloudstream_manager.dart',
      'lib/core/provider/cloudstream_source.dart',
      'lib/core/provider/cs_dns.dart',
      'lib/core/provider/js_engine.dart',
      'lib/core/reading/reader_image_budget.dart',
      'lib/core/reading/tiles/tile_decoder.dart',
      'lib/core/reading/volume_keys.dart',
      'lib/core/theme/theme_controller.dart',
      'lib/core/tv/low_end_device.dart',
      'lib/core/update/extension_auto_updater.dart',
      'lib/core/network/update_service.dart',
      'lib/core/widget/continue_widget_service.dart',
    ];

    test('migrated files read no platform static directly', () {
      final pattern = RegExp(r'Platform\.is(Android|IOS|MacOS|Windows|Linux)');
      for (final path in migrated) {
        final source = File(path).readAsStringSync();
        expect(pattern.hasMatch(source), isFalse, reason: path);
        expect(source.contains('platform_info.dart'), isTrue, reason: path);
      }
    });

    test('lexical platform-static count in lib is locked at 118', () {
      // 173 before ronde 40, minus 74 migrated code sites, plus the 5
      // reads inside platform_info.dart itself, minus 1 doc comment in
      // cloudstream_provider.dart that now names the seam instead.
      final pattern = RegExp(r'Platform\.is(Android|IOS|MacOS|Windows|Linux)');
      var total = 0;
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is File && entity.path.endsWith('.dart')) {
          total += pattern.allMatches(entity.readAsStringSync()).length;
        }
      }
      // Ronde 53: +5 platform statics in tsundoku Android-only paths.
      // Ronde 54: +5 platform statics in ireader Android-only paths.
      // Ronde 55: home boot no longer reads Platform.isAndroid
      // for the removed notify-only check, so 112.
      // Ronde 58: +2 platform statics — Hayase torrent support is
      // Android-only (manager default + hub row), so 117.
      // Ronde 59: +3 platform statics — Echo DEX is
      // Android-only (manager default + hub row + boot gate),
      // so 120.
      // W12 fix audit: -2 bacaan Platform.is* langsung hilang pada
      // merge gelombang 12 (pindah seam/dihapus, seam tetap 5 di
      // bawah), jadi 118.
      expect(total, 118);

      final seam =
          File('lib/core/platform/platform_info.dart').readAsStringSync();
      expect(pattern.allMatches(seam).length, 5);
    });

    test('target-platform sites did not gain the seam import', () {
      // These files read defaultTargetPlatform/kIsWeb (a different
      // source of truth) and have no dart:io; importing the seam
      // would close the web door and change semantics.
      const untouched = [
        'lib/core/discord/discord_rpc.dart',
        'lib/core/discord/discord_sdk_gateway.dart',
        'lib/features/companion/remote_session.dart',
        'lib/features/companion/tv_search_source_bridge.dart',
        'lib/features/detail/detail_hero.dart',
        'lib/features/player/episode_player_route.dart',
        'lib/features/tts/system_tts.dart',
      ];
      for (final path in untouched) {
        final source = File(path).readAsStringSync();
        expect(source.contains('platform_info.dart'), isFalse, reason: path);
      }
    });
  });
}
