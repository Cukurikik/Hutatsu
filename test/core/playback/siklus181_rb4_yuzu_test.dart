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

  test('internal-whitespace package rows drop alone, valid kept', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return <Object?>[
        {'package': 'org.video lan.vlc', 'label': 'Ghost VLC', 'known': '1'},
        {'package': 'org.videolan\t.vlc', 'label': 'Tab VLC', 'known': '1'},
        {'package': 'org.videolan\u0001.vlc', 'label': 'Ctrl VLC', 'known': '1'},
        {'package': 'org.videolan.vlc', 'label': 'VLC', 'known': '1'},
        {
          'package': '  com.mxtech.videoplayer.ad  ',
          'label': '  MX Player  ',
          'known': '0',
        },
      ];
    });

    final installed =
        await ExternalPlayer(platform: const PlatformInfo.android())
            .installed();

    expect(installed, [
      (package: 'org.videolan.vlc', label: 'VLC', known: true),
      (
        package: 'com.mxtech.videoplayer.ad',
        label: 'MX Player',
        known: false,
      ),
    ]);
  });

  test('valid duplicate and label fallback rows keep exact', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return <Object?>[
        {'package': 'org.xbmc.kodi', 'label': 'Kodi', 'known': '1'},
        {'package': ' org.xbmc.kodi ', 'label': 'Kodi Again', 'known': '0'},
        {'package': 'com.mxtech.videoplayer.ad', 'label': 123, 'known': '0'},
      ];
    });

    final installed =
        await ExternalPlayer(platform: const PlatformInfo.android())
            .installed();

    expect(installed, [
      (package: 'org.xbmc.kodi', label: 'Kodi', known: true),
      (
        package: 'com.mxtech.videoplayer.ad',
        label: 'com.mxtech.videoplayer.ad',
        known: false,
      ),
    ]);
  });
}
