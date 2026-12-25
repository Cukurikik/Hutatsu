import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/playback/external_player.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('hutatsu/external_player');

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('impossible-charset package rows drop alone, valid kept', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return <Object?>[
        {'package': 'org..vlc', 'label': 'Ghost1', 'known': '1'},
        {'package': 'org/vlc', 'label': 'Ghost2', 'known': '1'},
        {'package': '.org.vlc', 'label': 'Ghost3', 'known': '1'},
        {'package': 'org.vlc.', 'label': 'Ghost4', 'known': '1'},
        {'package': '9org.vlc', 'label': 'Ghost5', 'known': '1'},
        {'package': 'org.video-lan', 'label': 'Ghost6', 'known': '1'},
        {'package': 'org.videolan.vlc', 'label': 'VLC', 'known': '1'},
        {'package': 'com.mxtech.videoplayer.ad', 'label': 'MX', 'known': '0'},
      ];
    });
    final installed =
        await ExternalPlayer(platform: const PlatformInfo.android())
            .installed();
    expect(installed, [
      (package: 'org.videolan.vlc', label: 'VLC', known: true),
      (package: 'com.mxtech.videoplayer.ad', label: 'MX', known: false),
    ]);
  });

  test('impossible-charset launch package becomes chooser, valid exact',
      () async {
    final seen = <Object?>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      seen.add((call.arguments as Map)['package']);
      return <String, Object?>{'launched': true, 'played': false};
    });
    final player = ExternalPlayer(platform: const PlatformInfo.android());
    await player.launch(
      url: WebUrl('https://example.com/a.mp4'),
      package: 'org..vlc',
    );
    await player.launch(
      url: WebUrl('https://example.com/a.mp4'),
      package: ' org.videolan.vlc ',
    );
    expect(seen, ['', 'org.videolan.vlc']);
  });
}
