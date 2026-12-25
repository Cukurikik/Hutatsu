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

  test('non-String result keys keep launched/played/position', () async {
    final r = await launchWith(<Object?, Object?>{
      1: 'foreign',
      'launched': true,
      'played': true,
      'positionMs': 4242,
    });
    expect(r, (launched: true, played: true, positionMs: 4242));
  });

  test('plain String-keyed result is kept exact', () async {
    expect(
      await launchWith(<String, Object?>{
        'launched': true,
        'played': false,
        'positionMs': 98765,
      }),
      (launched: true, played: false, positionMs: 98765),
    );
    expect(
      await launchWith(<Object?, Object?>{2: true}),
      (launched: false, played: false, positionMs: 0),
    );
  });
}
