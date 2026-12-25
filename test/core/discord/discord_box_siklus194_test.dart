import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/discord/discord_rpc.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  DiscordRpc rpc() =>
      DiscordRpc(Dio(), applicationId: const AppId('123456789012345678'));

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('discord194');
    Hive.init(dir.path);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (_) async => null,
        );
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed discord box fails closed zero-write', () async {
    final foreign = await Hive.openBox<int>(DiscordRpc.boxName);
    await foreign.put('other', 7);
    await DiscordRpc.init();
    final r = rpc();
    expect(r.username, '');
    expect(r.nameSrc, 'title');
    expect(r.showWhenPaused, isTrue);
    expect(r.presenceStatus, 'online');
    await r.setEnabled(true);
    await r.setPresencePref('nameSrc', 'episode');
    expect(foreign.length, 1);
    expect(foreign.get('other'), 7);
    await r.dispose();
  });

  test('mistyped discord values default then overwritten', () async {
    final box = await Hive.openBox<dynamic>(DiscordRpc.boxName);
    await box.put('username', 42);
    await box.put('enabled', 'yes');
    await box.put('accessToken', 42);
    await box.put('nameSrc', 42);
    await box.put('showPaused', 'x');
    await box.put('presenceStatus', 42);
    final r = rpc();
    expect(r.username, '');
    expect(r.nameSrc, 'title');
    expect(r.showWhenPaused, isTrue);
    expect(r.presenceStatus, 'online');
    await r.start();
    expect(r.enabled, isFalse);
    expect(r.loggedIn, isFalse);
    await r.setPresencePref('nameSrc', 'episode');
    expect(box.get('nameSrc'), 'episode');
    await r.setEnabled(true);
    expect(box.get('enabled'), isTrue);
    await r.dispose();
  });

  test('Object discord box disk read and write', () async {
    final box = await Hive.openBox<Object>(DiscordRpc.boxName);
    await box.put('username', 'disk-user');
    await box.put('nameSrc', 'episode');
    await box.put('showPaused', false);
    final r = rpc();
    expect(r.username, 'disk-user');
    expect(r.nameSrc, 'episode');
    expect(r.showWhenPaused, isFalse);
    await r.setPresencePref('nameSrc', 'title');
    expect(box.get('nameSrc'), 'title');
    await box.delete('nameSrc');
    expect(r.nameSrc, 'title');
    await r.dispose();
  });

  test('Object? discord box disk read and write', () async {
    final box = await Hive.openBox<Object?>(DiscordRpc.boxName);
    await box.put('username', 'disk-user');
    await box.put('presenceStatus', 'idle');
    final r = rpc();
    expect(r.username, 'disk-user');
    expect(r.presenceStatus, 'idle');
    await r.setPresencePref('presenceStatus', 'dnd');
    expect(box.get('presenceStatus'), 'dnd');
    await r.dispose();
  });

  test('closed discord box opens as before and persists', () async {
    await DiscordRpc.init();
    expect(Hive.isBoxOpen(DiscordRpc.boxName), isTrue);
    final r = rpc();
    await r.setPresencePref('nameSrc', 'episode');
    expect(rpc().nameSrc, 'episode');
    await r.dispose();
  });
}
