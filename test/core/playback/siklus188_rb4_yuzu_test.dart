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

  Future<String?> proxyReturning(Object? value) {
    messenger.setMockMethodCallHandler(channel, (call) async => value);
    return ExternalPlayer(platform: const PlatformInfo.android())
        .proxyStreamUrl(WebUrl('https://example.invalid/stream.m3u8'), const {});
  }

  test('C1 control in proxy answer fails closed to null fallback', () async {
    for (final bad in [
      'http://127.0.0.1:18080/s/a\u0080b',
      'http://127.0.0.1:18080/s/a\u009Fb',
      'http://127.0.0.1:18080/s/abc?x=\u0085',
      'http://127.0.0.1\u009C:18080/s/abc',
    ]) {
      expect(await proxyReturning(bad), isNull, reason: 'proxy=$bad');
    }
  });

  test('valid http proxy URL kept exact', () async {
    expect(
      await proxyReturning('http://127.0.0.1:18080/s/abc.m3u8'),
      'http://127.0.0.1:18080/s/abc.m3u8',
    );
    expect(
      await proxyReturning('  http://192.168.1.20:18080/s/abc  '),
      'http://192.168.1.20:18080/s/abc',
    );
  });
}
