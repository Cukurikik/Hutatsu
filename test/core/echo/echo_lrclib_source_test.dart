import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_declarative_lyrics.dart';
import 'package:hutatsu/core/echo/echo_lrclib_source.dart';

const _lrc = '[00:01.00] first line\n[00:05.50] second line\n';

EchoLyricsGateContext _gate({
  bool identityLoaded = true,
  bool isKids = false,
  bool incognito = false,
  bool adult = false,
}) => EchoLyricsGateContext(
  identityLoaded: identityLoaded,
  isKids: isKids,
  incognito: incognito,
  adultContentEnabled: adult,
);

EchoLrclibRequest _request({
  String title = 'Blue Sky',
  String artist = 'The Examples',
  String? album = 'First Album',
  int? durationMs = 200000,
  bool? trackExplicit = false,
}) => EchoLrclibRequest(
  title: title,
  artist: artist,
  album: album,
  durationMs: durationMs,
  trackExplicit: trackExplicit,
);

Map<String, dynamic> _record({
  String trackName = 'Blue Sky',
  String artistName = 'The Examples',
  num duration = 200,
  bool instrumental = false,
  String? synced = _lrc,
  String? plain = 'first line\nsecond line',
}) => {
  'id': 1,
  'trackName': trackName,
  'artistName': artistName,
  'albumName': 'First Album',
  'duration': duration,
  'instrumental': instrumental,
  'plainLyrics': plain,
  'syncedLyrics': synced,
};

EchoLrclibRawResponse _json(Object body, {int status = 200}) =>
    EchoLrclibRawResponse(
      statusCode: status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
      bodyBytes: utf8.encode(jsonEncode(body)),
    );

class _FakeTransport {
  _FakeTransport(this.handler);

  final Future<EchoLrclibRawResponse> Function(Uri uri) handler;
  final List<Uri> calls = [];

  Future<EchoLrclibRawResponse> call(Uri uri, CancelToken token) {
    calls.add(uri);
    return handler(uri);
  }
}

void main() {
  group('gate fail-closed before network and cache', () {
    test('identity/kids/incognito/explicit/unknown all block', () async {
      final cases = <(EchoLyricsGateContext, EchoLrclibRequest)>[
        (_gate(identityLoaded: false), _request()),
        (_gate(isKids: true, adult: true), _request()),
        (_gate(incognito: true, adult: true), _request()),
        (_gate(), _request(trackExplicit: true)),
        (_gate(), _request(trackExplicit: null)),
      ];
      for (final (gate, request) in cases) {
        final fake = _FakeTransport((_) async => _json(_record()));
        final source = EchoLrclibLyricsSource(transport: fake.call);
        final result = await source.fetch(gate: gate, request: request);
        expect(result.status, EchoLrclibStatus.blocked);
        expect(result.candidate, isNull);
        expect(fake.calls, isEmpty);
      }
    });

    test('cached lyrics are not served to a Kids profile', () async {
      final fake = _FakeTransport((_) async => _json(_record()));
      final source = EchoLrclibLyricsSource(transport: fake.call);
      final found = await source.fetch(gate: _gate(), request: _request());
      expect(found.isFound, isTrue);
      final blocked = await source.fetch(
        gate: _gate(isKids: true, adult: true),
        request: _request(),
      );
      expect(blocked.status, EchoLrclibStatus.blocked);
      expect(blocked.candidate, isNull);
      expect(fake.calls, hasLength(1));
    });

    test('bindScope change drops cache across profiles', () async {
      final fake = _FakeTransport((_) async => _json(_record()));
      final source = EchoLrclibLyricsSource(transport: fake.call);
      source.bindScope('profile-a|incognito=false');
      await source.fetch(gate: _gate(), request: _request());
      await source.fetch(gate: _gate(), request: _request());
      expect(fake.calls, hasLength(1)); // same scope: cache hit
      source.bindScope('profile-b|incognito=false');
      await source.fetch(gate: _gate(), request: _request());
      expect(fake.calls, hasLength(2)); // new scope: refetch
      source.bindScope('profile-b|incognito=true');
      await source.fetch(gate: _gate(), request: _request());
      expect(fake.calls, hasLength(3)); // incognito flip: refetch
    });

    test('unknown explicit with 18+ on fetches, candidate stays explicit',
        () async {
      final fake = _FakeTransport((_) async => _json(_record()));
      final source = EchoLrclibLyricsSource(transport: fake.call);
      final result = await source.fetch(
        gate: _gate(adult: true),
        request: _request(trackExplicit: null),
      );
      expect(result.isFound, isTrue);
      expect(result.candidate!.isExplicit, isTrue);
      // The resolver then refuses it if the gate closes again.
      final resolution = resolveEchoLyricsCandidates(
        gate: _gate(),
        trackExplicit: false,
        candidates: [result.candidate!],
      );
      expect(resolution.candidate, isNull);
      expect(resolution.rejectedPluginIds, ['lrclib']);
    });
  });

  group('exact lookup', () {
    test('found: official host, query, validated candidate', () async {
      final fake = _FakeTransport((_) async => _json(_record()));
      final source = EchoLrclibLyricsSource(transport: fake.call);
      final result = await source.fetch(gate: _gate(), request: _request());
      expect(result.isFound, isTrue);
      expect(result.candidate!.pluginId, 'lrclib');
      expect(result.candidate!.isBuiltin, isFalse);
      expect(result.candidate!.lines, hasLength(2));
      expect(result.candidate!.declaredDurationMs, 200000);
      expect(fake.calls, hasLength(1));
      final uri = fake.calls.single;
      expect(uri.scheme, 'https');
      expect(uri.host, 'lrclib.net');
      expect(uri.path, '/api/get');
      expect(uri.userInfo, isEmpty);
      expect(uri.queryParameters['track_name'], 'Blue Sky');
      expect(uri.queryParameters['artist_name'], 'The Examples');
      expect(uri.queryParameters['duration'], '200');
    });

    test('plain-only record is not presented as synced', () async {
      final fake = _FakeTransport(
        (uri) async =>
            uri.path == '/api/get'
                ? _json(_record(synced: null))
                : _json(const []),
      );
      final source = EchoLrclibLyricsSource(transport: fake.call);
      final result = await source.fetch(gate: _gate(), request: _request());
      expect(result.status, EchoLrclibStatus.notFound);
      expect(result.candidate, isNull);
      expect(fake.calls, hasLength(2)); // get, then one search
    });

    test('duration mismatch is a different recording', () async {
      final fake = _FakeTransport(
        (uri) async =>
            uri.path == '/api/get'
                ? _json(_record(duration: 240))
                : _json([_record(duration: 240)]),
      );
      final source = EchoLrclibLyricsSource(transport: fake.call);
      final result = await source.fetch(gate: _gate(), request: _request());
      expect(result.status, EchoLrclibStatus.notFound);
    });

    test('metadata-tag LRC is refused by the strict parser', () async {
      final fake = _FakeTransport(
        (uri) async =>
            uri.path == '/api/get'
                ? _json(_record(synced: '[ti:Blue Sky]\n$_lrc'))
                : _json(const []),
      );
      final source = EchoLrclibLyricsSource(transport: fake.call);
      final result = await source.fetch(gate: _gate(), request: _request());
      expect(result.status, EchoLrclibStatus.notFound);
    });

    test('instrumental record yields no lyrics', () async {
      final fake = _FakeTransport(
        (uri) async =>
            uri.path == '/api/get'
                ? _json(_record(instrumental: true))
                : _json(const []),
      );
      final source = EchoLrclibLyricsSource(transport: fake.call);
      final result = await source.fetch(gate: _gate(), request: _request());
      expect(result.status, EchoLrclibStatus.notFound);
    });
  });

  group('search fallback', () {
    test('404 then search picks the matching record only', () async {
      final fake = _FakeTransport((uri) async {
        if (uri.path == '/api/get') return _json(const {}, status: 404);
        return _json([
          _record(artistName: 'Someone Else'),
          _record(duration: 260),
          _record(synced: null),
          _record(),
        ]);
      });
      final source = EchoLrclibLyricsSource(transport: fake.call);
      final result = await source.fetch(gate: _gate(), request: _request());
      expect(result.isFound, isTrue);
      expect(fake.calls.map((u) => u.path), ['/api/get', '/api/search']);
    });

    test('unknown track duration goes straight to search', () async {
      final fake = _FakeTransport((_) async => _json([_record()]));
      final source = EchoLrclibLyricsSource(transport: fake.call);
      final result = await source.fetch(
        gate: _gate(),
        request: _request(durationMs: null),
      );
      expect(result.isFound, isTrue);
      expect(fake.calls.single.path, '/api/search');
      expect(result.candidate!.declaredDurationMs, 200000);
    });

    test('empty search is an honest notFound', () async {
      final fake = _FakeTransport(
        (uri) async =>
            uri.path == '/api/get'
                ? _json(const {}, status: 404)
                : _json(const []),
      );
      final source = EchoLrclibLyricsSource(transport: fake.call);
      final result = await source.fetch(gate: _gate(), request: _request());
      expect(result.status, EchoLrclibStatus.notFound);
      expect(result.candidate, isNull);
    });
  });

  group('transport failures are honest and bounded', () {
    test('429: rateLimited, no retry, cooldown honoured', () async {
      var now = DateTime(2026, 12, 19, 6);
      final fake = _FakeTransport(
        (_) async => EchoLrclibRawResponse(
          statusCode: 429,
          headers: const {'retry-after': '120'},
          bodyBytes: const [],
        ),
      );
      final source = EchoLrclibLyricsSource(
        transport: fake.call,
        clock: () => now,
      );
      final first = await source.fetch(gate: _gate(), request: _request());
      expect(first.status, EchoLrclibStatus.rateLimited);
      expect(first.retryAfter, const Duration(seconds: 120));
      expect(fake.calls, hasLength(1)); // no blind retry, no search
      final second = await source.fetch(gate: _gate(), request: _request());
      expect(second.status, EchoLrclibStatus.rateLimited);
      expect(fake.calls, hasLength(1)); // cooldown: no new request
      now = now.add(const Duration(seconds: 121));
      final third = await source.fetch(gate: _gate(), request: _request());
      expect(third.status, EchoLrclibStatus.rateLimited);
      expect(fake.calls, hasLength(2)); // allowed again after cooldown
    });

    test('redirect is refused, never followed', () async {
      final fake = _FakeTransport(
        (_) async => EchoLrclibRawResponse(
          statusCode: 302,
          headers: const {'location': 'https://example.invalid/x'},
          bodyBytes: const [],
        ),
      );
      final source = EchoLrclibLyricsSource(transport: fake.call);
      final result = await source.fetch(gate: _gate(), request: _request());
      expect(result.status, EchoLrclibStatus.failed);
      expect(result.failure, EchoLrclibFailure.redirect);
      expect(fake.calls, hasLength(1));
    });

    test('500, malformed JSON, HTML body, oversize body', () async {
      final cases = <EchoLrclibRawResponse>[
        EchoLrclibRawResponse(
          statusCode: 500,
          headers: const {},
          bodyBytes: const [],
        ),
        EchoLrclibRawResponse(
          statusCode: 200,
          headers: const {'content-type': 'application/json'},
          bodyBytes: utf8.encode('not json'),
        ),
        EchoLrclibRawResponse(
          statusCode: 200,
          headers: const {'content-type': 'text/html'},
          bodyBytes: utf8.encode('<html></html>'),
        ),
        EchoLrclibRawResponse(
          statusCode: 200,
          headers: const {'content-type': 'application/json'},
          bodyBytes: List.filled(echoLrclibMaxResponseBytes + 1, 0x20),
        ),
      ];
      final failures = [
        EchoLrclibFailure.httpStatus,
        EchoLrclibFailure.malformed,
        EchoLrclibFailure.malformed,
        EchoLrclibFailure.tooLarge,
      ];
      for (var i = 0; i < cases.length; i++) {
        final fake = _FakeTransport((_) async => cases[i]);
        final source = EchoLrclibLyricsSource(transport: fake.call);
        final result = await source.fetch(gate: _gate(), request: _request());
        expect(result.status, EchoLrclibStatus.failed, reason: '$i');
        expect(result.failure, failures[i], reason: '$i');
        expect(result.candidate, isNull);
      }
    });

    test('timeout cancels the transport', () async {
      var cancelled = false;
      Future<EchoLrclibRawResponse> hanging(Uri uri, CancelToken token) {
        token.whenCancel.then((_) => cancelled = true);
        return Completer<EchoLrclibRawResponse>().future;
      }

      final source = EchoLrclibLyricsSource(
        transport: hanging,
        timeout: const Duration(milliseconds: 50),
      );
      final result = await source.fetch(gate: _gate(), request: _request());
      expect(result.status, EchoLrclibStatus.failed);
      expect(result.failure, EchoLrclibFailure.timeout);
      await Future<void>.delayed(Duration.zero);
      expect(cancelled, isTrue);
    });

    test('transport throw collapses to bare network failure', () async {
      final fake = _FakeTransport(
        (_) async => throw StateError('boom with Blue Sky inside'),
      );
      final source = EchoLrclibLyricsSource(transport: fake.call);
      final result = await source.fetch(gate: _gate(), request: _request());
      expect(result.failure, EchoLrclibFailure.network);
      expect(result.toString(), isNot(contains('Blue Sky')));
      expect(result.toString(), isNot(contains('Examples')));
    });
  });

  group('request validation, cache, single-flight', () {
    test('empty/control/oversize fields never reach network', () async {
      final bad = [
        _request(title: '   '),
        _request(artist: ''),
        _request(title: 'bad\u0007title'),
        _request(title: 'x' * 301),
        _request(durationMs: 0),
        _request(durationMs: -5),
      ];
      for (final request in bad) {
        final fake = _FakeTransport((_) async => _json(_record()));
        final source = EchoLrclibLyricsSource(transport: fake.call);
        final result = await source.fetch(gate: _gate(), request: request);
        expect(result.status, EchoLrclibStatus.invalidRequest);
        expect(fake.calls, isEmpty);
      }
    });

    test('second fetch is cached; clearCache forces refetch', () async {
      final fake = _FakeTransport((_) async => _json(_record()));
      final source = EchoLrclibLyricsSource(transport: fake.call);
      await source.fetch(gate: _gate(), request: _request());
      final again = await source.fetch(gate: _gate(), request: _request());
      expect(again.isFound, isTrue);
      expect(fake.calls, hasLength(1));
      source.clearCache();
      await source.fetch(gate: _gate(), request: _request());
      expect(fake.calls, hasLength(2));
    });

    test('dirty album tag drops the hint, fetch still works', () async {
      final fake = _FakeTransport((_) async => _json(_record()));
      final source = EchoLrclibLyricsSource(transport: fake.call);
      final result = await source.fetch(
        gate: _gate(),
        request: _request(album: 'bad\u0007album'),
      );
      expect(result.isFound, isTrue);
      expect(fake.calls.single.queryParameters['album_name'], isNull);
    });

    test('concurrent identical fetches share one request', () async {
      final completer = Completer<EchoLrclibRawResponse>();
      final fake = _FakeTransport((_) => completer.future);
      final source = EchoLrclibLyricsSource(transport: fake.call);
      final a = source.fetch(gate: _gate(), request: _request());
      final b = source.fetch(gate: _gate(), request: _request());
      completer.complete(_json(_record()));
      expect((await a).isFound, isTrue);
      expect((await b).isFound, isTrue);
      expect(fake.calls, hasLength(1));
    });

    test('failures are not cached', () async {
      var calls = 0;
      final fake = _FakeTransport((_) async {
        calls++;
        return calls == 1
            ? EchoLrclibRawResponse(
              statusCode: 500,
              headers: const {},
              bodyBytes: const [],
            )
            : _json(_record());
      });
      final source = EchoLrclibLyricsSource(transport: fake.call);
      final first = await source.fetch(gate: _gate(), request: _request());
      expect(first.status, EchoLrclibStatus.failed);
      final second = await source.fetch(gate: _gate(), request: _request());
      expect(second.isFound, isTrue);
      expect(fake.calls, hasLength(2));
    });
  });

  group('fetchResolution', () {
    test('found candidate passes through the declarative resolver',
        () async {
      final fake = _FakeTransport((_) async => _json(_record()));
      final source = EchoLrclibLyricsSource(transport: fake.call);
      final (result, resolution) = await source.fetchResolution(
        gate: _gate(),
        request: _request(),
      );
      expect(result.isFound, isTrue);
      expect(resolution.candidate?.pluginId, 'lrclib');
      expect(resolution.blockReason, isNull);
    });

    test('blocked gate yields blocked resolution, no network', () async {
      final fake = _FakeTransport((_) async => _json(_record()));
      final source = EchoLrclibLyricsSource(transport: fake.call);
      final (result, resolution) = await source.fetchResolution(
        gate: _gate(incognito: true),
        request: _request(),
      );
      expect(result.status, EchoLrclibStatus.blocked);
      expect(resolution.blockReason, EchoLyricsBlockReason.incognito);
      expect(resolution.candidate, isNull);
      expect(fake.calls, isEmpty);
    });
  });
}
