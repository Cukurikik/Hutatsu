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

  test('bidi/zero-width-only label falls back to package, valid exact',
      () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return <Object?>[
        {'package': 'org.videolan.vlc', 'label': '\u202A\u202E\u200B\uFEFF', 'known': '1'},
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

  test('embedded bidi/format controls stripped, ZWJ label kept exact',
      () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return <Object?>[
        {
          'package': 'org.videolan.vlc',
          'label': 'VLC\u202Efor\u200B Android\uFEFF',
          'known': '1'
        },
        {
          'package': 'com.mxtech.videoplayer.ad',
          'label': 'MX\u200DPlayer',
          'known': '0'
        },
      ];
    });
    final installed =
        await ExternalPlayer(platform: const PlatformInfo.android())
            .installed();
    expect(installed, [
      (package: 'org.videolan.vlc', label: 'VLCfor Android', known: true),
      (
        package: 'com.mxtech.videoplayer.ad',
        label: 'MX\u200DPlayer',
        known: false
      ),
    ]);
  });
}
