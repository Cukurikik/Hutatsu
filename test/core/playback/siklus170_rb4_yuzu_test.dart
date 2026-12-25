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

  Future<({bool launched, bool played, int positionMs})> launchWith(
    Object? result,
  ) {
    messenger.setMockMethodCallHandler(channel, (call) async => result);
    return ExternalPlayer(platform: const PlatformInfo.android()).launch(
      url: WebUrl('https://example.com/video.mp4'),
      package: 'org.videolan.vlc',
    );
  }

  test('mistyped positionMs keeps launched/played, position unknown', () async {
    final r = await launchWith(<String, Object?>{
      'launched': true,
      'played': true,
      'positionMs': '12345',
    });
    expect(r, (launched: true, played: true, positionMs: 0));
  });

  test('numeric positionMs is kept exact, absent stays unknown', () async {
    expect(
      await launchWith(<String, Object?>{
        'launched': true,
        'played': false,
        'positionMs': 98765,
      }),
      (launched: true, played: false, positionMs: 98765),
    );
    expect(
      await launchWith(<String, Object?>{'launched': true, 'played': true}),
      (launched: true, played: true, positionMs: 0),
    );
  });
}
