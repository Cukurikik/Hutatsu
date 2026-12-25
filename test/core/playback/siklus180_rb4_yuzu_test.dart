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

  Future<Object?> launchedPackage(String package) async {
    Object? sent;
    messenger.setMockMethodCallHandler(channel, (call) async {
      sent = (call.arguments as Map)['package'];
      return <String, Object?>{'launched': true, 'played': true};
    });
    final res = await ExternalPlayer(platform: const PlatformInfo.android())
        .launch(
          url: WebUrl('https://example.com/video.mp4'),
          package: package,
        );
    expect(res.launched, isTrue);
    return sent;
  }

  test('internal-whitespace launch package is empty chooser', () async {
    expect(await launchedPackage('org.video lan.vlc'), '');
    expect(await launchedPackage('org.videolan\t.vlc'), '');
    expect(await launchedPackage('org.videolan\n.vlc'), '');
    expect(await launchedPackage('org.videolan\u0001.vlc'), '');
  });

  test('valid and padded launch package kept exact after trim', () async {
    expect(await launchedPackage('org.videolan.vlc'), 'org.videolan.vlc');
    expect(await launchedPackage('  org.videolan.vlc  '), 'org.videolan.vlc');
    expect(await launchedPackage('   '), '');
    expect(await launchedPackage(''), '');
  });
}
