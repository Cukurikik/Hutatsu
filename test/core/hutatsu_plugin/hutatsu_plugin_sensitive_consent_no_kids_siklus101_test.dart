import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/'
    'hutatsu_plugin.dart';

// Pin siklus101 RB6: gate Kids seam sensitive consent
// dicabut (owner hapus gate umur total). Konteks umur
// muat (isKids true) melihat nama+izin dan bisa
// konfirmasi per izin; identity belum termuat dan
// NSFW tanpa adultToggle18 tetap fail-closed utuh.
void main() {
  test('pin101 consent: isKids tidak memblokir, '
      'identity tetap fail-closed, NSFW tanpa gate umur', () {
    final manifest = HutatsuPluginManifest(
      schemaVersion: 1,
      id: 'contoh.resmi',
      name: 'Contoh Resmi',
      version: '1.0.0',
      kind: HutatsuPluginKind.extension,
      capabilities: const [
        HutatsuPluginCapability.catalogProvide,
        HutatsuPluginCapability.networkFetch,
      ],
      entryUrl: 'https://plugins.example.com/entry.json',
      artifactUrl: 'https://cdn.example.com/plugin.zip',
      sha256: hutatsuPluginSha256Hex(
        utf8.encode('artefak-1.0.0'),
      ),
      entrySha256:
          hutatsuPluginSha256Hex(utf8.encode('entry')),
      nsfw: false,
      minAppVersion: '2.3.0',
    );
    HutatsuPluginGateContext ctx({
      bool identityLoaded = true,
      bool isKids = true,
      bool adultToggle18 = false,
    }) =>
        HutatsuPluginGateContext(
          identityLoaded: identityLoaded,
          isKids: isKids,
          isIncognito: false,
          adultToggle18: adultToggle18,
          currentAppVersion: '2.3.7',
        );
    HutatsuSensitiveConsentPresentation evaluate(
      HutatsuPluginGateContext context, {
      HutatsuPluginManifest? m,
    }) =>
        HutatsuSensitiveConsentPresentation.evaluate(
          manifest: m ?? manifest,
          provenance: HutatsuExtensionProvenance.official,
          quarantineUntilWallClockMs: null,
          context: context,
          profileKey: 'owner-a:default',
          nowWallClockMs: 1000000,
        );

    final shown = evaluate(ctx());
    expect(shown.block, isNull);
    expect(shown.visibleName, 'Contoh Resmi');
    expect(
      shown.sensitivePermissions.map((p) => p.capability),
      [HutatsuPluginCapability.networkFetch],
    );

    // Sesi konfirmasi per izin tetap wajib eksplisit.
    final session = HutatsuSensitiveConsentSession(
      presentation: shown,
      contextProvider: ctx,
      profileKeyProvider: () => 'owner-a:default',
      wallClockMs: () => 1000000,
    );
    expect(session.canConfirm, isFalse);
    expect(
      session.setApproved(
        HutatsuPluginCapability.networkFetch,
        true,
      ),
      isTrue,
    );
    expect(session.confirm(), isNotNull);

    // Identity belum termuat tetap menyembunyikan.
    final hiddenIdentity =
        evaluate(ctx(identityLoaded: false));
    expect(
      hiddenIdentity.block,
      HutatsuSensitiveConsentBlock.identityNotLoaded,
    );
    expect(hiddenIdentity.visibleName, isNull);

    // Gate umur dihapus total owner: manifest NSFW tampil
    // sesudah identity termuat, tanpa toggle 18+.
    final nsfw = HutatsuPluginManifest(
      schemaVersion: 1,
      id: manifest.id,
      name: manifest.name,
      version: manifest.version,
      kind: manifest.kind,
      capabilities: manifest.capabilities,
      entryUrl: manifest.entryUrl,
      artifactUrl: manifest.artifactUrl,
      sha256: manifest.sha256,
      entrySha256: manifest.entrySha256,
      nsfw: true,
      minAppVersion: manifest.minAppVersion,
    );
    expect(evaluate(ctx(), m: nsfw).block, isNull);
    expect(
      evaluate(ctx(adultToggle18: true), m: nsfw).block,
      isNull,
    );
  });
}
