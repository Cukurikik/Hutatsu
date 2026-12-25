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

  test('padded launch package trimmed exact before native', () async {
    expect(await launchedPackage('  org.videolan.vlc  '), 'org.videolan.vlc');
    expect(await launchedPackage('\torg.videolan.vlc\n'), 'org.videolan.vlc');
  });

  test('whitespace-only launch package is empty chooser, valid kept', () async {
    expect(await launchedPackage('   '), '');
    expect(await launchedPackage(''), '');
    expect(await launchedPackage('org.videolan.vlc'), 'org.videolan.vlc');
  });
}
