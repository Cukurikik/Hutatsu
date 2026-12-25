// Siklus144 RB4 durian: cast argumen handler native.
// call.arguments as String? throw TypeError di handler
// channel hutatsu/notifications bila argumen native
// mistyped/legacy non-String, tap live hilang jadi
// error envelope. Harus fail-closed: hanya String
// diteruskan, non-String no-op persis payload null.

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/notification_service.dart';
import 'package:hutatsu/core/platform/platform_info.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const codec = StandardMethodCodec();

  Future<Object?> sendNative(String method, Object? arguments) async {
    final data = codec.encodeMethodCall(MethodCall(method, arguments));
    ByteData? reply;
    await TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .handlePlatformMessage(
          'hutatsu/notifications',
          data,
          (ByteData? r) => reply = r,
        );
    // decodeEnvelope throw PlatformException pada error
    // envelope; sukses mengembalikan nilai handler.
    return codec.decodeEnvelope(reply!);
  }

  Future<void> wire() async {
    final svc = NotificationService.withPlatform(
      const PlatformInfo.android(),
      initializer: () async {},
    );
    await svc.handleLaunch();
  }

  group('siklus144 handler native fail-closed', () {
    test('argumen int tidak throw, no-op', () async {
      await wire();
      await expectLater(sendNative('openShow', 42), completes);
    });

    test('argumen map tidak throw, no-op', () async {
      await wire();
      await expectLater(
        sendNative('openShow', {'payload': 'src|url'}),
        completes,
      );
    });

    test('argumen list tidak throw, no-op', () async {
      await wire();
      await expectLater(sendNative('openShow', ['src|url']), completes);
    });

    test('payload string tanpa pemisah tetap no-op sah', () async {
      await wire();
      await expectLater(sendNative('openShow', 'tanpa-pemisah'), completes);
    });

    test('payload null dan metode lain tetap no-op', () async {
      await wire();
      await expectLater(sendNative('openShow', null), completes);
      await expectLater(sendNative('metodeLain', 42), completes);
    });
  });
}
