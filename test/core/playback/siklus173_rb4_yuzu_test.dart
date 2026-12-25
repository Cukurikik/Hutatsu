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

  test('whitespace-only proxy URL fails closed to null fallback', () async {
    expect(await proxyReturning('   '), isNull);
    expect(await proxyReturning('\t\n'), isNull);
    expect(await proxyReturning(''), isNull);
    expect(await proxyReturning(null), isNull);
  });

  test('valid proxy URL kept exact, padded URL trimmed', () async {
    expect(
      await proxyReturning('http://127.0.0.1:18080/proxy/abc'),
      'http://127.0.0.1:18080/proxy/abc',
    );
    expect(
      await proxyReturning('  http://127.0.0.1:18080/proxy/abc  '),
      'http://127.0.0.1:18080/proxy/abc',
    );
  });
}
