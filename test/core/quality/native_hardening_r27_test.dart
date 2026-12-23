import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/auth/auth_guard.dart';

/// R27 native hardening gate.
///
/// Pins three surfaces that must not silently widen:
/// 1. runtime permissions declared in the Android manifest, each
///    with its just-in-time request site and denied path;
/// 2. exported components (app manifest; plugin components that
///    merge in are pinned where the app overrides them);
/// 3. the Dart<->native channel-name contract, plus the two
///    unrestricted-JS WebViews and their navigation allowlists:
///    Turnstile (Cloudflare challenge origin only) and the film
///    embed player (RB2: embed player pages need JS to play; only
///    http(s) non-blacklisted hosts may navigate, pinned below and
///    unit-tested in film_player_wiring_p0_rb2_test.dart).
String read(String path) => File(path).readAsStringSync();

Iterable<File> dartFiles() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'));

Set<String> dartChannels() {
  final names = <String>{};
  final literal = RegExp(r"(?:MethodChannel|EventChannel)\(\s*'([^']+)'");
  final companion = RegExp(r"super\('([^']+)'\)");
  final tvConst = RegExp(r"kTvChannelName = '([^']+)'");
  for (final f in dartFiles()) {
    final t = f.readAsStringSync();
    for (final m in literal.allMatches(t)) {
      names.add(m.group(1)!);
    }
    if (f.path.endsWith('apple_companion.dart')) {
      for (final m in companion.allMatches(t)) {
        names.add(m.group(1)!);
      }
    }
    for (final m in tvConst.allMatches(t)) {
      names.add(m.group(1)!);
    }
  }
  return names.map(_normalize).toSet();
}

Set<String> nativeChannels() {
  final names = <String>{};
  final literal = RegExp(
    r'(?:MethodChannel|EventChannel|FlutterMethodChannel|'
    r'FlutterEventChannel)\([^)]*?"([^"]+)"',
    dotAll: true,
  );
  final constName = RegExp(r'(?:CHANNEL|channelName)\s*=\s*"([^"]+)"');
  for (final root in [
    'android/app/src/main/kotlin',
    'android/app/src/main/java',
    'ios',
    'apple',
    'tvos',
  ]) {
    final dir = Directory(root);
    if (!dir.existsSync()) continue;
    for (final f in dir.listSync(recursive: true).whereType<File>()) {
      if (!RegExp(r'\.(kt|java|swift|m|mm)$').hasMatch(f.path)) continue;
      final t = f.readAsStringSync();
      for (final m in literal.allMatches(t)) {
        names.add(m.group(1)!);
      }
      for (final m in constName.allMatches(t)) {
        if (m.group(1)!.contains('/')) names.add(m.group(1)!);
      }
    }
  }
  return names.map(_normalize).toSet();
}

/// Per-view channels interpolate the view id on both sides with
/// different variable names; fold them to one contract entry.
String _normalize(String name) => name
    .replaceAll(r'$viewId', '<id>')
    .replaceAll(r'$id', '<id>');

void main() {
  final manifest = read('android/app/src/main/AndroidManifest.xml');

  group('runtime permissions: declared set is exact and capped', () {
    test('permission list matches the audited set', () {
      final declared = RegExp(r'uses-permission android:name="([^"]+)"')
          .allMatches(manifest)
          .map((m) => m.group(1)!.split('.').last)
          .toSet();
      expect(declared, {
        'INTERNET',
        'CHANGE_WIFI_MULTICAST_STATE',
        'CHANGE_WIFI_STATE',
        'FOREGROUND_SERVICE_CONNECTED_DEVICE',
        'ACCESS_NETWORK_STATE',
        'BLUETOOTH',
        'BLUETOOTH_ADMIN',
        'BLUETOOTH_CONNECT',
        'BLUETOOTH_ADVERTISE',
        'BLUETOOTH_SCAN',
        'ACCESS_FINE_LOCATION',
        'RECORD_AUDIO',
        'CAMERA',
        'POST_NOTIFICATIONS',
        'REQUEST_INSTALL_PACKAGES',
        'FOREGROUND_SERVICE',
        'FOREGROUND_SERVICE_MEDIA_PLAYBACK',
        'WAKE_LOCK',
        'FOREGROUND_SERVICE_DATA_SYNC',
        'WRITE_EXTERNAL_STORAGE',
      });
    });

    test('legacy permissions stay SDK-capped, scan never for location', () {
      expect(
        manifest,
        contains(
          'ACCESS_FINE_LOCATION" android:maxSdkVersion="30"',
        ),
      );
      expect(
        manifest,
        contains('WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="28"'),
      );
      expect(manifest, contains('BLUETOOTH" android:maxSdkVersion="30"'));
      expect(
        manifest,
        contains('BLUETOOTH_ADMIN" android:maxSdkVersion="30"'),
      );
      expect(manifest, contains('usesPermissionFlags="neverForLocation"'));
      // No broad storage / background location / SMS-class grants.
      for (final banned in [
        'READ_EXTERNAL_STORAGE',
        'MANAGE_EXTERNAL_STORAGE',
        'ACCESS_BACKGROUND_LOCATION',
        'ACCESS_COARSE_LOCATION',
        'READ_MEDIA',
        'SYSTEM_ALERT_WINDOW',
      ]) {
        expect(manifest, isNot(contains(banned)), reason: banned);
      }
    });

    test('each dangerous permission has a just-in-time request site', () {
      // Microphone: phone + TV voice search, denied path present.
      final phoneVoice = read('lib/core/ui/phone_voice_search_sheet.dart');
      expect(phoneVoice, contains('Permission.microphone.request()'));
      expect(phoneVoice, contains('voice_permission'));
      final tvVoice = read('lib/features/home/search_screen_tv.dart');
      expect(tvVoice, contains('Permission.microphone.request()'));
      expect(tvVoice, contains('microphoneDenied'));
      // Install packages: only when handing the APK to the installer.
      final update = read('lib/core/network/update_service.dart');
      expect(update, contains('Permission.requestInstallPackages.request()'));
      expect(update, contains('if (!status.isGranted) return ApkInstallOutcome.permissionDenied;'));
      // Notifications: best-effort at download start, denial continues.
      final downloads = read('lib/core/download/download_manager.dart');
      expect(downloads, contains('Permission.notification.request()'));
      // Storage (gallery screenshot): request only after a denied
      // first attempt, explicit stop when still denied.
      final shot = read('lib/features/player/player_controller_failover.dart');
      expect(shot, contains('Gal.requestAccess()'));
      expect(shot, contains('if (!await Gal.requestAccess())'));
      // Camera: ZXing scanner asks itself; denial maps to a named
      // permission error with the manual address/code fallback.
      final companion =
          read('android/app/src/main/kotlin/com/hutatsu/app/RemoteCompanionBridge.kt');
      expect(companion, contains('Manifest.permission.CAMERA'));
      expect(companion, contains('Allow camera access to scan the TV QR code'));
      // Bluetooth + legacy location: connect/scan/advertise gated,
      // location only below Android 12 for discovery.
      expect(companion, contains('BLUETOOTH_CONNECT'));
      expect(companion, contains('BLUETOOTH_SCAN'));
      expect(companion, contains('BLUETOOTH_ADVERTISE'));
      expect(companion, contains('ACCESS_FINE_LOCATION'));
      expect(companion, contains('Allow Nearby devices'));
      // Receiver listener fails named, never a swallowed
      // SecurityException, when Nearby devices is not granted.
      final receiver =
          read('android/app/src/main/kotlin/com/hutatsu/app/CompanionReceiver.kt');
      expect(receiver, contains('Bluetooth permission needed'));
    });
  });

  group('exported components: exact set, each justified', () {
    test('exported=true set is launcher + aliases + Watch Next only', () {
      final exported = <String>{};
      final component = RegExp(
        r'<(activity|activity-alias|service|receiver|provider)\b[^>]*?>',
        dotAll: true,
      );
      for (final m in component.allMatches(manifest)) {
        final tag = m.group(0)!;
        if (!tag.contains('android:exported="true"')) continue;
        final name = RegExp(r'android:name="([^"]+)"').firstMatch(tag);
        exported.add(name?.group(1) ?? '?');
      }
      expect(exported, {
        '.MainActivity',
        '.MainActivityTorii',
        '.MainActivityDefault',
        '.MainActivityClassic',
        '.WatchNextInitReceiver',
      });
    });

    test('plugin background service + watchdog pinned non-exported', () {
      expect(
        manifest,
        contains(
          'id.flutter.flutter_background_service.BackgroundService',
        ),
      );
      expect(
        manifest,
        contains('id.flutter.flutter_background_service.WatchdogReceiver'),
      );
      // Both overrides must win the manifest merge.
      expect(
        'tools:replace="android:exported"'.allMatches(manifest).length,
        greaterThanOrEqualTo(2),
      );
      final bg = RegExp(
        r'BackgroundService"[^>]*?android:exported="false"',
        dotAll: true,
      );
      expect(bg.hasMatch(manifest), isTrue);
    });

    test('Watch Next receiver validates the system action', () {
      final watchNext =
          read('android/app/src/main/kotlin/com/hutatsu/app/WatchNextChannel.kt');
      expect(
        watchNext,
        contains(
          'intent?.action != "android.media.tv.action.INITIALIZE_PROGRAMS"',
        ),
      );
    });

    test('share-target input stays capped text/plain only', () {
      expect(manifest, contains('android:mimeType="text/plain"'));
      expect(manifest, isNot(contains('action.SEND_MULTIPLE')));
      final main =
          read('android/app/src/main/kotlin/com/hutatsu/app/MainActivity.kt');
      expect(main, contains('value.length > 2049'));
      expect(main, contains('hasExtra(Intent.EXTRA_STREAM)'));
    });
  });

  group('channel contract Dart<->native', () {
    test('names match except the documented hutatsu/tv contract', () {
      final dart = dartChannels();
      final native = nativeChannels();
      // hutatsu/tv is a published contract with no native handler
      // yet; its Dart client fails closed (see tv_native_contract).
      expect(dart.difference(native), {'hutatsu/tv'});
      // No native handler without a Dart caller (dead surface).
      expect(native.difference(dart), isEmpty);
      expect(dart.length, greaterThanOrEqualTo(45));
    });

    test('dead legacy channel is gone from both sides', () {
      for (final f in dartFiles()) {
        expect(
          f.readAsStringSync(),
          isNot(contains('legacy_app')),
          reason: f.path,
        );
      }
      final player = read(
        'android/app/src/main/kotlin/com/hutatsu/app/MainChannelsPlayer.kt',
      );
      expect(player, isNot(contains('legacy_app')));
    });
  });

  group('WebView navigation allowlists (Turnstile + film embed)', () {
    test('only blank + Cloudflare challenge origin over HTTPS', () {
      expect(turnstileNavigationAllowed('about:blank'), isTrue);
      expect(
        turnstileNavigationAllowed(
          'https://challenges.cloudflare.com/cdn-cgi/challenge-platform/x',
        ),
        isTrue,
      );
      expect(
        turnstileNavigationAllowed('https://challenges.cloudflare.com:443/'),
        isTrue,
      );
    });

    test('everything else is refused before the bridge', () {
      for (final url in [
        'data:text/html,<script>1</script>',
        'http://challenges.cloudflare.com/',
        'https://evil.example/',
        'https://challenges.cloudflare.com.evil.example/',
        'https://challenges.cloudflare.com@evil.example/',
        'https://challenges.cloudflare.com:8443/',
        'about:config',
        'file:///etc/passwd',
        'intent://x#Intent;scheme=hutatsu;end',
        'not a url',
        '',
      ]) {
        expect(turnstileNavigationAllowed(url), isFalse, reason: url);
      }
    });

    test('widget uses the allowlist, JS stays named exceptions only', () {
      final widget = read('lib/features/auth/turnstile_widget.dart');
      expect(widget, contains('turnstileNavigationAllowed(request.url)'));
      // Pengecualian kedua bernama (AY13 siklus41): embed player film
      // e78555ce wajib NavigationDelegate + allowlist navigasi sendiri;
      // permukaan unrestricted lain tetap merah. Peta persis juga
      // digate extension_permission_surface_gate_test.dart.
      final embed = read('lib/features/sources/film_embed_player_screen.dart');
      expect(embed, contains('setNavigationDelegate'));
      expect(embed, contains('filmEmbedNavigationAllowed(request.url)'));
      final unrestricted = dartFiles()
          .where(
            (f) => f.readAsStringSync().contains('JavaScriptMode.unrestricted'),
          )
          .map((f) => f.path)
          .toList()
        ..sort();
      expect(unrestricted, [
        'lib/features/auth/turnstile_widget.dart',
        'lib/features/sources/film_embed_player_screen.dart',
      ]);
    });
  });
}
