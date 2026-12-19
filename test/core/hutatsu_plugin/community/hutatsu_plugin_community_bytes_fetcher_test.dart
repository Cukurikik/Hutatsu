import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final _entryBytes = utf8.encode(
  jsonEncode(<String, Object?>{
    'schemaVersion': 1,
    'id': 'komunitas.satu',
    'version': '1.0.0',
    'kind': 'extension',
    'runtime': 'declarative',
    'hooks': const ['catalogProvide'],
  }),
);
final _artifactBytes = utf8.encode(
  'artefak-komunitas-fixture',
);

HutatsuPluginGateContext _context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  Set<HutatsuPluginCapability> approved = const {},
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
    approvedCapabilities: approved,
  );
}

HutatsuPluginCatalogCandidate _candidate({
  HutatsuPluginSource source =
      HutatsuPluginSource.communityVerified,
  bool nsfw = false,
  String entryUrl =
      'https://example.com/komunitas.satu/entry.json',
  String artifactUrl =
      'https://example.com/komunitas.satu/artifact.zip',
  String? entryPin,
  String? artifactSha,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.catalogProvide,
  ],
}) {
  return HutatsuPluginCatalogCandidate(
    manifest: HutatsuPluginManifest(
      schemaVersion: 1,
      id: 'komunitas.satu',
      name: 'Komunitas Satu',
      version: '1.0.0',
      kind: HutatsuPluginKind.extension,
      capabilities: capabilities,
      entryUrl: entryUrl,
      artifactUrl: artifactUrl,
      sha256:
          artifactSha ??
          hutatsuPluginSha256Hex(_artifactBytes),
      entrySha256:
          entryPin ?? hutatsuPluginSha256Hex(_entryBytes),
      nsfw: nsfw,
      minAppVersion: '2.0.0',
    ),
    source: source,
    entrySha256Pin:
        entryPin ?? hutatsuPluginSha256Hex(_entryBytes),
  );
}

HutatsuPluginIndexHttpResponse _response(
  int status, {
  List<int>? body,
  Map<String, String> headers = const {},
  Stream<List<int>>? stream,
}) {
  return HutatsuPluginIndexHttpResponse(
    statusCode: status,
    headers: headers,
    body:
        stream ??
        Stream<List<int>>.value(body ?? const <int>[]),
  );
}

/// Transport mock: rute per URL persis, catat panggilan
/// + header. Nol jaringan nyata di seluruh test ini.
class _MockTransport {
  _MockTransport(this.routes);

  final Map<
    String,
    Future<HutatsuPluginIndexHttpResponse> Function()
  >
  routes;
  final List<Uri> calls = [];
  final List<Map<String, String>> sentHeaders = [];

  Future<HutatsuPluginIndexHttpResponse> call(
    Uri url,
    Map<String, String> headers,
  ) {
    calls.add(url);
    sentHeaders.add(headers);
    final route = routes[url.toString()];
    if (route == null) {
      return Future.value(_response(404));
    }
    return route();
  }
}

_MockTransport _happyTransport() {
  return _MockTransport({
    'https://example.com/komunitas.satu/entry.json':
        () async => _response(200, body: _entryBytes),
    'https://example.com/komunitas.satu/artifact.zip':
        () async => _response(200, body: _artifactBytes),
  });
}

HutatsuCommunityBytesFetcher _fetcher(
  _MockTransport transport, {
  HutatsuPluginGateContext Function()? contextProvider,
  bool Function()? explicitTapGate,
  bool Function()? purgeBlocked,
  DateTime Function()? now,
  Duration timeout = const Duration(seconds: 5),
}) {
  return HutatsuCommunityBytesFetcher(
    contextProvider: contextProvider ?? _context,
    explicitTapGate: explicitTapGate ?? () => true,
    transport: transport.call,
    purgeBlocked: purgeBlocked,
    now: now,
    timeout: timeout,
  );
}

void main() {
  group('fetcher byte komunitas produksi', () {
    test(
      'sukses: entry dulu pin cocok, artefak hash '
      'cocok, tanpa header kredensial',
      () async {
        final transport = _happyTransport();
        final bytes = await _fetcher(
          transport,
        )(_candidate());
        expect(bytes.entryBytes, _entryBytes);
        expect(bytes.artifactBytes, _artifactBytes);
        expect(
          transport.calls.map((u) => u.path),
          [
            '/komunitas.satu/entry.json',
            '/komunitas.satu/artifact.zip',
          ],
        );
        for (final headers in transport.sentHeaders) {
          expect(headers.keys, isNot(contains('authorization')));
          expect(headers.keys, isNot(contains('cookie')));
          expect(headers['accept-encoding'], 'identity');
        }
      },
    );

    test(
      'gate tertutup = nol jaringan: tanpa ketukan, '
      'Kids, incognito, identitas, purge, NSFW, '
      'sensitif, resmi, pin rusak, blacklist',
      () async {
        final cases =
            <
              (
                HutatsuPluginCatalogCandidate,
                HutatsuCommunityBytesFetcher Function(
                  _MockTransport,
                ),
              )
            >[
              (
                _candidate(),
                (t) => _fetcher(
                  t,
                  explicitTapGate: () => false,
                ),
              ),
              (
                _candidate(),
                (t) => _fetcher(
                  t,
                  contextProvider: () =>
                      _context(isKids: true),
                ),
              ),
              (
                _candidate(),
                (t) => _fetcher(
                  t,
                  contextProvider: () =>
                      _context(isIncognito: true),
                ),
              ),
              (
                _candidate(),
                (t) => _fetcher(
                  t,
                  contextProvider: () =>
                      _context(identityLoaded: false),
                ),
              ),
              (
                _candidate(),
                (t) => _fetcher(
                  t,
                  purgeBlocked: () => true,
                ),
              ),
              (
                _candidate(nsfw: true),
                (t) => _fetcher(t),
              ),
              (
                _candidate(
                  capabilities: const [
                    HutatsuPluginCapability.networkFetch,
                  ],
                ),
                (t) => _fetcher(t),
              ),
              (
                _candidate(
                  source:
                      HutatsuPluginSource.officialIndex,
                ),
                (t) => _fetcher(t),
              ),
              (
                _candidate(entryPin: 'bukan-hash'),
                (t) => _fetcher(t),
              ),
              (
                _candidate(
                  entryUrl:
                      'https://animeindo.cloud/entry.json',
                ),
                (t) => _fetcher(t),
              ),
              (
                _candidate(
                  artifactUrl:
                      'http://example.com/artifact.zip',
                ),
                (t) => _fetcher(t),
              ),
              (
                _candidate(
                  entryUrl:
                      'https://example.com/entry.json?v=2',
                ),
                (t) => _fetcher(t),
              ),
            ];
        for (final (candidate, make) in cases) {
          final transport = _happyTransport();
          await expectLater(
            make(transport)(candidate),
            throwsA(
              isA<HutatsuPluginInstallFetchException>(),
            ),
          );
          expect(transport.calls, isEmpty);
        }
        // NSFW + toggle dan sensitif + persetujuan
        // lolos gate yang sama.
        final transport = _happyTransport();
        final bytes = await _fetcher(
          transport,
          contextProvider: () => _context(
            adultToggle18: true,
            approved: const {
              HutatsuPluginCapability.networkFetch,
            },
          ),
        )(
          _candidate(
            nsfw: true,
            capabilities: const [
              HutatsuPluginCapability.networkFetch,
            ],
          ),
        );
        expect(bytes.artifactBytes, _artifactBytes);
      },
    );

    test(
      'pin entry tidak cocok: artefak tidak diambil',
      () async {
        final transport = _happyTransport();
        await expectLater(
          _fetcher(transport)(
            _candidate(
              entryPin: hutatsuPluginSha256Hex(
                utf8.encode('entry-lain'),
              ),
            ),
          ),
          throwsA(
            isA<HutatsuPluginInstallFetchException>(),
          ),
        );
        expect(transport.calls, hasLength(1));
      },
    );

    test(
      'hash artefak tidak cocok dan body kosong '
      'ditolak tanpa byte diserahkan',
      () async {
        final mismatch = _happyTransport();
        await expectLater(
          _fetcher(mismatch)(
            _candidate(
              artifactSha: hutatsuPluginSha256Hex(
                utf8.encode('artefak-lain'),
              ),
            ),
          ),
          throwsA(
            isA<HutatsuPluginInstallFetchException>(),
          ),
        );
        final empty = _MockTransport({
          'https://example.com/komunitas.satu/entry.json':
              () async => _response(200),
        });
        await expectLater(
          _fetcher(empty)(_candidate()),
          throwsA(
            isA<HutatsuPluginInstallFetchException>(),
          ),
        );
        expect(empty.calls, hasLength(1));
      },
    );

    test(
      'cap byte selama aliran + Content-Length di '
      'atas cap/rusak ditolak',
      () async {
        final bigChunk = List<int>.filled(
          hutatsuPluginInstallEntryMaxBytes + 1,
          65,
        );
        final streamed = _MockTransport({
          'https://example.com/komunitas.satu/entry.json':
              () async => _response(
                200,
                stream: Stream.fromIterable([
                  bigChunk.sublist(0, 1024),
                  bigChunk.sublist(1024),
                ]),
              ),
        });
        await expectLater(
          _fetcher(streamed)(_candidate()),
          throwsA(
            isA<HutatsuPluginInstallFetchException>(),
          ),
        );
        for (final declared in [
          '${hutatsuPluginInstallEntryMaxBytes + 1}',
          'bukan-angka',
          '-5',
        ]) {
          final transport = _MockTransport({
            'https://example.com/komunitas.satu/entry.json':
                () async => _response(
                  200,
                  body: _entryBytes,
                  headers: {'content-length': declared},
                ),
          });
          await expectLater(
            _fetcher(transport)(_candidate()),
            throwsA(
              isA<HutatsuPluginInstallFetchException>(),
            ),
          );
          expect(transport.calls, hasLength(1));
        }
      },
    );

    test(
      'redirect sah diikuti terbatas; http/blacklist/'
      'query/loop/terlalu banyak ditolak',
      () async {
        final ok = _MockTransport({
          'https://example.com/komunitas.satu/entry.json':
              () async => _response(
                302,
                headers: {
                  'location': '/cdn/entry.json',
                },
              ),
          'https://example.com/cdn/entry.json': () async =>
              _response(200, body: _entryBytes),
          'https://example.com/komunitas.satu/artifact.zip':
              () async => _response(
                307,
                headers: {
                  'location':
                      'https://cdn.example.net/a.zip',
                },
              ),
          'https://cdn.example.net/a.zip': () async =>
              _response(200, body: _artifactBytes),
        });
        final bytes = await _fetcher(ok)(_candidate());
        expect(bytes.artifactBytes, _artifactBytes);
        expect(ok.calls, hasLength(4));

        for (final location in [
          'http://example.com/cdn/entry.json',
          'https://animeindo.cloud/entry.json',
          'https://example.com/cdn/entry.json?sig=abc',
          'https://user:pass@example.com/entry.json',
          '/komunitas.satu/entry.json',
        ]) {
          final transport = _MockTransport({
            'https://example.com/komunitas.satu/entry.json':
                () async => _response(
                  302,
                  headers: {'location': location},
                ),
          });
          await expectLater(
            _fetcher(transport)(_candidate()),
            throwsA(
              isA<HutatsuPluginInstallFetchException>(),
            ),
          );
          expect(transport.calls, hasLength(1));
        }

        // Rantai redirect melewati batas hop.
        final chain = _MockTransport({
          for (var i = 0; i <= 4; i++)
            'https://example.com/hop$i.json': () async =>
                _response(
                  302,
                  headers: {
                    'location': '/hop${i + 1}.json',
                  },
                ),
        });
        await expectLater(
          _fetcher(chain)(
            _candidate(
              entryUrl: 'https://example.com/hop0.json',
            ),
          ),
          throwsA(
            isA<HutatsuPluginInstallFetchException>(),
          ),
        );
        expect(
          chain.calls,
          hasLength(
            hutatsuCommunityBytesMaxRedirects + 1,
          ),
        );
      },
    );

    test(
      '429 Retry-After: cooldown host, panggilan '
      'berikutnya nol jaringan sampai lewat',
      () async {
        var now = DateTime.utc(2026, 12, 19, 10);
        var limited = true;
        final transport = _MockTransport({
          'https://example.com/komunitas.satu/entry.json':
              () async => limited
              ? _response(
                  429,
                  headers: {'retry-after': '120'},
                )
              : _response(200, body: _entryBytes),
          'https://example.com/komunitas.satu/artifact.zip':
              () async =>
                  _response(200, body: _artifactBytes),
        });
        final fetcher = _fetcher(
          transport,
          now: () => now,
        );
        await expectLater(
          fetcher(_candidate()),
          throwsA(
            isA<HutatsuPluginInstallFetchException>(),
          ),
        );
        expect(
          fetcher.cooldownUntilFor('example.com'),
          now.add(const Duration(seconds: 120)),
        );
        limited = false;
        await expectLater(
          fetcher(_candidate()),
          throwsA(
            isA<HutatsuPluginInstallFetchException>(),
          ),
        );
        expect(transport.calls, hasLength(1));
        now = now.add(const Duration(seconds: 121));
        final bytes = await fetcher(_candidate());
        expect(bytes.artifactBytes, _artifactBytes);
      },
    );

    test(
      'timeout total: transport menggantung dan '
      'slow-drip ditolak',
      () async {
        final hanging = _MockTransport({
          'https://example.com/komunitas.satu/entry.json':
              () => Completer<
                    HutatsuPluginIndexHttpResponse
                  >()
                  .future,
        });
        await expectLater(
          _fetcher(
            hanging,
            timeout: const Duration(milliseconds: 50),
          )(_candidate()),
          throwsA(
            isA<HutatsuPluginInstallFetchException>(),
          ),
        );

        final dripController =
            StreamController<List<int>>();
        final drip = _MockTransport({
          'https://example.com/komunitas.satu/entry.json':
              () async => _response(
                200,
                stream: dripController.stream,
              ),
        });
        final future = _fetcher(
          drip,
          timeout: const Duration(milliseconds: 50),
        )(_candidate());
        dripController.add([123]);
        await expectLater(
          future,
          throwsA(
            isA<HutatsuPluginInstallFetchException>(),
          ),
        );
        await dripController.close();
      },
    );

    test(
      'gate flip di tengah fetch: byte dibuang, '
      'artefak tidak diambil',
      () async {
        var kids = false;
        final transport = _MockTransport({
          'https://example.com/komunitas.satu/entry.json':
              () async {
                kids = true;
                return _response(200, body: _entryBytes);
              },
          'https://example.com/komunitas.satu/artifact.zip':
              () async =>
                  _response(200, body: _artifactBytes),
        });
        await expectLater(
          _fetcher(
            transport,
            contextProvider: () =>
                _context(isKids: kids),
          )(_candidate()),
          throwsA(
            isA<HutatsuPluginInstallFetchException>(),
          ),
        );
        expect(transport.calls, hasLength(1));
      },
    );

    test(
      'konkuren ditolak jujur, tidak diantre',
      () async {
        final gate = Completer<void>();
        final transport = _MockTransport({
          'https://example.com/komunitas.satu/entry.json':
              () async {
                await gate.future;
                return _response(200, body: _entryBytes);
              },
          'https://example.com/komunitas.satu/artifact.zip':
              () async =>
                  _response(200, body: _artifactBytes),
        });
        final fetcher = _fetcher(transport);
        final first = fetcher(_candidate());
        await expectLater(
          fetcher(_candidate()),
          throwsA(
            isA<HutatsuPluginInstallFetchException>(),
          ),
        );
        gate.complete();
        final bytes = await first;
        expect(bytes.artifactBytes, _artifactBytes);
      },
    );

    test(
      'wiring produksi: muat nol jaringan, pasang '
      'tanpa pengakuan nol jaringan, ketukan + '
      'pengakuan memasang mulai nonaktif',
      () async {
        final transport = _happyTransport();
        final wiring = HutatsuCommunityWiring(
          contextProvider: _context,
          now: () => DateTime.utc(2026, 12, 19, 10),
        );
        final entry = HutatsuCommunityHubEntry(
          candidate: _candidate(),
          ecosystem: HutatsuCommunityEcosystem.hayase,
          signerStatus:
              HutatsuCommunitySignerStatus.consistent,
          signerFingerprint: 'AA:BB:CC',
          scanStatus: HutatsuCommunityScanStatus.passed,
          nsfwDeclaration:
              HutatsuCommunityNsfwDeclaration
                  .declaredSafe,
          quarantineUntil: DateTime.utc(2026, 12, 18),
        );
        expect(
          wiring.registerSource(
            HutatsuCommunityEcosystem.hayase,
            () async => [entry],
          ),
          isTrue,
        );
        expect(
          wiring.registerProductionBytesFetcher(
            transport: transport.call,
          ),
          isTrue,
        );
        expect(
          wiring.registerProductionBytesFetcher(
            transport: transport.call,
          ),
          isFalse,
        );

        final loaded = await wiring.loadCatalog();
        expect(loaded, hasLength(1));
        expect(transport.calls, isEmpty);
        expect(wiring.explicitInstallInProgress, isFalse);

        final unacknowledged = await wiring.install(
          entry.candidate,
          HutatsuPluginInstallConfirmation
              .fromDisplayedCandidate(entry.candidate),
        );
        expect(unacknowledged.isInstalled, isFalse);
        expect(transport.calls, isEmpty);

        final installed = await wiring.install(
          entry.candidate,
          HutatsuPluginInstallConfirmation
              .fromDisplayedCandidate(
                entry.candidate,
                unverifiedAcknowledged: true,
              ),
        );
        expect(installed.isInstalled, isTrue);
        expect(installed.startsDisabled, isTrue);
        expect(transport.calls, hasLength(2));
        expect(wiring.explicitInstallInProgress, isFalse);
      },
    );
  });
}
