import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/discord/discord_rpc.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Adapter implements HttpClientAdapter {
  Map<String, dynamic> account = {'id': '123', 'username': 'tester'};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final token = options.path.endsWith('/token');
    return ResponseBody.fromString(
      jsonEncode(
        token
            ? {
                'access_token': 'test-access',
                'refresh_token': 'test-refresh',
                'expires_in': 3600,
              }
            : account,
      ),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('S73 label profil kontrol/bidi/zero-width/overlong fail-closed',
      () async {
    final dir = await Directory.systemTemp.createTemp('discord_s73');
    Hive.init(dir.path);
    await Hive.openBox(DiscordRpc.boxName);
    final box = Hive.box(DiscordRpc.boxName);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    const links = MethodChannel('com.llfbandit.app_links/messages');
    const events = MethodChannel('com.llfbandit.app_links/events');
    messenger.setMockMethodCallHandler(links, (_) async => null);
    messenger.setMockMethodCallHandler(events, (_) async => null);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final adapter = _Adapter();
    final dio = Dio()..httpClientAdapter = adapter;
    final rpc = DiscordRpc(dio, applicationId: const AppId('123456789012345678'));
    try {
      messenger.setMockMethodCallHandler(launcher, (call) async {
        final uri = Uri.parse((call.arguments as Map)['url'] as String);
        final callback = Uri.parse(
          'discord-123456789012345678:/authorize/callback',
        ).replace(queryParameters: {
          'state': uri.queryParameters['state']!,
          'code': 'test-code',
        });
        messenger.handlePlatformMessage(
          events.name,
          const StandardMethodCodec().encodeSuccessEnvelope(callback.toString()),
          (_) {},
        );
        return true;
      });

      final bad = <String>[
        'evil\nadmin',
        'evil\r\nx',
        'a\u202Etxt',
        'a\u2066x\u2069',
        'a\u200Bx',
        'a\uFEFFx',
        'a\u00ADx',
        'a\u061Cx',
        'a\u0085x',
        'a\u2060x',
        'x' * 65,
      ];
      for (final label in bad) {
        // Bad username, good display: username empty, display kept.
        adapter.account = {
          'id': '123456789012345678',
          'username': label,
          'global_name': 'Good Name',
          'avatar': 'h1',
        };
        expect(await rpc.connect().timeout(const Duration(seconds: 5)),
            isTrue);
        expect(box.get('username'), '',
            reason: 'bad username label must not be stored');
        expect(box.get('displayName'), 'Good Name');
        expect(box.get('avatarUrl'),
            contains('/avatars/123456789012345678/h1.png'),
            reason: 'profile otherwise intact');
        await rpc.logout();
        // Good username, bad display: display falls back to username.
        adapter.account = {
          'id': '123456789012345678',
          'username': 'tester_1',
          'global_name': label,
          'avatar': 'h1',
        };
        expect(await rpc.connect().timeout(const Duration(seconds: 5)),
            isTrue);
        expect(box.get('username'), 'tester_1');
        expect(box.get('displayName'), 'tester_1',
            reason: 'bad display label must fall back to username');
        await rpc.logout();
      }

      // Valid unicode incl. ZWJ emoji + ZWNJ stays intact.
      adapter.account = {
        'id': '123456789012345678',
        'username': 'tester_1',
        'global_name': 'テスト 👨‍👩‍👧 a\u200Cb',
        'avatar': 'h1',
      };
      expect(await rpc.connect().timeout(const Duration(seconds: 5)), isTrue);
      expect(box.get('username'), 'tester_1');
      expect(box.get('displayName'), 'テスト 👨‍👩‍👧 a\u200Cb');
    } finally {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(launcher, null);
      messenger.setMockMethodCallHandler(links, null);
      messenger.setMockMethodCallHandler(events, null);
      dio.close();
      await Hive.close();
      await dir.delete(recursive: true);
    }
  });
}
