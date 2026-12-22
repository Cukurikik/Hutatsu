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
  Completer<void>? holdMalToken;
  int malExchanges = 0;
  String malAccessToken = 'mal-access';
  Object? malRefreshToken = 'mal-refresh';
  Object? malExpiresIn = 3600;
  Object? mbAccessToken = 'mb-access';
  Object? mbRefreshToken = 'mb-refresh';
  Object? mbExpiresIn = 3600;
  Object? malViewerName = 'Mal User';
  Object? malPicture;
  Object? simklAvatar;
  Object? mbNickname;
  Object? mbPicture;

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
        'access_token': mbAccessToken,
        if (mbRefreshToken != null) 'refresh_token': mbRefreshToken,
        'expires_in': mbExpiresIn,
      };
    } else if (path.endsWith('/auth/oauth2/userinfo')) {
      if (holdUserinfo != null) await holdUserinfo!.future;
      body = {
        'sub': 'mb-1',
        'name': 'Manga User',
        if (mbPicture != null) 'picture': mbPicture,
      };
    } else if (options.uri.host.contains('myanimelist') &&
        path.endsWith('/token')) {
      malExchanges++;
      if (holdMalToken != null) await holdMalToken!.future;
      body = {
        'access_token': malAccessToken,
        if (malRefreshToken != null) 'refresh_token': malRefreshToken,
        'expires_in': malExpiresIn,
      };
    } else if (path.endsWith('/users/@me')) {
      if (holdMalViewer != null) await holdMalViewer!.future;
      body = {
        'name': malViewerName,
        if (malPicture != null) 'picture': malPicture,
      };
    } else if (path.endsWith('/oauth/token')) {
      simklExchanges++;
      body = {'access_token': 'simkl-access'};
    } else if (path.endsWith('/users/settings')) {
      if (holdSimklViewer != null) await holdSimklViewer!.future;
      body = {
        'user': {
          'name': 'Simkl User',
          if (simklAvatar != null) 'avatar': simklAvatar,
        },
      };
    } else if (path.endsWith('/my/profile')) {
      body = {
        'data': {if (mbNickname != null) 'nickname': mbNickname},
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
    // Let the async redirect handler settle. Poll for quiescence
    // instead of one fixed delay: under load the handler (Hive
    // writes + viewer fetch) can take longer than 50ms, and a
    // fixed wait made this file flaky in full-suite runs.
    String snapshot() =>
        '${adapter.requests.length}|${anilist.isConnected}|'
        '${anilist.viewerName}|${AniListStore().token}';
    var stable = 0;
    var last = snapshot();
    for (var i = 0; i < 500 && stable < 10; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final now = snapshot();
      stable = now == last ? stable + 1 : 0;
      last = now;
    }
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

  test('S43 MAL: disconnect during importSession leaves no residue',
      () async {
    final imp = mal.importSession({
      'accessToken': 'imp-access',
      'refreshToken': 'imp-refresh',
      'expiresAt': 9999999999999,
      'viewerName': 'Imp User',
      'viewerAvatar': 'https://x/a.png',
    });
    final dis = mal.disconnect();
    await Future.wait([imp, dis]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final box = Hive.box(MalService.boxName);
    expect(box.get('accessToken'), isNull);
    expect(box.get('refreshToken'), isNull,
        reason: 'import must not resurrect after disconnect');
    expect(mal.viewerName, isNull);
    expect(mal.isConnected, isFalse);
  });

  test('S43 Simkl: disconnect during importSession leaves no residue',
      () async {
    final imp = simkl.importSession({
      'accessToken': 'imp-access',
      'viewerName': 'Imp User',
      'viewerAvatar': 'https://x/a.png',
    });
    final dis = simkl.disconnect();
    await Future.wait([imp, dis]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(Hive.box(SimklService.boxName).get('accessToken'), isNull);
    expect(simkl.viewerName, isNull,
        reason: 'import must not resurrect after disconnect');
    expect(simkl.isConnected, isFalse);
  });

  test('S43 MangaBaka: disconnect during importSession leaves no residue',
      () async {
    final imp = mangabaka.importSession({
      'accessToken': 'imp-access',
      'refreshToken': 'imp-refresh',
      'expiresAt': 9999999999999,
      'viewerName': 'Imp User',
      'viewerAvatar': 'https://x/a.png',
    });
    final dis = mangabaka.disconnect();
    await Future.wait([imp, dis]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final box = Hive.box(MangaBakaService.boxName);
    expect(box.get('accessToken'), isNull);
    expect(box.get('refreshToken'), isNull,
        reason: 'import must not resurrect after disconnect');
    expect(mangabaka.viewerName, isNull);
    expect(mangabaka.isConnected, isFalse);
  });

  test('S43 AniList: disconnect during importSession leaves no residue',
      () async {
    final imp = anilist.importSession({
      'accessToken': 'imp-access',
      'expiresAt': 9999999999999,
      'viewerId': 7,
      'viewerName': 'Imp User',
      'viewerAvatar': 'https://x/a.png',
    });
    final dis = anilist.disconnect();
    await Future.wait([imp, dis]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(AniListStore().token, isNull,
        reason: 'import must not resurrect after disconnect');
    expect(anilist.viewerName, isNull);
    expect(anilist.isConnected, isFalse);
  });

  test('S43 AniList: importSession cancels a pending connect', () async {
    final connect = anilist.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await anilist.importSession({
      'accessToken': 'imp-access',
      'expiresAt': 9999999999999,
      'viewerId': 7,
      'viewerName': 'Imp User',
      'viewerAvatar': null,
    });
    expect(await connect.timeout(const Duration(seconds: 2)), isFalse,
        reason: 'import is the newer action; pending connect dies');
    expect(AniListStore().token, 'imp-access');
    expect(anilist.viewerName, 'Imp User');
  });

  test('S43 MAL: disconnect during refresh exchange leaves no residue',
      () async {
    final box = Hive.box(MalService.boxName);
    await box.put('accessToken', 'old-access');
    await box.put('refreshToken', 'old-refresh');
    await box.put('expiresAt', 1);
    await box.put('viewerName', 'Old User');
    adapter.holdMalToken = Completer<void>();
    final fetch = mal.fetchList();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(adapter.malExchanges, 1, reason: 'refresh in flight');
    await mal.disconnect();
    adapter.holdMalToken!.complete();
    await fetch.timeout(const Duration(seconds: 5));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(box.get('accessToken'), isNull,
        reason: 'late refresh must not resurrect after disconnect');
    expect(box.get('refreshToken'), isNull);
    expect(mal.isConnected, isFalse);
  });

  test('S44 Simkl: disconnect during viewer fetch, reconnect survives '
      'the old handler', () async {
    adapter.holdSimklViewer = Completer<void>();
    final first = simkl.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final stateA = launched[0].queryParameters['state'];
    emitSync(Uri.parse('hutatsu://auth/simkl?code=code-a&state=$stateA'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(adapter.simklExchanges, 1, reason: 'exchange done, viewer held');
    await simkl.disconnect();
    expect(await first, isFalse);
    final second = simkl.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(launched, hasLength(2), reason: 'reconnect launches fresh');
    final stateB = launched[1].queryParameters['state'];
    expect(stateB, isNot(stateA));
    // Old handler resumes now: it must not resolve the new pending.
    adapter.holdSimklViewer!.complete();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await emit(Uri.parse('hutatsu://auth/simkl?code=code-b&state=$stateB'));
    expect(await second.timeout(const Duration(seconds: 2)), isTrue,
        reason: 'old handler must not kill the reconnect');
    expect(simkl.isConnected, isTrue);
    expect(simkl.viewerName, 'Simkl User');
  });

  test('S44 MAL: disconnect during viewer fetch, reconnect survives '
      'the old handler', () async {
    adapter.holdMalViewer = Completer<void>();
    final first = mal.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final stateA = launched[0].queryParameters['state'];
    emitSync(Uri.parse('hutatsu://mal-auth?code=code-a&state=$stateA'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(adapter.malExchanges, 1, reason: 'exchange done, viewer held');
    await mal.disconnect();
    expect(await first, isFalse);
    final second = mal.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(launched, hasLength(2), reason: 'reconnect launches fresh');
    final stateB = launched[1].queryParameters['state'];
    adapter.holdMalViewer!.complete();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await emit(Uri.parse('hutatsu://mal-auth?code=code-b&state=$stateB'));
    expect(await second.timeout(const Duration(seconds: 2)), isTrue,
        reason: 'old handler must not kill the reconnect');
    expect(mal.isConnected, isTrue);
  });

  test('S44 AniList: reconnect callback during old viewer fetch adopts '
      'exactly the new token', () async {
    adapter.holdViewer = Completer<void>();
    final first = anilist.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    emitSync(anilistLink('token-a'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(adapter.anilistViewerFetches, 1, reason: 'viewer A held');
    await anilist.disconnect();
    expect(await first, isFalse);
    final second = anilist.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    emitSync(anilistLink('token-b'));
    emitSync(anilistLink('attacker-token'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    adapter.holdViewer!.complete();
    expect(await second.timeout(const Duration(seconds: 2)), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(AniListStore().token, 'token-b',
        reason: 'one-shot claim belongs to the reconnect attempt');
    expect(anilist.isConnected, isTrue);
  });

  test('S44 MangaBaka: disconnect during exchange, reconnect survives '
      'the old handler', () async {
    adapter.holdToken = Completer<void>();
    final first = mangabaka.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final stateA = launched[0].queryParameters['state'];
    emitSync(Uri.parse('hutatsu://mangabaka-auth?code=code-a'
        '&state=$stateA&iss=https://mangabaka.org/auth'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(adapter.tokenExchanges, 1, reason: 'exchange A held');
    await mangabaka.disconnect();
    expect(await first, isFalse);
    final second = mangabaka.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(launched, hasLength(2), reason: 'reconnect launches fresh');
    final stateB = launched[1].queryParameters['state'];
    adapter.holdToken!.complete();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await emit(Uri.parse('hutatsu://mangabaka-auth?code=code-b'
        '&state=$stateB&iss=https://mangabaka.org/auth'));
    expect(await second.timeout(const Duration(seconds: 2)), isTrue,
        reason: 'old handler must not kill the reconnect');
    expect(mangabaka.isConnected, isTrue);
  });

  test('S45 Simkl: stale callback after reconnect does not kill it',
      () async {
    final first = simkl.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final stateA = launched[0].queryParameters['state'];
    await simkl.disconnect();
    expect(await first, isFalse);
    final second = simkl.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(launched, hasLength(2));
    final stateB = launched[1].queryParameters['state'];
    // Attempt A's link (and an error variant) arriving late must be
    // ignored as a state mismatch, never fail pending B.
    await emit(Uri.parse('hutatsu://auth/simkl?code=code-a&state=$stateA'));
    await emit(
        Uri.parse('hutatsu://auth/simkl?error=access_denied&state=$stateA'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(adapter.simklExchanges, 0);
    await emit(Uri.parse('hutatsu://auth/simkl?code=code-b&state=$stateB'));
    expect(await second.timeout(const Duration(seconds: 2)), isTrue,
        reason: 'stale callback must not kill the reconnect');
    expect(simkl.isConnected, isTrue);
  });

  test('S45 MAL: stale callback after reconnect does not kill it',
      () async {
    final first = mal.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final stateA = launched[0].queryParameters['state'];
    await mal.disconnect();
    expect(await first, isFalse);
    final second = mal.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(launched, hasLength(2));
    final stateB = launched[1].queryParameters['state'];
    await emit(Uri.parse('hutatsu://mal-auth?code=code-a&state=$stateA'));
    await emit(
        Uri.parse('hutatsu://mal-auth?error=access_denied&state=$stateA'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(adapter.malExchanges, 0);
    await emit(Uri.parse('hutatsu://mal-auth?code=code-b&state=$stateB'));
    expect(await second.timeout(const Duration(seconds: 2)), isTrue,
        reason: 'stale callback must not kill the reconnect');
    expect(mal.isConnected, isTrue);
  });

  test('S45 AniList: unawaited disconnect does not kill the reconnect',
      () async {
    final first = anilist.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    // Do not await: the reconnect starts while disconnect's mark
    // delete is still in flight. Disconnect must resolve only the
    // pending it captured, and its mark delete must not erase the
    // reconnect's mark.
    final dis = anilist.disconnect();
    final second = anilist.connect();
    await dis;
    expect(await first.timeout(const Duration(seconds: 2)), isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    emitSync(anilistLink('token-b'));
    expect(await second.timeout(const Duration(seconds: 2)), isTrue,
        reason: 'disconnect must not resolve/erase the reconnect');
    expect(AniListStore().token, 'token-b');
    expect(anilist.isConnected, isTrue);
  });

  test('S46 AniList: connect mark is a per-attempt identity, '
      'not a bare millisecond timestamp', () async {
    final box = Hive.box(AniListStore.boxName);
    final first = anilist.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final markA = box.get('loginStartedAt');
    await anilist.disconnect();
    expect(await first.timeout(const Duration(seconds: 2)), isFalse);
    final second = anilist.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final markB = box.get('loginStartedAt');
    // Two attempts started in the same millisecond must still
    // have distinct marks, or a stale value-matched cleanup of
    // attempt A can erase attempt B's mark (AniList has no
    // state nonce, so the mark is the only attempt identity).
    expect(markA, isA<String>(),
        reason: 'mark carries a per-attempt nonce, not just ms');
    expect(markB, isA<String>());
    expect(markB, isNot(markA));
    emitSync(anilistLink('token-b'));
    expect(await second.timeout(const Duration(seconds: 2)), isTrue);
    expect(AniListStore().token, 'token-b');
  });

  test('S46 Simkl: unawaited disconnect does not kill the reconnect',
      () async {
    final first = simkl.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(launched, hasLength(1));
    // Do not await: reconnect starts while disconnect's delete
    // loop is still in flight. Its blind deletes must not erase
    // the reconnect's state/mark pair.
    final dis = simkl.disconnect();
    final second = simkl.connect();
    await dis;
    expect(await first.timeout(const Duration(seconds: 2)), isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(launched, hasLength(2));
    final stateB = launched[1].queryParameters['state'];
    await emit(Uri.parse('hutatsu://auth/simkl?code=code-b&state=$stateB'));
    expect(await second.timeout(const Duration(seconds: 2)), isTrue,
        reason: 'disconnect delete loop must not erase reconnect pair');
    expect(simkl.isConnected, isTrue);
  });

  test('S46 MAL: unawaited disconnect does not kill the reconnect',
      () async {
    final first = mal.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(launched, hasLength(1));
    final dis = mal.disconnect();
    final second = mal.connect();
    await dis;
    expect(await first.timeout(const Duration(seconds: 2)), isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(launched, hasLength(2));
    final stateB = launched[1].queryParameters['state'];
    await emit(Uri.parse('hutatsu://mal-auth?code=code-b&state=$stateB'));
    expect(await second.timeout(const Duration(seconds: 2)), isTrue,
        reason: 'disconnect delete loop must not erase reconnect pair');
    expect(mal.isConnected, isTrue);
  });

  test('S46 MangaBaka: unawaited disconnect does not kill the reconnect',
      () async {
    final first = mangabaka.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(launched, hasLength(1));
    final dis = mangabaka.disconnect();
    final second = mangabaka.connect();
    await dis;
    expect(await first.timeout(const Duration(seconds: 2)), isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(launched, hasLength(2));
    final stateB = launched[1].queryParameters['state'];
    await emit(Uri.parse('hutatsu://mangabaka-auth?code=code-b'
        '&state=$stateB&iss=https://mangabaka.org/auth'));
    expect(await second.timeout(const Duration(seconds: 2)), isTrue,
        reason: 'disconnect must not erase the reconnect');
    expect(mangabaka.isConnected, isTrue);
  });

  test('S48 Simkl: malformed relay import rejected, box never poisoned',
      () async {
    await simkl.importSession({
      'accessToken': 123,
      'viewerName': ['x'],
      'viewerAvatar': true,
    });
    expect(simkl.isConnected, isFalse);
    expect(simkl.viewerName, isNull);
    expect(Hive.box(SimklService.boxName).get('accessToken'), isNull);
  });

  test('S48 MAL: malformed relay fields dropped, valid token kept',
      () async {
    await mal.importSession({
      'accessToken': 'tok',
      'refreshToken': 42,
      'expiresAt': 'soon',
      'viewerName': 7,
      'viewerAvatar': false,
    });
    final box = Hive.box(MalService.boxName);
    expect(box.get('accessToken'), 'tok');
    expect(box.get('refreshToken'), isNull);
    expect(box.get('expiresAt'), isNull);
    expect(mal.viewerName, isNull);
    expect(mal.isConnected, isFalse);
  });

  test('S48 MangaBaka: malformed relay fields dropped, valid token kept',
      () async {
    await mangabaka.importSession({
      'accessToken': 'tok',
      'refreshToken': 42,
      'expiresAt': 'soon',
      'viewerName': 7,
      'viewerAvatar': false,
    });
    final box = Hive.box(MangaBakaService.boxName);
    expect(box.get('accessToken'), 'tok');
    expect(box.get('refreshToken'), isNull);
    expect(box.get('expiresAt'), isNull);
    expect(mangabaka.viewerName, isNull);
    expect(mangabaka.isConnected, isTrue);
  });

  test('S48 poisoned box values fail closed instead of throwing', () async {
    for (final name in [
      SimklService.boxName,
      MalService.boxName,
      MangaBakaService.boxName,
    ]) {
      final box = Hive.box(name);
      await box.put('accessToken', 123);
      await box.put('viewerName', 7);
      await box.put('viewerAvatar', true);
      await box.put('autoSync', 'yes');
    }
    expect(simkl.isConnected, isFalse);
    expect(simkl.viewerName, isNull);
    expect(simkl.autoSync, isTrue);
    expect(mal.isConnected, isFalse);
    expect(mal.viewerName, isNull);
    expect(mal.autoSync, isTrue);
    expect(mangabaka.isConnected, isFalse);
    expect(mangabaka.viewerName, isNull);
    expect(mangabaka.autoSync, isTrue);
  });

  test('S49 MangaBaka: import over old session leaves no stale pair',
      () async {
    final box = Hive.box(MangaBakaService.boxName);
    await box.putAll({
      'accessToken': 'old-token',
      'refreshToken': 'old-refresh',
      'expiresAt': 1893456000000,
      'viewerName': 'Old Viewer',
      'viewerAvatar': 'https://x/old.jpg',
    });
    // Token-only / mistyped relay payload: every other field is
    // absent, so nothing from the old account may stay paired
    // with the new token (review48 jarum 1).
    await mangabaka.importSession({
      'accessToken': 'new-token',
      'refreshToken': 42,
      'viewerName': 7,
    });
    expect(box.get('accessToken'), 'new-token');
    expect(box.get('refreshToken'), isNull);
    expect(box.get('expiresAt'), isNull);
    expect(box.get('viewerName'), isNull);
    expect(box.get('viewerAvatar'), isNull);
    expect(mangabaka.viewerName, isNull);
  });

  test('S49 empty viewerName is no viewer (Simkl/MAL/MangaBaka)', () async {
    await simkl.importSession({'accessToken': 'tok', 'viewerName': ''});
    expect(simkl.viewerName, isNull);
    expect(simkl.isConnected, isFalse);
    await mal.importSession({'accessToken': 'tok', 'viewerName': ''});
    expect(mal.viewerName, isNull);
    expect(mal.isConnected, isFalse);
    await mangabaka.importSession({'accessToken': 'tok', 'viewerName': ''});
    expect(mangabaka.viewerName, isNull);
    // Poisoned box: empty viewer already persisted reads as absent.
    await Hive.box(SimklService.boxName).put('viewerName', '');
    await Hive.box(MalService.boxName).put('viewerName', '');
    expect(simkl.isConnected, isFalse);
    expect(mal.isConnected, isFalse);
  });

  test('S49 expiresAt NaN/Infinity import drops instead of throwing',
      () async {
    await mal.importSession({
      'accessToken': 'tok',
      'viewerName': 'v',
      'expiresAt': double.nan,
    });
    expect(Hive.box(MalService.boxName).get('expiresAt'), isNull);
    await mangabaka.importSession({
      'accessToken': 'tok',
      'expiresAt': double.infinity,
    });
    expect(Hive.box(MangaBakaService.boxName).get('expiresAt'), isNull);
  });

  test('S49 exportSession exports only type-safe values', () async {
    await Hive.box(MalService.boxName).putAll({
      'accessToken': 'tok',
      'viewerName': 'v',
      'refreshToken': 42,
      'expiresAt': 'soon',
      'viewerAvatar': true,
    });
    final malExport = mal.exportSession();
    expect(malExport?['accessToken'], 'tok');
    expect(malExport?['refreshToken'], isNull);
    expect(malExport?['expiresAt'], isNull);
    expect(malExport?['viewerAvatar'], isNull);
    await Hive.box(MangaBakaService.boxName).putAll({
      'accessToken': 'tok',
      'viewerName': 7,
      'refreshToken': 42,
      'expiresAt': 'soon',
      'viewerAvatar': true,
    });
    final mbExport = mangabaka.exportSession();
    expect(mbExport?['viewerName'], isNull);
    expect(mbExport?['refreshToken'], isNull);
    expect(mbExport?['expiresAt'], isNull);
    expect(mbExport?['viewerAvatar'], isNull);
    await Hive.box(SimklService.boxName).putAll({
      'accessToken': 'tok',
      'viewerName': 'v',
      'viewerAvatar': true,
    });
    expect(simkl.exportSession()?['viewerAvatar'], isNull);
  });

  test('S49 MAL poisoned cache maps fail closed instead of throwing',
      () async {
    await mal.importSession({
      'accessToken': 'tok',
      'viewerName': 'v',
      'expiresAt': 1893456000000,
    });
    final box = Hive.box(MalService.boxName);
    await box.put('title2mal', 'junk');
    await box.put('eps', 42);
    await box.put('scrobbled', true);
    await box.put('title2mal_manga', 'junk');
    await box.put('eps_manga', 42);
    await box.put('scrobbled_manga', true);
    // Resolve misses (adapter returns {}) and returns quietly;
    // a cast on the poisoned cache must not throw first.
    await mal.scrobble(title: 'Some Show', episode: 1);
    await mal.markWatching(title: 'Some Show');
  });

  test('S50 whitespace viewer/token is no viewer/token', () async {
    await simkl.importSession({'accessToken': 'tok', 'viewerName': ' \t'});
    expect(simkl.viewerName, isNull);
    expect(simkl.isConnected, isFalse);
    await mal.importSession({'accessToken': 'tok', 'viewerName': '  '});
    expect(mal.viewerName, isNull);
    expect(mal.isConnected, isFalse);
    await mangabaka.importSession({'accessToken': 'tok', 'viewerName': ' '});
    expect(mangabaka.viewerName, isNull);
    // Whitespace token is rejected outright, never stored.
    await simkl.importSession({'accessToken': ' ', 'viewerName': 'v'});
    expect(Hive.box(SimklService.boxName).get('accessToken'), 'tok');
    await mal.importSession({'accessToken': '\t', 'viewerName': 'v'});
    expect(Hive.box(MalService.boxName).get('accessToken'), 'tok');
    await mangabaka.importSession({'accessToken': ' ', 'viewerName': 'v'});
    expect(Hive.box(MangaBakaService.boxName).get('accessToken'), 'tok');
    // Poisoned box: whitespace viewer/token already persisted.
    await Hive.box(SimklService.boxName).put('viewerName', ' ');
    await Hive.box(MalService.boxName).put('viewerName', ' ');
    expect(simkl.isConnected, isFalse);
    expect(mal.isConnected, isFalse);
    await Hive.box(MangaBakaService.boxName).put('accessToken', ' ');
    expect(mangabaka.isConnected, isFalse);
    expect(mangabaka.exportSession(), isNull);
  });

  test('S50 absurd expiresAt import drops instead of saturating', () async {
    await mal.importSession({
      'accessToken': 'tok',
      'viewerName': 'v',
      'expiresAt': 1e30,
    });
    expect(Hive.box(MalService.boxName).get('expiresAt'), isNull);
    await mangabaka.importSession({
      'accessToken': 'tok',
      'expiresAt': -5,
    });
    expect(Hive.box(MangaBakaService.boxName).get('expiresAt'), isNull);
  });

  test('S50 MangaBaka import aborted by connect restores old session',
      () async {
    final box = Hive.box(MangaBakaService.boxName);
    await box.putAll({
      'accessToken': 'old-token',
      'refreshToken': 'old-refresh',
      'expiresAt': 1893456000000,
      'viewerName': 'Old Viewer',
      'viewerAvatar': 'https://x/old.jpg',
    });
    // Token-only import starts, then a connect supersedes it
    // mid-puts: the aborted import must roll back to the old
    // session, not delete it (review49 jarum 2).
    final imp = mangabaka.importSession({'accessToken': 'new-token'});
    final connect = mangabaka.connect();
    await imp;
    expect(box.get('accessToken'), 'old-token');
    expect(box.get('refreshToken'), 'old-refresh');
    expect(box.get('expiresAt'), 1893456000000);
    expect(box.get('viewerName'), 'Old Viewer');
    expect(box.get('viewerAvatar'), 'https://x/old.jpg');
    await mangabaka.disconnect();
    expect(await connect.timeout(const Duration(seconds: 2)), isFalse);
  });

  test('S50 MangaBaka disconnect during import over old session wins',
      () async {
    final box = Hive.box(MangaBakaService.boxName);
    await box.putAll({
      'accessToken': 'old-token',
      'refreshToken': 'old-refresh',
      'viewerName': 'Old Viewer',
    });
    final imp = mangabaka.importSession({'accessToken': 'new-token'});
    final dis = mangabaka.disconnect();
    await Future.wait([imp, dis]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(box.get('accessToken'), isNull);
    expect(box.get('refreshToken'), isNull);
    expect(mangabaka.viewerName, isNull);
    expect(mangabaka.isConnected, isFalse);
  });

  test('S51 padded token/viewer normalised on import/export/read', () async {
    await simkl.importSession({
      'accessToken': '  tok  ',
      'viewerName': '  Alice  ',
      'viewerAvatar': ' https://x/a.jpg ',
    });
    expect(Hive.box(SimklService.boxName).get('accessToken'), 'tok');
    expect(simkl.viewerName, 'Alice');
    expect(simkl.exportSession()?['accessToken'], 'tok');
    expect(simkl.exportSession()?['viewerName'], 'Alice');
    await mal.importSession({
      'accessToken': '\ttok\n',
      'refreshToken': ' ref ',
      'viewerName': ' Bob ',
    });
    expect(Hive.box(MalService.boxName).get('accessToken'), 'tok');
    expect(Hive.box(MalService.boxName).get('refreshToken'), 'ref');
    expect(mal.viewerName, 'Bob');
    expect(mal.exportSession()?['refreshToken'], 'ref');
    await mangabaka.importSession({
      'accessToken': ' tok ',
      'refreshToken': ' ref ',
      'viewerName': ' Carol ',
    });
    expect(Hive.box(MangaBakaService.boxName).get('accessToken'), 'tok');
    expect(mangabaka.viewerName, 'Carol');
    expect(mangabaka.exportSession()?['accessToken'], 'tok');
    // Poisoned box: padded values already persisted read trimmed.
    await Hive.box(SimklService.boxName).put('viewerName', '  Alice  ');
    await Hive.box(MalService.boxName).put('accessToken', '  tok  ');
    expect(simkl.viewerName, 'Alice');
    expect(simkl.exportSession()?['viewerName'], 'Alice');
    expect(mal.exportSession()?['accessToken'], 'tok');
  });

  test('S51 absurd expiresAt in old box: export drops, MAL refreshes',
      () async {
    await Hive.box(MalService.boxName).putAll({
      'accessToken': 'tok',
      'refreshToken': 'ref',
      'viewerName': 'v',
      'expiresAt': 9223372036854775807,
    });
    expect(mal.exportSession()?['expiresAt'], isNull);
    await Hive.box(MangaBakaService.boxName).putAll({
      'accessToken': 'tok',
      'viewerName': 'v',
      'expiresAt': 9223372036854775807,
    });
    expect(mangabaka.exportSession()?['expiresAt'], isNull);
    // Refresh must run instead of trusting int64-max forever.
    await mal.scrobble(title: 'Some Show', episode: 1);
    expect(adapter.malExchanges, 1);
    expect(Hive.box(MalService.boxName).get('accessToken'), 'mal-access');
    // Fractional sub-ms expiry imports as no expiry, never 0.
    await mal.importSession({
      'accessToken': 'tok',
      'viewerName': 'v',
      'expiresAt': 0.5,
    });
    expect(Hive.box(MalService.boxName).get('expiresAt'), isNull);
    await mangabaka.importSession({'accessToken': 'tok', 'expiresAt': 0.5});
    expect(Hive.box(MangaBakaService.boxName).get('expiresAt'), isNull);
  });

  test('S51 Simkl import aborted by connect restores old session', () async {
    final box = Hive.box(SimklService.boxName);
    await box.putAll({
      'accessToken': 'old-token',
      'viewerName': 'Old Viewer',
      'viewerAvatar': 'https://x/old.jpg',
    });
    final imp = simkl.importSession({'accessToken': 'new-token'});
    final connect = simkl.connect();
    await imp;
    expect(box.get('accessToken'), 'old-token');
    expect(box.get('viewerName'), 'Old Viewer');
    expect(box.get('viewerAvatar'), 'https://x/old.jpg');
    await simkl.disconnect();
    expect(await connect.timeout(const Duration(seconds: 2)), isFalse);
  });

  test('S51 MAL import aborted by connect restores old session', () async {
    final box = Hive.box(MalService.boxName);
    await box.putAll({
      'accessToken': 'old-token',
      'refreshToken': 'old-refresh',
      'expiresAt': 1893456000000,
      'viewerName': 'Old Viewer',
      'viewerAvatar': 'https://x/old.jpg',
    });
    final imp = mal.importSession({'accessToken': 'new-token'});
    final connect = mal.connect();
    await imp;
    expect(box.get('accessToken'), 'old-token');
    expect(box.get('refreshToken'), 'old-refresh');
    expect(box.get('expiresAt'), 1893456000000);
    expect(box.get('viewerName'), 'Old Viewer');
    await mal.disconnect();
    expect(await connect.timeout(const Duration(seconds: 2)), isFalse);
  });

  test('S51 Simkl/MAL disconnect during import over old session wins',
      () async {
    final sbox = Hive.box(SimklService.boxName);
    await sbox.putAll({'accessToken': 'old', 'viewerName': 'Old'});
    final simp = simkl.importSession({'accessToken': 'new-token'});
    final sdis = simkl.disconnect();
    await Future.wait([simp, sdis]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(sbox.get('accessToken'), isNull);
    expect(simkl.viewerName, isNull);
    expect(simkl.isConnected, isFalse);
    final mbox = Hive.box(MalService.boxName);
    await mbox.putAll({
      'accessToken': 'old',
      'refreshToken': 'old-ref',
      'viewerName': 'Old',
    });
    final mimp = mal.importSession({'accessToken': 'new-token'});
    final mdis = mal.disconnect();
    await Future.wait([mimp, mdis]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(mbox.get('accessToken'), isNull);
    expect(mbox.get('refreshToken'), isNull);
    expect(mal.viewerName, isNull);
    expect(mal.isConnected, isFalse);
  });

  test('S51 disconnect during restore does not resurrect old session',
      () async {
    final box = Hive.box(MangaBakaService.boxName);
    await box.putAll({
      'accessToken': 'old-token',
      'refreshToken': 'old-refresh',
      'expiresAt': 1893456000000,
      'viewerName': 'Old Viewer',
      'viewerAvatar': 'https://x/old.jpg',
    });
    // Supersede the import (restore path), then disconnect while
    // the restore loop is in flight: disconnect must still win.
    final imp = mangabaka.importSession({'accessToken': 'new-token'});
    final connect = mangabaka.connect();
    await Future<void>(() {});
    final dis = mangabaka.disconnect();
    await Future.wait([imp, dis]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(box.get('accessToken'), isNull);
    expect(box.get('refreshToken'), isNull);
    expect(mangabaka.viewerName, isNull);
    expect(mangabaka.isConnected, isFalse);
    expect(await connect.timeout(const Duration(seconds: 2)), isFalse);
  });

  test('S52 MAL padded refresh response stored/returned trimmed', () async {
    adapter.malAccessToken = '  mal-access  ';
    adapter.malRefreshToken = ' mal-refresh ';
    final box = Hive.box(MalService.boxName);
    await box.putAll({
      'accessToken': 'tok',
      'refreshToken': 'ref',
      'viewerName': 'v',
      'expiresAt': 1,
    });
    await mal.scrobble(title: 'Some Show', episode: 1);
    expect(adapter.malExchanges, 1);
    expect(box.get('accessToken'), 'mal-access');
    expect(box.get('refreshToken'), 'mal-refresh');
    final auths = adapter.requests
        .map((r) => r.headers['Authorization'])
        .whereType<String>()
        .toList();
    expect(auths, contains('Bearer mal-access'));
    expect(auths.any((a) => a.contains('  mal-access')), isFalse);
  });

  test('S52 MAL whitespace refresh token never stored', () async {
    adapter.malAccessToken = '   ';
    final box = Hive.box(MalService.boxName);
    await box.putAll({
      'accessToken': 'tok',
      'refreshToken': 'ref',
      'viewerName': 'v',
      'expiresAt': 1,
    });
    await mal.scrobble(title: 'Some Show', episode: 1);
    expect(adapter.malExchanges, 1);
    expect(box.get('accessToken'), 'tok');
  });

  test('S52 supersede during restore leaves no stale pair', () async {
    final box = Hive.box(SimklService.boxName);
    await box.putAll({
      'accessToken': 'old-token',
      'viewerName': 'Old Viewer',
      'viewerAvatar': 'https://x/old.jpg',
    });
    final imp = simkl.importSession({
      'accessToken': 'new-token',
      'viewerName': 'New Viewer',
    });
    final connect = simkl.connect();
    await Future<void>.microtask(() {});
    final imp2 = simkl.importSession({
      'accessToken': 'third-token',
      'viewerName': 'Third Viewer',
    });
    await Future.wait([imp, imp2]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(box.get('accessToken'), 'third-token');
    expect(simkl.viewerName, 'Third Viewer');
    expect(box.get('viewerAvatar'), isNull);
    await simkl.disconnect();
    expect(await connect.timeout(const Duration(seconds: 2)), isFalse);
  });

  test('S52 disconnect+reconnect same previous value survives undo',
      () async {
    final box = Hive.box(MangaBakaService.boxName);
    await box.putAll({
      'accessToken': 'old-token',
      'refreshToken': 'old-refresh',
      'expiresAt': 1893456000000,
      'viewerName': 'Old Viewer',
      'viewerAvatar': 'https://x/old.jpg',
    });
    final imp = mangabaka.importSession({'accessToken': 'new-token'});
    final connect = mangabaka.connect();
    await Future<void>.microtask(() {});
    final dis = mangabaka.disconnect();
    final impOld = mangabaka.importSession({
      'accessToken': 'old-token',
      'refreshToken': 'old-refresh',
      'expiresAt': 1893456000000,
      'viewerName': 'Old Viewer',
      'viewerAvatar': 'https://x/old.jpg',
    });
    await Future.wait([imp, dis, impOld]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(box.get('accessToken'), 'old-token');
    expect(mangabaka.viewerName, 'Old Viewer');
    expect(mangabaka.isConnected, isTrue);
    expect(await connect.timeout(const Duration(seconds: 2)), isFalse);
  });

  test('S53 MangaBaka whitespace exchange keeps old viewer and token',
      () async {
    adapter.mbAccessToken = '   ';
    final box = Hive.box(MangaBakaService.boxName);
    await box.putAll({
      'accessToken': 'old-token',
      'refreshToken': 'old-refresh',
      'expiresAt': 1893456000000,
      'viewerName': 'Old Viewer',
      'viewerAvatar': 'https://x/old.jpg',
    });
    final connect = mangabaka.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    await emit(Uri.parse('hutatsu://mangabaka-auth?code=real-code'
        '&state=$state&iss=https://mangabaka.org/auth'));
    expect(await connect, isFalse);
    expect(box.get('accessToken'), 'old-token');
    expect(box.get('refreshToken'), 'old-refresh');
    expect(mangabaka.viewerName, 'Old Viewer');
    expect(box.get('viewerAvatar'), 'https://x/old.jpg');
  });

  test('S53 MangaBaka absent refresh and mistyped expires clear residue',
      () async {
    adapter.mbAccessToken = 'new-access';
    adapter.mbRefreshToken = null;
    adapter.mbExpiresIn = '3600';
    final box = Hive.box(MangaBakaService.boxName);
    await box.putAll({
      'accessToken': 'old-token',
      'refreshToken': 'old-refresh',
      'expiresAt': 1893456000000,
      'viewerName': 'Old Viewer',
    });
    final connect = mangabaka.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    await emit(Uri.parse('hutatsu://mangabaka-auth?code=real-code'
        '&state=$state&iss=https://mangabaka.org/auth'));
    expect(await connect, isTrue);
    expect(box.get('accessToken'), 'new-access');
    expect(box.get('refreshToken'), isNull,
        reason: 'absent refresh must not pair old refresh with new token');
    expect(box.get('expiresAt'), isNull,
        reason: 'mistyped expires_in must not keep old expiry');
  });

  test('S53 MAL mistyped expires and absent refresh do not crash or pair',
      () async {
    adapter.malAccessToken = 'mal-new';
    adapter.malRefreshToken = null;
    adapter.malExpiresIn = '3600';
    final box = Hive.box(MalService.boxName);
    await box.putAll({
      'accessToken': 'tok',
      'refreshToken': 'ref',
      'viewerName': 'v',
      'expiresAt': 1,
    });
    await mal.scrobble(title: 'Some Show', episode: 1);
    expect(adapter.malExchanges, 1);
    expect(box.get('accessToken'), 'mal-new');
    expect(box.get('refreshToken'), isNull);
    expect(box.get('expiresAt'), greaterThan(1));
  });

  test('S53 disconnect+reconnect different value never resurrects previous',
      () async {
    final box = Hive.box(MangaBakaService.boxName);
    await box.putAll({
      'accessToken': 'old-token',
      'refreshToken': 'old-refresh',
      'expiresAt': 1893456000000,
      'viewerName': 'Old Viewer',
      'viewerAvatar': 'https://x/old.jpg',
    });
    final imp = mangabaka.importSession({'accessToken': 'new-token'});
    final connect = mangabaka.connect();
    await Future<void>.microtask(() {});
    final dis = mangabaka.disconnect();
    final impNew = mangabaka.importSession({
      'accessToken': 'third-token',
      'viewerName': 'Third Viewer',
    });
    await Future.wait([imp, dis, impNew]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(box.get('accessToken'), isNot('old-token'),
        reason: 'restore put must not resurrect the previous session');
    expect(mangabaka.viewerName, isNot('Old Viewer'));
    expect(await connect.timeout(const Duration(seconds: 2)), isFalse);
  });

  test('S53 MAL mistyped viewer name is not stringified', () async {
    adapter.malViewerName = 123;
    final connect = mal.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    await emit(Uri.parse('hutatsu://mal-auth?code=real-code&state=$state'));
    expect(await connect, isFalse);
    expect(mal.viewerName, isNull);
    expect(Hive.box(MalService.boxName).get('viewerName'), isNull);
  });

  test('S54 MangaBaka double expires_in accepted, huge clears residue',
      () async {
    adapter.mbAccessToken = 'new-access';
    adapter.mbExpiresIn = 3600.0;
    final box = Hive.box(MangaBakaService.boxName);
    await box.putAll({'accessToken': 'old', 'expiresAt': 1});
    var connect = mangabaka.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    var state = launched.single.queryParameters['state'];
    await emit(Uri.parse('hutatsu://mangabaka-auth?code=c1'
        '&state=$state&iss=https://mangabaka.org/auth'));
    expect(await connect, isTrue);
    final exp = box.get('expiresAt') as int;
    expect(exp, greaterThan(DateTime.now().millisecondsSinceEpoch));
    expect(exp,
        lessThan(DateTime.now().millisecondsSinceEpoch + 3700 * 1000));
    launched.clear();
    adapter.mbExpiresIn = 9223372036854775807;
    connect = mangabaka.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    state = launched.single.queryParameters['state'];
    await emit(Uri.parse('hutatsu://mangabaka-auth?code=c2'
        '&state=$state&iss=https://mangabaka.org/auth'));
    expect(await connect, isTrue);
    expect(box.get('expiresAt'), isNull,
        reason: 'absurd expires_in must not overflow into a deadline');
  });

  test('S54 MAL negative and huge expires_in fall back bounded', () async {
    final box = Hive.box(MalService.boxName);
    await box.putAll(
        {'accessToken': 'tok', 'refreshToken': 'ref', 'viewerName': 'v', 'expiresAt': 1});
    adapter.malExpiresIn = -5;
    await mal.scrobble(title: 'Some Show', episode: 1);
    var exp = box.get('expiresAt') as int;
    expect(exp, greaterThan(DateTime.now().millisecondsSinceEpoch),
        reason: 'negative expires_in must not write a past deadline');
    await box.put('expiresAt', 1);
    adapter.malExpiresIn = 9223372036854775807;
    await mal.scrobble(title: 'Some Show', episode: 2);
    exp = box.get('expiresAt') as int;
    expect(exp,
        lessThan(DateTime.now().millisecondsSinceEpoch + 31 * 86400 * 1000),
        reason: 'huge expires_in must not overflow');
  });

  test('S54 disconnect reconnect supersede never resurrects previous',
      () async {
    final box = Hive.box(MangaBakaService.boxName);
    await box.putAll({
      'accessToken': 'old-token',
      'refreshToken': 'old-refresh',
      'expiresAt': 1893456000000,
      'viewerName': 'Old Viewer',
    });
    final imp = mangabaka.importSession({'accessToken': 'new-token'});
    final connect = mangabaka.connect();
    await Future<void>.microtask(() {});
    final dis = mangabaka.disconnect();
    final impNew = mangabaka.importSession(
        {'accessToken': 'third-token', 'viewerName': 'Third Viewer'});
    final impFourth = mangabaka.importSession(
        {'accessToken': 'fourth-token', 'viewerName': 'Fourth Viewer'});
    await Future.wait([imp, dis, impNew, impFourth]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(box.get('accessToken'), isNot('old-token'));
    expect(mangabaka.viewerName, isNot('Old Viewer'));
    expect(box.get('refreshToken'), isNot('old-refresh'));
    expect(await connect.timeout(const Duration(seconds: 2)), isFalse);
  });

  test('S55 fractional expires_in bounded MAL default, MangaBaka clears',
      () async {
    final malBox = Hive.box(MalService.boxName);
    await malBox.putAll(
        {'accessToken': 'tok', 'refreshToken': 'ref', 'viewerName': 'v', 'expiresAt': 1});
    adapter.malExpiresIn = 0.5;
    await mal.scrobble(title: 'Some Show', episode: 1);
    final exp = malBox.get('expiresAt') as int;
    expect(exp,
        greaterThan(DateTime.now().millisecondsSinceEpoch + 86400 * 1000),
        reason: 'fractional expires_in must not write a now deadline');
    adapter.mbExpiresIn = 0.5;
    final mbBox = Hive.box(MangaBakaService.boxName);
    await mbBox.putAll({'accessToken': 'old', 'expiresAt': 1});
    final connect = mangabaka.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    await emit(Uri.parse('hutatsu://mangabaka-auth?code=c55'
        '&state=$state&iss=https://mangabaka.org/auth'));
    expect(await connect, isTrue);
    expect(mbBox.get('expiresAt'), isNull,
        reason: 'fractional expires_in is no expiry, not a deadline');
  });

  test('S55 MAL whitespace picture clears retained avatar', () async {
    adapter.holdMalViewer = Completer<void>();
    adapter.malViewerName = 'New Mal';
    adapter.malPicture = '   ';
    final connect = mal.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    emitSync(Uri.parse('hutatsu://mal-auth?code=real-code&state=$state'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(adapter.malExchanges, 1, reason: 'viewer held');
    final box = Hive.box(MalService.boxName);
    await box.put('viewerAvatar', 'https://x/old.png');
    adapter.holdMalViewer!.complete();
    expect(await connect, isTrue);
    expect(mal.viewerName, 'New Mal');
    expect(box.get('viewerAvatar'), isNull,
        reason: 'whitespace picture must not pair new name with old avatar');
  });

  test('S55 Simkl whitespace avatar clears retained avatar', () async {
    adapter.holdSimklViewer = Completer<void>();
    adapter.simklAvatar = '   ';
    final connect = simkl.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    emitSync(Uri.parse('hutatsu://auth/simkl?code=code55&state=$state'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final box = Hive.box(SimklService.boxName);
    await box.put('viewerAvatar', 'https://x/old.png');
    adapter.holdSimklViewer!.complete();
    expect(await connect, isTrue);
    expect(simkl.viewerName, 'Simkl User');
    expect(box.get('viewerAvatar'), isNull,
        reason: 'whitespace avatar must not pair new name with old avatar');
  });

  test('S55 MangaBaka whitespace nickname keeps userinfo name', () async {
    adapter.mbNickname = '   ';
    final connect = mangabaka.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    await emit(Uri.parse('hutatsu://mangabaka-auth?code=c55b'
        '&state=$state&iss=https://mangabaka.org/auth'));
    expect(await connect, isTrue);
    expect(mangabaka.viewerName, 'Manga User',
        reason: 'whitespace nickname must not overwrite the real name');
  });

  test('S55 MAL whitespace name clears retained viewer pair', () async {
    adapter.holdMalViewer = Completer<void>();
    adapter.malViewerName = '   ';
    final connect = mal.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    emitSync(Uri.parse('hutatsu://mal-auth?code=real-code&state=$state'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final box = Hive.box(MalService.boxName);
    await box.put('viewerName', 'Old Mal');
    await box.put('viewerAvatar', 'https://x/old.png');
    adapter.holdMalViewer!.complete();
    expect(await connect, isFalse);
    expect(box.get('viewerName'), isNull);
    expect(box.get('viewerAvatar'), isNull);
  });

  test('S56 MAL viewer delete rechecks generation between deletes',
      () async {
    adapter.holdMalViewer = Completer<void>();
    adapter.malViewerName = '   ';
    final connect = mal.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    emitSync(Uri.parse('hutatsu://mal-auth?code=real-code&state=$state'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final box = Hive.box(MalService.boxName);
    await box.put('viewerName', 'Old Mal');
    await box.put('viewerAvatar', 'https://x/old.png');
    // Between the whitespace branch's two deletes, a disconnect
    // bumps the generation and a new owner lands an avatar: the
    // second delete must not erase the new owner's avatar
    // (review55 jarum 1).
    var seeded = false;
    final sub = box.watch(key: 'viewerName').listen((event) {
      if (!seeded && event.deleted) {
        seeded = true;
        unawaited(mal.disconnect());
        unawaited(box.put('viewerAvatar', 'https://x/new-owner.png'));
      }
    });
    adapter.holdMalViewer!.complete();
    expect(await connect, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await sub.cancel();
    expect(seeded, isTrue, reason: 'watch seam must fire between deletes');
    expect(box.get('viewerAvatar'), 'https://x/new-owner.png',
        reason: 'stale fetch delete must not erase new owner avatar');
  });

  test('S57 MangaBaka rollback after disconnect keeps new owner keys',
      () async {
    // Review56 jarum 1: rollback cabang stored==null menghapus
    // 5 kunci membabi-buta (residu S42). Pemilik baru mendarat
    // sesudah disconnect, sebelum rollback: refresh/expires/
    // viewer bernilai beda tidak boleh ikut terhapus.
    adapter.holdUserinfo = Completer<void>();
    final connect = mangabaka.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    emitSync(Uri.parse('hutatsu://mangabaka-auth?code=real-code'
        '&state=$state&iss=https://mangabaka.org/auth'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await mangabaka.disconnect();
    final box = Hive.box(MangaBakaService.boxName);
    await box.put('refreshToken', 'new-owner-refresh');
    await box.put('expiresAt', 4102444800000);
    await box.put('viewerName', 'New Manga');
    await box.put('viewerAvatar', 'https://x/new.png');
    adapter.holdUserinfo!.complete();
    expect(await connect, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(box.get('accessToken'), isNull);
    expect(box.get('refreshToken'), 'new-owner-refresh',
        reason: 'rollback must not blind-delete a new owner refresh');
    expect(box.get('expiresAt'), 4102444800000,
        reason: 'rollback must not blind-delete a new owner expiry');
    expect(box.get('viewerName'), 'New Manga',
        reason: 'rollback must not blind-delete a new owner viewer');
    expect(box.get('viewerAvatar'), 'https://x/new.png',
        reason: 'rollback must not blind-delete a new owner avatar');
  });

  test('S57 MangaBaka same-valued refresh rollback is fail-closed pin',
      () async {
    // Decision pin (review56 jarum 3): a new owner refresh with
    // the exact value this attempt landed is indistinguishable
    // by value-match without a per-key generation marker.
    // Deleting it is fail-closed (reconnect re-authenticates);
    // a marker scheme stays on the board, not silent.
    adapter.holdUserinfo = Completer<void>();
    final connect = mangabaka.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    emitSync(Uri.parse('hutatsu://mangabaka-auth?code=real-code'
        '&state=$state&iss=https://mangabaka.org/auth'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await mangabaka.disconnect();
    final box = Hive.box(MangaBakaService.boxName);
    await box.put('refreshToken', 'mb-refresh');
    adapter.holdUserinfo!.complete();
    expect(await connect, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(box.get('refreshToken'), isNull,
        reason: 'same-valued landed refresh is fail-closed deleted');
  });

  test('S58 MangaBaka whitespace picture keeps avatar landed mid-fetch',
      () async {
    // Review57 jarum 2: whitespace picture deleted viewerAvatar
    // with only a generation check, no capture+value-match, so
    // an avatar landing without a generation bump (retention /
    // import) during the userinfo fetch was erased. Only the
    // avatar captured at fetch entry may be cleared.
    adapter.mbPicture = '   ';
    adapter.holdUserinfo = Completer<void>();
    final connect = mangabaka.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    emitSync(Uri.parse('hutatsu://mangabaka-auth?code=real-code'
        '&state=$state&iss=https://mangabaka.org/auth'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final box = Hive.box(MangaBakaService.boxName);
    await box.put('viewerAvatar', 'https://x/landed.png');
    adapter.holdUserinfo!.complete();
    expect(await connect, isTrue);
    expect(box.get('viewerAvatar'), 'https://x/landed.png',
        reason: 'whitespace picture must not erase a mid-fetch avatar');
  });

  test('S59 MangaBaka capture-null whitespace picture retention pin',
      () async {
    // Review58 jarum 2 (reverse of S58): avatarAtStart is null,
    // an avatar lands mid-fetch (retention/import, no generation
    // bump) and picture is whitespace — the clear is skipped
    // and the landed avatar is retained beside the new name.
    // Decision pin: retention is the fail-safe direction (never
    // erase a possible new owner avatar); the name/avatar pair
    // may be inconsistent until the next userinfo fetch. S58
    // pinned the landed avatar surviving; this pins the
    // capture-null branch + pairing explicitly.
    adapter.mbPicture = '   ';
    adapter.holdUserinfo = Completer<void>();
    final connect = mangabaka.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final state = launched.single.queryParameters['state'];
    emitSync(Uri.parse('hutatsu://mangabaka-auth?code=real-code'
        '&state=$state&iss=https://mangabaka.org/auth'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final box = Hive.box(MangaBakaService.boxName);
    expect(box.get('viewerAvatar'), isNull,
        reason: 'capture-null branch: no avatar at fetch entry');
    await box.put('viewerAvatar', 'https://x/landed.png');
    adapter.holdUserinfo!.complete();
    expect(await connect, isTrue);
    expect(box.get('viewerName'), 'Manga User',
        reason: 'new userinfo name lands');
    expect(box.get('viewerAvatar'), 'https://x/landed.png',
        reason: 'landed avatar retained fail-safe beside new name');
  });

}
