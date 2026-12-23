import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

// Siklus112 RB6: seam install plugin tidak lagi
// memblokir visibleRecords/_contextBlock hanya
// karena konteks isKids (lanjutan seam wiring
// siklus111). Identity/incognito/adultToggle18
// fail-closed tetap utuh. Residual jujur: gate
// fondasi hutatsu_plugin_gate kidsProfile +
// install_manager multi-situs + reader siklus95
// masih residual stack, install/enable isKids
// tetap ditolak gate fondasi.
void main() {
  final artifactBytes = utf8.encode('artefak-install112-fixture');
  final artifactHash = hutatsuPluginSha256Hex(artifactBytes);
  final entryBytes = utf8.encode('entry-install112-fixture');
  const indexUrl = 'https://plugins.example.com/index.json';

  HutatsuPluginManifest manifest({
    String id = 'contoh.install112',
    bool nsfw = true,
  }) =>
      HutatsuPluginManifest(
        schemaVersion: 1,
        id: id,
        name: 'Contoh Install112',
        version: '1.0.0',
        kind: HutatsuPluginKind.player,
        capabilities: const [
          HutatsuPluginCapability.playbackProvide,
          HutatsuPluginCapability.networkFetch,
        ],
        entryUrl: 'https://plugins.example.com/$id/entry.json',
        artifactUrl: 'https://cdn.example.com/$id.zip',
        sha256: artifactHash,
        entrySha256: hutatsuPluginSha256Hex(entryBytes),
        nsfw: nsfw,
        minAppVersion: '2.3.0',
      );

  HutatsuPluginGateContext ctx({
    bool identityLoaded = true,
    bool isKids = false,
    bool isIncognito = false,
    bool adultToggle18 = false,
  }) =>
      HutatsuPluginGateContext(
        identityLoaded: identityLoaded,
        isKids: isKids,
        isIncognito: isIncognito,
        adultToggle18: adultToggle18,
        currentAppVersion: '2.3.7',
      );

  test('install seam isKids visible/aktif, fondasi utuh', () async {
    final store = _FakeStore();
    final artifacts = _FakeArtifacts();
    final fetcher = _FakeFetcher({
      'https://cdn.example.com/contoh.install112.zip': artifactBytes,
      'https://plugins.example.com/contoh.install112/entry.json':
          entryBytes,
      'https://cdn.example.com/contoh.install112b.zip': artifactBytes,
      'https://plugins.example.com/contoh.install112b/entry.json':
          entryBytes,
    });
    final manager = HutatsuPluginInstallManager(
      store: store,
      artifacts: artifacts,
      fetcher: fetcher,
      now: () => DateTime.utc(2026, 12, 23, 12),
    );
    final installed = await manager.installFromIndex(
      manifest: manifest(),
      indexUrl: indexUrl,
      approvedCapabilities: const {
        HutatsuPluginCapability.networkFetch,
      },
      context: ctx(adultToggle18: true),
      consentProfileId: 'owner:default',
    );
    expect(installed.isOk, isTrue);
    final enabled = await manager.setEnabled(
      pluginId: 'contoh.install112',
      profileId: 'owner:default',
      enabled: true,
      context: ctx(adultToggle18: true),
    );
    expect(enabled.isOk, isTrue);
    final record = enabled.record!;
    final state = await manager.load();

    // Record NSFW tidak lagi disembunyikan seam
    // hanya karena konteks isKids.
    expect(
      state.visibleRecords(ctx(isKids: true)).map((r) => r.id),
      ['contoh.install112'],
    );
    expect(
      hutatsuPluginRecordVisibleInContext(record, ctx(isKids: true)),
      isTrue,
    );
    // Identity/incognito tetap menyembunyikan NSFW.
    expect(
      state.visibleRecords(ctx(isKids: true, isIncognito: true)),
      isEmpty,
    );
    expect(
      state.visibleRecords(ctx(isKids: true, identityLoaded: false)),
      isEmpty,
    );

    // isActiveFor seam: isKids + toggle 18+ aktif,
    // tanpa toggle tetap tidak aktif (adult utuh),
    // incognito/identity tetap tidak aktif.
    expect(
      manager.isActiveFor(
        record,
        profileId: 'owner:default',
        context: ctx(isKids: true, adultToggle18: true),
      ),
      isTrue,
    );
    expect(
      manager.isActiveFor(
        record,
        profileId: 'owner:default',
        context: ctx(isKids: true),
      ),
      isFalse,
    );
    expect(
      manager.isActiveFor(
        record,
        profileId: 'owner:default',
        context: ctx(isIncognito: true, adultToggle18: true),
      ),
      isFalse,
    );
    expect(
      manager.isActiveFor(
        record,
        profileId: 'owner:default',
        context: ctx(identityLoaded: false, adultToggle18: true),
      ),
      isFalse,
    );

    // _contextBlock seam: preview isKids lanjut ke
    // validasi URL, incognito/identity tetap blokir.
    final previewKids = await manager.previewIndex(
      'bukan-url',
      ctx(isKids: true),
    );
    expect(
      previewKids.decision,
      HutatsuPluginInstallDecision.invalidIndexUrl,
    );
    final previewIncognito = await manager.previewIndex(
      'bukan-url',
      ctx(isIncognito: true),
    );
    expect(
      previewIncognito.decision,
      HutatsuPluginInstallDecision.gateRejected,
    );
    expect(
      previewIncognito.gateDecision,
      HutatsuPluginGateDecision.incognito,
    );
    final previewIdentity = await manager.previewIndex(
      'bukan-url',
      ctx(identityLoaded: false),
    );
    expect(
      previewIdentity.gateDecision,
      HutatsuPluginGateDecision.identityNotLoaded,
    );

    // Residual fondasi: install/enable isKids tetap
    // ditolak gate fondasi kidsProfile, nol fetch
    // artefak untuk install baru.
    final fetchedBefore = fetcher.fetched.length;
    final installKids = await manager.installFromIndex(
      manifest: manifest(id: 'contoh.install112b', nsfw: false),
      indexUrl: indexUrl,
      approvedCapabilities: const {
        HutatsuPluginCapability.networkFetch,
      },
      context: ctx(isKids: true, adultToggle18: true),
    );
    expect(
      installKids.decision,
      HutatsuPluginInstallDecision.gateRejected,
    );
    expect(
      installKids.gateDecision,
      HutatsuPluginGateDecision.kidsProfile,
    );
    expect(fetcher.fetched.length, fetchedBefore);
    final enableKids = await manager.setEnabled(
      pluginId: 'contoh.install112',
      profileId: 'owner:lain',
      enabled: true,
      context: ctx(isKids: true, adultToggle18: true),
    );
    // Consent sensitif per profil tidak diwarisi profil lain.
    expect(
      enableKids.gateDecision,
      HutatsuPluginGateDecision.sensitiveCapabilityNotApproved,
    );

    // Uninstall tidak lagi terkunci seam isKids.
    final uninstalled = await manager.uninstall(
      'contoh.install112',
      context: ctx(isKids: true),
    );
    expect(uninstalled.isOk, isTrue);
    expect((await manager.load()).records, isEmpty);
  });
}

class _FakeStore implements HutatsuPluginInstallStore {
  String? document;

  @override
  Future<String?> read() async => document;

  @override
  Future<void> write(String value) async {
    document = value;
  }
}

class _FakeArtifacts implements HutatsuPluginArtifactStore {
  final Map<String, List<int>> files = {};

  @override
  Future<void> write(String pluginId, List<int> bytes) async {
    files[pluginId] = [...bytes];
  }

  @override
  Future<List<int>?> read(String pluginId) async => files[pluginId];

  @override
  Future<void> delete(String pluginId) async {
    files.remove(pluginId);
  }

  @override
  String keyFor(String pluginId) => pluginId;

  @override
  Future<List<String>> listKeys() async => files.keys.toList();

  @override
  Future<void> deleteKey(String key) async {
    files.remove(key);
  }
}

class _FakeFetcher implements HutatsuPluginFetcher {
  _FakeFetcher(this.responses);

  final Map<String, List<int>> responses;
  final List<String> fetched = [];

  @override
  Future<List<int>> fetch(String url, {required int maxBytes}) async {
    fetched.add(url);
    final bytes = responses[url];
    if (bytes == null) {
      throw const HutatsuPluginFetchException(
        HutatsuPluginFetchFailure.httpStatus,
        status: 404,
      );
    }
    return bytes;
  }
}
