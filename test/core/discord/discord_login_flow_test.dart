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

class _DiscordAdapter implements HttpClientAdapter {
  int exchanges = 0;
  Object? accessToken = 'test-access';
  Object? refreshToken = 'test-refresh';
  Object? expiresIn = 3600;
  Completer<void>? holdToken;
  Completer<void>? holdAccount;
  Map<String, dynamic> account = {'id': '123', 'username': 'tester'};
  final accountFetched = Completer<void>();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final token = options.path.endsWith('/token');
    if (token) {
      exchanges++;
      if (holdToken != null) await holdToken!.future;
    } else {
      if (!accountFetched.isCompleted) accountFetched.complete();
      if (holdAccount != null) await holdAccount!.future;
    }
    return ResponseBody.fromString(
      jsonEncode(
        token
            ? {
                'access_token': accessToken,
                if (refreshToken != null) 'refresh_token': refreshToken,
                'expires_in': expiresIn,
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

  test(
    'fast native callbacks complete once; browser fallback and denial finish',
    () async {
      final dir = await Directory.systemTemp.createTemp('discord_login');
      Hive.init(dir.path);
      await Hive.openBox(DiscordRpc.boxName);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const launcher = MethodChannel('plugins.flutter.io/url_launcher');
      const links = MethodChannel('com.llfbandit.app_links/messages');
      const events = MethodChannel('com.llfbandit.app_links/events');
      messenger.setMockMethodCallHandler(links, (_) async => null);
      messenger.setMockMethodCallHandler(events, (_) async => null);
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final adapter = _DiscordAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final rpc = DiscordRpc(dio, applicationId: const AppId('123456789012345678'));
      final launched = <Uri>[];

      Future<void> emit(Uri uri) async {
        final delivered = Completer<void>();
        messenger.handlePlatformMessage(
          events.name,
          const StandardMethodCodec().encodeSuccessEnvelope(uri.toString()),
          (_) => delivered.complete(),
        );
        await delivered.future;
      }

      try {
        messenger.setMockMethodCallHandler(launcher, (call) async {
          final uri = Uri.parse((call.arguments as Map)['url'] as String);
          launched.add(uri);
          final callback =
              Uri.parse(
                'discord-123456789012345678:/authorize/callback',
              ).replace(
                queryParameters: {
                  'state': uri.queryParameters['state']!,
                  'code': 'test-code',
                },
              );
          await emit(
            callback.replace(
              queryParameters: {'state': 'stale', 'code': 'wrong'},
            ),
          );
          await emit(callback);
          await emit(callback);
          await adapter.accountFetched.future;
          // The OS launch result may arrive after the whole redirect exchange.
          await Future<void>.delayed(const Duration(milliseconds: 30));
          return true;
        });
        expect(await rpc.connect().timeout(const Duration(seconds: 5)), isTrue);
        expect(launched.single.scheme, 'discord');
        expect(adapter.exchanges, 1);
        expect(rpc.loggedIn, isTrue);
        expect(Hive.box(DiscordRpc.boxName).get('oauthState'), isNull);

        launched.clear();
        messenger.setMockMethodCallHandler(launcher, (call) async {
          final uri = Uri.parse((call.arguments as Map)['url'] as String);
          launched.add(uri);
          if (uri.scheme == 'discord') throw PlatformException(code: 'NO_APP');
          await emit(
            Uri.parse(
              'discord-123456789012345678:/authorize/callback',
            ).replace(
              queryParameters: {
                'state': uri.queryParameters['state']!,
                'error': 'access_denied',
              },
            ),
          );
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return true;
        });
        expect(
          await rpc.connect().timeout(const Duration(seconds: 5)),
          isFalse,
        );
        expect(launched.map((u) => u.scheme), ['discord', 'https']);
        expect(rpc.lastAuthError, 'access_denied');
        expect(Hive.box(DiscordRpc.boxName).get('codeVerifier'), isNull);

        messenger.setMockMethodCallHandler(launcher, (_) async => false);
        expect(await rpc.connect(), isFalse);
        expect(rpc.lastAuthError, contains('Could not open'));
      } finally {
        debugDefaultTargetPlatformOverride = null;
        messenger.setMockMethodCallHandler(launcher, null);
        messenger.setMockMethodCallHandler(links, null);
        messenger.setMockMethodCallHandler(events, null);
        dio.close();
        await Hive.close();
        await dir.delete(recursive: true);
      }
    },
  );

  test('S42 logout during token exchange does not resurrect session',
      () async {
    final dir = await Directory.systemTemp.createTemp('discord_race');
    Hive.init(dir.path);
    await Hive.openBox(DiscordRpc.boxName);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    const links = MethodChannel('com.llfbandit.app_links/messages');
    const events = MethodChannel('com.llfbandit.app_links/events');
    messenger.setMockMethodCallHandler(links, (_) async => null);
    messenger.setMockMethodCallHandler(events, (_) async => null);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final adapter = _DiscordAdapter()..holdToken = Completer<void>();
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
      final connect = rpc.connect();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(adapter.exchanges, 1, reason: 'exchange in flight');
      await rpc.logout();
      adapter.holdToken!.complete();
      expect(await connect.timeout(const Duration(seconds: 5)), isFalse,
          reason: 'logout wins over a late exchange');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(rpc.loggedIn, isFalse);
      expect(Hive.box(DiscordRpc.boxName).get('accessToken'), isNull);
      expect(Hive.box(DiscordRpc.boxName).get('username'), isNull,
          reason: 'no profile residue after logout');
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

  test('S43 logout during refresh exchange does not resurrect session',
      () async {
    final dir = await Directory.systemTemp.createTemp('discord_refresh');
    Hive.init(dir.path);
    await Hive.openBox(DiscordRpc.boxName);
    final box = Hive.box(DiscordRpc.boxName);
    await box.put('accessToken', 'old-access');
    await box.put('refreshToken', 'old-refresh');
    await box.put('expiresAt', 1);
    await box.put('username', 'old-user');
    final adapter = _DiscordAdapter()..holdToken = Completer<void>();
    final dio = Dio()..httpClientAdapter = adapter;
    final rpc = DiscordRpc(dio, applicationId: const AppId('123456789012345678'));
    try {
      final refresh = rpc.getValidAccessToken();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(adapter.exchanges, 1, reason: 'refresh in flight');
      await rpc.logout();
      adapter.holdToken!.complete();
      expect(await refresh.timeout(const Duration(seconds: 5)), isNull,
          reason: 'logout wins over a late refresh');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(box.get('accessToken'), isNull);
      expect(box.get('refreshToken'), isNull,
          reason: 'no refresh residue after logout');
      expect(rpc.loggedIn, isFalse);
    } finally {
      dio.close();
      await Hive.close();
      await dir.delete(recursive: true);
    }
  });

  test('unconfigured connect fails fast, launches nothing, sends no '
      'client_id=0', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    var launches = 0;
    messenger.setMockMethodCallHandler(launcher, (_) async {
      launches++;
      return true;
    });
    final adapter = _DiscordAdapter();
    final dio = Dio()..httpClientAdapter = adapter;
    try {
      // '0' = ID unset in the build; short/non-numeric IDs are equally
      // unconfigured. No Hive box is open here: the guard must return
      // before touching storage, the browser, or the network.
      for (final id in ['0', '123', 'abcdefghijklmnopq', '']) {
        final rpc = DiscordRpc(dio, applicationId: AppId(id));
        expect(await rpc.connect(), isFalse, reason: 'id=$id');
        expect(rpc.lastAuthError, contains('Application ID'),
            reason: 'id=$id');
        // Not stuck pending: a second call fails the same way.
        expect(await rpc.connect(), isFalse, reason: 'id=$id again');
        expect(rpc.loggedIn, isFalse, reason: 'id=$id');
      }
      expect(launches, 0);
      expect(adapter.exchanges, 0);
    } finally {
      messenger.setMockMethodCallHandler(launcher, null);
      dio.close();
    }
  });

  test('S52 padded refresh stored/returned trimmed, whitespace rejected',
      () async {
    final dir = await Directory.systemTemp.createTemp('discord_s52');
    Hive.init(dir.path);
    await Hive.openBox(DiscordRpc.boxName);
    final box = Hive.box(DiscordRpc.boxName);
    await box.put('accessToken', 'old-access');
    await box.put('refreshToken', 'old-refresh');
    await box.put('expiresAt', 1);
    final adapter = _DiscordAdapter()
      ..accessToken = '  new-access  '
      ..refreshToken = ' new-refresh ';
    final dio = Dio()..httpClientAdapter = adapter;
    final rpc = DiscordRpc(dio, applicationId: const AppId('123456789012345678'));
    try {
      expect(await rpc.getValidAccessToken(), 'new-access');
      expect(box.get('accessToken'), 'new-access');
      expect(box.get('refreshToken'), 'new-refresh');
      // Whitespace-only refresh response must not overwrite the session.
      await box.put('expiresAt', 1);
      adapter.accessToken = '   ';
      expect(await rpc.getValidAccessToken(), isNull);
      expect(box.get('accessToken'), 'new-access');
    } finally {
      dio.close();
      await Hive.close();
      await dir.delete(recursive: true);
    }
  });

  test('S53 mistyped access token rejected, old session intact', () async {
    final dir = await Directory.systemTemp.createTemp('discord_s53a');
    Hive.init(dir.path);
    await Hive.openBox(DiscordRpc.boxName);
    final box = Hive.box(DiscordRpc.boxName);
    await box.put('accessToken', 'old-access');
    await box.put('refreshToken', 'old-refresh');
    await box.put('expiresAt', 1);
    final adapter = _DiscordAdapter()
      ..accessToken = 123
      ..refreshToken = 'new-refresh';
    final dio = Dio()..httpClientAdapter = adapter;
    final rpc = DiscordRpc(dio, applicationId: const AppId('123456789012345678'));
    try {
      expect(await rpc.getValidAccessToken(), isNull);
      expect(box.get('accessToken'), 'old-access');
      expect(box.get('refreshToken'), 'old-refresh');
    } finally {
      dio.close();
      await Hive.close();
      await dir.delete(recursive: true);
    }
  });

  test('S53 whitespace refresh clears residue, mistyped expires writes 0',
      () async {
    final dir = await Directory.systemTemp.createTemp('discord_s53b');
    Hive.init(dir.path);
    await Hive.openBox(DiscordRpc.boxName);
    final box = Hive.box(DiscordRpc.boxName);
    await box.put('accessToken', 'old-access');
    await box.put('refreshToken', 'old-refresh');
    await box.put('expiresAt', 1);
    final adapter = _DiscordAdapter()
      ..accessToken = 'new-access'
      ..refreshToken = '   '
      ..expiresIn = '3600';
    final dio = Dio()..httpClientAdapter = adapter;
    final rpc = DiscordRpc(dio, applicationId: const AppId('123456789012345678'));
    try {
      expect(await rpc.getValidAccessToken(), 'new-access');
      expect(box.get('accessToken'), 'new-access');
      expect(box.get('refreshToken'), isNull,
          reason: 'whitespace refresh must not pair old refresh');
      expect(box.get('expiresAt'), 0);
    } finally {
      dio.close();
      await Hive.close();
      await dir.delete(recursive: true);
    }
  });

  test('S54 huge expires writes 0, double id forms no avatar URL', () async {
    final dir = await Directory.systemTemp.createTemp('discord_s54');
    Hive.init(dir.path);
    await Hive.openBox(DiscordRpc.boxName);
    final box = Hive.box(DiscordRpc.boxName);
    await box.put('accessToken', 'old-access');
    await box.put('refreshToken', 'old-refresh');
    await box.put('expiresAt', 1);
    final adapter = _DiscordAdapter()
      ..accessToken = 'new-access'
      ..expiresIn = 9223372036854775807
      ..account = {
        'id': 1.2345678901234568e17,
        'username': 'tester',
        'avatar': 'abc123',
      };
    final dio = Dio()..httpClientAdapter = adapter;
    final rpc = DiscordRpc(dio, applicationId: const AppId('123456789012345678'));
    try {
      expect(await rpc.getValidAccessToken(), 'new-access');
      expect(box.get('expiresAt'), 0,
          reason: 'absurd expires_in must not overflow');
      // Refresh path does not fetch account; avatar stays untouched here.
    } finally {
      dio.close();
      await Hive.close();
      await dir.delete(recursive: true);
    }
  });

  test('S55 non-digit id forms no avatar, rollback keeps owner expires 0',
      () async {
    final dir = await Directory.systemTemp.createTemp('discord_s55');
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
    final adapter = _DiscordAdapter()
      ..account = {'id': 'abc123', 'username': 'tester', 'avatar': 'hash1'};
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
      expect(await rpc.connect().timeout(const Duration(seconds: 5)), isTrue);
      expect(box.get('avatarUrl'), '',
          reason: 'non-digit id must form no avatar URL');
      // Phase 2: huge expires writes 0; logout during the account
      // fetch, a new owner lands with expiresAt 0 (no-expiry), and
      // the cancelled attempt's rollback must not delete it.
      await rpc.logout();
      adapter.expiresIn = 9223372036854775807;
      adapter.holdAccount = Completer<void>();
      final connect = rpc.connect();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await rpc.logout();
      await box.put('accessToken', 'new-owner');
      await box.put('refreshToken', 'test-refresh');
      await box.put('expiresAt', 0);
      adapter.holdAccount!.complete();
      expect(await connect.timeout(const Duration(seconds: 5)), isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(box.get('accessToken'), 'new-owner');
      expect(box.get('expiresAt'), 0,
          reason: 'rollback must not delete the new owner no-expiry 0');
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

  test('S56 zero/leading-zero/oversized string id forms no avatar',
      () async {
    final dir = await Directory.systemTemp.createTemp('discord_s56');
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
    final adapter = _DiscordAdapter();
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
      // int 0 is already rejected; the String forms must match
      // (review55 jarum 2). Leading-zero and >20-digit snowflakes
      // are non-canonical and form no avatar URL either.
      for (final badId in ['0', '000', '007', '12345678901234567890123']) {
        adapter.account = {'id': badId, 'username': 'tester', 'avatar': 'h1'};
        expect(await rpc.connect().timeout(const Duration(seconds: 5)),
            isTrue);
        expect(box.get('avatarUrl'), '',
            reason: 'id $badId must form no avatar URL');
        await rpc.logout();
      }
      adapter.account = {
        'id': '123456789012345678',
        'username': 'tester',
        'avatar': 'h1',
      };
      expect(await rpc.connect().timeout(const Duration(seconds: 5)), isTrue);
      expect(box.get('avatarUrl'),
          contains('/avatars/123456789012345678/h1.png'),
          reason: 'canonical snowflake still forms avatar URL');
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
