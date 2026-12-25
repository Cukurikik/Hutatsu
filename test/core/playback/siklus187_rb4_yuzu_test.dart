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

  test('C1-control-only label falls back to package, valid exact', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return <Object?>[
        {'package': 'org.videolan.vlc', 'label': '\u0080\u009B\u009F', 'known': '1'},
        {
          'package': 'com.mxtech.videoplayer.ad',
          'label': '\u0085\u009C',
          'known': '0'
        },
        {'package': 'org.example.other', 'label': 'Other', 'known': '0'},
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
      (package: 'org.example.other', label: 'Other', known: false),
    ]);
  });

  test('embedded C1 control in valid label collapses to single space',
      () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return <Object?>[
        {
          'package': 'org.videolan.vlc',
          'label': 'VLC\u0085for\u009B\u009BAndroid',
          'known': '1'
        },
      ];
    });
    final installed =
        await ExternalPlayer(platform: const PlatformInfo.android())
            .installed();
    expect(installed, [
      (package: 'org.videolan.vlc', label: 'VLC for Android', known: true),
    ]);
  });
}
