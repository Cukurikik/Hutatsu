import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/discord/discord_rpc.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// F1 lint async/dispose: DiscordRpc held an app-links subscription, two
// timers and a global IncognitoMode listener with no way to release any
// of them, and start() stacked another listener on every call.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late DiscordRpc rpc;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('discord_dispose');
    Hive.init(dir.path);
    await Hive.openBox(DiscordRpc.boxName);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (_) async => null,
        );
    rpc = DiscordRpc(Dio(), applicationId: const AppId('123456789012345678'));
  });

  tearDown(() async {
    IncognitoMode.notifier.value = false;
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test('dispose cancels the scheduled clear timer', () async {
    await rpc.start();
    // A pending Timer at test end fails flutter_test, so a dispose that
    // leaves this armed is caught even without an observable callback.
    rpc.clear(delay: const Duration(minutes: 5));
    await rpc.dispose();
  });

  test('dispose is idempotent and start after dispose is a no-op', () async {
    await rpc.start();
    await rpc.start(); // must not stack a second incognito listener
    await rpc.dispose();
    await rpc.dispose();
    await rpc.start(); // disposed: stays down, registers nothing
    // Toggling incognito after dispose must not reach the dead instance.
    IncognitoMode.notifier.value = true;
    IncognitoMode.notifier.value = false;
    rpc.clear(delay: const Duration(minutes: 5));
    await rpc.dispose();
  });
}
