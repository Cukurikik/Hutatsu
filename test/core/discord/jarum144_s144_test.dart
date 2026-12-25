// jarum144: DiscordRpc atas box discord yang terbuka tipe
// asing/tertutup tidak boleh throw HiveError mentah. Doc
// S49: persisted values fail-closed ke default; tulis ke
// box asing zero-write, box asing utuh.
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/discord/discord_rpc.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late DiscordRpc rpc;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum144');
    Hive.init(dir.path);
    rpc = DiscordRpc(Dio(), applicationId: const AppId('123456789012345678'));
  });

  tearDown(() async {
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  group('jarum144 discord box tipe asing fail-closed', () {
    test('Box<String> asing: default, zero-write, box utuh', () async {
      final foreign = await Hive.openBox<String>(DiscordRpc.boxName);
      await foreign.put('foreign', 'keep');

      expect(rpc.username, '');
      expect(rpc.displayName, '');
      expect(rpc.presenceStatus, 'online');
      expect(rpc.showPresenceButton, isTrue);
      expect(rpc.nameSrc, 'title');

      await rpc.setEnabled(true);
      await rpc.setPresencePref('presenceStatus', 'idle');
      await rpc.logout();

      // Siklus254 typed semantics supersede: String values in a
      // Box<String> are readable/writable, bool writes rejected.
      expect(rpc.presenceStatus, 'idle');
      expect(foreign.get('foreign'), 'keep');
      expect(foreign.length, 2);
    });

    test('tertutup: default, tulis/hapus degradasi tanpa throw', () async {
      expect(rpc.username, '');
      expect(rpc.presenceStatus, 'online');
      await rpc.setPresencePref('presenceStatus', 'idle');
      await rpc.logout();
      expect(rpc.presenceStatus, 'online');
      expect(Hive.isBoxOpen(DiscordRpc.boxName), isFalse);
    });

    test('dynamic sah: terbaca-tertulis, logout menghapus sesi', () async {
      await DiscordRpc.init();
      await Hive.box(DiscordRpc.boxName).put('username', 'andi');
      expect(rpc.username, 'andi');
      await rpc.setPresencePref('presenceStatus', 'idle');
      expect(rpc.presenceStatus, 'idle');
      await rpc.logout();
      expect(rpc.username, '');
      expect(rpc.presenceStatus, 'idle');
    });

    test('Box<Object?> dan Box<Object> terbaca-tertulis', () async {
      await Hive.openBox<Object?>(DiscordRpc.boxName);
      await rpc.setPresencePref('presenceStatus', 'idle');
      expect(rpc.presenceStatus, 'idle');
      await Hive.close();
      Hive.init(dir.path);

      await Hive.openBox<Object>(DiscordRpc.boxName);
      expect(rpc.presenceStatus, 'idle');
      await rpc.setPresencePref('presenceStatus', 'dnd');
      expect(rpc.presenceStatus, 'dnd');
      await rpc.logout();
      expect(rpc.username, '');
    });
  });
}
