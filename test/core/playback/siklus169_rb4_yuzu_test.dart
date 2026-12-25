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

  test('mistyped getPlayers rows drop alone, valid rows keep exact', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return <Object?>[
        {'package': 'org.videolan.vlc', 'label': 'VLC', 'known': '1'},
        'junk',
        42,
        {'package': 123, 'label': 'Numeric package', 'known': '1'},
        {'label': 'No package', 'known': '1'},
        {'package': '', 'label': 'Empty package', 'known': '1'},
        {'package': 'com.mxtech.videoplayer.ad', 'label': 123, 'known': '0'},
        {'package': 'org.xbmc.kodi'},
      ];
    });

    final installed =
        await ExternalPlayer(platform: const PlatformInfo.android())
            .installed();

    expect(installed, [
      (package: 'org.videolan.vlc', label: 'VLC', known: true),
      (
        package: 'com.mxtech.videoplayer.ad',
        label: 'com.mxtech.videoplayer.ad',
        known: false,
      ),
      (package: 'org.xbmc.kodi', label: 'org.xbmc.kodi', known: true),
    ]);
  });

  test('all-mistyped getPlayers rows stay empty, never null strings', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return <Object?>[
        {'label': 'No package'},
        {'package': null, 'label': null},
        null,
      ];
    });

    final installed =
        await ExternalPlayer(platform: const PlatformInfo.android())
            .installed();

    expect(installed, isEmpty);
  });
}
