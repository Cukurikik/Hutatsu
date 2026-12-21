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
import 'package:hutatsu/core/tracker/mal_service.dart';
import 'package:hutatsu/core/tracker/mangabaka_service.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';

/// AY11 (siklus40 RB1): PKCE/state proof for the two tracker callbacks
/// that did not have it. AniList's implicit-grant redirect used to be
/// honoured with no connect pending at all (any app/page firing
/// hutatsu://anilist-auth#access_token=... logged the user into that
/// account); MangaBaka had PKCE S256 but no state, and any matching
/// link consumed the verifier and killed the pending connect.
class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  int tokenExchanges = 0;
  int simklExchanges = 0;
  int anilistViewerFetches = 0;
  Completer<void>? holdToken;
  Completer<void>? holdViewer;
  Completer<void>? holdUserinfo;
  Completer<void>? holdSimklViewer;
  Completer<void>? holdMalViewer;
  int malExchanges = 0;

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
      if (holdToken != null) await holdToken!.future;
      body = {
        'access_token': 'mb-access',
        'refresh_token': 'mb-refresh',
        'expires_in': 3600,
      };
    } else if (path.endsWith('/auth/oauth2/userinfo')) {
      if (holdUserinfo != null) await holdUserinfo!.future;
      body = {'sub': 'mb-1', 'name': 'Manga User'};
    } else if (options.uri.host.contains('myanimelist') &&
        path.endsWith('/token')) {
      malExchanges++;
      body = {'access_token': 'mal-access', 'expires_in': 3600};
    } else if (path.endsWith('/users/@me')) {
      if (holdMalViewer != null) await holdMalViewer!.future;
      body = {'name': 'Mal User'};
    } else if (path.endsWith('/oauth/token')) {
      simklExchanges++;
      body = {'access_token': 'simkl-access'};
    } else if (path.endsWith('/users/settings')) {
      if (holdSimklViewer != null) await holdSimklViewer!.future;
      body = {
        'user': {'name': 'Simkl User'},
      };
    } else if (options.uri.host.contains('anilist')) {
      anilistViewerFetches++;
      if (holdViewer != null) await holdViewer!.future;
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
  late SimklService simkl;
  late MalService mal;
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

  /// Deliver without settling, so two links can race in flight.
  void emitSync(Uri uri) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      events.name,
      const StandardMethodCodec().encodeSuccessEnvelope(uri.toString()),
      (_) {},
    );
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('oauth_ay11');
    Hive.init(dir.path);
    await AniListStore.init();
    await MangaBakaService.init();
    await SimklService.init();
    await MalService.init();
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
    simkl = SimklService(dio);
    mal = MalService(dio);
  });

  tearDown(() async {
    anilist.dispose();
    mangabaka.dispose();
    simkl.dispose();
    mal.dispose();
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

  test('S41 MangaBaka: iss absent is ignored, pending survives '
      '(RFC 9207: discovery advertises iss support)', () async {
    final connect = mangabaka.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    await emit(Uri.parse('hutatsu://mangabaka-auth?code=real-code'
        '&state=$state'));
    expect(adapter.tokenExchanges, 0,
        reason: 'no iss from an iss-advertising issuer: reject');
    expect(mangabaka.isConnected, isFalse);
    await emit(Uri.parse('hutatsu://mangabaka-auth?code=real-code'
        '&state=$state&iss=https://mangabaka.org/auth'));
    expect(await connect, isTrue);
    expect(adapter.tokenExchanges, 1);
  });

  test('S41 MangaBaka: duplicate state parameter is ignored', () async {
    final connect = mangabaka.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    await emit(Uri.parse('hutatsu://mangabaka-auth?code=forged'
        '&state=$state&state=$state&iss=https://mangabaka.org/auth'));
    expect(adapter.tokenExchanges, 0);
    await emit(Uri.parse('hutatsu://mangabaka-auth?code=real-code'
        '&state=$state&iss=https://mangabaka.org/auth'));
    expect(await connect, isTrue);
    expect(adapter.tokenExchanges, 1);
  });

  test('S41 MangaBaka: disconnect during token exchange does not '
      'resurrect the session', () async {
    adapter.holdToken = Completer<void>();
    final connect = mangabaka.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    emitSync(Uri.parse('hutatsu://mangabaka-auth?code=real-code'
        '&state=$state&iss=https://mangabaka.org/auth'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(adapter.tokenExchanges, 1, reason: 'exchange in flight');
    await mangabaka.disconnect();
    adapter.holdToken!.complete();
    expect(await connect, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(mangabaka.isConnected, isFalse,
        reason: 'disconnect wins over a late exchange');
    expect(Hive.box(MangaBakaService.boxName).get('accessToken'), isNull);
    expect(mangabaka.viewerName, isNull);
  });

  test('S41 AniList: disconnect during viewer fetch leaves no residue',
      () async {
    adapter.holdViewer = Completer<void>();
    final connect = anilist.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    emitSync(anilistLink('real-token'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(adapter.anilistViewerFetches, 1, reason: 'viewer in flight');
    await anilist.disconnect();
    adapter.holdViewer!.complete();
    expect(await connect, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(anilist.isConnected, isFalse);
    expect(AniListStore().token, isNull);
    expect(anilist.viewerName, isNull,
        reason: 'no viewer residue after disconnect');
  });

  test('S41 AniList: two token links racing adopt exactly once', () async {
    await Hive.box(AniListStore.boxName).put(
      'loginStartedAt',
      DateTime.now().millisecondsSinceEpoch,
    );
    adapter.holdViewer = Completer<void>();
    emitSync(anilistLink('real-token'));
    emitSync(anilistLink('attacker-token'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    adapter.holdViewer!.complete();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(AniListStore().token, 'real-token');
    expect(adapter.anilistViewerFetches, 1,
        reason: 'second link must not start a second adoption');
  });

  test('S41 Simkl: authorize carries state; wrong state exchanges '
      'nothing, right state connects', () async {
    final connect = simkl.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final url = launched.single;
    expect(url.host, 'simkl.com');
    final state = url.queryParameters['state'];
    expect(state, isNotNull,
        reason: 'Simkl docs: state is echoed for CSRF protection');
    expect(state!.length, greaterThanOrEqualTo(16));
    await emit(Uri.parse('hutatsu://auth/simkl?code=forged&state=wrong'));
    expect(adapter.simklExchanges, 0);
    expect(simkl.isConnected, isFalse);
    await emit(Uri.parse('hutatsu://auth/simkl?code=real-code&state=$state'));
    expect(await connect, isTrue);
    expect(adapter.simklExchanges, 1);
    expect(simkl.isConnected, isTrue);
    expect(simkl.viewerName, 'Simkl User');
  });

  test('S42 MangaBaka: disconnect during userinfo leaves no residue',
      () async {
    adapter.holdUserinfo = Completer<void>();
    final connect = mangabaka.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    emitSync(Uri.parse('hutatsu://mangabaka-auth?code=real-code'
        '&state=$state&iss=https://mangabaka.org/auth'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await mangabaka.disconnect();
    adapter.holdUserinfo!.complete();
    expect(await connect, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(mangabaka.isConnected, isFalse);
    expect(Hive.box(MangaBakaService.boxName).get('accessToken'), isNull);
    expect(mangabaka.viewerName, isNull,
        reason: 'no viewer residue after disconnect');
    expect(mangabaka.viewerAvatar, isNull);
  });

  test('S42 Simkl: disconnect during viewer fetch leaves no residue',
      () async {
    adapter.holdSimklViewer = Completer<void>();
    final connect = simkl.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    emitSync(Uri.parse('hutatsu://auth/simkl?code=real-code&state=$state'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(adapter.simklExchanges, 1, reason: 'exchange done, viewer held');
    await simkl.disconnect();
    adapter.holdSimklViewer!.complete();
    expect(await connect, isFalse,
        reason: 'disconnect wins over a late viewer fetch');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(simkl.isConnected, isFalse);
    expect(simkl.viewerName, isNull,
        reason: 'no viewer residue after disconnect');
  });

  test('S42 Simkl: disconnect while connect marker is written leaves '
      'no live state/mark and launches nothing', () async {
    final connect = simkl.connect();
    final disconnect = simkl.disconnect();
    await Future.wait([connect, disconnect]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(await connect, isFalse);
    expect(launched, isEmpty, reason: 'cancelled connect never launches');
    final box = Hive.box(SimklService.boxName);
    expect(box.get('state'), isNull,
        reason: 'no live state after disconnect-during-put');
    expect(box.get('loginStartedAt'), isNull,
        reason: 'no live mark after disconnect-during-put');
  });

  test('S42 MAL: disconnect during viewer fetch leaves no residue',
      () async {
    adapter.holdMalViewer = Completer<void>();
    final connect = mal.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    emitSync(Uri.parse('hutatsu://mal-auth?code=real-code&state=$state'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(adapter.malExchanges, 1, reason: 'exchange done, viewer held');
    await mal.disconnect();
    adapter.holdMalViewer!.complete();
    expect(await connect, isFalse,
        reason: 'disconnect wins over a late viewer fetch');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(mal.isConnected, isFalse);
    expect(mal.viewerName, isNull,
        reason: 'no viewer residue after disconnect');
    expect(Hive.box(MalService.boxName).get('accessToken'), isNull);
  });
}
