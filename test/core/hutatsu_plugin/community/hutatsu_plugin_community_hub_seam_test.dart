import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/community/hutatsu_plugin_community_hub_seam.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_gate.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_manifest.dart';
import 'package:hutatsu/core/hutatsu_plugin/install/hutatsu_plugin_install_wiring.dart';

final _now = DateTime.utc(2026, 12, 19, 9);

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
  bool nsfw = false,
  String sha256 = '',
  String entryPin = '',
  HutatsuPluginSource source =
      HutatsuPluginSource.communityVerified,
  HutatsuCommunityEcosystem ecosystem =
      HutatsuCommunityEcosystem.hayase,
  HutatsuCommunitySignerStatus signerStatus =
      HutatsuCommunitySignerStatus.consistent,
  String? signerFingerprint = 'AA:BB:CC',
  HutatsuCommunityScanStatus scanStatus =
      HutatsuCommunityScanStatus.passed,
  HutatsuCommunityNsfwDeclaration? nsfwDeclaration,
  DateTime? quarantineUntil,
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
        sha256: sha256.isEmpty ? 'a' * 64 : sha256,
        entrySha256: sha256.isEmpty ? 'a' * 64 : sha256,
        nsfw: nsfw,
        minAppVersion: '2.0.0',
      ),
      source: source,
      entrySha256Pin: entryPin.isEmpty
          ? 'b' * 64
          : entryPin,
    ),
    ecosystem: ecosystem,
    signerStatus: signerStatus,
    signerFingerprint: signerFingerprint,
    scanStatus: scanStatus,
    nsfwDeclaration:
        nsfwDeclaration ??
        (nsfw
            ? HutatsuCommunityNsfwDeclaration
                  .declaredAdult
            : HutatsuCommunityNsfwDeclaration
                  .declaredSafe),
    quarantineUntil: quarantineUntil,
  );
}

HutatsuCommunityHubView _evaluate(
  List<HutatsuCommunityHubEntry> entries, {
  HutatsuPluginGateContext? context,
}) {
  return HutatsuCommunityHubSeam.evaluate(
    entries,
    context: context ?? _context(),
    now: _now,
  );
}

void main() {
  group('seam komunitas hub', () {
    test(
      'semua jalur ekosistem tampil belum terverifikasi',
      () {
        final view = _evaluate([
          for (final ecosystem
              in HutatsuCommunityEcosystem.values)
            _entry(
              id: 'komunitas.${ecosystem.name}',
              ecosystem: ecosystem,
            ),
        ]);
        expect(view.visible, hasLength(6));
        expect(view.withheldCount, 0);
        expect(
          view.visible.every((e) => e.unverified),
          isTrue,
        );
        expect(
          view.visible.map((e) => e.ecosystem.label),
          containsAll([
            'Aniyomi/Mihon',
            'CloudStream',
            'LNReader/Shosetsu',
            'Hayase',
            'Shiru',
          ]),
        );
      },
    );

    test(
      'gate Kids/incognito/identitas menyembunyikan '
      'seluruh katalog tanpa hitungan bocor',
      () {
        for (final context in [
          _context(isKids: true),
          _context(isIncognito: true),
          _context(identityLoaded: false),
        ]) {
          final view = _evaluate(
            [_entry(), _entry(id: 'komunitas.dua')],
            context: context,
          );
          expect(view.gateBlocked, isTrue);
          expect(view.visible, isEmpty);
          expect(view.withheldCount, 0);
          expect(view.hiddenNsfwCount, 0);
        }
      },
    );

    test(
      'tanda tangan berubah/belum dicek/hilang/sidik '
      'kosong ditahan',
      () {
        final view = _evaluate([
          _entry(
            id: 'komunitas.berubah',
            signerStatus:
                HutatsuCommunitySignerStatus.changed,
          ),
          _entry(
            id: 'komunitas.belum',
            signerStatus:
                HutatsuCommunitySignerStatus.unchecked,
          ),
          _entry(
            id: 'komunitas.hilang',
            signerStatus:
                HutatsuCommunitySignerStatus.missing,
          ),
          _entry(
            id: 'komunitas.sidik',
            signerFingerprint: '  ',
          ),
          _entry(
            id: 'komunitas.sidik-panjang',
            signerFingerprint: 'A' * 129,
          ),
          _entry(id: 'komunitas.lolos'),
        ]);
        expect(view.visible.map((e) => e.id), [
          'komunitas.lolos',
        ]);
        expect(view.withheldCount, 5);
      },
    );

    test('hash artefak/pin entry rusak ditahan', () {
      final view = _evaluate([
        _entry(id: 'komunitas.hash', sha256: 'xyz'),
        _entry(
          id: 'komunitas.pin',
          entryPin: 'B' * 64,
        ),
        _entry(id: 'komunitas.lolos'),
      ]);
      expect(view.visible.map((e) => e.id), [
        'komunitas.lolos',
      ]);
      expect(view.withheldCount, 2);
    });

    test(
      'pindai menunggu/gagal/karantina/tidak dikenal '
      'dan karantina singkat aktif ditahan; lewat '
      'karantina + pindai lolos tampil',
      () {
        final view = _evaluate([
          for (final status in [
            HutatsuCommunityScanStatus.pending,
            HutatsuCommunityScanStatus.failed,
            HutatsuCommunityScanStatus.quarantined,
            HutatsuCommunityScanStatus.unknown,
          ])
            _entry(
              id: 'komunitas.${status.name}',
              scanStatus: status,
            ),
          _entry(
            id: 'komunitas.karantina-aktif',
            quarantineUntil: _now.add(
              const Duration(hours: 1),
            ),
          ),
          _entry(
            id: 'komunitas.karantina-lewat',
            quarantineUntil: _now.subtract(
              const Duration(hours: 1),
            ),
          ),
        ]);
        expect(view.visible.map((e) => e.id), [
          'komunitas.karantina-lewat',
        ]);
        expect(view.withheldCount, 5);
      },
    );

    test(
      'NSFW terdeklarasi dan tidak terdeklarasi '
      'tersembunyi tanpa toggle, tampil dengan toggle; '
      'deklarasi bertentangan ditahan',
      () {
        final entries = [
          _entry(id: 'komunitas.dewasa', nsfw: true),
          _entry(
            id: 'komunitas.tanpa',
            nsfwDeclaration:
                HutatsuCommunityNsfwDeclaration
                    .undeclared,
          ),
          _entry(
            id: 'komunitas.bohong',
            nsfw: true,
            nsfwDeclaration:
                HutatsuCommunityNsfwDeclaration
                    .declaredSafe,
          ),
          _entry(id: 'komunitas.aman'),
        ];
        final closed = _evaluate(entries);
        expect(closed.visible.map((e) => e.id), [
          'komunitas.aman',
        ]);
        expect(closed.hiddenNsfwCount, 2);
        expect(closed.withheldCount, 1);

        final open = _evaluate(
          entries,
          context: _context(adultToggle18: true),
        );
        expect(open.visible.map((e) => e.id), [
          'komunitas.dewasa',
          'komunitas.tanpa',
          'komunitas.aman',
        ]);
        expect(open.withheldCount, 1);
      },
    );

    test(
      'kandidat resmi tidak dilabel ulang, duplikat '
      'pertama menang, batas katalog ditegakkan',
      () {
        final view = _evaluate([
          _entry(
            id: 'resmi.samaran',
            source: HutatsuPluginSource.officialIndex,
          ),
          _entry(id: 'komunitas.sama'),
          _entry(id: 'komunitas.sama'),
        ]);
        expect(view.visible.map((e) => e.id), [
          'komunitas.sama',
        ]);
        expect(view.withheldCount, 2);

        final capped = _evaluate([
          for (
            var i = 0;
            i < hutatsuCommunityHubMaxEntries + 3;
            i++
          )
            _entry(id: 'komunitas.$i'),
        ]);
        expect(
          capped.visible,
          hasLength(hutatsuCommunityHubMaxEntries),
        );
        expect(capped.withheldCount, 3);
      },
    );

    test(
      'pasang hanya ketukan eksplisit + pengakuan; '
      'muat katalog tidak membuat rencana siap',
      () {
        final entry = _entry();
        final noTap =
            HutatsuCommunityHubSeam.planExplicitInstall(
              entry,
              context: _context(),
              now: _now,
              unverifiedAcknowledged: true,
            );
        expect(
          noTap.decision,
          HutatsuCommunityInstallDecision.notExplicit,
        );
        expect(noTap.confirmation, isNull);

        final noAck =
            HutatsuCommunityHubSeam.planExplicitInstall(
              entry,
              context: _context(),
              now: _now,
              explicitTap: true,
            );
        expect(
          noAck.decision,
          HutatsuCommunityInstallDecision
              .unverifiedNotAcknowledged,
        );

        final ready =
            HutatsuCommunityHubSeam.planExplicitInstall(
              entry,
              context: _context(),
              now: _now,
              explicitTap: true,
              unverifiedAcknowledged: true,
            );
        expect(ready.isReady, isTrue);
        expect(
          ready.confirmation!.unverifiedAcknowledged,
          isTrue,
        );
        expect(
          ready.confirmation!.approvedEntrySha256,
          'b' * 64,
        );
      },
    );

    test(
      'rencana pasang fail-closed gate/NSFW/karantina '
      'walau ketukan + pengakuan ada',
      () {
        HutatsuCommunityInstallPlan plan(
          HutatsuCommunityHubEntry entry,
          HutatsuPluginGateContext context,
        ) {
          return HutatsuCommunityHubSeam
              .planExplicitInstall(
                entry,
                context: context,
                now: _now,
                explicitTap: true,
                unverifiedAcknowledged: true,
              );
        }

        expect(
          plan(_entry(), _context(isKids: true))
              .decision,
          HutatsuCommunityInstallDecision.kidsProfile,
        );
        expect(
          plan(_entry(), _context(isIncognito: true))
              .decision,
          HutatsuCommunityInstallDecision.incognito,
        );
        expect(
          plan(
            _entry(),
            _context(identityLoaded: false),
          ).decision,
          HutatsuCommunityInstallDecision
              .identityNotLoaded,
        );
        expect(
          plan(
            _entry(nsfw: true),
            _context(),
          ).decision,
          HutatsuCommunityInstallDecision
              .nsfwNeedsAdultToggle,
        );
        final quarantined = plan(
          _entry(
            quarantineUntil: _now.add(
              const Duration(days: 1),
            ),
          ),
          _context(),
        );
        expect(
          quarantined.decision,
          HutatsuCommunityInstallDecision.withheld,
        );
        expect(
          quarantined.block,
          HutatsuCommunityHubBlock.quarantineActive,
        );
        expect(quarantined.confirmation, isNull);
      },
    );
  });
}
