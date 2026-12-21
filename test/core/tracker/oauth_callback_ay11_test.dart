import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_service.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/tracker/mangabaka_service.dart';

/// AY11 (siklus40 RB1): PKCE/state proof for the two tracker callbacks
/// that did not have it. AniList's implicit-grant redirect used to be
/// honoured with no connect pending at all (any app/page firing
/// hutatsu://anilist-auth#access_token=... logged the user into that
/// account); MangaBaka had PKCE S256 but no state, and any matching
/// link consumed the verifier and killed the pending connect.
class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  int tokenExchanges = 0;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final path = options.uri.path;
    final Object body;
    if (path.endsWith('/auth/oauth2/token')) {
      tokenExchanges++;
      body = {
        'access_token': 'mb-access',
        'refresh_token': 'mb-refresh',
        'expires_in': 3600,
      };
    } else if (path.endsWith('/auth/oauth2/userinfo')) {
      body = {'sub': 'mb-1', 'name': 'Manga User'};
    } else if (options.uri.host.contains('anilist')) {
      body = {
        'data': {
          'Viewer': {
            'id': 42,
            'name': 'Ani User',
            'avatar': {'large': null, 'medium': null},
            'options': {'titleLanguage': 'ROMAJI'},
          },
        },
      };
    } else {
      body = <String, dynamic>{};
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late _Adapter adapter;
  late AniListService anilist;
  late MangaBakaService mangabaka;
  final launched = <Uri>[];

  const launcher = MethodChannel('plugins.flutter.io/url_launcher');
  const links = MethodChannel('com.llfbandit.app_links/messages');
  const events = MethodChannel('com.llfbandit.app_links/events');

  Future<void> emit(Uri uri) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final delivered = Completer<void>();
    messenger.handlePlatformMessage(
      events.name,
      const StandardMethodCodec().encodeSuccessEnvelope(uri.toString()),
      (_) => delivered.complete(),
    );
    await delivered.future;
    // Let the async redirect handler settle.
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('oauth_ay11');
    Hive.init(dir.path);
    await AniListStore.init();
    await MangaBakaService.init();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(links, (_) async => null);
    messenger.setMockMethodCallHandler(events, (_) async => null);
    messenger.setMockMethodCallHandler(launcher, (call) async {
      final args = call.arguments as Map;
      launched.add(Uri.parse(args['url'] as String));
      return true;
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    adapter = _Adapter();
    final dio = Dio()..httpClientAdapter = adapter;
    anilist = AniListService(dio);
    mangabaka = MangaBakaService(dio);
  });

  tearDown(() async {
    anilist.dispose();
    mangabaka.dispose();
    launched.clear();
    debugDefaultTargetPlatformOverride = null;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(launcher, null);
    messenger.setMockMethodCallHandler(links, null);
    messenger.setMockMethodCallHandler(events, null);
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Uri anilistLink(String token) =>
      Uri.parse('hutatsu://anilist-auth#access_token=$token&expires_in=3600');

  test('AY11 AniList: unsolicited token link is ignored, never stored',
      () async {
    await emit(anilistLink('attacker-token'));
    expect(anilist.isConnected, isFalse);
    expect(AniListStore().token, isNull);
    expect(adapter.requests, isEmpty,
        reason: 'no viewer fetch for a forged callback');
  });

  test('AY11 AniList: expired persisted connect mark does not adopt',
      () async {
    await Hive.box(AniListStore.boxName).put(
      'loginStartedAt',
      DateTime.now()
          .subtract(const Duration(minutes: 10))
          .millisecondsSinceEpoch,
    );
    await emit(anilistLink('attacker-token'));
    expect(anilist.isConnected, isFalse);
    expect(AniListStore().token, isNull);
  });

  test('AY11 AniList: fresh persisted mark (cold start) still adopts once',
      () async {
    await Hive.box(AniListStore.boxName).put(
      'loginStartedAt',
      DateTime.now().millisecondsSinceEpoch,
    );
    await emit(anilistLink('real-token'));
    expect(anilist.isConnected, isTrue);
    expect(anilist.viewerName, 'Ani User');
    // One-shot: the mark is spent, a second token link is unsolicited.
    await emit(anilistLink('attacker-token'));
    expect(AniListStore().token, 'real-token');
  });

  test('AY11 AniList: malformed probe does not kill the pending connect',
      () async {
    final connect = anilist.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(launched.single.host, 'anilist.co');
    await emit(Uri.parse('hutatsu://anilist-auth#nothing=here'));
    await emit(anilistLink('real-token'));
    expect(await connect, isTrue);
    expect(anilist.isConnected, isTrue);
  });

  test('AY11 MangaBaka: authorize carries S256 challenge and state; '
      'wrong state/iss ignored, right state exchanges with the verifier',
      () async {
    final connect = mangabaka.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final url = launched.single;
    expect(url.queryParameters['code_challenge_method'], 'S256');
    final challenge = url.queryParameters['code_challenge'];
    expect(challenge, isNotNull);
    final state = url.queryParameters['state'];
    expect(state, isNotNull, reason: 'state nonce must be sent');
    expect(state!.length, greaterThanOrEqualTo(16));

    // Forged callbacks: wrong state, then right state but wrong issuer.
    // Neither may exchange or kill the pending connect.
    await emit(Uri.parse(
        'hutatsu://mangabaka-auth?code=forged&state=wrong-state-value'));
    await emit(Uri.parse('hutatsu://mangabaka-auth?code=forged'
        '&state=$state&iss=https://evil.example/auth'));
    expect(adapter.tokenExchanges, 0);
    expect(mangabaka.isConnected, isFalse);

    await emit(Uri.parse('hutatsu://mangabaka-auth?code=real-code'
        '&state=$state&iss=https://mangabaka.org/auth'));
    expect(await connect, isTrue);
    expect(mangabaka.isConnected, isTrue);
    expect(adapter.tokenExchanges, 1);
    final tokenReq = adapter.requests
        .firstWhere((r) => r.uri.path.endsWith('/auth/oauth2/token'));
    final verifier = (tokenReq.data as Map)['code_verifier'] as String;
    expect(MangaBakaService.challengeFor(verifier), challenge,
        reason: 'exchanged verifier must match the launched challenge');
    expect(verifier, isNot(challenge));
  });

  test('AY11 MangaBaka: unsolicited code link exchanges nothing', () async {
    await emit(Uri.parse('hutatsu://mangabaka-auth?code=forged&state=x'));
    expect(adapter.tokenExchanges, 0);
    expect(mangabaka.isConnected, isFalse);
  });
}
