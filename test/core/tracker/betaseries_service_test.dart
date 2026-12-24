import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/environment.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/tracker/betaseries_service.dart';
import 'package:hutatsu/core/tracker/tracker.dart';

/// BetaSeries is the tracker whose OAuth secret must never reach the
/// client: the code swap goes through the server Edge Function, the API
/// key is a build input, and an unconfigured build fails closed. These
/// tests pin the authorize/callback shape, the gate, per-profile token
/// scoping, incognito session-only storage, and the API headers.

class _RecordingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  Map<String, dynamic>? memberOverride;
  Completer<void>? holdMember;
  Completer<void>? holdSearch;
  Completer<void>? holdEpisodes;
  Completer<void>? holdShowsShow;
  Completer<void>? holdShowsMember;
  Completer<void>? holdShowsDisplay;
  Completer<void>? holdMoviesMovie;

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
    final Map<String, dynamic> body;
    if (path.endsWith('/members/infos')) {
      if (holdMember != null) await holdMember!.future;
      body = {
        'member': memberOverride ??
            {'id': 7, 'login': 'viewer7', 'avatar': 'https://x/a.png'},
      };
    } else if (path.endsWith('/shows/search')) {
      if (holdSearch != null) await holdSearch!.future;
      body = {
        'shows': [
          {'id': 42, 'title': 'Some Show', 'images': {'poster': 'https://x/p.jpg'}},
        ],
      };
    } else if (path.endsWith('/movies/search')) {
      body = {
        'movies': [
          {'id': 99, 'title': 'Some Movie', 'images': {'poster': 'https://x/m.jpg'}},
        ],
      };
    } else if (path.endsWith('/shows/episodes')) {
      if (holdEpisodes != null) await holdEpisodes!.future;
      body = {
        'episodes': [
          {'id': 1234, 'season': 2, 'episode': 3},
        ],
      };
    } else if (path.endsWith('/shows/member')) {
      if (holdShowsMember != null) await holdShowsMember!.future;
      body = {
        'shows': [
          {
            'id': 42,
            'title': 'Some Show',
            'user': {'archived': false},
            'images': {'poster': 'https://x/p.jpg'},
          },
        ],
      };
    } else if (path.endsWith('/movies/member')) {
      body = {'movies': <dynamic>[]};
    } else if (path.endsWith('/shows/display')) {
      if (holdShowsDisplay != null) await holdShowsDisplay!.future;
      body = {
        'show': {
          'id': 42,
          'title': 'Some Show',
          'user': {'archived': false},
        },
      };
    } else if (path.endsWith('/movies/movie')) {
      if (holdMoviesMovie != null) await holdMoviesMovie!.future;
      body = {
        'movie': {
          'id': 99,
          'title': 'Some Movie',
          'user': {'state': 1},
        },
      };
    } else if (path.endsWith('/shows/show') && options.method == 'POST') {
      if (holdShowsShow != null) await holdShowsShow!.future;
      body = {'ok': true};
    } else {
      body = {'ok': true};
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
  late _RecordingAdapter adapter;
  late Dio dio;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('betaseries_test');
    Hive.init(dir.path);
    await BetaSeriesService.init();
    adapter = _RecordingAdapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  BetaSeriesService make({
    String apiKey = 'test-key',
    bool identityLoaded = true,
    bool isKids = false,
    bool incognito = false,
    String scope = 'account-a|profile-1',
    BetaSeriesCodeExchange? exchange,
  }) {
    return BetaSeriesService(
      dio,
      apiKey: apiKey,
      identityLoaded: () => identityLoaded,
      isKids: () => isKids,
      incognito: () => incognito,
      scopeKey: () => scope,
      exchangeCode: exchange ?? ((code) async => 'token-for-$code'),
      listenForLinks: false,
    );
  }

  Future<void> seedConnected(BetaSeriesService svc) async {
    await svc.importSession({
      'accessToken': 'seed-token',
      'viewerName': 'viewer7',
      'viewerAvatar': null,
    });
  }

  /// The scoped Hive prefix for [svc]'s scope, discovered from its keys.
  Future<String> scopePrefixOf(BetaSeriesService svc) async {
    await seedConnected(svc);
    final box = Hive.box(BetaSeriesService.boxName);
    final key = box.keys.firstWhere(
      (k) => '$k'.endsWith(':accessToken'),
    ) as String;
    return key.substring(0, key.length - ':accessToken'.length);
  }

  group('authorize + callback shape', () {
    test('authorize URL carries client_id and the exact redirect', () {
      final url = BetaSeriesService.authorizeUrl('KEY123');
      expect(url.scheme, 'https');
      expect(url.host, 'www.betaseries.com');
      expect(url.path, '/authorize');
      expect(url.queryParameters['client_id'], 'KEY123');
      expect(
        url.queryParameters['redirect_uri'],
        'hutatsu://auth/betaseries',
      );
      expect(Environment.betaSeriesRedirectUri, 'hutatsu://auth/betaseries');
      // The per-connect CSRF nonce rides along when connect() supplies it.
      final withState =
          BetaSeriesService.authorizeUrl('KEY123', state: 'nonce-1');
      expect(withState.queryParameters['state'], 'nonce-1');
    });

    test('callback parsing accepts only hutatsu://auth/betaseries?code=', () {
      expect(
        BetaSeriesService.callbackCode(
          Uri.parse('hutatsu://auth/betaseries?code=abc'),
        ),
        'abc',
      );
      for (final bad in [
        'hutatsu://auth/betaseries',
        'hutatsu://auth/betaseries?code=',
        'hutatsu://auth/other?code=abc',
        'hutatsu://betaseries?code=abc',
        'https://auth/betaseries?code=abc',
      ]) {
        expect(BetaSeriesService.callbackCode(Uri.parse(bad)), isNull,
            reason: bad);
      }
    });

    test('no build-time key means unconfigured and connect fails closed',
        () async {
      final svc = make(apiKey: '');
      expect(svc.isConfigured, isFalse);
      expect(await svc.connect(), isFalse);
      expect(svc.isConnected, isFalse);
      expect(adapter.requests, isEmpty);
    });
  });

  group('connect exchange (mock server seam)', () {
    /// Plant the marker + state nonce the way connect() does.
    Future<void> plantConnectMarker(
        Box box, String prefix, String state) async {
      await box.put(
        '$prefix:connectStartedAt',
        DateTime.now().millisecondsSinceEpoch,
      );
      await box.put('$prefix:connectState', state);
    }

    test('callback exchanges the code once and stores the token', () async {
      var exchanges = 0;
      final svc = make(exchange: (code) async {
        exchanges++;
        expect(code, 'code-1');
        return 'live-token';
      });
      // No started-connect marker yet: a stray callback is ignored.
      expect(
        await svc.handleCallback(
          Uri.parse('hutatsu://auth/betaseries?code=code-1'),
        ),
        isFalse,
      );
      expect(exchanges, 0);

      // Plant the marker the way connect() does, from a clean slate.
      final prefix = await scopePrefixOf(svc);
      await svc.disconnect();
      final box = Hive.box(BetaSeriesService.boxName);
      await plantConnectMarker(box, prefix, 'nonce-1');

      expect(
        await svc.handleCallback(
          Uri.parse('hutatsu://auth/betaseries?code=code-1&state=nonce-1'),
        ),
        isTrue,
      );
      expect(exchanges, 1);
      expect(svc.isConnected, isTrue);
      expect(svc.viewerName, 'viewer7');
      // Replay of the same callback link is refused (marker consumed).
      expect(
        await svc.handleCallback(
          Uri.parse('hutatsu://auth/betaseries?code=code-1&state=nonce-1'),
        ),
        isFalse,
      );
      expect(exchanges, 1);
    });

    test('failed exchange leaves the tracker disconnected', () async {
      final svc = make(exchange: (code) async => null);
      final prefix = await scopePrefixOf(svc);
      await svc.disconnect();
      final box = Hive.box(BetaSeriesService.boxName);
      await plantConnectMarker(box, prefix, 'nonce-2');
      expect(
        await svc.handleCallback(
          Uri.parse('hutatsu://auth/betaseries?code=x&state=nonce-2'),
        ),
        isFalse,
      );
      expect(svc.isConnected, isFalse);
    });

    test('S42 disconnect during exchange does not resurrect session',
        () async {
      final hold = Completer<void>();
      final svc = make(exchange: (code) async {
        await hold.future;
        return 'live-token';
      });
      final prefix = await scopePrefixOf(svc);
      await svc.disconnect();
      final box = Hive.box(BetaSeriesService.boxName);
      await plantConnectMarker(box, prefix, 'nonce-race');
      final callback = svc.handleCallback(
        Uri.parse('hutatsu://auth/betaseries?code=c&state=nonce-race'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await svc.disconnect();
      hold.complete();
      expect(await callback, isFalse,
          reason: 'disconnect wins over a late exchange');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(svc.isConnected, isFalse);
      expect(svc.viewerName, isNull,
          reason: 'no viewer residue after disconnect');
      expect(
        box.keys.where((k) => '$k'.endsWith(':accessToken')),
        isEmpty,
      );
    });

    test('S43 disconnect during importSession leaves no residue',
        () async {
      final svc = make();
      final prefix = await scopePrefixOf(svc);
      await svc.disconnect();
      final imp = svc.importSession({
        'accessToken': 'imp-token',
        'viewerName': 'Imp User',
        'viewerAvatar': 'https://x/a.png',
      });
      final dis = svc.disconnect();
      await Future.wait([imp, dis]);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final box = Hive.box(BetaSeriesService.boxName);
      expect(box.get('$prefix:accessToken'), isNull,
          reason: 'import must not resurrect after disconnect');
      expect(svc.viewerName, isNull);
      expect(svc.isConnected, isFalse);
    });

    test('S45 missing or mismatched state is a probe: marker and '
        'pending survive, legit callback still succeeds', () async {
      var exchanges = 0;
      final svc = make(exchange: (code) async {
        exchanges++;
        return 'live-token';
      });
      final prefix = await scopePrefixOf(svc);
      await svc.disconnect();
      final box = Hive.box(BetaSeriesService.boxName);
      await plantConnectMarker(box, prefix, 'nonce-3');

      // Forged probes (wrong state, missing state, missing code)
      // exchange nothing and must not consume the marker or kill
      // the pending connect — the bridge rule MAL/Simkl/MangaBaka
      // already follow (ignoredStateMismatch). Consuming the
      // marker here only let any app/page DoS the real flow.
      for (final probe in [
        'hutatsu://auth/betaseries?code=c&state=wrong',
        'hutatsu://auth/betaseries?code=c',
        'hutatsu://auth/betaseries?state=nonce-3',
        'hutatsu://auth/betaseries',
      ]) {
        expect(await svc.handleCallback(Uri.parse(probe)), isFalse,
            reason: probe);
      }
      expect(exchanges, 0);
      expect(svc.isConnected, isFalse);
      // The legitimate callback still owns the one-shot marker.
      expect(
        await svc.handleCallback(
          Uri.parse('hutatsu://auth/betaseries?code=c&state=nonce-3'),
        ),
        isTrue,
      );
      expect(exchanges, 1);
      expect(svc.isConnected, isTrue);
    });

    // S44: connect() must join an in-flight attempt like the other
    // trackers instead of overwriting its marker/state/pending, a
    // duplicate callback during the exchange must not kill the
    // pending connect, and a disconnect-during-exchange handler
    // must not resolve a reconnect's pending.
    Future<List<Uri>> mockLauncher() async {
      final launched = <Uri>[];
      const launcher = MethodChannel('plugins.flutter.io/url_launcher');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(launcher, (call) async {
        final args = call.arguments as Map;
        launched.add(Uri.parse(args['url'] as String));
        return true;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(launcher, null);
      });
      return launched;
    }

    test('S44 second connect joins the in-flight attempt', () async {
      final launched = await mockLauncher();
      var exchanges = 0;
      final svc = make(exchange: (code) async {
        exchanges++;
        return 'live-token';
      });
      final first = svc.connect();
      final second = svc.connect();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(launched, hasLength(1),
          reason: 'second tap joins, never overwrites state/pending');
      final state = launched.single.queryParameters['state'];
      expect(state, isNotNull);
      expect(
        await svc.handleCallback(
          Uri.parse('hutatsu://auth/betaseries?code=c&state=$state'),
        ),
        isTrue,
      );
      expect(await first.timeout(const Duration(seconds: 2)), isTrue);
      expect(await second.timeout(const Duration(seconds: 2)), isTrue);
      expect(exchanges, 1);
      expect(svc.isConnected, isTrue);
    });

    test('S44 duplicate callback during exchange does not kill pending',
        () async {
      final launched = await mockLauncher();
      final hold = Completer<void>();
      var exchanges = 0;
      final svc = make(exchange: (code) async {
        exchanges++;
        await hold.future;
        return 'live-token';
      });
      final connect = svc.connect();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final state = launched.single.queryParameters['state'];
      final uri =
          Uri.parse('hutatsu://auth/betaseries?code=c&state=$state');
      final callback = svc.handleCallback(uri);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(exchanges, 1, reason: 'exchange in flight');
      expect(await svc.handleCallback(uri), isFalse,
          reason: 'duplicate is refused one-shot');
      hold.complete();
      expect(await callback, isTrue);
      expect(await connect.timeout(const Duration(seconds: 2)), isTrue,
          reason: 'duplicate must not resolve the pending connect');
      expect(exchanges, 1);
      expect(svc.isConnected, isTrue);
    });

    test('S44 disconnect during exchange, reconnect survives old handler',
        () async {
      final launched = await mockLauncher();
      final hold = Completer<void>();
      var exchanges = 0;
      final svc = make(exchange: (code) async {
        exchanges++;
        if (exchanges == 1) await hold.future;
        return 'token-$exchanges';
      });
      final first = svc.connect();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final stateA = launched[0].queryParameters['state'];
      final callbackA = svc.handleCallback(
        Uri.parse('hutatsu://auth/betaseries?code=a&state=$stateA'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(exchanges, 1, reason: 'exchange A held');
      await svc.disconnect();
      expect(await first, isFalse);
      final second = svc.connect();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(launched, hasLength(2), reason: 'reconnect launches fresh');
      final stateB = launched[1].queryParameters['state'];
      expect(stateB, isNot(stateA));
      hold.complete();
      expect(await callbackA, isFalse,
          reason: 'disconnect wins over the late exchange A');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(
        await svc.handleCallback(
          Uri.parse('hutatsu://auth/betaseries?code=b&state=$stateB'),
        ),
        isTrue,
      );
      expect(await second.timeout(const Duration(seconds: 2)), isTrue,
          reason: 'old handler must not kill the reconnect');
      expect(svc.isConnected, isTrue);
    });

    test('S45 probes and stale callback do not kill the reconnect',
        () async {
      final launched = await mockLauncher();
      var exchanges = 0;
      final svc = make(exchange: (code) async {
        exchanges++;
        return 'token-';
      });
      final first = svc.connect();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final stateA = launched[0].queryParameters['state'];
      await svc.disconnect();
      expect(await first, isFalse);
      final second = svc.connect();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(launched, hasLength(2), reason: 'reconnect launches fresh');
      final stateB = launched[1].queryParameters['state'];
      expect(stateB, isNot(stateA));
      // Stale callback from attempt A arriving after the reconnect,
      // plus code-less probes: none may resolve pending B.
      for (final probe in [
        'hutatsu://auth/betaseries?code=a&state=$stateA',
        'hutatsu://auth/betaseries?state=$stateB',
        'hutatsu://auth/betaseries',
      ]) {
        expect(await svc.handleCallback(Uri.parse(probe)), isFalse,
            reason: probe);
      }
      expect(exchanges, 0);
      expect(
        await svc.handleCallback(
          Uri.parse('hutatsu://auth/betaseries?code=b&state=$stateB'),
        ),
        isTrue,
      );
      expect(await second.timeout(const Duration(seconds: 2)), isTrue,
          reason: 'stale/probe callbacks must not kill the reconnect');
      expect(exchanges, 1);
      expect(svc.isConnected, isTrue);
    });

    test('S46 provider error with correct state fails promptly, '
        'wrong-state error is a probe', () async {
      final launched = await mockLauncher();
      var exchanges = 0;
      final svc = make(exchange: (code) async {
        exchanges++;
        return 'live-token';
      });
      final connect = svc.connect();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final state = launched.single.queryParameters['state'];
      expect(state, isNotNull);
      // Forged error (wrong state) must not kill the pending
      // connect — the bridge rule (state checked before error).
      expect(
        await svc.handleCallback(Uri.parse(
            'hutatsu://auth/betaseries?error=access_denied&state=wrong')),
        isFalse,
      );
      expect(exchanges, 0);
      // The provider error answering THIS connect (state exact)
      // fails it promptly instead of waiting out the timeout.
      expect(
        await svc.handleCallback(Uri.parse(
            'hutatsu://auth/betaseries?error=access_denied&state=$state')),
        isFalse,
      );
      expect(await connect.timeout(const Duration(seconds: 2)), isFalse,
          reason: 'provider error must resolve pending promptly');
      expect(exchanges, 0);
      expect(svc.isConnected, isFalse);
    });
    test('S47 connect mark is a per-attempt identity and an '
        'unawaited disconnect does not kill the reconnect', () async {
      final launched = await mockLauncher();
      var exchanges = 0;
      final svc = make(exchange: (code) async {
        exchanges++;
        return 'token-';
      });
      Object? markOf() {
        final box = Hive.box(BetaSeriesService.boxName);
        final key = box.keys.firstWhere(
          (k) => '$k'.endsWith(':connectStartedAt'),
          orElse: () => null,
        );
        return key == null ? null : box.get(key);
      }

      final first = svc.connect();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final markA = markOf();
      // Do not await: the reconnect starts while disconnect's
      // purge is still in flight (the S46 family pattern).
      final dis = svc.disconnect();
      final second = svc.connect();
      await dis;
      expect(await first.timeout(const Duration(seconds: 2)), isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(launched, hasLength(2), reason: 'reconnect launches fresh');
      final markB = markOf();
      // Review46 window: connect wrote startedAt before state, so
      // a stale clear resuming between the reconnect's two puts
      // (same millisecond, state not yet present) could erase the
      // reconnect's startedAt. The mark must carry a per-attempt
      // nonce (AniList S46 pattern), never a bare millisecond.
      expect(markA, isA<String>(),
          reason: 'mark carries a per-attempt nonce, not just ms');
      expect(markB, isA<String>());
      expect(markB, isNot(markA));
      final stateB = launched[1].queryParameters['state'];
      expect(
        await svc.handleCallback(
          Uri.parse('hutatsu://auth/betaseries?code=b&state=$stateB'),
        ),
        isTrue,
      );
      expect(await second.timeout(const Duration(seconds: 2)), isTrue,
          reason: 'unawaited disconnect must not kill the reconnect');
      expect(exchanges, 1);
      expect(svc.isConnected, isTrue);
    });
  });

  group('gate + scoping + purge', () {
    test('Kids profile fails closed for connect and writes', () async {
      final svc = make(isKids: true);
      await seedConnected(svc); // import is gated too: nothing stored
      expect(svc.isConnected, isFalse);
      expect(await svc.connect(), isFalse);
      await svc.scrobble(title: 'Some Show', episode: 1);
      expect(adapter.requests, isEmpty);
    });

    test('unloaded identity fails closed', () async {
      final svc = make(identityLoaded: false);
      await seedConnected(svc);
      expect(svc.isConnected, isFalse);
      expect(await svc.connect(), isFalse);
      expect(await svc.fetchList(), isEmpty);
      expect(adapter.requests, isEmpty);
    });

    test('token is per account+profile; other scope sees disconnected',
        () async {
      final a = make(scope: 'account-a|profile-1');
      await seedConnected(a);
      expect(a.isConnected, isTrue);
      final b = make(scope: 'account-a|profile-2');
      expect(b.isConnected, isFalse);
      final c = make(scope: 'account-b|profile-1');
      expect(c.isConnected, isFalse);
    });

    test('disconnect purges only this scope', () async {
      final a = make(scope: 'account-a|profile-1');
      final b = make(scope: 'account-a|profile-2');
      await seedConnected(a);
      await seedConnected(b);
      await a.disconnect();
      expect(a.isConnected, isFalse);
      expect(b.isConnected, isTrue);
      final box = Hive.box(BetaSeriesService.boxName);
      final tokenKeys =
          box.keys.where((k) => '$k'.endsWith(':accessToken')).toList();
      expect(tokenKeys, hasLength(1));
    });

    test('incognito token is session-only and never exported', () async {
      final svc = make(incognito: true);
      await seedConnected(svc);
      expect(svc.isConnected, isTrue);
      expect(svc.exportSession(), isNull);
      final box = Hive.box(BetaSeriesService.boxName);
      expect(
        box.keys.where((k) => '$k'.endsWith(':accessToken')),
        isEmpty,
        reason: 'incognito must not persist the token',
      );
      await svc.disconnect();
      expect(svc.isConnected, isFalse);
    });
  });

  group('API operations + headers', () {
    test('headers carry key, version and bearer token — never in URL',
        () async {
      final svc = make();
      await seedConnected(svc);
      await svc.searchEntries('Some', kind: MediaKind.tv);
      final req = adapter.requests.single;
      expect(req.headers['X-BetaSeries-Key'], 'test-key');
      expect(req.headers['X-BetaSeries-Version'], '3.0');
      expect(req.headers['Authorization'], 'Bearer seed-token');
      expect(req.uri.toString(), isNot(contains('seed-token')));
      expect(req.uri.path, '/shows/search');
    });

    test('mark episode watched resolves show then posts episode id',
        () async {
      final svc = make();
      await seedConnected(svc);
      final ok = await svc.markEpisodeWatched(
        title: 'Some Show',
        season: 2,
        episode: 3,
        generation: svc.loginGeneration,
      );
      expect(ok, isTrue);
      final paths = adapter.requests.map((r) => r.uri.path).toList();
      expect(paths, ['/shows/search', '/shows/episodes', '/episodes/watched']);
      final post = adapter.requests.last;
      expect(post.method, 'POST');
      expect((post.data as Map)['id'], 1234);
    });

    test('mark movie watched posts state=1', () async {
      final svc = make();
      await seedConnected(svc);
      final ok = await svc.markMovieWatched(
          title: 'Some Movie', generation: svc.loginGeneration);
      expect(ok, isTrue);
      final post = adapter.requests.last;
      expect(post.uri.path, '/movies/movie');
      expect((post.data as Map)['id'], 99);
      expect((post.data as Map)['state'], 1);
    });

    test('searchEntries maps shows and movies, manga is empty', () async {
      final svc = make();
      await seedConnected(svc);
      final shows = await svc.searchEntries('Some', kind: MediaKind.tv);
      expect(shows.single.title, 'Some Show');
      expect(shows.single.id, '42');
      final movies = await svc.searchEntries('Some', kind: MediaKind.movie);
      expect(movies.single.title, 'Some Movie');
      expect(await svc.searchEntries('Some', kind: MediaKind.manga), isEmpty);
    });
  });

  group('S48 malformed relay import + poisoned box', () {
    test('non-string token rejected without throwing or storing', () async {
      final svc = make();
      await svc.importSession({'accessToken': 123, 'viewerName': 'v'});
      expect(svc.isConnected, isFalse);
      expect(svc.viewerName, isNull);
    });

    test('non-string viewer dropped, valid token kept fail-closed',
        () async {
      final svc = make();
      await svc.importSession({
        'accessToken': 'tok',
        'viewerName': 7,
        'viewerAvatar': true,
      });
      expect(svc.viewerName, isNull);
      expect(svc.isConnected, isFalse);
    });

    test('poisoned box values fail closed instead of throwing', () async {
      final svc = make();
      final prefix = await scopePrefixOf(svc);
      final box = Hive.box(BetaSeriesService.boxName);
      await box.put('$prefix:accessToken', 123);
      await box.put('$prefix:viewerName', 7);
      await box.put('$prefix:autoSync', 'yes');
      expect(svc.isConnected, isFalse);
      expect(svc.viewerName, isNull);
      expect(svc.autoSync, isTrue);
    });

    test('S49 empty viewerName is no viewer', () async {
      final svc = make();
      await svc.importSession({'accessToken': 'tok', 'viewerName': ''});
      expect(svc.viewerName, isNull);
      expect(svc.isConnected, isFalse);
    });

    test('S50 whitespace viewer/token is no viewer/token', () async {
      final svc = make();
      await svc.importSession({'accessToken': 'tok', 'viewerName': '  '});
      expect(svc.viewerName, isNull);
      expect(svc.isConnected, isFalse);
      await svc.importSession({'accessToken': ' ', 'viewerName': 'v'});
      expect(svc.viewerName, isNull,
          reason: 'whitespace token rejected, nothing stored');
    });

    test('S49 exportSession exports only type-safe values', () async {
      final svc = make();
      final prefix = await scopePrefixOf(svc);
      final box = Hive.box(BetaSeriesService.boxName);
      await box.put('$prefix:viewerAvatar', true);
      final exported = svc.exportSession();
      expect(exported?['accessToken'], 'seed-token');
      expect(exported?['viewerName'], 'viewer7');
      expect(exported?['viewerAvatar'], isNull);
    });

    test('S51 padded token/viewer normalised (incl incognito)', () async {
      final svc = make();
      await svc.importSession({
        'accessToken': '  tok  ',
        'viewerName': '  Alice  ',
        'viewerAvatar': ' https://x/a.jpg ',
      });
      expect(svc.viewerName, 'Alice');
      expect(svc.exportSession()?['accessToken'], 'tok');
      expect(svc.exportSession()?['viewerName'], 'Alice');
      final inc = make(incognito: true);
      await inc.importSession({
        'accessToken': '  tok  ',
        'viewerName': '  Alice  ',
      });
      expect(inc.viewerName, 'Alice');
      expect(inc.isConnected, isTrue);
      expect(inc.exportSession(), isNull);
    });

    test('S51 import aborted by connect restores old session', () async {
      const launcher = MethodChannel('plugins.flutter.io/url_launcher');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(launcher, (_) async => true);
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(launcher, null);
      });
      final svc = make();
      final prefix = await scopePrefixOf(svc);
      final box = Hive.box(BetaSeriesService.boxName);
      final imp = svc.importSession({'accessToken': 'new-token'});
      final connect = svc.connect();
      await imp;
      expect(box.get('$prefix:accessToken'), 'seed-token');
      expect(box.get('$prefix:viewerName'), 'viewer7');
      await svc.disconnect();
      expect(await connect.timeout(const Duration(seconds: 2)), isFalse);
    });

    test('S51 disconnect during import over old session wins', () async {
      final svc = make();
      final prefix = await scopePrefixOf(svc);
      final imp = svc.importSession({'accessToken': 'new-token'});
      final dis = svc.disconnect();
      await Future.wait([imp, dis]);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final box = Hive.box(BetaSeriesService.boxName);
      expect(box.get('$prefix:accessToken'), isNull);
      expect(svc.viewerName, isNull);
      expect(svc.isConnected, isFalse);
    });

    test('S52 apiHeaders whitespace token carries no Authorization',
        () async {
      expect(
        BetaSeriesService.apiHeaders('k', '   '),
        isNot(contains('Authorization')),
      );
      expect(
        BetaSeriesService.apiHeaders('k', '  tok  ')['Authorization'],
        'Bearer tok',
      );
      expect(
        BetaSeriesService.apiHeaders('k', null),
        isNot(contains('Authorization')),
      );
    });

    test('S52 whitespace/padded exchange token rejected/trimmed', () async {
      const launcher = MethodChannel('plugins.flutter.io/url_launcher');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(launcher, (_) async => true);
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(launcher, null);
      });
      final svc = make(exchange: (code) async => '   ');
      final prefix = await scopePrefixOf(svc);
      await svc.disconnect();
      final box = Hive.box(BetaSeriesService.boxName);
      await box.put(
        '$prefix:connectStartedAt',
        DateTime.now().millisecondsSinceEpoch,
      );
      await box.put('$prefix:connectState', 'nonce-ws');
      expect(
        await svc.handleCallback(
          Uri.parse('hutatsu://auth/betaseries?code=x&state=nonce-ws'),
        ),
        isFalse,
      );
      expect(svc.isConnected, isFalse);
      expect(box.get('$prefix:accessToken'), isNull);

      final svc2 = make(exchange: (code) async => '  live-token  ');
      final prefix2 = await scopePrefixOf(svc2);
      await svc2.disconnect();
      await box.put(
        '$prefix2:connectStartedAt',
        DateTime.now().millisecondsSinceEpoch,
      );
      await box.put('$prefix2:connectState', 'nonce-pad');
      expect(
        await svc2.handleCallback(
          Uri.parse('hutatsu://auth/betaseries?code=x&state=nonce-pad'),
        ),
        isTrue,
      );
      expect(box.get('$prefix2:accessToken'), 'live-token');
      expect(svc2.isConnected, isTrue);
    });
  });

  test('S54 viewer fallback skips mistyped login, trims avatar', () async {
    adapter.memberOverride = {
      'id': 7,
      'login': 123,
      'name': '  Beta User  ',
      'username': 'betauser',
      'avatar': '  https://x/a.png  ',
    };
    final svc = make();
    final prefix = await scopePrefixOf(svc);
    await svc.disconnect();
    await svc.importSession({'accessToken': 'seed-token'});
    final box = Hive.box(BetaSeriesService.boxName);
    await box.put('$prefix:connectStartedAt',
        DateTime.now().millisecondsSinceEpoch);
    await box.put('$prefix:connectState', 'nonce-s54');
    expect(
      await svc.handleCallback(
          Uri.parse('hutatsu://auth/betaseries?code=x&state=nonce-s54')),
      isTrue,
    );
    expect(svc.viewerName, 'Beta User');
    expect(box.get('$prefix:viewerAvatar'), 'https://x/a.png');
  });

  test('S55 whitespace avatar clears retained avatar', () async {
    adapter.memberOverride = {
      'id': 7,
      'login': 'betauser',
      'avatar': '   ',
    };
    adapter.holdMember = Completer<void>();
    final svc = make();
    final prefix = await scopePrefixOf(svc);
    await svc.disconnect();
    await svc.importSession({'accessToken': 'seed-token'});
    final box = Hive.box(BetaSeriesService.boxName);
    await box.put('$prefix:connectStartedAt',
        DateTime.now().millisecondsSinceEpoch);
    await box.put('$prefix:connectState', 'nonce-s55');
    final callback = svc.handleCallback(
        Uri.parse('hutatsu://auth/betaseries?code=x&state=nonce-s55'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await box.put('$prefix:viewerAvatar', 'https://x/old.png');
    adapter.holdMember!.complete();
    expect(await callback, isTrue);
    expect(svc.viewerName, 'betauser');
    expect(box.get('$prefix:viewerAvatar'), isNull,
        reason: 'whitespace avatar must not pair new name with old avatar');
  });

  test('S56 mixed whitespace/absent/mistyped name fields clear pair',
      () async {
    // Decision pin (review55 jarum 3): one explicit whitespace
    // name field is an identity statement and clears the retained
    // pair even when sibling fields are absent/mistyped; purely
    // absent/mistyped fields retain (broken response).
    adapter.memberOverride = {'id': 7, 'login': '   ', 'username': 123};
    adapter.holdMember = Completer<void>();
    final svc = make();
    final prefix = await scopePrefixOf(svc);
    await svc.disconnect();
    await svc.importSession({'accessToken': 'seed-token'});
    final box = Hive.box(BetaSeriesService.boxName);
    await box.put('$prefix:connectStartedAt',
        DateTime.now().millisecondsSinceEpoch);
    await box.put('$prefix:connectState', 'nonce-s56');
    final callback = svc.handleCallback(
        Uri.parse('hutatsu://auth/betaseries?code=x&state=nonce-s56'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await box.put('$prefix:viewerName', 'Old Beta');
    await box.put('$prefix:viewerAvatar', 'https://x/old.png');
    adapter.holdMember!.complete();
    // No valid name: callback reports not-connected (viewer null).
    expect(await callback, isFalse);
    expect(box.get('$prefix:viewerName'), isNull,
        reason: 'explicit whitespace among absent/mistyped clears name');
    expect(box.get('$prefix:viewerAvatar'), isNull,
        reason: 'explicit whitespace among absent/mistyped clears avatar');
  });

  test('S57 rollback after disconnect keeps new owner viewer', () async {
    // Review56 jarum 1: rollback cabang stored==null menghapus
    // viewer membabi-buta (residu S42). Pemilik baru mendarat
    // sesudah disconnect, sebelum rollback jalan: viewer-nya
    // tidak boleh ikut terhapus.
    adapter.holdMember = Completer<void>();
    final svc = make();
    final prefix = await scopePrefixOf(svc);
    await svc.disconnect();
    await svc.importSession({'accessToken': 'seed-token'});
    final box = Hive.box(BetaSeriesService.boxName);
    await box.put('$prefix:connectStartedAt',
        DateTime.now().millisecondsSinceEpoch);
    await box.put('$prefix:connectState', 'nonce-s57');
    final callback = svc.handleCallback(
        Uri.parse('hutatsu://auth/betaseries?code=x&state=nonce-s57'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await svc.disconnect();
    await box.put('$prefix:viewerName', 'New Beta');
    await box.put('$prefix:viewerAvatar', 'https://x/new.png');
    adapter.holdMember!.complete();
    expect(await callback, isFalse);
    expect(box.get('$prefix:accessToken'), isNull);
    expect(box.get('$prefix:viewerName'), 'New Beta',
        reason: 'rollback must not blind-delete a new owner viewer');
    expect(box.get('$prefix:viewerAvatar'), 'https://x/new.png',
        reason: 'rollback must not blind-delete a new owner avatar');
  });

  test('S58 removeFromList does not delete with a new owner token',
      () async {
    // Review57 jarum 1 family: Beta _delete re-read _token after
    // the resolve await, so a reconnect mid-resolve deleted the
    // entry from the NEW account. Capture + abort fail-closed.
    adapter.holdSearch = Completer<void>();
    final svc = make();
    await seedConnected(svc);
    final removal = svc.removeFromList(title: 'Some Show');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await svc.importSession(
        {'accessToken': 'new-token', 'viewerName': 'New Beta'});
    adapter.holdSearch!.complete();
    await expectLater(removal, throwsA(isA<TrackerWriteException>()));
    expect(adapter.requests.where((r) => r.method == 'DELETE'), isEmpty,
        reason: 'DELETE must not run under the new owner token');
  });

  test('S58 markEpisodeWatched does not post with a new owner token',
      () async {
    adapter.holdEpisodes = Completer<void>();
    final svc = make();
    await seedConnected(svc);
    final write = svc.markEpisodeWatched(
        title: 'Some Show',
        season: 2,
        episode: 3,
        generation: svc.loginGeneration);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await svc.importSession(
        {'accessToken': 'new-token', 'viewerName': 'New Beta'});
    adapter.holdEpisodes!.complete();
    expect(await write, isFalse);
    expect(
      adapter.requests.where((r) => r.uri.path.endsWith('/episodes/watched')),
      isEmpty,
      reason: 'watched POST must not run under the new owner token',
    );
  });

  test('S58 same-valued import during fetch rollback is fail-closed pin',
      () async {
    // Review57 jarum 3: a new owner session with the exact same
    // token+viewer values is indistinguishable by value-match
    // without a per-key generation marker (S57 decision, same
    // as MangaBaka refresh pin). Rollback deletes fail-closed;
    // reconnect re-authenticates. Marker stays on the board.
    adapter.holdMember = Completer<void>();
    final svc = make();
    final prefix = await scopePrefixOf(svc);
    await svc.disconnect();
    await svc.importSession({'accessToken': 'seed-token'});
    final box = Hive.box(BetaSeriesService.boxName);
    await box.put('$prefix:connectStartedAt',
        DateTime.now().millisecondsSinceEpoch);
    await box.put('$prefix:connectState', 'nonce-s58');
    final callback = svc.handleCallback(
        Uri.parse('hutatsu://auth/betaseries?code=x&state=nonce-s58'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await svc.importSession(
        {'accessToken': 'token-for-x', 'viewerName': 'Same Beta'});
    adapter.holdMember!.complete();
    expect(await callback, isFalse);
    expect(box.get('$prefix:accessToken'), isNull,
        reason: 'same-valued token rollback is fail-closed');
    expect(box.get('$prefix:viewerName'), isNull,
        reason: 'same-valued viewer rollback is fail-closed');
  });

  test('S59 tokenUsed is required, never null-recaptured (source gate)', () {
    // Review58 jarum 1: _tokenStillCurrent(null) passed and the
    // header fell back to the CURRENT token, so a future
    // multi-step caller forgetting to thread tokenUsed would
    // silently go cross-account again; MangaBaka _patch had the
    // same recapture shape. tokenUsed is now a required
    // non-null parameter everywhere internal — this gate reds
    // if the nullable/recapture shape returns.
    final beta =
        File('lib/core/tracker/betaseries_service.dart').readAsStringSync();
    expect(beta.contains('String? tokenUsed'), isFalse,
        reason: 'Beta tokenUsed must stay required non-null');
    expect(beta.contains('tokenUsed ?? _token'), isFalse,
        reason: 'Beta header must never re-read the current token');
    expect(beta.contains('tokenUsed == null ||'), isFalse,
        reason: 'null tokenUsed must not pass the currency check');
    final manga =
        File('lib/core/tracker/mangabaka_service.dart').readAsStringSync();
    expect(manga.contains('tokenUsed ??='), isFalse,
        reason: 'MangaBaka _patch must never recapture the token');
    expect(manga.contains('{Object? tokenUsed}'), isFalse,
        reason: 'MangaBaka _patch tokenUsed must stay required');
  });


  test('S60 source gate spacing-tolerant, first step checked', () {
    // Review59 jarum 1: the S59 gate matched exact strings, so
    // equivalent shapes (spaced `String ? tokenUsed`,
    // `tokenUsed ??= _token` in Beta, brace-less
    // `Object? tokenUsed` in MangaBaka) slipped past it.
    // Review59 jarum 3: updateEntry's first step had no written
    // currency check. Regex gate + mutant samples pin both.
    final beta =
        File('lib/core/tracker/betaseries_service.dart').readAsStringSync();
    final manga =
        File('lib/core/tracker/mangabaka_service.dart').readAsStringSync();
    final betaForbidden = <RegExp>[
      RegExp(r'String\s*\?\s*tokenUsed'),
      RegExp(r'tokenUsed\s*\?\?=?'),
      RegExp(r'tokenUsed\s*==\s*null\s*\|\|'),
    ];
    final mangaForbidden = <RegExp>[
      RegExp(r'Object\s*\?\s*tokenUsed'),
      RegExp(r'tokenUsed\s*\?\?=?'),
    ];
    expect(betaForbidden[0].hasMatch('String ? tokenUsed'), isTrue,
        reason: 'mutant: spaced nullable must match');
    expect(betaForbidden[1].hasMatch('tokenUsed ??= _token'), isTrue,
        reason: 'mutant: Beta recapture must match');
    expect(mangaForbidden[0].hasMatch('Object? tokenUsed'), isTrue,
        reason: 'mutant: brace-less nullable must match');
    expect(mangaForbidden[1].hasMatch('tokenUsed??=_box.get(x)'), isTrue,
        reason: 'mutant: tight recapture must match');
    for (final p in betaForbidden) {
      expect(p.hasMatch(beta), isFalse, reason: 'Beta forbidden shape: $p');
    }
    for (final p in mangaForbidden) {
      expect(p.hasMatch(manga), isFalse,
          reason: 'MangaBaka forbidden shape: $p');
    }
    expect(
      RegExp(r'if \(status != null &&\s*_tokenStillCurrent\(tokenUsed\)\)')
          .hasMatch(beta),
      isTrue,
      reason: 'updateEntry first step must check currency in writing',
    );
  });

  test('S59 updateEntry swap between steps skips later steps', () async {
    // Review58 jarum 3: inter-step safety relies on the
    // synchronous check->call segment in updateEntry (no await
    // between _tokenStillCurrent and invoking the next step,
    // which captures its own token at entry). Pin it: the
    // status POST is held, the account swaps, and the progress
    // step must not run under the new owner.
    adapter.holdShowsShow = Completer<void>();
    final svc = make();
    await seedConnected(svc);
    final write = svc.updateEntry(
      title: 'Some Show',
      status: WatchStatus.watching,
      progress: 3,
    );
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc.importSession(
        {'accessToken': 'new-token', 'viewerName': 'New Beta'});
    adapter.holdShowsShow!.complete();
    await write;
    expect(
      adapter.requests.where((r) => r.uri.path.contains('/episodes')),
      isEmpty,
      reason: 'progress step must not run after a mid-update swap',
    );
    expect(
      adapter.requests.where(
          (r) => r.headers['Authorization'] == 'Bearer new-token'),
      isEmpty,
      reason: 'no request may ride the new owner token',
    );
  });

  test('S60 fetchList swap mid-flight returns no old list', () async {
    // S60 audit: Beta fetchList used the shows response after a
    // mid-flight account swap (only later _get calls were
    // currency-blocked), returning the old account's list under
    // the new owner. Fail closed with an empty list instead.
    adapter.holdShowsMember = Completer<void>();
    final svc = make();
    await seedConnected(svc);
    final fetch = svc.fetchList();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc.importSession(
        {'accessToken': 'new-token', 'viewerName': 'New Beta'});
    adapter.holdShowsMember!.complete();
    expect(await fetch, isEmpty,
        reason: 'old account list must not render under the new owner');
  });

  test('S61 source gate comment/paren/rename-tolerant', () {
    // Review60 jarum 2: the S60 regex gate could be slipped by
    // equivalent shapes — a block comment between tokens
    // (`String? /*c*/ tokenUsed`, `tokenUsed /*c*/ ??=`),
    // parentheses (`(tokenUsed) ?? _token`), or renaming the
    // parameter (`capturedUsed`). Compile-required non-null
    // stays the primary defence; this second layer now
    // tolerates comments/parens and any *Used capture name.
    // A rename to a name without the Used suffix remains
    // outside any source gate's reach (legit `String? token`
    // header params exist) — acknowledged limit, not hidden.
    // The first-step pin also tolerates a line break before
    // && (S60 pin red-falsed on formatting, safe direction).
    final beta =
        File('lib/core/tracker/betaseries_service.dart').readAsStringSync();
    final manga =
        File('lib/core/tracker/mangabaka_service.dart').readAsStringSync();
    const sep = r'(?:\s|/\*.*?\*/)*';
    final forbidden = <RegExp>[
      RegExp('String$sep\\?$sep' r'\w*Used\b', dotAll: true),
      RegExp('Object$sep\\?$sep' r'\w*Used\b', dotAll: true),
      RegExp(r'\(?' '$sep' r'\w*Used' '$sep' r'\)?' '$sep' r'\?\?=?',
          dotAll: true),
      RegExp(r'\(?' '$sep' r'\w*Used' '$sep' r'\)?' '$sep'
          r'==\s*null\s*\|\|',
          dotAll: true),
    ];
    // Mutants that slipped the S60 gate now match.
    final s60 = RegExp(r'String\s*\?\s*tokenUsed');
    expect(s60.hasMatch('String? /*c*/ tokenUsed'), isFalse,
        reason: 'mutant slipped S60: comment between tokens');
    for (final mutant in [
      'String? /*c*/ tokenUsed',
      'Object? /*x*/ authUsed',
      'String? capturedUsed',
      'tokenUsed /*c*/ ??= _token',
      '(tokenUsed) ?? _token',
      'capturedUsed ??= _token',
      '(capturedUsed) == null || true',
    ]) {
      expect(forbidden.any((p) => p.hasMatch(mutant)), isTrue,
          reason: 'mutant must match S61 gate: $mutant');
    }
    for (final src in [beta, manga]) {
      for (final p in forbidden) {
        expect(p.hasMatch(src), isFalse, reason: 'forbidden shape: $p');
      }
    }
    final firstStep = RegExp(
        r'if\s*\(\s*status\s*!=\s*null\s*&&\s*_tokenStillCurrent\s*\(\s*tokenUsed\s*\)\s*\)');
    expect(
        firstStep.hasMatch(
            'if (status != null\n        && _tokenStillCurrent(tokenUsed)) {'),
        isTrue,
        reason: 'mutant: line break before && must still pin');
    expect(firstStep.hasMatch(beta), isTrue,
        reason: 'updateEntry first step must check currency in writing');
  });

  test('S61 fetchEntry show swap mid-flight returns no old entry',
      () async {
    // Review60 jarum 1: Beta fetchEntry checked currency only
    // before the request (_get); a swap while /shows/display
    // was in flight returned the old account's status/onList
    // under the new owner (fetchList pre-S60 shape).
    adapter.holdShowsDisplay = Completer<void>();
    final svc = make();
    await seedConnected(svc);
    final fetch = svc.fetchEntry(title: 'Some Show', kind: MediaKind.tv);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc.importSession(
        {'accessToken': 'new-token', 'viewerName': 'New Beta'});
    adapter.holdShowsDisplay!.complete();
    expect(await fetch, isNull,
        reason: 'old account entry must not render under the new owner');
  });

  test('S61 fetchEntry movie swap mid-flight returns no old entry',
      () async {
    adapter.holdMoviesMovie = Completer<void>();
    final svc = make();
    await seedConnected(svc);
    final fetch =
        svc.fetchEntry(title: 'Some Movie', kind: MediaKind.movie);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc.importSession(
        {'accessToken': 'new-token', 'viewerName': 'New Beta'});
    adapter.holdMoviesMovie!.complete();
    expect(await fetch, isNull,
        reason: 'old account entry must not render under the new owner');
  });

  test('S62 fetchEntry same-value swap returns no old entry', () async {
    // Review61 jarum62: the S61 guard compares token VALUE, so a
    // disconnect + re-import of the identical token mid-flight
    // passed it. The login-generation marker must fail closed.
    adapter.holdShowsDisplay = Completer<void>();
    final svc = make();
    await seedConnected(svc);
    final fetch = svc.fetchEntry(title: 'Some Show', kind: MediaKind.tv);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc.disconnect();
    await seedConnected(svc);
    adapter.holdShowsDisplay!.complete();
    expect(await fetch, isNull,
        reason: 'same-value re-login mid-flight must fail closed');
  });

  test('S62 source gate line-comment/double-paren/cast/rename2', () {
    // Review61 jarum62: shapes that still slipped the S61 gate —
    // a line comment between tokens, double parentheses, a cast,
    // and renames where Used is not the suffix (tokenUsed2,
    // usedToken). Compile-required non-null stays primary; a
    // rename with no Used substring at all remains outside any
    // source gate's reach (acknowledged S61 limit).
    final beta =
        File('lib/core/tracker/betaseries_service.dart').readAsStringSync();
    final manga =
        File('lib/core/tracker/mangabaka_service.dart').readAsStringSync();
    const sep = r'(?:\s|/\*.*?\*/|//[^\n]*\n?)*';
    const name = r'\w*[Uu]sed\w*';
    const open = r'(?:\(' + sep + r')*';
    const close = r'(?:' + sep + r'\))*';
    final forbidden = <RegExp>[
      RegExp('String$sep\\?$sep$name\\b', dotAll: true),
      RegExp('Object$sep\\?$sep$name\\b', dotAll: true),
      RegExp(open + name + close + sep + r'\?\?=?', dotAll: true),
      RegExp(open + name + sep + r'as\s+[\w?<>]+' + close + sep + r'\?\?',
          dotAll: true),
      RegExp(open + name + close + sep + r'==\s*null\s*\|\|',
          dotAll: true),
    ];
    // Mutants that slipped the S61 gate now match.
    const s61sep = r'(?:\s|/\*.*?\*/)*';
    final s61 = <RegExp>[
      RegExp('String$s61sep\\?$s61sep' r'\w*Used\b', dotAll: true),
      RegExp(r'\(?' '$s61sep' r'\w*Used' '$s61sep' r'\)?' '$s61sep'
          r'\?\?=?',
          dotAll: true),
    ];
    for (final mutant in [
      'String? // c\n tokenUsed',
      '((tokenUsed)) ?? _token',
      '(tokenUsed as String?) ?? _token',
      'String? tokenUsed2',
      'String? usedToken',
      'tokenUsed2 ??= _token',
      'usedToken ?? _token',
      '((capturedUsed)) == null || true',
    ]) {
      expect(s61.any((p) => p.hasMatch(mutant)), isFalse,
          reason: 'mutant slipped S61: $mutant');
      expect(forbidden.any((p) => p.hasMatch(mutant)), isTrue,
          reason: 'mutant must match S62 gate: $mutant');
    }
    for (final src in [beta, manga]) {
      for (final p in forbidden) {
        expect(p.hasMatch(src), isFalse, reason: 'forbidden shape: $p');
      }
    }
    // First-step pin tolerates a comment between tokens too.
    final firstStep = RegExp(r'if\s*\(\s*status\s*!=\s*null' +
        sep +
        r'&&' +
        sep +
        r'_tokenStillCurrent\s*\(\s*tokenUsed\s*\)\s*\)',
        dotAll: true);
    expect(
        firstStep.hasMatch(
            'if (status != null /*c*/ && _tokenStillCurrent(tokenUsed)) {'),
        isTrue,
        reason: 'mutant: comment before && must still pin');
    expect(firstStep.hasMatch(beta), isTrue,
        reason: 'updateEntry first step must check currency in writing');
  });

  test('S63 fetchList same-value swap returns no old list', () async {
    adapter.holdShowsMember = Completer<void>();
    final svc = make();
    await seedConnected(svc);
    final fetch = svc.fetchList();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc.disconnect();
    await seedConnected(svc);
    adapter.holdShowsMember!.complete();
    expect(await fetch, isEmpty,
        reason: 'same-value re-login mid-flight must fail closed');
  });

  test('S63 updateEntry same-value swap between steps stops writes',
      () async {
    adapter.holdShowsShow = Completer<void>();
    final svc = make();
    await seedConnected(svc);
    final write = svc.updateEntry(
        title: 'Some Show',
        status: WatchStatus.watching,
        progress: 3,
        kind: MediaKind.tv);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    await svc.disconnect();
    await seedConnected(svc);
    adapter.holdShowsShow!.complete();
    await write;
    expect(
        adapter.requests
            .where((r) => r.uri.path.endsWith('/shows/episodes')),
        isEmpty,
        reason: 'progress step must not run for the old session');
  });
}
