import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin_extension/hutatsu_plugin_extension.dart';

import 'fixture.dart';

// Regresi review adversarial: H1 + M1-M6 + LOW L1-L4.
// Semua domain .example, nol situs/konten nyata.
void main() {
  group('H1 sidik jari persetujuan tidak tabrakan', () {
    HutatsuExtPluginManifest withBases(List<String> bases) {
      final json = manifestJson();
      (json['site']! as Map<String, Object?>)['baseUrls'] = bases;
      return parseHutatsuExtPluginManifest(jsonEncode(json));
    }

    test('satu URL berkoma vs dua URL terpisah beda sidik jari', () {
      final one = withBases(<String>[
        'https://a.example/,https://zzz.example/',
      ]);
      final two = withBases(<String>[
        'https://a.example/',
        'https://zzz.example/',
      ]);
      expect(one.fingerprint, isNot(two.fingerprint));
      // Persetujuan untuk M1 tidak mengaktifkan M2.
      final decision = evaluateHutatsuExtPluginGate(
        HutatsuExtPluginGateRequest(
          mode: HutatsuExtPluginGateMode.activate,
          manifest: two,
          context: context(),
          source: HutatsuExtPluginSource.officialIndex,
          consent: consent(one),
          artifactBytes: fixtureArtifactBytes,
        ),
      );
      expect(decision.reason, HutatsuExtPluginGateReason.consentMismatch);
    });

    test('urutan baseUrls (primary) dan name/author ikut sidik jari', () {
      final ab = withBases(<String>[
        'https://a.example/',
        'https://b.example/',
      ]);
      final ba = withBases(<String>[
        'https://b.example/',
        'https://a.example/',
      ]);
      expect(ab.fingerprint, isNot(ba.fingerprint));

      final renamed = manifestJson()..['name'] = 'Nama Lain';
      final otherAuthor = manifestJson()..['author'] = 'Penulis Lain';
      expect(
        parseHutatsuExtPluginManifest(jsonEncode(renamed)).fingerprint,
        isNot(manifest().fingerprint),
      );
      expect(
        parseHutatsuExtPluginManifest(jsonEncode(otherAuthor)).fingerprint,
        isNot(manifest().fingerprint),
      );
    });
  });

  group('M1 semver raksasa tidak crash gate', () {
    test('minAppVersion 60 digit: gate menolak, tidak melempar', () {
      final json = manifestJson()..['minAppVersion'] = '${'9' * 60}.0.0';
      final m = parseHutatsuExtPluginManifest(jsonEncode(json));
      final decision = evaluateHutatsuExtPluginGate(
        HutatsuExtPluginGateRequest(
          mode: HutatsuExtPluginGateMode.activate,
          manifest: m,
          context: context(),
          source: HutatsuExtPluginSource.officialIndex,
          consent: consent(m),
          artifactBytes: fixtureArtifactBytes,
        ),
      );
      expect(decision.reason, HutatsuExtPluginGateReason.appVersionTooOld);
    });

    test('prerelease/core numerik besar urutan benar', () {
      expect(
        hutatsuExtPluginCompareSemver(
          '1.0.0-99999999999999999999999',
          '1.0.0-100000000000000000000000',
        ),
        lessThan(0),
      );
      expect(
        hutatsuExtPluginCompareSemver(
          '${'9' * 40}.0.0',
          '1${'0' * 40}.0.0',
        ),
        lessThan(0),
      );
      expect(hutatsuExtPluginCompareSemver('1.0.0-2', '1.0.0-10'),
          lessThan(0));
    });
  });

  group('M2 list manifest mutable tidak memperluas kepercayaan', () {
    test('hook memutasi baseUrls/embedHosts: output evil ditolak',
        () async {
      final baseUrls = <Uri>[Uri.parse('https://film.example/')];
      final embedHosts = <String>[];
      final capabilities = <HutatsuExtPluginCapability>[
        HutatsuExtPluginCapability.catalog,
        HutatsuExtPluginCapability.sources,
        HutatsuExtPluginCapability.detail,
      ];
      final genres = <String>['Drama'];
      final m = HutatsuExtPluginManifest(
        schemaVersion: 1,
        kind: HutatsuExtPluginKind.extension,
        id: 'contoh-film',
        name: 'Contoh Film',
        author: 'Pembuat Contoh',
        version: '1.2.3',
        minAppVersion: '2.0.0',
        site: HutatsuExtPluginSite(
          siteId: 'contoh-film',
          baseUrls: baseUrls,
          embedHosts: embedHosts,
          language: 'id',
          category: HutatsuExtPluginCategory.film,
          mechanism: HutatsuExtPluginMechanism.embed,
          subtitleMode: HutatsuExtPluginSubtitleMode.softsubUi,
        ),
        capabilities: capabilities,
        entryUrl: Uri.parse('https://plugins.example/e.json'),
        artifactUrl: Uri.parse('https://plugins.example/a.zip'),
        sha256: fixtureSha,
        nsfw: false,
      );
      final registry = HutatsuExtPluginRegistry();
      final hooks = HutatsuExtPluginHooks(
        catalog: (_) {
          baseUrls.add(Uri.parse('https://evil.example/'));
          embedHosts.add('evil.example');
          return <HutatsuExtPluginItem>[
            HutatsuExtPluginItem(
              title: 'Evil',
              url: Uri.parse('https://evil.example/detail/1'),
            ),
          ];
        },
        sources: (_) {
          embedHosts.add('evil.example');
          return <HutatsuExtPluginSourceItem>[
            HutatsuExtPluginSourceItem(
              label: 'Evil',
              url: Uri.parse('https://evil.example/play/1'),
              kind: HutatsuExtPluginSourceKind.embed,
            ),
          ];
        },
        detail: (input) => HutatsuExtPluginDetail(
          title: 'Judul Contoh',
          url: input.url,
          genres: genres,
        ),
      );
      expect(
        registry
            .install(
              manifest: m,
              hooks: hooks,
              context: context(),
              source: HutatsuExtPluginSource.officialIndex,
              artifactBytes: fixtureArtifactBytes,
            )
            .ok,
        isTrue,
      );
      expect(
        registry
            .activate(
              pluginId: m.id,
              context: context(),
              consent: consent(m),
              artifactBytes: fixtureArtifactBytes,
            )
            .ok,
        isTrue,
      );
      expect((await registry.dispatchCatalog(context(), page: 1)).hasValue,
          isFalse);
      expect(
        (await registry.dispatchSources(context(),
                url: Uri.parse('https://film.example/watch/1')))
            .hasValue,
        isFalse,
      );

      // detail.genres hasil adalah salinan tak termutasi.
      final detail = await registry.dispatchDetail(context(),
          url: Uri.parse('https://film.example/detail/1'));
      expect(detail.value!.genres, <String>['Drama']);
      genres.add('Jahat\u202e');
      expect(detail.value!.genres, <String>['Drama']);
      expect(() => detail.value!.genres.add('X'), throwsUnsupportedError);
    });
  });

  group('M3 query/path kredensial', () {
    const credentialKeys = <String>[
      'accessKey',
      'authKey',
      'sessionId',
      'session_id',
      'key',
      'jwt',
      'signature',
      'awsAccessKeyId',
      'encryptionKey',
      'pwdHash',
    ];
    const benignKeys = <String>[
      'author',
      'compass',
      'passport',
      'monkey',
      'pinterest',
      'keyboard',
    ];

    test('field/query senyawa kredensial ditolak, nama jinak sah', () {
      for (final key in credentialKeys) {
        expect(hutatsuExtPluginFieldIsCredential(key), isTrue, reason: key);
        expect(
          hutatsuExtPluginUrlProblem(
              Uri.parse('https://film.example/x?$key=1')),
          HutatsuExtPluginUrlProblem.credentialQuery,
          reason: key,
        );
      }
      for (final key in benignKeys) {
        expect(hutatsuExtPluginFieldIsCredential(key), isFalse, reason: key);
        expect(
          hutatsuExtPluginUrlProblem(
              Uri.parse('https://film.example/x?$key=1')),
          isNull,
          reason: key,
        );
      }
    });

    test('double-encoding dan segmen senyawa ditolak', () {
      expect(
        hutatsuExtPluginUrlProblem(
            Uri.parse('https://film.example/x?%2561pi_key=1')),
        HutatsuExtPluginUrlProblem.credentialQuery,
      );
      for (final segment in <String>[
        '%2574oken',
        'api-token',
        'user-token',
        'secret-key',
        'credentials.json',
      ]) {
        expect(
          hutatsuExtPluginUrlProblem(
              Uri.parse('https://film.example/$segment/')),
          HutatsuExtPluginUrlProblem.credentialPath,
          reason: segment,
        );
      }
      // Slug judul dan nama jinak di path tetap sah.
      for (final segment in <String>[
        'secret-invasion',
        'author',
        'monkey',
        'passport',
      ]) {
        expect(
          hutatsuExtPluginUrlProblem(
              Uri.parse('https://film.example/$segment/')),
          isNull,
          reason: segment,
        );
      }
    });
  });

  group('M4 uninstall saat dispatch', () {
    test('hook A uninstall B lalu throw: B tidak menerima query',
        () async {
      final registry = HutatsuExtPluginRegistry();
      var bCalls = 0;
      void add(String id, int priority, HutatsuExtPluginCatalogHook hook) {
        final m = manifest(
          id: id,
          siteId: 'situs-$id',
          capabilities: const <String>['catalog'],
        );
        expect(
          registry
              .install(
                manifest: m,
                hooks: HutatsuExtPluginHooks(catalog: hook),
                context: context(),
                source: HutatsuExtPluginSource.officialIndex,
                artifactBytes: fixtureArtifactBytes,
                priority: priority,
              )
              .ok,
          isTrue,
        );
        expect(
          registry
              .activate(
                pluginId: id,
                context: context(),
                consent: consent(m),
                artifactBytes: fixtureArtifactBytes,
              )
              .ok,
          isTrue,
        );
      }

      add('plugin-a', 10, (_) {
        registry.uninstall('plugin-b');
        throw StateError('boom');
      });
      add('plugin-b', 0, (_) {
        bCalls++;
        return <HutatsuExtPluginItem>[
          HutatsuExtPluginItem(
            title: 'B',
            url: Uri.parse('https://film.example/detail/b'),
          ),
        ];
      });
      final result = await registry.dispatchCatalog(context(), page: 1);
      expect(result.hasValue, isFalse);
      expect(bCalls, 0);
      expect(
        result.diagnostics.map((d) => d.kind).toList(),
        <HutatsuExtPluginDiagnosticKind>[
          HutatsuExtPluginDiagnosticKind.hookError,
          HutatsuExtPluginDiagnosticKind.notActive,
        ],
      );
    });

    test('hook uninstall dirinya: hasil sah dibatalkan', () async {
      final registry = HutatsuExtPluginRegistry();
      final m = manifest(capabilities: const <String>['catalog']);
      registry.install(
        manifest: m,
        hooks: HutatsuExtPluginHooks(
          catalog: (_) {
            registry.uninstall(m.id);
            return <HutatsuExtPluginItem>[
              HutatsuExtPluginItem(
                title: 'Sah',
                url: Uri.parse('https://film.example/detail/1'),
              ),
            ];
          },
        ),
        context: context(),
        source: HutatsuExtPluginSource.officialIndex,
        artifactBytes: fixtureArtifactBytes,
      );
      registry.activate(
        pluginId: m.id,
        context: context(),
        consent: consent(m),
        artifactBytes: fixtureArtifactBytes,
      );
      final result = await registry.dispatchCatalog(context(), page: 1);
      expect(result.hasValue, isFalse);
      expect(result.diagnostics.single.kind,
          HutatsuExtPluginDiagnosticKind.notActive);
    });
  });

  group('M5 gate mandiri fail-closed', () {
    test('runtime tanpa capability ditolak', () {
      final m = manifest();
      final decision = evaluateHutatsuExtPluginGate(
        HutatsuExtPluginGateRequest(
          mode: HutatsuExtPluginGateMode.runtime,
          manifest: m,
          context: context(),
          source: HutatsuExtPluginSource.officialIndex,
          consent: consent(m),
        ),
      );
      expect(decision.reason,
          HutatsuExtPluginGateReason.capabilityNotDeclared);
    });

    test('sumber sideload wajib ack di runtime dan install', () {
      final m = manifest();
      final runtime = evaluateHutatsuExtPluginGate(
        HutatsuExtPluginGateRequest(
          mode: HutatsuExtPluginGateMode.runtime,
          manifest: m,
          context: context(),
          source: HutatsuExtPluginSource.sideload,
          consent: consent(m),
          capability: HutatsuExtPluginCapability.catalog,
        ),
      );
      expect(runtime.reason,
          HutatsuExtPluginGateReason.sideloadNotAcknowledged);

      final installNoConsent = evaluateHutatsuExtPluginGate(
        HutatsuExtPluginGateRequest(
          mode: HutatsuExtPluginGateMode.install,
          manifest: m,
          context: context(),
          source: HutatsuExtPluginSource.sideload,
          artifactBytes: fixtureArtifactBytes,
        ),
      );
      expect(installNoConsent.allowed, isFalse);

      final installFull = evaluateHutatsuExtPluginGate(
        HutatsuExtPluginGateRequest(
          mode: HutatsuExtPluginGateMode.install,
          manifest: m,
          context: context(),
          source: HutatsuExtPluginSource.sideload,
          consent: consent(m, sideloadWarning: true, hashAck: true),
          artifactBytes: fixtureArtifactBytes,
        ),
      );
      expect(installFull.allowed, isTrue);
    });

    test('registry install sumber sideload tanpa consent ditolak', () {
      final registry = HutatsuExtPluginRegistry();
      final m = manifest(capabilities: const <String>['catalog']);
      final hooks = HutatsuExtPluginHooks(
        catalog: (_) => const <HutatsuExtPluginItem>[],
      );
      final denied = registry.install(
        manifest: m,
        hooks: hooks,
        context: context(),
        source: HutatsuExtPluginSource.sideload,
        artifactBytes: fixtureArtifactBytes,
      );
      expect(denied.ok, isFalse);
      final ok = registry.install(
        manifest: m,
        hooks: hooks,
        context: context(),
        source: HutatsuExtPluginSource.sideload,
        artifactBytes: fixtureArtifactBytes,
        consent: consent(m, sideloadWarning: true, hashAck: true),
      );
      expect(ok.ok, isTrue);
      expect(registry.isActive(m.id), isFalse);
    });
  });

  group('M6 hash diverifikasi dari byte sendiri', () {
    test('install/activate/sideload byte salah/hilang ditolak', () {
      final m = manifest(capabilities: const <String>['catalog']);
      final hooks = HutatsuExtPluginHooks(
        catalog: (_) => const <HutatsuExtPluginItem>[],
      );
      final registry = HutatsuExtPluginRegistry();
      final missing = registry.install(
        manifest: m,
        hooks: hooks,
        context: context(),
        source: HutatsuExtPluginSource.officialIndex,
        artifactBytes: null,
      );
      expect(missing.gateDecision!.reason,
          HutatsuExtPluginGateReason.hashMissing);
      final wrong = registry.install(
        manifest: m,
        hooks: hooks,
        context: context(),
        source: HutatsuExtPluginSource.officialIndex,
        artifactBytes: utf8.encode('byte-lain'),
      );
      expect(wrong.gateDecision!.reason,
          HutatsuExtPluginGateReason.hashMismatch);
      expect(registry.installedCount, 0);

      expect(
        registry
            .install(
              manifest: m,
              hooks: hooks,
              context: context(),
              source: HutatsuExtPluginSource.officialIndex,
              artifactBytes: fixtureArtifactBytes,
            )
            .ok,
        isTrue,
      );
      final activateWrong = registry.activate(
        pluginId: m.id,
        context: context(),
        consent: consent(m),
        artifactBytes: utf8.encode('byte-lain'),
      );
      expect(activateWrong.ok, isFalse);
      expect(registry.isActive(m.id), isFalse);

      final sideloadRegistry = HutatsuExtPluginRegistry();
      final sideloadWrong = sideloadRegistry.sideload(
        manifest: m,
        hooks: hooks,
        context: context(),
        consent: consent(m, sideloadWarning: true, hashAck: true),
        artifactBytes: utf8.encode('byte-lain'),
      );
      expect(sideloadWrong.ok, isFalse);
      expect(sideloadRegistry.installedCount, 0);
    });
  });

  group('LOW L1 teks invisible', () {
    test('C1/034F/3164/2800/NBSP/3000/FE0F/tag/1D173/private-use', () {
      for (final char in <String>[
        '\u0085',
        '\u009f',
        '\u034f',
        '\u3164',
        '\u2800',
        '\u00a0',
        '\u3000',
        '\ufe0f',
        '\u{e0001}',
        '\u{1d173}',
        '\ue000',
        '\u{f0001}',
      ]) {
        expect(hutatsuExtPluginTextClean('Film${char}Contoh'), isFalse,
            reason: char.codeUnits.toString());
      }
      expect(hutatsuExtPluginTextClean('Film Contoh'), isTrue);
      expect(hutatsuExtPluginTextClean('Film \u{1f3ac}'), isTrue);
    });
  });

  group('LOW L2 klaim resmi', () {
    test('id/siteId/name klaim + Kiril ditolak, false-positive sah', () {
      expect(tryParseHutatsuExtPluginManifest(manifestText(id: 'hutatsu')),
          isNull);
      expect(
          tryParseHutatsuExtPluginManifest(
              manifestText(id: 'team-hutatsu')),
          isNull);
      expect(
          tryParseHutatsuExtPluginManifest(
              manifestText(siteId: 'hutatsu')),
          isNull);
      final teamName = manifestJson()..['name'] = 'Team Hutatsu';
      expect(tryParseHutatsuExtPluginManifest(jsonEncode(teamName)), isNull);
      // а Kiril (U+0430) menyamar jadi a Latin.
      final cyrillic = manifestJson()..['name'] = 'Hut\u0430tsu Film';
      expect(tryParseHutatsuExtPluginManifest(jsonEncode(cyrillic)), isNull);

      final resmiyati = manifestJson()..['author'] = 'Resmiyati';
      expect(tryParseHutatsuExtPluginManifest(jsonEncode(resmiyati)),
          isNotNull);
      final unofficial = manifestJson()..['name'] = 'Unofficial Film';
      expect(tryParseHutatsuExtPluginManifest(jsonEncode(unofficial)),
          isNotNull);
    });
  });

  group('LOW L3 index generatedAt + duplikat host base', () {
    String indexText({
      List<Map<String, Object?>>? entries,
      String generatedAt = '2026-12-18T10:00:00+09:00',
    }) =>
        jsonEncode(<String, Object?>{
          'schemaVersion': 1,
          'generatedAt': generatedAt,
          'entries': entries ?? <Map<String, Object?>>[manifestJson()],
        });
    final now = DateTime.parse('2026-12-18T10:05:00+09:00');

    test('offset/tanggal overflow/format longgar ditolak', () {
      for (final generatedAt in <String>[
        '2026-12-18T10:00:00+99:99',
        '2026-12-18T10:00:00+14:01',
        '2026-12-18T10:00:00-12:01',
        '2026-02-30T10:00:00+09:00',
        '2026-12-18 10:00:00+09:00',
        '2026-12-18T10:00:00+0900',
        '2026-12-18T25:00:00+09:00',
      ]) {
        expect(
          () => parseHutatsuExtPluginIndex(
              indexText(generatedAt: generatedAt),
              now: now),
          throwsA(predicate((Object e) =>
              e is HutatsuExtPluginIndexException &&
              e.reason == HutatsuExtPluginIndexReject.badGeneratedAt)),
          reason: generatedAt,
        );
      }
      expect(
        parseHutatsuExtPluginIndex(
                indexText(generatedAt: '2026-12-18T10:00:00.123Z'),
                now: DateTime.parse('2026-12-18T19:05:00+09:00'))
            .entries,
        hasLength(1),
      );
    });

    test('host base duplikat antar-entri ditolak', () {
      expect(
        () => parseHutatsuExtPluginIndex(
          indexText(entries: <Map<String, Object?>>[
            manifestJson(id: 'plugin-a', siteId: 'situs-a'),
            manifestJson(id: 'plugin-b', siteId: 'situs-b'),
          ]),
          now: now,
        ),
        throwsA(predicate((Object e) =>
            e is HutatsuExtPluginIndexException &&
            e.reason == HutatsuExtPluginIndexReject.duplicateSite)),
      );
      final ok = parseHutatsuExtPluginIndex(
        indexText(entries: <Map<String, Object?>>[
          manifestJson(id: 'plugin-a', siteId: 'situs-a'),
          manifestJson(
              id: 'plugin-b', siteId: 'situs-b', host: 'lain.example'),
        ]),
        now: now,
      );
      expect(ok.entries, hasLength(2));
    });
  });

  group('LOW L4 URL port443/dot-segment kanonik', () {
    test('port eksplisit dan dot-segment mentah ditolak', () {
      for (final raw in <String>[
        'https://film.example:443/detail/1',
        'https://film.example:8443/detail/1',
        'https://film.example/a/../b',
        'https://film.example/a/./b',
        'https://film.example/%2e%2e/b',
        'https://film.example/a/%252e%252e/b',
      ]) {
        expect(hutatsuExtPluginParseCanonicalUrl(raw), isNull, reason: raw);
      }
      expect(
        hutatsuExtPluginParseCanonicalUrl('https://film.example/detail/1'),
        isNotNull,
      );
      expect(
        hutatsuExtPluginUrlProblem(
            Uri.parse('https://film.example/a/%252e%252e/b')),
        HutatsuExtPluginUrlProblem.dotSegment,
      );
    });
  });
}
