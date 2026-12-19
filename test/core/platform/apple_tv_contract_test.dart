import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/platform/apple_tv.dart';
import 'package:hutatsu/core/platform/platform_info.dart';

/// F3 contract: `com.spyou.watch_app/device` / `isTv` is the one channel
/// Android and iOS/tvOS both answer with a bool. Everything else — no
/// handler, an error, null, a wrong-typed reply — is a fallback, never a
/// crash and never a permanently cached false on a real Apple TV.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.spyou.watch_app/device');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(resetAppleTvCacheForTest);
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    resetAppleTvCacheForTest();
  });

  Future<bool> resolve({
    String os = 'ios',
    String version = 'Version 17.0 (Build 21A329)',
  }) => resolveAppleTv(
    platform: const PlatformInfo.ios(),
    operatingSystem: os,
    operatingSystemVersion: version,
  );

  test('native true (tvOS idiom) is definitive and cached', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls++;
      expect(call.method, 'isTv');
      expect(call.arguments, isNull);
      return true;
    });
    expect(await resolve(), isTrue);
    expect(isAppleTv, isTrue);
    expect(await resolve(), isTrue);
    expect(calls, 1, reason: 'second resolve must hit the cache');
  });

  test('native false (iPhone idiom) is definitive and cached', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls++;
      return false;
    });
    // Even a tvOS-looking OS string must not override the native answer.
    expect(await resolve(os: 'tvos'), isFalse);
    expect(await resolve(), isFalse);
    expect(calls, 1);
  });

  test('missing handler falls back to the OS guess, uncached', () async {
    // No mock handler: MissingPluginException, like an older iOS build
    // with no device channel registered at all.
    expect(await resolve(), isFalse);
    // The handler appearing later (registered after boot) is still heard:
    // a false guess must not pin the process to the phone layout.
    messenger.setMockMethodCallHandler(channel, (call) async => true);
    expect(await resolve(), isTrue);
  });

  test('missing handler + tvOS OS string still detects Apple TV', () async {
    expect(
      await resolve(version: 'Version 17.0 tvOS (Build 21K365)'),
      isTrue,
    );
    expect(isAppleTv, isTrue);
  });

  test('platform error and null reply fall back without caching', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'unavailable');
    });
    expect(await resolve(), isFalse);
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    expect(await resolve(), isFalse);
    messenger.setMockMethodCallHandler(channel, (call) async => true);
    expect(await resolve(), isTrue);
  });

  test('wrong-typed reply falls back instead of crashing boot', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => 'tv');
    expect(await resolve(), isFalse);
    messenger.setMockMethodCallHandler(channel, (call) async => 1);
    expect(await resolve(), isFalse);
  });

  test('off Apple platforms the channel is never touched', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls++;
      return true;
    });
    expect(
      await resolveAppleTv(
        platform: const PlatformInfo.android(),
        operatingSystem: 'android',
        operatingSystemVersion: '14',
      ),
      isFalse,
    );
    expect(calls, 0);
  });
}
