import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/discord/discord_rpc.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('discord_rpc208');
    Hive.init(dir.path);
    IncognitoMode.notifier.value = false;
  });
  tearDown(() async {
    IncognitoMode.notifier.value = false;
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  DiscordRpc rpc() =>
      DiscordRpc(Dio(), applicationId: const AppId('123456789012345678'));

  test('foreign typed box reads defaults and writes are zero-write',
      () async {
    final foreign = await Hive.openBox<String>(DiscordRpc.boxName);
    await foreign.put('username', 'asing');
    final r = rpc();
    expect(r.username, 'asing'); // typed Box<String> terbaca (siklus254)
    expect(r.nameSrc, 'title');
    expect(r.presenceStatus, 'online');
    expect(r.showWhenPaused, isTrue);
    await r.setPresencePref('nameSrc', 'episode');
    await r.setEnabled(true);
    expect(foreign.get('username'), 'asing');
    expect(foreign.containsKey('nameSrc'), isTrue); // String ke Box<String> sah (siklus254)
    expect(foreign.containsKey('enabled'), isFalse);
    await r.dispose();
  });

  test('Object? and Object boxes stay readable and writable', () async {
    final nullable = await Hive.openBox<Object?>(DiscordRpc.boxName);
    await nullable.put('username', 'sah');
    await nullable.put('presenceStatus', 'idle');
    final r = rpc();
    expect(r.username, 'sah');
    expect(r.presenceStatus, 'idle');
    await r.setPresencePref('nameSrc', 'episode');
    expect(nullable.get('nameSrc'), 'episode');
    await nullable.close();
    final object = await Hive.openBox<Object>(DiscordRpc.boxName);
    expect(rpc().username, 'sah');
    await rpc().setPresencePref('stateSrc', 'app');
    expect(object.get('stateSrc'), 'app');
    await r.dispose();
  });

  test('mistyped values read as defaults then explicit write overwrites',
      () async {
    final box = await Hive.openBox<dynamic>(DiscordRpc.boxName);
    await box.put('username', 42);
    await box.put('showPaused', 'yes');
    await box.put('presenceStatus', 7);
    await box.put('nameSrc', true);
    final r = rpc();
    expect(r.username, '');
    expect(r.showWhenPaused, isTrue);
    expect(r.presenceStatus, 'online');
    expect(r.nameSrc, 'title');
    await r.setPresencePref('nameSrc', 'episode');
    expect(box.get('nameSrc'), 'episode');
    expect(r.nameSrc, 'episode');
    await r.dispose();
  });

  test('closed box reads defaults and writes do not throw', () async {
    final r = rpc();
    expect(r.username, '');
    expect(r.presenceStatus, 'online');
    await r.setPresencePref('nameSrc', 'episode');
    await r.setEnabled(false);
    expect(r.nameSrc, 'title');
    await r.dispose();
  });

  test('incognito gate stays intact with a lawful box', () async {
    final box = await Hive.openBox<dynamic>(DiscordRpc.boxName);
    await box.put('username', 'sah');
    IncognitoMode.notifier.value = true;
    final r = rpc();
    expect(IncognitoMode.on, isTrue);
    expect(r.username, 'sah');
    expect(r.loggedIn, isFalse);
    await r.dispose();
  });
}
