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

  test('non-URL proxy answer fails closed to null fallback', () async {
    for (final bad in [
      'garbage',
      'file:///tmp/stream.mp4',
      'ftp://127.0.0.1/stream.mp4',
      'http:///proxy/abc',
      'http://127.0.0.1:18080/proxy/a b',
      '//127.0.0.1:18080/proxy/abc',
    ]) {
      expect(await proxyReturning(bad), isNull, reason: 'proxy=$bad');
    }
  });

  test('valid http proxy URL kept exact, padded URL trimmed', () async {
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
