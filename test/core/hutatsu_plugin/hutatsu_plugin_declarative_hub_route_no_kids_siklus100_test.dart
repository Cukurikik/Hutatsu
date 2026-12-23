import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

HutatsuPluginManifest _manifest(String id, {bool nsfw = false}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: id,
    name: 'Ekstensi $id',
    version: '1.0.0',
    kind: HutatsuPluginKind.extension,
    capabilities: const [
      HutatsuPluginCapability.catalogProvide,
      HutatsuPluginCapability.networkFetch,
    ],
    entryUrl: 'https://plugins.example.com/entry.json',
    artifactUrl: 'https://cdn.example.com/plugin.zip',
    sha256: hutatsuPluginSha256Hex(utf8.encode('artefak-$id')),
    entrySha256: hutatsuPluginSha256Hex(utf8.encode('entry-$id')),
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuDeclarativeUiRecord _record(String id, {bool nsfw = false}) {
  final manifest = _manifest(id, nsfw: nsfw);
  final pin = hutatsuPluginSha256Hex(utf8.encode('entry-$id'));
  return HutatsuDeclarativeUiRecord(
    manifest: manifest,
    declaredEntryHooks: manifest.capabilities.toSet(),
    entrySha256Pin: pin,
    entrySha256Actual: pin,
    enabledForProfile: true,
    provenance: HutatsuExtensionProvenance.official,
    endpointTemplates: const {
      HutatsuPluginCapability.catalogProvide:
          'https://plugins.example.com/catalog?page={page}',
    },
    consentBinding: HutatsuPluginConsentBinding.fromManifest(manifest),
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

void main() {
  test('pin100 hub route tanpa gate Kids, fail-closed lain utuh', () async {
    final source = File(
      'lib/core/hutatsu_plugin/executor_host/'
      'hutatsu_plugin_declarative_hub_route.dart',
    ).readAsStringSync();
    expect(source.contains('!context.isKids'), isFalse);
    expect(source.contains('fresh.isKids'), isFalse);
    expect(source.contains('kidsProfile'), isFalse);

    // Konteks umur muat: gate terbuka, loader dipanggil,
    // entri resmi tampil; NSFW hanya dengan toggle 18+.
    expect(hutatsuDeclarativeHubGateOpen(_context(isKids: true)), isTrue);
    var calls = 0;
    final route = HutatsuDeclarativeHubRoute(
      recordsLoader: () async {
        calls++;
        return [_record('satu.resmi'), _record('dewasa.resmi', nsfw: true)];
      },
      contextProvider: () => _context(isKids: true),
    );
    final loaded = await route.loadEntries();
    expect(calls, 1);
    expect(loaded.phase, HutatsuDeclarativeHubPhase.ready);
    expect(loaded.entries, hasLength(1));
    expect(loaded.hiddenCount, 1);
    final adult = hutatsuDeclarativeHubVisibleEntries(
      [_record('satu.resmi'), _record('dewasa.resmi', nsfw: true)],
      _context(isKids: true, adultToggle18: true),
      nowWallClockMs: 1000,
    );
    expect(adult.entries, hasLength(2));
    expect(
      HutatsuDeclarativeHubRoute(
        recordsLoader: () async => const [],
        contextProvider: () =>
            _context(isKids: true, adultToggle18: true),
      ).contentIsAdult(),
      isTrue,
    );

    // Identity/incognito tetap fail-closed: loader nol.
    for (final ctx in [
      _context(identityLoaded: false),
      _context(isIncognito: true),
    ]) {
      expect(hutatsuDeclarativeHubGateOpen(ctx), isFalse);
      final blocked = hutatsuDeclarativeHubVisibleEntries(
        [_record('satu.resmi')],
        ctx,
        nowWallClockMs: 1000,
      );
      expect(blocked.phase, HutatsuDeclarativeHubPhase.blocked);
      expect(blocked.hiddenCount, 1);
    }
  });
}
