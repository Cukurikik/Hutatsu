import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/environment.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/tracker/mangabaka_service.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/tracker/tracker_hub.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';
import 'package:hutatsu/features/home/cubit/tracker_home_rows.dart';

/// MangaBaka is the only PUBLIC OAuth client of the four trackers — PKCE, no
/// secret — so the verifier/challenge maths is ours to get right, not a
/// library's. The rest covers the tolerance the interface demands: reads are
/// best-effort and must never throw.

class _Hold401Adapter implements HttpClientAdapter {
  final Completer<void> hold = Completer<void>();

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await hold.future;
    return ResponseBody.fromString(
      '{}',
      401,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

/// S58: records requests; PATCH and series search can be held so a
/// reconnect (token swap) lands mid-flight.
class _S58Adapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  Completer<void>? holdPatch;
  Completer<void>? holdSearch;
  Completer<void>? holdList;
  Completer<void>? holdSeries;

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
    var status = 200;
    Object body = {'ok': true};
    if (options.method == 'PATCH') {
      if (holdPatch != null) await holdPatch!.future;
      status = 404;
      body = {'error': 'not in library'};
    } else if (path.endsWith('/series/search')) {
      if (holdSearch != null) await holdSearch!.future;
      body = {
        'data': [
          {'id': 725, 'title': 'One Punch Man', 'type': 'manga'},
        ],
      };
    } else if (path.endsWith('/my/library')) {
      if (holdList != null) await holdList!.future;
      body = {
        'data': [
          {
            'state': 'reading',
            'progress_chapter': 3,
            'Series': {'id': 725, 'title': 'One Punch Man', 'type': 'manga'},
          },
        ],
      };
    } else if (path.contains('/my/library/')) {
      body = {
        'data': {'state': 'reading', 'progress_chapter': 3},
      };
    } else if (path.contains('/series/')) {
      if (holdSeries != null) await holdSeries!.future;
      body = {
        'data': {'id': 725, 'title': 'One Punch Man', 'total_chapters': 100},
      };
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late MangaBakaService svc;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mangabaka_test');
    Hive.init(dir.path);
    await MangaBakaService.init();
    svc = MangaBakaService(Dio());
  });

  tearDown(() async {
    svc.dispose();
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  group('PKCE', () {
    test('the verifier is RFC 7636 legal and different every time', () {
      final a = MangaBakaService.newVerifier();
      final b = MangaBakaService.newVerifier();
      expect(a, isNot(b), reason: 'reusing one would defeat PKCE entirely');
      for (final v in [a, b]) {
        expect(v.length, greaterThanOrEqualTo(43));
        expect(v.length, lessThanOrEqualTo(128));
        expect(RegExp(r'^[A-Za-z0-9\-._~]+$').hasMatch(v), isTrue,
            reason: 'unreserved characters only: $v');
      }
    });

    test('the challenge is unpadded base64url of SHA-256, as S256 requires',
        () {
      const v = 'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk';
      final expected =
          base64Url.encode(sha256.convert(ascii.encode(v)).bytes)
              .replaceAll('=', '');
      final got = MangaBakaService.challengeFor(v);
      expect(got, expected);
      expect(got.contains('='), isFalse, reason: 'padding breaks S256');
      expect(got, isNot(v), reason: 'sending the verifier itself is the bug');
    });
  });

  group('status mapping', () {
    test('reading maps to watching — the wording differs, the meaning does not',
        () {
      expect(MangaBakaService.statusFrom('reading'), WatchStatus.watching);
      expect(MangaBakaService.statusFrom('completed'), WatchStatus.completed);
      expect(MangaBakaService.statusFrom('on_hold'), WatchStatus.paused);
      expect(MangaBakaService.statusFrom('dropped'), WatchStatus.dropped);
    });

    test('case and whitespace do not decide it', () {
      expect(MangaBakaService.statusFrom('  READING '), WatchStatus.watching);
    });

    test('an unknown status falls back instead of throwing', () {
      // The real spellings are unverified; one odd value must not take down a
      // whole library fetch.
      expect(MangaBakaService.statusFrom('something_new'), WatchStatus.planning);
      expect(MangaBakaService.statusFrom(null), WatchStatus.planning);
      expect(MangaBakaService.statusFrom(42), WatchStatus.planning);
    });

    test('the spellings are the API\'s own, not conventional guesses', () {
      // Both confirmed live: a row's `state` came back as `reading`, and the
      // profile's `library_default_state` as `plan_to_read`. The conventional
      // guesses ("planning", "watching") are wrong here.
      expect(MangaBakaService.statusOut[WatchStatus.planning], 'plan_to_read');
      expect(MangaBakaService.statusOut[WatchStatus.watching], 'reading');
    });

    test('a status round-trips out and back', () {
      for (final s in WatchStatus.values) {
        expect(MangaBakaService.statusFrom(MangaBakaService.statusOut[s]), s,
            reason: '$s must survive a write followed by a read');
      }
    });

    test('every WatchStatus has an outgoing spelling', () {
      for (final s in WatchStatus.values) {
        expect(MangaBakaService.statusOut[s], isNotNull, reason: '$s');
      }
    });
  });

  group('disconnected behaviour', () {
    test('starts disconnected with no viewer', () {
      expect(svc.isConnected, isFalse);
      expect(svc.viewerName, isNull);
      expect(svc.exportSession(), isNull, reason: 'nothing to relay');
    });

    test('fetchList returns empty rather than throwing', () async {
      expect(await svc.fetchList(), isEmpty);
    });

    test('every write is a silent no-op', () async {
      // Deliberately unimplemented until the real payloads are captured — a
      // GUESSED write corrupts a real library, which is worse than no write.
      await svc.scrobble(title: 'X', episode: 3, kind: MediaKind.manga);
      await svc.setStatus(title: 'X', status: WatchStatus.completed);
      await svc.updateEntry(title: 'X', progress: 5);
      await svc.removeFromList(title: 'X');
      expect(svc.isConnected, isFalse);
    });

    test('an empty search query never hits the network', () async {
      expect(await svc.searchEntries('   '), isEmpty);
    });
  });

  group('session relay', () {
    test('a session round-trips for the TV relay', () async {
      await svc.importSession({
        'accessToken': 'tok',
        'refreshToken': 'ref',
        'viewerName': 'andika',
      });
      expect(svc.isConnected, isTrue);
      expect(svc.viewerName, 'andika');
      final out = svc.exportSession();
      expect(out?['accessToken'], 'tok');
      expect(out?['refreshToken'], 'ref');
    });

    test('disconnect clears the token and the viewer', () async {
      await svc.importSession({'accessToken': 'tok', 'viewerName': 'k'});
      await svc.disconnect();
      expect(svc.isConnected, isFalse);
      expect(svc.viewerName, isNull);
    });
  });

  group('it is reading-only — it has no anime library', () {
    test('it claims a reading library and no video one', () {
      expect(svc.supportsReading, isTrue);
      expect(trackerSupportsVideo(svc), isFalse);
      expect(svc.displayName, 'MangaBaka');
    });

    test('a watching mode does not offer it; a reading mode does', () {
      final hub = TrackerHub([svc]);
      expect(hub.forMode(ContentMode.anime), isEmpty);
      expect(hub.forMode(ContentMode.manga), [svc]);
      expect(hub.forMode(ContentMode.novel), [svc]);
    });

    test('it answers no home row for anime, film or series', () {
      expect(trackerServesKind(svc, ZKind.anime), isFalse);
      expect(trackerServesKind(svc, ZKind.movie), isFalse);
      expect(trackerServesKind(svc, ZKind.tv), isFalse);
      expect(trackerServesKind(svc, ZKind.manga), isTrue);
      expect(trackerServesKind(svc, ZKind.novel), isTrue);
    });
  });

  // MangaBaka rates 0-100, the sheet is 0-10. The two halves have to agree or
  // the bug gets worse, not better: write-only shows 86/10, read-only stores
  // every score at 0.8/10.
  group('rating scale', () {
    test('the app score is scaled up on the way out', () {
      expect(MangaBakaService.ratingOut(8), 80);
      expect(MangaBakaService.ratingOut(10), 100);
      expect(MangaBakaService.ratingOut(0), 0);
      expect(MangaBakaService.ratingOut(7.5), 75);
    });

    test("MangaBaka's rating is scaled down on the way in", () {
      // The real value the live API returns for ONE-PUNCH MAN.
      expect(MangaBakaService.ratingIn(86.6237142857143), closeTo(8.66, 0.01));
      expect(MangaBakaService.ratingIn(100), 10);
      expect(MangaBakaService.ratingIn(0), 0);
    });

    test('a round trip returns the score it started with', () {
      for (var i = 0; i <= 10; i++) {
        expect(MangaBakaService.ratingIn(MangaBakaService.ratingOut(i.toDouble())),
            i.toDouble());
      }
    });

    test('a value outside the scale is clamped, never sent wild', () {
      expect(MangaBakaService.ratingOut(99), 100);
      expect(MangaBakaService.ratingOut(-3), 0);
      expect(MangaBakaService.ratingIn(9999), 10);
    });
  });

  test('the registered client is public: the id ships, no secret exists', () {
    expect(Environment.mangabakaClientId, isNotEmpty);
    expect(Environment.mangabakaRedirectUri, 'hutatsu://mangabaka-auth');
    expect(Environment.mangabakaScopes, contains('library.write'));
    expect(Environment.mangabakaScopes, contains('offline_access'));
  });

  test('S57 stale 401 does not delete a new owner token', () async {
    // Audit S57: _onUnauthorized deleted accessToken blindly, so
    // a 401 answering the OLD token after a reconnect erased the
    // new owner's token. Only the token the request used may go.
    final adapter = _Hold401Adapter();
    final svc2 = MangaBakaService(Dio()..httpClientAdapter = adapter);
    await svc2.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old'});
    final fetch = svc2.fetchList();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await svc2.importSession(
        {'accessToken': 'new-token', 'viewerName': 'New'});
    adapter.hold.complete();
    expect(await fetch, isEmpty);
    final box = Hive.box(MangaBakaService.boxName);
    expect(box.get('accessToken'), 'new-token',
        reason: 'stale 401 must not erase the new owner token');
    expect(svc2.isConnected, isTrue);
    svc2.dispose();
  });

  test('S58 patch 404 batch add does not write with a new owner token',
      () async {
    // Review57 jarum 1: _patch re-read _headers for the POST
    // batch after PATCH 404, so a reconnect landing between
    // PATCH and POST wrote the old account's entry with the new
    // owner's token (cross-account). Abort fail-closed instead.
    final adapter = _S58Adapter()..holdPatch = Completer<void>();
    final svc2 = MangaBakaService(Dio()..httpClientAdapter = adapter);
    await svc2.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old'});
    final write = svc2.updateEntry(
      pinnedId: EntityId('725'),
      status: WatchStatus.watching,
      kind: MediaKind.manga,
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await svc2.importSession(
        {'accessToken': 'new-token', 'viewerName': 'New'});
    adapter.holdPatch!.complete();
    await expectLater(write, throwsA(isA<TrackerWriteException>()));
    expect(
      adapter.requests.where((r) => r.uri.path.endsWith('/library/batch')),
      isEmpty,
      reason: 'batch add must not run under the new owner token',
    );
    svc2.dispose();
  });

  test('S58 removeFromList does not delete with a new owner token',
      () async {
    final adapter = _S58Adapter()..holdSearch = Completer<void>();
    final svc2 = MangaBakaService(Dio()..httpClientAdapter = adapter);
    await svc2.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old'});
    final removal =
        svc2.removeFromList(title: 'One Punch Man', kind: MediaKind.manga);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await svc2.importSession(
        {'accessToken': 'new-token', 'viewerName': 'New'});
    adapter.holdSearch!.complete();
    await expectLater(removal, throwsA(isA<TrackerWriteException>()));
    expect(
      adapter.requests.where((r) => r.method == 'DELETE'),
      isEmpty,
      reason: 'DELETE must not run under the new owner token',
    );
    svc2.dispose();
  });

  test('S58 fetchEntry does not read with a new owner token', () async {
    final adapter = _S58Adapter()..holdSearch = Completer<void>();
    final svc2 = MangaBakaService(Dio()..httpClientAdapter = adapter);
    await svc2.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old'});
    final fetch =
        svc2.fetchEntry(title: 'One Punch Man', kind: MediaKind.manga);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await svc2.importSession(
        {'accessToken': 'new-token', 'viewerName': 'New'});
    adapter.holdSearch!.complete();
    expect(await fetch, isNull);
    expect(
      adapter.requests.where((r) => r.uri.path.contains('/my/library/')),
      isEmpty,
      reason: 'entry read must not run under the new owner token',
    );
    svc2.dispose();
  });

  test('S60 fetchList swap mid-flight returns no old list', () async {
    // Review59 jarum 2 + S60 audit: fetchList captured without an
    // explicit null return and never re-checked currency after
    // the response, so a mid-flight swap returned the old
    // account's library under the new owner (fetchEntry/_patch
    // already abort). Fail closed with an empty list instead.
    final adapter = _S58Adapter()..holdList = Completer<void>();
    final svc2 = MangaBakaService(Dio()..httpClientAdapter = adapter);
    await svc2.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old'});
    final fetch = svc2.fetchList();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await svc2.importSession(
        {'accessToken': 'new-token', 'viewerName': 'New'});
    adapter.holdList!.complete();
    expect(await fetch, isEmpty,
        reason: 'old account list must not render under the new owner');
    svc2.dispose();
  });

  test('S61 fetchEntry swap during series fetch returns no old entry',
      () async {
    // Review60 jarum 1: MangaBaka fetchEntry re-checked
    // currency after the library response but not after the
    // public-catalogue _series await, so a swap during that
    // fetch returned the old account's entry (state/progress)
    // under the new owner.
    final adapter = _S58Adapter()..holdSeries = Completer<void>();
    final svc2 = MangaBakaService(Dio()..httpClientAdapter = adapter);
    await svc2.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old'});
    final fetch = svc2.fetchEntry(
        pinnedId: EntityId('725'), kind: MediaKind.manga);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc2.importSession(
        {'accessToken': 'new-token', 'viewerName': 'New'});
    adapter.holdSeries!.complete();
    expect(await fetch, isNull,
        reason: 'old account entry must not render under the new owner');
    svc2.dispose();
  });

  test('S62 fetchEntry same-value swap returns no old entry', () async {
    // Review61 jarum62: value-only guard — disconnect + re-import
    // of the identical token during the _series fetch passed it.
    // The login-generation marker must fail closed.
    final adapter = _S58Adapter()..holdSeries = Completer<void>();
    final svc2 = MangaBakaService(Dio()..httpClientAdapter = adapter);
    await svc2.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old'});
    final fetch = svc2.fetchEntry(
        pinnedId: EntityId('725'), kind: MediaKind.manga);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc2.disconnect();
    await svc2.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old'});
    adapter.holdSeries!.complete();
    expect(await fetch, isNull,
        reason: 'same-value re-login mid-flight must fail closed');
    svc2.dispose();
  });

  test('S63 fetchList same-value swap returns no old list', () async {
    final adapter = _S58Adapter()..holdList = Completer<void>();
    final svc2 = MangaBakaService(Dio()..httpClientAdapter = adapter);
    await svc2.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old'});
    final fetch = svc2.fetchList();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc2.disconnect();
    await svc2.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old'});
    adapter.holdList!.complete();
    expect(await fetch, isEmpty,
        reason: 'same-value re-login mid-flight must fail closed');
    svc2.dispose();
  });

  test('S63 updateEntry same-value swap during resolve writes nothing',
      () async {
    final adapter = _S58Adapter()..holdSearch = Completer<void>();
    final svc2 = MangaBakaService(Dio()..httpClientAdapter = adapter);
    await svc2.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old'});
    final write = svc2.updateEntry(
        title: 'One Punch Man',
        status: WatchStatus.watching,
        progress: 3,
        kind: MediaKind.manga);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc2.disconnect();
    await svc2.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old'});
    adapter.holdSearch!.complete();
    await expectLater(write, throwsA(anything),
        reason: 'stale write must fail closed, not land cross-session');
    expect(adapter.requests.where((r) => r.method == 'PATCH'), isEmpty,
        reason: 'no PATCH may be sent for the old session');
    svc2.dispose();
  });
}
