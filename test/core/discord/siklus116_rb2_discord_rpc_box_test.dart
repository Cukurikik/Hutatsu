import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/discord/discord_rpc.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus116 RB2 lime: a closed or foreign-typed open discord
// box must not crash DiscordRpc. Getters fail closed to
// defaults, setters are inert with zero writes to a foreign
// box, junk values decode to defaults, and valid values
// round-trip exactly.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late DiscordRpc rpc;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('discord116');
    Hive.init(tmp.path);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (_) async => null,
        );
    rpc = DiscordRpc(Dio(), applicationId: const AppId('123456789012345678'));
  });

  tearDown(() async {
    await rpc.dispose();
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  void expectDefaults() {
    expect(rpc.username, '');
    expect(rpc.displayName, '');
    expect(rpc.avatarUrl, '');
    expect(rpc.nameSrc, 'title');
    expect(rpc.detailsSrc, 'episode');
    expect(rpc.stateSrc, 'app');
    expect(rpc.presenceStatus, 'online');
    expect(rpc.largeImageSrc, 'poster');
    expect(rpc.smallImageSrc, 'logo');
    expect(rpc.showPresenceButton, isTrue);
    expect(rpc.presenceButtonLabel, '');
    expect(rpc.showWhenPaused, isTrue);
    expect(rpc.browsingShowsTitle, isTrue);
    expect(rpc.enabled, isFalse);
    expect(rpc.loggedIn, isFalse);
  }

  Future<void> exerciseSetters() async {
    await rpc.setEnabled(true);
    await rpc.setPresencePref('nameSrc', 'series');
    await rpc.setPresencePref('showPaused', false);
    await rpc.logout();
  }

  test('closed box: defaults, setters inert, start inert', () async {
    expectDefaults();
    await rpc.start();
    expectDefaults();
    await exerciseSetters();
    expect(Hive.isBoxOpen(DiscordRpc.boxName), isFalse);
    expect(await rpc.getValidAccessToken(), isNull);
  });

  test('foreign-typed box: defaults, inert setters, box untouched',
      () async {
    final foreign = await Hive.openBox<int>(DiscordRpc.boxName);
    await foreign.put('keep', 7);
    expectDefaults();
    await rpc.start();
    expectDefaults();
    await exerciseSetters();
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(await rpc.getValidAccessToken(), isNull);
  });

  test('junk values in valid box decode to defaults', () async {
    final box = await Hive.openBox(DiscordRpc.boxName);
    await box.put('username', 42);
    await box.put('displayName', true);
    await box.put('avatarUrl', 3.5);
    await box.put('enabled', 'yes');
    await box.put('accessToken', 123);
    await box.put('expiresAt', 'soon');
    await box.put('nameSrc', 1);
    await box.put('detailsSrc', false);
    await box.put('stateSrc', 2);
    await box.put('presenceStatus', 9);
    await box.put('largeImage', true);
    await box.put('smallImage', 4);
    await box.put('showButton', 'on');
    await box.put('buttonLabel', 5);
    await box.put('showPaused', 0);
    await box.put('browsingTitle', 'x');
    await rpc.start();
    expectDefaults();
    expect(await rpc.getValidAccessToken(), isNull);
  });

  test('valid box round-trips exactly', () async {
    final box = await Hive.openBox(DiscordRpc.boxName);
    await box.put('username', 'andi');
    await box.put('displayName', 'Andi');
    await box.put('avatarUrl', 'https://example.invalid/a.png');
    await rpc.setPresencePref('nameSrc', 'series');
    await rpc.setPresencePref('presenceStatus', 'idle');
    await rpc.setPresencePref('showPaused', false);
    expect(rpc.username, 'andi');
    expect(rpc.displayName, 'Andi');
    expect(rpc.avatarUrl, 'https://example.invalid/a.png');
    expect(rpc.nameSrc, 'series');
    expect(rpc.presenceStatus, 'idle');
    expect(rpc.showWhenPaused, isFalse);
    await rpc.logout();
    expect(rpc.username, '');
    expect(box.get('username'), isNull);
  });
}
