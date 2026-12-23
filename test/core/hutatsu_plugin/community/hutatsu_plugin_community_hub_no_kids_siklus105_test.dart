// Pin siklus105: seam hub komunitas + wiring tidak lagi
// memblokir konteks Kids (gate umur dihapus owner);
// identity/incognito/purge/NSFW fail-closed utuh.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final _now = DateTime.utc(2026, 12, 23, 9);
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
  bool nsfw = false,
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
        entrySha256: hutatsuPluginSha256Hex(
          _entryBytes(id),
        ),
        nsfw: nsfw,
        minAppVersion: '2.0.0',
      ),
      source: HutatsuPluginSource.communityVerified,
      entrySha256Pin: hutatsuPluginSha256Hex(
        _entryBytes(id),
      ),
    ),
    ecosystem: HutatsuCommunityEcosystem.hayase,
    signerStatus: HutatsuCommunitySignerStatus.consistent,
    signerFingerprint: 'AA:BB:CC',
    scanStatus: HutatsuCommunityScanStatus.passed,
    nsfwDeclaration: nsfw
        ? HutatsuCommunityNsfwDeclaration.declaredAdult
        : HutatsuCommunityNsfwDeclaration.declaredSafe,
  );
}

void main() {
  test(
    'siklus105: isKids tidak memblokir seam hub, '
    'identity/incognito/nsfw fail-closed utuh',
    () {
      final view = HutatsuCommunityHubSeam.evaluate(
        [_entry(), _entry(id: 'komunitas.dewasa', nsfw: true)],
        context: _context(isKids: true),
        now: _now,
      );
      expect(view.gateBlocked, isFalse);
      expect(
        view.visible.map((e) => e.id),
        ['komunitas.satu'],
      );
      expect(view.hiddenNsfwCount, 1);
      final adult = HutatsuCommunityHubSeam.evaluate(
        [_entry(id: 'komunitas.dewasa', nsfw: true)],
        context: _context(isKids: true, adultToggle18: true),
        now: _now,
      );
      expect(adult.visible, hasLength(1));

      for (final blocked in [
        _context(isKids: true, isIncognito: true),
        _context(isKids: true, identityLoaded: false),
      ]) {
        final closed = HutatsuCommunityHubSeam.evaluate(
          [_entry()],
          context: blocked,
          now: _now,
        );
        expect(closed.gateBlocked, isTrue);
        expect(closed.visible, isEmpty);
        expect(closed.withheldCount, 0);
        expect(closed.hiddenNsfwCount, 0);
      }

      final plan = HutatsuCommunityHubSeam
          .planExplicitInstall(
            _entry(),
            context: _context(isKids: true),
            now: _now,
            explicitTap: true,
            unverifiedAcknowledged: true,
          );
      expect(plan.isReady, isTrue);
      expect(
        HutatsuCommunityHubSeam.planExplicitInstall(
          _entry(),
          context: _context(
            isKids: true,
            isIncognito: true,
          ),
          now: _now,
          explicitTap: true,
          unverifiedAcknowledged: true,
        ).decision,
        HutatsuCommunityInstallDecision.incognito,
      );
      expect(
        HutatsuCommunityHubSeam.planExplicitInstall(
          _entry(nsfw: true),
          context: _context(isKids: true),
          now: _now,
          explicitTap: true,
          unverifiedAcknowledged: true,
        ).decision,
        HutatsuCommunityInstallDecision
            .nsfwNeedsAdultToggle,
      );
    },
  );

  test(
    'siklus105: isKids tidak memblokir wiring load, '
    'incognito/purge nol sumber',
    () async {
      var sourceCalls = 0;
      final wiring = HutatsuCommunityWiring(
        contextProvider: () => _context(isKids: true),
        now: () => _now,
      );
      wiring.registerSource(
        HutatsuCommunityEcosystem.hayase,
        () async {
          sourceCalls++;
          return [_entry()];
        },
      );
      final entries = await wiring.loadCatalog();
      expect(entries.map((e) => e.id), ['komunitas.satu']);
      expect(sourceCalls, 1);

      for (final make in [
        () => HutatsuCommunityWiring(
              contextProvider: () => _context(
                isKids: true,
                isIncognito: true,
              ),
              now: () => _now,
            ),
        () => HutatsuCommunityWiring(
              contextProvider: () => _context(isKids: true),
              purgeBlocked: () => true,
              now: () => _now,
            ),
      ]) {
        var calls = 0;
        final blocked = make();
        blocked.registerSource(
          HutatsuCommunityEcosystem.hayase,
          () async {
            calls++;
            return [_entry()];
          },
        );
        expect(await blocked.loadCatalog(), isEmpty);
        expect(calls, 0);
      }
    },
  );
}
