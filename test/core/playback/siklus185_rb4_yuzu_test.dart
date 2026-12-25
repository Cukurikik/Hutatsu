import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/playback/external_player.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('hutatsu/external_player');

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('invisible-only label falls back to package, valid exact', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return <Object?>[
        {'package': 'org.videolan.vlc', 'label': '\u200C\u200D', 'known': '1'},
        {
          'package': 'com.mxtech.videoplayer.ad',
          'label': '\uFE0F\u{E0067}\u2800\u115F',
          'known': '0'
        },
        {'package': 'org.example.player', 'label': 'Example', 'known': '1'},
      ];
    });
    final installed =
        await ExternalPlayer(platform: const PlatformInfo.android())
            .installed();
    expect(installed, [
      (package: 'org.videolan.vlc', label: 'org.videolan.vlc', known: true),
      (
        package: 'com.mxtech.videoplayer.ad',
        label: 'com.mxtech.videoplayer.ad',
        known: false
      ),
      (package: 'org.example.player', label: 'Example', known: true),
    ]);
  });

  test('embedded ZWJ and emoji variation selector kept exact', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return <Object?>[
        {
          'package': 'org.videolan.vlc',
          'label': 'VLC\u200DPlayer',
          'known': '1'
        },
        {
          'package': 'com.mxtech.videoplayer.ad',
          'label': 'MX \u2764\uFE0F Player',
          'known': '0'
        },
      ];
    });
    final installed =
        await ExternalPlayer(platform: const PlatformInfo.android())
            .installed();
    expect(installed, [
      (package: 'org.videolan.vlc', label: 'VLC\u200DPlayer', known: true),
      (
        package: 'com.mxtech.videoplayer.ad',
        label: 'MX \u2764\uFE0F Player',
        known: false
      ),
    ]);
  });
}
