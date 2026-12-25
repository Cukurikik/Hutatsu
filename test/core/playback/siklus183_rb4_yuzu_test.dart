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

  test('control-only label falls back to package, valid label exact',
      () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return <Object?>[
        {'package': 'org.videolan.vlc', 'label': '\x00\x01\x7f', 'known': '1'},
        {'package': 'com.mxtech.videoplayer.ad', 'label': 'MX Player', 'known': '0'},
      ];
    });
    final installed =
        await ExternalPlayer(platform: const PlatformInfo.android())
            .installed();
    expect(installed, [
      (package: 'org.videolan.vlc', label: 'org.videolan.vlc', known: true),
      (
        package: 'com.mxtech.videoplayer.ad',
        label: 'MX Player',
        known: false
      ),
    ]);
  });

  test('newline/tab/control inside label collapse to single spaces',
      () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return <Object?>[
        {
          'package': 'org.videolan.vlc',
          'label': 'VLC\nfor\tAndroid\x07',
          'known': '1'
        },
        {'package': 'com.mxtech.videoplayer.ad', 'label': '  MX   Player  ', 'known': '0'},
      ];
    });
    final installed =
        await ExternalPlayer(platform: const PlatformInfo.android())
            .installed();
    expect(installed, [
      (package: 'org.videolan.vlc', label: 'VLC for Android', known: true),
      (
        package: 'com.mxtech.videoplayer.ad',
        label: 'MX Player',
        known: false
      ),
    ]);
  });
}
