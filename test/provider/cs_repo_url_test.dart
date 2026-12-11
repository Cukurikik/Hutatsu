import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/provider/cs_repo_url.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Pasted repo links rarely arrive clean. These pin the tidy-up applied before
/// a repo is fetched — modelled on CloudStream's `RepositoryManager.parseRepoUrl`
/// (verified against their source) but never rejecting, so no link that worked
/// before can stop working.

/// Named probes (ronde 20): the function name must survive in the caught
/// stack trace, proving the resolver rethrows with the original stack
/// instead of a fresh one that starts at the resolver.
Future<String?> _throwTimeout(String code) async =>
    throw TimeoutException('slow');

Future<String?> _throwSocket(String code) async =>
    throw const SocketException('offline');

Future<String?> _throwGeneric(String code) async =>
    throw Exception('boom');

void main() {
  Future<String> resolve(String raw, String? location) =>
      resolveCsRepoUrl(raw, probe: (_) async => location);

  group('leaves a good URL alone', () {
    test('https passes through untouched', () {
      const u = 'https://raw.githubusercontent.com/user/repo/builds/repo.json';
      expect(normalizeCsRepoUrl(u), u);
    });

    test('http is NOT upgraded — the scheme is the user\'s choice', () {
      // Whether cleartext is allowed at all is a separate (security) decision;
      // silently rewriting it here would hide which one was actually used.
      const u = 'http://example.com/repo.json';
      expect(normalizeCsRepoUrl(u), u);
    });

    test('query strings and ports survive', () {
      const u = 'https://example.com:8443/repo.json?ref=main&x=1';
      expect(normalizeCsRepoUrl(u), u);
    });
  });

  group('paste hygiene', () {
    test('whitespace and newlines around the link', () {
      expect(
        normalizeCsRepoUrl('  https://example.com/repo.json \n'),
        'https://example.com/repo.json',
      );
    });

    test('Discord/markdown angle brackets that suppress link previews', () {
      expect(
        normalizeCsRepoUrl('<https://example.com/repo.json>'),
        'https://example.com/repo.json',
      );
    });

    test('quotes, including smart quotes from docs and chat', () {
      for (final q in [
        '"https://example.com/repo.json"',
        "'https://example.com/repo.json'",
        '`https://example.com/repo.json`',
        '“https://example.com/repo.json”',
      ]) {
        expect(normalizeCsRepoUrl(q), 'https://example.com/repo.json');
      }
    });

    test('a full stop dragged in from the end of a sentence', () {
      expect(
        normalizeCsRepoUrl('https://example.com/repo.json.'),
        'https://example.com/repo.json',
      );
    });

    test('a closing bracket is kept when something opened it', () {
      // Legitimately part of the URL — dropping it would break the link.
      const u = 'https://example.com/repo_(v2).json';
      expect(normalizeCsRepoUrl(u), u);
    });

    test('an unmatched closing bracket from "(see https://…)" is dropped', () {
      expect(
        normalizeCsRepoUrl('https://example.com/repo.json)'),
        'https://example.com/repo.json',
      );
    });

    test('invisible zero-width characters copied from a web page', () {
      expect(
        normalizeCsRepoUrl('https://example.com/repo.json​'),
        'https://example.com/repo.json',
      );
    });
  });

  group("CloudStream's own link formats", () {
    test('cloudstreamrepo:// becomes https', () {
      expect(
        normalizeCsRepoUrl('cloudstreamrepo://example.com/repo.json'),
        'https://example.com/repo.json',
      );
    });

    test('https://cs.repo/? prefix is stripped', () {
      expect(
        normalizeCsRepoUrl('https://cs.repo/?example.com/repo.json'),
        'https://example.com/repo.json',
      );
    });

    test('cs.repo without the question mark', () {
      expect(
        normalizeCsRepoUrl('https://cs.repo/example.com/repo.json'),
        'https://example.com/repo.json',
      );
    });

    test('a prefix wrapping a full URL keeps that URL"s scheme', () {
      expect(
        normalizeCsRepoUrl('cloudstreamrepo://http://example.com/repo.json'),
        'http://example.com/repo.json',
      );
    });
  });

  group('missing scheme', () {
    test('a host gets https:// — the most common paste', () {
      expect(
        normalizeCsRepoUrl('raw.githubusercontent.com/u/r/repo.json'),
        'https://raw.githubusercontent.com/u/r/repo.json',
      );
    });

    test('host:port too', () {
      expect(
        normalizeCsRepoUrl('192.168.1.5:8080/repo.json'),
        'https://192.168.1.5:8080/repo.json',
      );
    });

    test('a word that is not a host is left alone, not turned into a URL', () {
      // Would otherwise become https://notaurl and fail confusingly rather than
      // failing as the nonsense it is.
      expect(normalizeCsRepoUrl('notaurl'), 'notaurl');
      expect(normalizeCsRepoUrl('some/path/only'), 'some/path/only');
    });
  });

  group('never rejects', () {
    test('empty and whitespace-only input come back empty', () {
      expect(normalizeCsRepoUrl(''), '');
      expect(normalizeCsRepoUrl('   '), '');
    });

    test('junk is returned unchanged so the caller reports its own error', () {
      expect(normalizeCsRepoUrl('¯\\_(ツ)_/¯'), '¯\\_(ツ)_/¯');
    });
  });

  group('resolving a repo URL', () {
    test('a direct https URL passes through without a lookup', () async {
      var probed = false;
      const url = 'https://raw.githubusercontent.com/u/r/repo.json';
      final out = await resolveCsRepoUrl(
        url,
        probe: (_) async {
          probed = true;
          return null;
        },
      );
      expect(out, url);
      expect(probed, isFalse);
    });

    test('a direct http URL keeps its scheme', () async {
      const url = 'http://example.com/repo.json';
      expect(await resolve(url, null), url);
    });

    test('cloudstreamrepo:// is normalized before fetching', () async {
      expect(
        await resolve(
          'cloudstreamrepo://example.com/repo.json',
          'https://unused.example',
        ),
        'https://example.com/repo.json',
      );
    });

    test('https://cs.repo/? is normalized before fetching', () async {
      expect(
        await resolve(
          'https://cs.repo/?example.com/repo.json',
          'https://unused.example',
        ),
        'https://example.com/repo.json',
      );
    });
  });

  group('short codes', () {
    test('a bare code resolves through the Location header', () async {
      const target = 'https://example.com/repo.json';
      expect(
        await resolveCsRepoUrl('examplecode', probe: (_) async => target),
        target,
      );
    });

    test('surrounding whitespace is trimmed before the lookup', () async {
      String? seen;
      await resolveCsRepoUrl(
        '  othercode \n',
        probe: (code) async {
          seen = code;
          return 'https://example.com/p.json';
        },
      );
      expect(seen, 'othercode');
    });

    test('case is preserved — cutt.ly codes are case sensitive', () async {
      String? seen;
      await resolveCsRepoUrl(
        'MegaRepo',
        probe: (code) async {
          seen = code;
          return 'https://example.com/repo.json';
        },
      );
      expect(seen, 'MegaRepo');
    });

    test('the ! prefix is passed through for the py.md form', () async {
      String? seen;
      final out = await resolveCsRepoUrl(
        '!othercode',
        probe: (code) async {
          seen = code;
          return 'https://example.com/p.json';
        },
      );
      expect(seen, '!othercode');
      expect(out, 'https://example.com/p.json');
    });
  });

  group('bad short codes', () {
    Future<void> expectRejected(String code, String? location) async {
      await expectLater(
        resolveCsRepoUrl(code, probe: (_) async => location),
        throwsA(
          isA<CsRepoShortcodeException>().having(
            (e) => e.reason,
            'reason',
            'the code did not lead to a repository URL',
          ),
        ),
      );
    }

    test('a 404 redirect target is rejected', () async {
      await expectRejected('missing', 'https://cutt.ly/404');
      await expectRejected('missing', 'https://cutt.ly/404/not-found');
    });

    test('cutt.ly pointing at itself is rejected', () async {
      await expectRejected('missing', 'https://cutt.ly');
      await expectRejected('missing', 'https://cutt.ly/');
    });

    test('a missing Location header is rejected', () async {
      await expectRejected('missing', null);
    });

    test('an empty Location header is rejected', () async {
      await expectRejected('missing', '   ');
    });

    test('a non-http(s) target is rejected', () async {
      await expectRejected('missing', 'javascript:alert(1)');
    });

    test('a word that is neither URL nor short code is rejected', () async {
      await expectLater(
        resolveCsRepoUrl('some/path/only', probe: (_) async => null),
        throwsA(
          isA<CsRepoShortcodeException>().having(
            (e) => e.reason,
            'reason',
            'that is not a repository URL or shortcode',
          ),
        ),
      );
    });

    test('empty input is rejected with a prompt', () async {
      await expectLater(
        resolveCsRepoUrl('   ', probe: (_) async => null),
        throwsA(
          isA<CsRepoShortcodeException>().having(
            (e) => e.toString(),
            'message',
            'Enter a repository URL or shortcode.',
          ),
        ),
      );
    });
  });

  group('short code lookup failures', () {
    test('a timeout becomes a clear short-code error', () async {
      await expectLater(
        resolveCsRepoUrl(
          'examplecode',
          probe: (_) async => throw TimeoutException('slow'),
        ),
        throwsA(
          isA<CsRepoShortcodeException>().having(
            (e) => e.reason,
            'reason',
            'the lookup timed out',
          ),
        ),
      );
    });

    test('a network error becomes a clear short-code error', () async {
      await expectLater(
        resolveCsRepoUrl(
          'examplecode',
          probe: (_) async => throw const SocketException('offline'),
        ),
        throwsA(
          isA<CsRepoShortcodeException>().having(
            (e) => e.reason,
            'reason',
            'network error',
          ),
        ),
      );
    });

    test('any other lookup failure is surfaced too', () async {
      await expectLater(
        resolveCsRepoUrl(
          'examplecode',
          probe: (_) async => throw Exception('boom'),
        ),
        throwsA(
          isA<CsRepoShortcodeException>().having(
            (e) => e.reason,
            'reason',
            'the lookup failed',
          ),
        ),
      );
    });

    // Ronde 20 (R15 R10-1): the wrapped error must keep the probe's own
    // stack trace - a fresh `throw` would point at the resolver instead of
    // the failing lookup, hiding where it actually failed.
    test('a timeout keeps the probe stack trace (ronde 20)', () async {
      try {
        await resolveCsRepoUrl('examplecode', probe: _throwTimeout);
        fail('expected a CsRepoShortcodeException');
      } on CsRepoShortcodeException catch (e, s) {
        expect(e.reason, 'the lookup timed out');
        expect(s.toString(), contains('_throwTimeout'));
      }
    });

    test('a network error keeps the probe stack trace (ronde 20)', () async {
      try {
        await resolveCsRepoUrl('examplecode', probe: _throwSocket);
        fail('expected a CsRepoShortcodeException');
      } on CsRepoShortcodeException catch (e, s) {
        expect(e.reason, 'network error');
        expect(s.toString(), contains('_throwSocket'));
      }
    });

    test(
      'any other lookup failure keeps the probe stack trace (ronde 20)',
      () async {
        try {
          await resolveCsRepoUrl('examplecode', probe: _throwGeneric);
          fail('expected a CsRepoShortcodeException');
        } on CsRepoShortcodeException catch (e, s) {
          expect(e.reason, 'the lookup failed');
          expect(s.toString(), contains('_throwGeneric'));
        }
      },
    );
  });

  group('duplicate check after resolution', () {
    test('a code resolving to an installed repo is a duplicate', () async {
      final repos = <Map<dynamic, dynamic>>[
        {'url': 'https://example.com/repo.json'},
      ];
      final resolved = await resolveCsRepoUrl(
        'examplecode',
        probe: (_) async => 'https://example.com/repo.json',
      );
      expect(csRepoUrlIsInstalled(repos, WebUrl(resolved)), isTrue);
    });

    test('a code resolving elsewhere is not a duplicate', () async {
      final repos = <Map<dynamic, dynamic>>[
        {'url': 'https://example.com/repo.json'},
      ];
      final resolved = await resolveCsRepoUrl(
        'othercode',
        probe: (_) async => 'https://other.example/repo.json',
      );
      expect(csRepoUrlIsInstalled(repos, WebUrl(resolved)), isFalse);
    });
  });

  group('default short-code probe retry (no network)', () {
    test('a failed retry still reports the original lookup failure',
        () async {
      // Drives the REAL _probeShortcode through HttpOverrides: the first
      // cutt.ly request fails, the Cloudflare DoH lookup answers, the
      // retry fails differently. The failure reported must be the
      // ORIGINAL one, not the retry's (ronde 6 LOW-2). A bare `rethrow`
      // in the inner catch would surface the retry's SocketException
      // ('network error') instead and fail this test.
      final client = _ScriptedHttpClient([
        // First cutt.ly request: the blocked DNS lookup.
        () async => throw TimeoutException('slow'),
        // Cloudflare DoH lookup answers with an address.
        () async => _FakeRequest(
          _FakeResponse(
            HttpStatus.ok,
            utf8.encode('{"Answer":[{"type":1,"data":"1.2.3.4"}]}'),
          ),
        ),
        // Retry against the DoH address fails differently.
        () async => throw const SocketException('retry blocked'),
      ]);
      await HttpOverrides.runWithHttpOverrides(
        () async {
          await expectLater(
            resolveCsRepoUrl('examplecode'),
            throwsA(
              isA<CsRepoShortcodeException>().having(
                (e) => e.reason,
                'reason',
                'the lookup timed out',
              ),
            ),
          );
        },
        _ScriptedHttpOverrides(client),
      );
      expect(client.calls, 3);
    });

    test('py.md has no DoH fallback: the first failure is reported at once',
        () async {
      final client = _ScriptedHttpClient([
        () async => throw const SocketException('offline'),
      ]);
      await HttpOverrides.runWithHttpOverrides(
        () async {
          await expectLater(
            resolveCsRepoUrl('!somecode'),
            throwsA(
              isA<CsRepoShortcodeException>().having(
                (e) => e.reason,
                'reason',
                'network error',
              ),
            ),
          );
        },
        _ScriptedHttpOverrides(client),
      );
      // No second call: no DoH lookup was attempted for py.md.
      expect(client.calls, 1);
    });
  });
}

/// Scripted [HttpClient]: each `getUrl` runs the next scripted step.
/// Steps that return a request get a canned response; steps that throw
/// simulate the network failing at that point.
class _ScriptedHttpClient implements HttpClient {
  _ScriptedHttpClient(this._steps);

  final List<Future<HttpClientRequest> Function()> _steps;
  var calls = 0;

  @override
  Future<HttpClientRequest> getUrl(Uri url) => _steps[calls++]();

  @override
  set connectionTimeout(Duration? value) {}

  @override
  set userAgent(String? value) {}

  @override
  set connectionFactory(
    Future<ConnectionTask<Socket>> Function(Uri url, HostName? proxyHost, int? proxyPort)?
    factory,
  ) {}

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ScriptedHttpOverrides extends HttpOverrides {
  _ScriptedHttpOverrides(this._client);

  final HttpClient _client;

  @override
  HttpClient createHttpClient(SecurityContext? context) => _client;
}

class _FakeHeaders implements HttpHeaders {
  // The only header call the probe code makes. A noSuchMethod fallback
  // cannot serve it: the call carries a named argument, so the dispatch
  // fails before noSuchMethod can answer.
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRequest implements HttpClientRequest {
  _FakeRequest(this._response);

  final HttpClientResponse _response;

  @override
  final HttpHeaders headers = _FakeHeaders();

  @override
  bool followRedirects = true;

  @override
  Future<HttpClientResponse> close() async => _response;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeResponse extends Stream<List<int>> implements HttpClientResponse {
  _FakeResponse(this.statusCode, List<int> body) : _body = Stream.value(body);

  final Stream<List<int>> _body;

  @override
  final int statusCode;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) =>
      _body.listen(
        onData,
        onError: onError,
        onDone: onDone,
        cancelOnError: cancelOnError,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
