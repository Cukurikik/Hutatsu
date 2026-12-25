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

  test('default-ignorable-only label falls back to package', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return <Object?>[
        {'package': 'org.videolan.vlc', 'label': '\u3164\u180B', 'known': '1'},
        {
          'package': 'com.mxtech.videoplayer.ad',
          'label': '\u206A\uFFF9\u{E0000}',
          'known': '0'
        },
        {
          'package': 'org.example.player',
          'label': '\u{1BCA0}\u{1D173}\u{13430}',
          'known': '1'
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
      (
        package: 'org.example.player',
        label: 'org.example.player',
        known: true
      ),
      (package: 'org.example.other', label: 'Other', known: false),
    ]);
  });

  test('embedded default-ignorable in valid label kept exact', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return <Object?>[
        {
          'package': 'org.videolan.vlc',
          'label': 'VLC\u3164Player',
          'known': '1'
        },
      ];
    });
    final installed =
        await ExternalPlayer(platform: const PlatformInfo.android())
            .installed();
    expect(installed, [
      (package: 'org.videolan.vlc', label: 'VLC\u3164Player', known: true),
    ]);
  });
}
