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
    Object? positionMs,
  ) {
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => <String, Object?>{
        'launched': true,
        'played': true,
        'positionMs': positionMs,
      },
    );
    return ExternalPlayer(platform: const PlatformInfo.android()).launch(
      url: WebUrl('https://example.com/video.mp4'),
      package: 'org.videolan.vlc',
    );
  }

  test('non-finite or negative positionMs keeps launch, unknown', () async {
    for (final bad in [double.infinity, double.nan, -1, -4242.5]) {
      expect(
        await launchWith(bad),
        (launched: true, played: true, positionMs: 0),
        reason: 'positionMs=$bad',
      );
    }
  });

  test('finite positionMs kept exact, huge finite capped', () async {
    expect(
      await launchWith(4242),
      (launched: true, played: true, positionMs: 4242),
    );
    expect(
      await launchWith(0),
      (launched: true, played: true, positionMs: 0),
    );
    expect(
      await launchWith(1e30),
      (launched: true, played: true, positionMs: 1 << 62),
    );
  });
}
