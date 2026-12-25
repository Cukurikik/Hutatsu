// Siklus254: DiscordRpc box discord asing/tertutup/junk harus
// fail-closed ke default/logged-out persis, bukan throw
// HiveError/TypeError yang melumpuhkan start/presence.
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/discord/discord_rpc.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late DiscordRpc rpc;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('discord254');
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
    IncognitoMode.notifier.value = false;
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  void expectDefaults() {
    expect(rpc.username, '');
    expect(rpc.displayName, '');
    expect(rpc.avatarUrl.value, '');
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
  }

  test('box dynamic sah: round-trip profil+presence+start persis', () async {
    final box = await Hive.openBox(DiscordRpc.boxName);
    await box.put('username', 'andi');
    await box.put('displayName', 'Andi');
    await box.put('avatarUrl', 'https://cdn.example/a.png');
    await box.put('enabled', true);
    await box.put('accessToken', 'tok');
    expect(rpc.username, 'andi');
    expect(rpc.displayName, 'Andi');
    expect(rpc.avatarUrl.value, 'https://cdn.example/a.png');
    await rpc.setPresencePref('nameSrc', 'series');
    await rpc.setPresencePref('showButton', false);
    await rpc.setPresencePref('presenceStatus', 'idle');
    expect(rpc.nameSrc, 'series');
    expect(rpc.showPresenceButton, isFalse);
    expect(rpc.presenceStatus, 'idle');
    await expectLater(
      rpc.setPresencePref('presenceStatus', 'bogus'),
      throwsArgumentError,
    );
    await rpc.start();
    expect(rpc.enabled, isTrue);
    expect(rpc.loggedIn, isTrue);
    await rpc.logout();
    expect(rpc.loggedIn, isFalse);
    expect(box.containsKey('accessToken'), isFalse);
    expect(box.containsKey('username'), isFalse);
  });

  test('Box<Object?> sah: round-trip', () async {
    final box = await Hive.openBox<Object?>(DiscordRpc.boxName);
    await box.put('username', 'andi');
    await rpc.setPresencePref('buttonLabel', 'Tonton');
    expect(rpc.username, 'andi');
    expect(rpc.presenceButtonLabel, 'Tonton');
  });

  test('Box<String>: String terbaca, tulis bool ditolak utuh', () async {
    final box = await Hive.openBox<String>(DiscordRpc.boxName);
    await box.put('username', 'andi');
    expect(rpc.username, 'andi');
    expect(rpc.showPresenceButton, isTrue);
    await rpc.setPresencePref('showButton', false);
    expect(box.containsKey('showButton'), isFalse);
    expect(rpc.username, 'andi');
    await rpc.setPresencePref('nameSrc', 'series');
    expect(rpc.nameSrc, 'series');
  });

  test('Box<bool>: bool terbaca, tulis String ditolak utuh', () async {
    final box = await Hive.openBox<bool>(DiscordRpc.boxName);
    await box.put('showButton', false);
    await box.put('enabled', true);
    expect(rpc.showPresenceButton, isFalse);
    expect(rpc.username, '');
    await rpc.setPresencePref('nameSrc', 'series');
    expect(box.containsKey('nameSrc'), isFalse);
    await rpc.start();
    expect(rpc.enabled, isTrue);
    expect(rpc.loggedIn, isFalse);
  });

  test('Box<int>: getter default, tulis ditolak utuh, start logged-out',
      () async {
    final box = await Hive.openBox<int>(DiscordRpc.boxName);
    await box.put('expiresAt', 9999999999999);
    expectDefaults();
    await rpc.setPresencePref('nameSrc', 'series');
    expect(box.containsKey('nameSrc'), isFalse);
    await rpc.start();
    expect(rpc.enabled, isFalse);
    expect(rpc.loggedIn, isFalse);
  });

  test('box asing List: default + zero-write utuh', () async {
    final box = await Hive.openBox<List>(DiscordRpc.boxName);
    expectDefaults();
    await rpc.setPresencePref('nameSrc', 'series');
    await rpc.setEnabled(true);
    await rpc.start();
    expect(rpc.enabled, isFalse);
    expect(rpc.loggedIn, isFalse);
    await rpc.logout();
    expect(box.length, 0);
    expectDefaults();
  });

  test('junk salah-tipe: default + logged-out, bukan crash', () async {
    final box = await Hive.openBox(DiscordRpc.boxName);
    await box.put('username', 42);
    await box.put('displayName', true);
    await box.put('avatarUrl', 3.5);
    await box.put('enabled', 'yes');
    await box.put('accessToken', 42);
    await box.put('expiresAt', 'soon');
    await box.put('nameSrc', true);
    await box.put('presenceStatus', 42);
    await box.put('showButton', 'no');
    await box.put('showPaused', 0);
    expectDefaults();
    await rpc.start();
    expect(rpc.enabled, isFalse);
    expect(rpc.loggedIn, isFalse);
  });

  test('box tertutup: default tanpa reopen, tulis no-op', () async {
    final box = await Hive.openBox(DiscordRpc.boxName);
    await box.put('username', 'andi');
    await box.close();
    expectDefaults();
    await rpc.setPresencePref('nameSrc', 'series');
    await rpc.setEnabled(true);
    await rpc.logout();
    expect(Hive.isBoxOpen(DiscordRpc.boxName), isFalse);
    expectDefaults();
  });
}
