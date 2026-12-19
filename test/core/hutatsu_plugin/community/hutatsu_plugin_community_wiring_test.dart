import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final _now = DateTime.utc(2026, 12, 19, 9);
final _artifactBytes = utf8.encode('artefak-komunitas-fixture');

List<int> _entryBytes(String id) {
  return utf8.encode(
    jsonEncode(<String, Object?>{
      'schemaVersion': 1,
      'id': id,
      'version': '1.0.0',
      'kind': 'extension',
      'runtime': 'declarative',
      'hooks': const ['catalogProvide'],
    }),
  );
}

HutatsuPluginGateContext _context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
  );
}

HutatsuCommunityHubEntry _entry({
  String id = 'komunitas.satu',
  HutatsuCommunityEcosystem ecosystem =
      HutatsuCommunityEcosystem.hayase,
  HutatsuPluginSource source =
      HutatsuPluginSource.communityVerified,
  HutatsuCommunityScanStatus scanStatus =
      HutatsuCommunityScanStatus.passed,
  bool nsfw = false,
  DateTime? quarantineUntil,
  String? entryPin,
}) {
  return HutatsuCommunityHubEntry(
    candidate: HutatsuPluginCatalogCandidate(
      manifest: HutatsuPluginManifest(
        schemaVersion: 1,
        id: id,
        name: 'Komunitas $id',
        version: '1.0.0',
        kind: HutatsuPluginKind.extension,
        capabilities: const [
          HutatsuPluginCapability.catalogProvide,
        ],
        entryUrl: 'https://example.com/$id/entry.json',
        artifactUrl:
            'https://example.com/$id/artifact.zip',
        sha256: hutatsuPluginSha256Hex(_artifactBytes),
        entrySha256: hutatsuPluginSha256Hex(_entryBytes(id)),
        nsfw: nsfw,
        minAppVersion: '2.0.0',
      ),
      source: source,
      entrySha256Pin:
          entryPin ??
          hutatsuPluginSha256Hex(_entryBytes(id)),
    ),
    ecosystem: ecosystem,
    signerStatus: HutatsuCommunitySignerStatus.consistent,
    signerFingerprint: 'AA:BB:CC',
    scanStatus: scanStatus,
    nsfwDeclaration: nsfw
        ? HutatsuCommunityNsfwDeclaration.declaredAdult
        : HutatsuCommunityNsfwDeclaration.declaredSafe,
    quarantineUntil: quarantineUntil,
  );
}

HutatsuPluginInstallConfirmation _confirmation(
  HutatsuCommunityHubEntry entry, {
  bool acknowledged = true,
}) {
  return HutatsuPluginInstallConfirmation
      .fromDisplayedCandidate(
        entry.candidate,
        unverifiedAcknowledged: acknowledged,
      );
}

void main() {
  group('wiring komunitas hub', () {
    test(
      'tanpa sumber/fetcher loader+installer null jujur, '
      'registrasi pertama menang per ekosistem/fetcher',
      () {
        final wiring = HutatsuCommunityWiring(
          contextProvider: _context,
          now: () => _now,
        );
        expect(wiring.loader, isNull);
        expect(wiring.installer, isNull);
        expect(wiring.hasSource, isFalse);
        expect(wiring.hasInstaller, isFalse);

        expect(
          wiring.registerSource(
            HutatsuCommunityEcosystem.hayase,
            () async => [_entry()],
          ),
          isTrue,
        );
        expect(
          wiring.registerSource(
            HutatsuCommunityEcosystem.hayase,
            () async => const [],
          ),
          isFalse,
        );
        expect(wiring.loader, isNotNull);
        expect(wiring.installer, isNull);

        Future<HutatsuPluginInstallBytes> fetcher(
          HutatsuPluginCatalogCandidate candidate,
        ) async {
          return HutatsuPluginInstallBytes(
            artifactBytes: _artifactBytes,
            entryBytes: _entryBytes(
              candidate.manifest.id,
            ),
          );
        }

        expect(wiring.registerBytesFetcher(fetcher), isTrue);
        expect(wiring.registerBytesFetcher(fetcher), isFalse);
        expect(wiring.installer, isNotNull);
        expect(
          wiring.registeredEcosystems,
          [HutatsuCommunityEcosystem.hayase],
        );
      },
    );

    test(
      'muat gabungan urutan ekosistem, entri ekosistem '
      'asing ditahan, muat tidak memasang',
      () async {
        var fetches = 0;
        final wiring = HutatsuCommunityWiring(
          contextProvider: _context,
          now: () => _now,
        );
        wiring.registerSource(
          HutatsuCommunityEcosystem.shiru,
          () async => [
            _entry(
              id: 'komunitas.shiru',
              ecosystem: HutatsuCommunityEcosystem.shiru,
            ),
          ],
        );
        wiring.registerSource(
          HutatsuCommunityEcosystem.aniyomiMihon,
          () async => [
            _entry(
              id: 'komunitas.aniyomi',
              ecosystem:
                  HutatsuCommunityEcosystem.aniyomiMihon,
            ),
            // Mengaku Hayase dari sumber Aniyomi/Mihon:
            // label jalur tidak boleh dipalsukan sumber.
            _entry(id: 'komunitas.palsu'),
          ],
        );
        wiring.registerBytesFetcher((candidate) async {
          fetches++;
          return HutatsuPluginInstallBytes(
            artifactBytes: _artifactBytes,
            entryBytes: _entryBytes(
              candidate.manifest.id,
            ),
          );
        });

        final entries = await wiring.loadCatalog();
        expect(
          entries.map((e) => e.id),
          ['komunitas.aniyomi', 'komunitas.shiru'],
        );
        expect(
          entries.every((e) => e.unverified),
          isTrue,
        );
        expect(fetches, 0);
      },
    );

    test(
      'gate Kids/incognito/identitas/purge: nol sumber '
      'dipanggil, katalog kosong, pasang ditolak',
      () async {
        for (final blocked in [
          _context(isKids: true),
          _context(isIncognito: true),
          _context(identityLoaded: false),
        ]) {
          var sourceCalls = 0;
          var fetches = 0;
          final wiring = HutatsuCommunityWiring(
            contextProvider: () => blocked,
            now: () => _now,
          );
          final entry = _entry();
          wiring.registerSource(
            HutatsuCommunityEcosystem.hayase,
            () async {
              sourceCalls++;
              return [entry];
            },
          );
          wiring.registerBytesFetcher((candidate) async {
            fetches++;
            return HutatsuPluginInstallBytes(
              artifactBytes: _artifactBytes,
              entryBytes: _entryBytes(entry.id),
            );
          });

          expect(await wiring.loadCatalog(), isEmpty);
          final result = await wiring.install(
            entry.candidate,
            _confirmation(entry),
          );
          expect(result.isInstalled, isFalse);
          expect(sourceCalls, 0);
          expect(fetches, 0);
        }

        var sourceCalls = 0;
        final purging = HutatsuCommunityWiring(
          contextProvider: _context,
          purgeBlocked: () => true,
          now: () => _now,
        );
        purging.registerSource(
          HutatsuCommunityEcosystem.hayase,
          () async {
            sourceCalls++;
            return [_entry()];
          },
        );
        expect(await purging.loadCatalog(), isEmpty);
        expect(sourceCalls, 0);
      },
    );

    test(
      'pasang eksplisit terkonfirmasi: re-resolve, fetch '
      'sekali, terpasang mulai nonaktif',
      () async {
        var fetches = 0;
        final wiring = HutatsuCommunityWiring(
          contextProvider: _context,
          now: () => _now,
        );
        final entry = _entry();
        wiring.registerSource(
          HutatsuCommunityEcosystem.hayase,
          () async => [entry],
        );
        wiring.registerBytesFetcher((candidate) async {
          fetches++;
          return HutatsuPluginInstallBytes(
            artifactBytes: _artifactBytes,
            entryBytes: _entryBytes(candidate.manifest.id),
          );
        });

        final result = await wiring.install(
          entry.candidate,
          _confirmation(entry),
        );
        expect(fetches, 1);
        expect(result.isInstalled, isTrue);
        expect(result.startsDisabled, isTrue);
        expect(
          result.planDecision,
          HutatsuPluginInstallPlanDecision
              .readyCommunityManual,
        );
      },
    );

    test(
      'tanpa pengakuan / kandidat resmi / belum terhubung: '
      'ditolak tanpa fetch',
      () async {
        var fetches = 0;
        final wiring = HutatsuCommunityWiring(
          contextProvider: _context,
          now: () => _now,
        );
        final entry = _entry();
        wiring.registerSource(
          HutatsuCommunityEcosystem.hayase,
          () async => [entry],
        );
        wiring.registerBytesFetcher((candidate) async {
          fetches++;
          return HutatsuPluginInstallBytes(
            artifactBytes: _artifactBytes,
            entryBytes: _entryBytes(entry.id),
          );
        });

        final unacknowledged = await wiring.install(
          entry.candidate,
          _confirmation(entry, acknowledged: false),
        );
        expect(unacknowledged.isInstalled, isFalse);
        expect(
          unacknowledged.planDecision,
          HutatsuPluginInstallPlanDecision
              .unverifiedNotAcknowledged,
        );

        final official = _entry(
          id: 'resmi.satu',
          source: HutatsuPluginSource.officialIndex,
        );
        final officialResult = await wiring.install(
          official.candidate,
          _confirmation(official),
        );
        expect(officialResult.isInstalled, isFalse);
        expect(fetches, 0);

        final bare = HutatsuCommunityWiring(
          contextProvider: _context,
          now: () => _now,
        );
        final notConnected = await bare.install(
          entry.candidate,
          _confirmation(entry),
        );
        expect(notConnected.isInstalled, isFalse);
        expect(
          notConnected.decision,
          HutatsuPluginInstallWiringDecision
              .fetchUnavailable,
        );
      },
    );

    test(
      'entri berubah/hilang/karantina/NSFW sesudah '
      'ditampilkan: re-resolve menolak tanpa fetch',
      () async {
        Future<void> check(
          HutatsuCommunityHubEntry displayed,
          List<HutatsuCommunityHubEntry> current, {
          HutatsuPluginGateContext? context,
        }) async {
          var fetches = 0;
          final wiring = HutatsuCommunityWiring(
            contextProvider: () => context ?? _context(),
            now: () => _now,
          );
          wiring.registerSource(
            HutatsuCommunityEcosystem.hayase,
            () async => current,
          );
          wiring.registerBytesFetcher((candidate) async {
            fetches++;
            return HutatsuPluginInstallBytes(
              artifactBytes: _artifactBytes,
              entryBytes: _entryBytes(displayed.id),
            );
          });
          final result = await wiring.install(
            displayed.candidate,
            _confirmation(displayed),
          );
          expect(result.isInstalled, isFalse);
          expect(fetches, 0);
        }

        final displayed = _entry();
        // Pin berubah sejak dialog ditampilkan.
        await check(displayed, [
          _entry(entryPin: 'c' * 64),
        ]);
        // Entri ditarik dari katalog.
        await check(displayed, const []);
        // Masuk karantina singkat.
        await check(displayed, [
          _entry(
            quarantineUntil: _now.add(
              const Duration(hours: 1),
            ),
          ),
        ]);
        // Pindai gagal belakangan.
        await check(displayed, [
          _entry(
            scanStatus:
                HutatsuCommunityScanStatus.failed,
          ),
        ]);
        // NSFW tanpa toggle 18+.
        final adult = _entry(nsfw: true);
        await check(adult, [adult]);
      },
    );

    test(
      'purge di tengah muat membuang hasil; sumber gagal '
      'membuat muat + pasang gagal jujur tanpa fetch',
      () async {
        final completer =
            Completer<List<HutatsuCommunityHubEntry>>();
        final wiring = HutatsuCommunityWiring(
          contextProvider: _context,
          now: () => _now,
        );
        wiring.registerSource(
          HutatsuCommunityEcosystem.hayase,
          () => completer.future,
        );
        final loading = wiring.loadCatalog();
        wiring.purge();
        completer.complete([_entry()]);
        expect(await loading, isEmpty);

        var fetches = 0;
        final failing = HutatsuCommunityWiring(
          contextProvider: _context,
          now: () => _now,
        );
        final entry = _entry();
        failing.registerSource(
          HutatsuCommunityEcosystem.hayase,
          () async => throw StateError('sumber mati'),
        );
        failing.registerBytesFetcher((candidate) async {
          fetches++;
          return HutatsuPluginInstallBytes(
            artifactBytes: _artifactBytes,
            entryBytes: _entryBytes(entry.id),
          );
        });
        await expectLater(
          failing.loadCatalog(),
          throwsStateError,
        );
        final result = await failing.install(
          entry.candidate,
          _confirmation(entry),
        );
        expect(result.isInstalled, isFalse);
        expect(
          result.decision,
          HutatsuPluginInstallWiringDecision
              .fetchUnavailable,
        );
        expect(fetches, 0);
      },
    );

    test(
      'fetcher terdaftar sesudah percobaan pasang gagal '
      'tetap dipakai; purge di tengah fetch membatalkan',
      () async {
        final entry = _entry();
        final wiring = HutatsuCommunityWiring(
          contextProvider: _context,
          now: () => _now,
        );
        wiring.registerSource(
          HutatsuCommunityEcosystem.hayase,
          () async => [entry],
        );
        final before = await wiring.install(
          entry.candidate,
          _confirmation(entry),
        );
        expect(before.isInstalled, isFalse);
        var fetches = 0;
        wiring.registerBytesFetcher((candidate) async {
          fetches++;
          return HutatsuPluginInstallBytes(
            artifactBytes: _artifactBytes,
            entryBytes: _entryBytes(entry.id),
          );
        });
        final after = await wiring.install(
          entry.candidate,
          _confirmation(entry),
        );
        expect(after.isInstalled, isTrue);
        expect(fetches, 1);

        final other = _entry(id: 'komunitas.dua');
        final purging = HutatsuCommunityWiring(
          contextProvider: _context,
          now: () => _now,
        );
        purging.registerSource(
          HutatsuCommunityEcosystem.hayase,
          () async => [other],
        );
        final gate = Completer<void>();
        purging.registerBytesFetcher((candidate) async {
          await gate.future;
          return HutatsuPluginInstallBytes(
            artifactBytes: _artifactBytes,
            entryBytes: _entryBytes(other.id),
          );
        });
        final installing = purging.install(
          other.candidate,
          _confirmation(other),
        );
        // Beri re-resolve selesai dan fetch mulai, lalu
        // purge transisi profil di tengah fetch.
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        purging.purge();
        gate.complete();
        final purged = await installing;
        expect(purged.isInstalled, isFalse);
      },
    );
  });
}
