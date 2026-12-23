import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final artifactBytes = utf8.encode('artefak-plugin-seam');
final artifactHash = hutatsuPluginSha256Hex(artifactBytes);
final entryBytes = utf8.encode('entry-plugin-seam');
final now = DateTime.utc(2026, 12, 18, 12);
const indexUrl = 'https://plugins.example.com/index.json';

HutatsuPluginManifest manifest({
  String id = 'contoh.player',
  String name = 'Contoh Player',
  String version = '1.2.3',
  HutatsuPluginKind kind = HutatsuPluginKind.player,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.playbackProvide,
    HutatsuPluginCapability.networkFetch,
  ],
  String? sha256,
  String? entrySha256,
  bool nsfw = false,
  String minAppVersion = '2.3.0',
  String? author,
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: id,
    name: name,
    version: version,
    kind: kind,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/$id/entry.json',
    artifactUrl: 'https://cdn.example.com/$id.zip',
    sha256: sha256 ?? artifactHash,
    entrySha256:
        entrySha256 ?? hutatsuPluginSha256Hex(entryBytes),
    nsfw: nsfw,
    minAppVersion: minAppVersion,
    author: author,
  );
}

HutatsuPluginGateContext context({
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

class FakeStore implements HutatsuPluginInstallStore {
  String? document;
  bool failWrite = false;

  @override
  Future<String?> read() async => document;

  @override
  Future<void> write(String value) async {
    if (failWrite) throw StateError('store gagal');
    document = value;
  }
}

class FakeArtifacts implements HutatsuPluginArtifactStore {
  final Map<String, List<int>> files = {};
  bool failDelete = false;

  @override
  Future<void> write(String pluginId, List<int> bytes) async {
    files[pluginId] = [...bytes];
  }

  @override
  Future<List<int>?> read(String pluginId) async => files[pluginId];

  @override
  Future<void> delete(String pluginId) async {
    if (failDelete) throw StateError('hapus gagal');
    files.remove(pluginId);
  }

  @override
  String keyFor(String pluginId) => pluginId;

  @override
  Future<List<String>> listKeys() async => files.keys.toList();

  @override
  Future<void> deleteKey(String key) async {
    if (failDelete) throw StateError('hapus gagal');
    files.remove(key);
  }
}

class FakeFetcher implements HutatsuPluginFetcher {
  FakeFetcher({Map<String, List<int>>? responses})
    : responses = responses ?? {};

  final Map<String, List<int>> responses;
  final List<String> fetched = [];
  bool failAll = false;

  @override
  Future<List<int>> fetch(String url, {required int maxBytes}) async {
    fetched.add(url);
    if (failAll) {
      throw const HutatsuPluginFetchException(
        HutatsuPluginFetchFailure.network,
      );
    }
    final bytes = responses[url];
    if (bytes == null) {
      throw const HutatsuPluginFetchException(
        HutatsuPluginFetchFailure.httpStatus,
        status: 404,
      );
    }
    if (bytes.length > maxBytes) {
      throw const HutatsuPluginFetchException(
        HutatsuPluginFetchFailure.tooLarge,
      );
    }
    return bytes;
  }
}

class Harness {
  Harness() {
    fetcher.responses.addAll({
      'https://cdn.example.com/contoh.player.zip': artifactBytes,
      'https://plugins.example.com/contoh.player/entry.json': entryBytes,
    });
  }

  final store = FakeStore();
  final artifacts = FakeArtifacts();
  final fetcher = FakeFetcher();

  HutatsuPluginInstallManager get manager => HutatsuPluginInstallManager(
    store: store,
    artifacts: artifacts,
    fetcher: fetcher,
    now: () => now,
  );

  Future<HutatsuPluginInstallResult> install({
    HutatsuPluginManifest? plugin,
    Set<HutatsuPluginCapability> approved = const {
      HutatsuPluginCapability.networkFetch,
    },
    HutatsuPluginGateContext? gateContext,
  }) {
    return manager.installFromIndex(
      manifest: plugin ?? manifest(),
      indexUrl: indexUrl,
      approvedCapabilities: approved,
      context: gateContext ?? context(),
      consentProfileId: 'owner:default',
    );
  }
}

void main() {
  group('install manager seam', () {
    test('install index: tercatat community, pin hash, nonaktif', () async {
      final h = Harness();
      final result = await h.install();
      expect(result.isOk, isTrue);
      final record = result.record!;
      expect(record.provenance, HutatsuPluginProvenance.community);
      expect(record.indexUrl, indexUrl);
      expect(record.manifestSha256, hutatsuPluginManifestPin(manifest()));
      expect(record.entrySha256, hutatsuPluginSha256Hex(entryBytes));
      expect(record.enabledProfileIds, isEmpty);
      expect(h.artifacts.files.keys, ['contoh.player']);
      final state = await h.manager.load();
      expect(state.records.single.id, 'contoh.player');
      expect(state.droppedRecords, 0);
      expect(
        h.manager.isActiveFor(
          record,
          profileId: 'owner:default',
          context: context(),
        ),
        isFalse,
      );
    });

    test('hash artefak tidak cocok: tidak tercatat, tanpa file', () async {
      final h = Harness();
      h.fetcher.responses['https://cdn.example.com/contoh.player.zip'] =
          utf8.encode('artefak-lain');
      final result = await h.install();
      expect(result.isOk, isFalse);
      expect(result.gateDecision, HutatsuPluginGateDecision.hashMismatch);
      expect((await h.manager.load()).records, isEmpty);
      expect(h.artifacts.files, isEmpty);
    });

    test('Kids/incognito/identitas: ditolak sebelum fetch', () async {
      for (final gateContext in [
        context(isKids: true),
        context(isIncognito: true),
        context(identityLoaded: false),
      ]) {
        final h = Harness();
        final result = await h.install(gateContext: gateContext);
        expect(result.decision, HutatsuPluginInstallDecision.gateRejected);
        expect(h.fetcher.fetched, isEmpty);
        expect((await h.manager.load()).records, isEmpty);
      }
    });

    test('kemampuan sensitif tanpa consent per kemampuan ditolak', () async {
      final h = Harness();
      final result = await h.install(approved: const {});
      expect(
        result.gateDecision,
        HutatsuPluginGateDecision.sensitiveCapabilityNotApproved,
      );
      // Gate tahap non-hash sebelum fetch apa pun.
      expect(h.fetcher.fetched, isEmpty);
      expect((await h.manager.load()).records, isEmpty);
    });

    test('consent kemampuan asing ditolak, tidak disimpan', () async {
      final h = Harness();
      final result = await h.install(
        approved: const {
          HutatsuPluginCapability.networkFetch,
          HutatsuPluginCapability.syncWrite,
        },
      );
      expect(result.isOk, isFalse);
      expect((await h.manager.load()).records, isEmpty);
    });

    test('NSFW tanpa toggle 18+ ditolak gate', () async {
      final h = Harness();
      final result = await h.install(plugin: manifest(nsfw: true));
      expect(
        result.gateDecision,
        HutatsuPluginGateDecision.nsfwNeedsAdultToggle,
      );
      expect(h.fetcher.fetched, isEmpty);
      final ok = await h.install(
        plugin: manifest(nsfw: true),
        gateContext: context(adultToggle18: true),
      );
      expect(ok.isOk, isTrue);
    });

    test('index URL http/blacklist/query ditolak tanpa fetch', () async {
      final h = Harness();
      for (final url in [
        'http://plugins.example.com/index.json',
        'https://animeindo.cloud/index.json',
        'https://sub.myanimeku.com/index.json',
        'https://plugins.example.com/index.json?v=2',
        'https://user@plugins.example.com/index.json',
      ]) {
        final preview = await h.manager.previewIndex(url, context());
        expect(
          preview.decision,
          HutatsuPluginInstallDecision.invalidIndexUrl,
          reason: url,
        );
      }
      expect(h.fetcher.fetched, isEmpty);
    });

    test('preview index sah dan index rusak fail-closed', () async {
      final h = Harness();
      final indexJson = jsonEncode({
        'schemaVersion': 1,
        'generatedAt': '2026-12-18T11:00:00Z',
        'plugins': [hutatsuPluginCanonicalManifestMap(manifest())],
      });
      h.fetcher.responses[indexUrl] = utf8.encode(indexJson);
      final preview = await h.manager.previewIndex(indexUrl, context());
      expect(preview.isOk, isTrue);
      expect(preview.plugins.single.id, 'contoh.player');

      h.fetcher.responses[indexUrl] = utf8.encode('{"schemaVersion":1}');
      final broken = await h.manager.previewIndex(indexUrl, context());
      expect(broken.decision, HutatsuPluginInstallDecision.indexRejected);
    });

    test('sideload wajib peringatan + consent + hash eksplisit', () async {
      final h = Harness();
      Future<HutatsuPluginInstallResult> sideload({
        bool warning = true,
        bool consent = true,
        String? hash,
      }) {
        return h.manager.sideload(
          manifest: manifest(),
          approvedCapabilities: const {
            HutatsuPluginCapability.networkFetch,
          },
          context: context(),
          warningAcknowledged: warning,
          explicitConsent: consent,
          expectedSha256: hash ?? artifactHash,
          consentProfileId: 'owner:default',
        );
      }

      expect(
        (await sideload(warning: false)).gateDecision,
        HutatsuPluginGateDecision.sideloadWarningNotAcknowledged,
      );
      expect(
        (await sideload(consent: false)).gateDecision,
        HutatsuPluginGateDecision.sideloadConsentMissing,
      );
      expect(
        (await sideload(hash: '')).gateDecision,
        HutatsuPluginGateDecision.sideloadHashMissing,
      );
      expect(
        (await sideload(hash: 'b' * 64)).gateDecision,
        HutatsuPluginGateDecision.sideloadHashMismatch,
      );
      expect((await h.manager.load()).records, isEmpty);
      // Ack/consent/hash sideload salah: nol fetch.
      expect(h.fetcher.fetched, isEmpty);

      final ok = await sideload();
      expect(ok.isOk, isTrue);
      expect(ok.record!.provenance, HutatsuPluginProvenance.sideload);
      expect(ok.record!.indexUrl, isNull);
      expect(ok.record!.sideloadWarningAcknowledged, isTrue);
    });

    test('duplikat ditolak, maks 32 ditegakkan', () async {
      final h = Harness();
      expect((await h.install()).isOk, isTrue);
      final duplicate = await h.install();
      expect(
        duplicate.decision,
        HutatsuPluginInstallDecision.alreadyInstalled,
      );

      final full = Harness();
      for (var i = 0; i < hutatsuPluginMaxInstalled; i++) {
        final plugin = manifest(id: 'contoh.p$i');
        full.fetcher.responses['https://cdn.example.com/contoh.p$i.zip'] =
            artifactBytes;
        full.fetcher.responses['https://plugins.example.com/contoh.p$i/entry.json'] =
            entryBytes;
        expect((await full.install(plugin: plugin)).isOk, isTrue);
      }
      final extra = manifest(id: 'contoh.extra');
      full.fetcher.responses['https://cdn.example.com/contoh.extra.zip'] =
          artifactBytes;
      full.fetcher.responses['https://plugins.example.com/contoh.extra/entry.json'] =
          entryBytes;
      final rejected = await full.install(plugin: extra);
      expect(
        rejected.decision,
        HutatsuPluginInstallDecision.tooManyPlugins,
      );
    });

    test('aktivasi per profil terisolasi, seam Kids aktif '
        'tetapi enable fondasi ditolak', () async {
      final h = Harness();
      await h.install();
      final enabled = await h.manager.setEnabled(
        pluginId: 'contoh.player',
        profileId: 'owner:default',
        enabled: true,
        context: context(),
      );
      expect(enabled.isOk, isTrue);
      final record = enabled.record!;
      expect(
        h.manager.isActiveFor(
          record,
          profileId: 'owner:default',
          context: context(),
        ),
        isTrue,
      );
      expect(
        h.manager.isActiveFor(
          record,
          profileId: 'owner:lain',
          context: context(),
        ),
        isFalse,
      );
      // Siklus112: seam isActiveFor tidak lagi
      // memblokir isKids; incognito tetap tidak aktif.
      expect(
        h.manager.isActiveFor(
          record,
          profileId: 'owner:default',
          context: context(isKids: true),
        ),
        isTrue,
      );
      expect(
        h.manager.isActiveFor(
          record,
          profileId: 'owner:default',
          context: context(isIncognito: true),
        ),
        isFalse,
      );
      final kidsEnable = await h.manager.setEnabled(
        pluginId: 'contoh.player',
        profileId: 'owner:anak',
        enabled: true,
        context: context(isKids: true),
      );
      // Consent sensitif per profil tidak diwarisi profil lain.
      expect(
        kidsEnable.gateDecision,
        HutatsuPluginGateDecision.sensitiveCapabilityNotApproved,
      );
      // Menonaktifkan selalu boleh, termasuk konteks Kids.
      final disabled = await h.manager.setEnabled(
        pluginId: 'contoh.player',
        profileId: 'owner:default',
        enabled: false,
        context: context(isKids: true),
      );
      expect(disabled.isOk, isTrue);
      expect(disabled.record!.enabledProfileIds, isEmpty);
    });

    test('aktivasi memverifikasi hash artefak tersimpan', () async {
      final h = Harness();
      await h.install();
      h.artifacts.files['contoh.player'] = utf8.encode('diutak-atik');
      final result = await h.manager.setEnabled(
        pluginId: 'contoh.player',
        profileId: 'owner:default',
        enabled: true,
        context: context(),
      );
      expect(result.gateDecision, HutatsuPluginGateDecision.hashMismatch);

      h.artifacts.files.remove('contoh.player');
      final missing = await h.manager.setEnabled(
        pluginId: 'contoh.player',
        profileId: 'owner:default',
        enabled: true,
        context: context(),
      );
      expect(
        missing.decision,
        HutatsuPluginInstallDecision.artifactMissingLocal,
      );
    });

    test('update wajib consent baru dan menonaktifkan semua profil', () async {
      final h = Harness();
      await h.install();
      await h.manager.setEnabled(
        pluginId: 'contoh.player',
        profileId: 'owner:default',
        enabled: true,
        context: context(),
      );
      final updatedManifest = manifest(
        version: '1.3.0',
        capabilities: const [
          HutatsuPluginCapability.playbackProvide,
          HutatsuPluginCapability.networkFetch,
          HutatsuPluginCapability.notificationShow,
        ],
      );
      final noConsent = await h.manager.updateFromIndex(
        manifest: updatedManifest,
        indexUrl: indexUrl,
        approvedCapabilities: const {
          HutatsuPluginCapability.networkFetch,
          HutatsuPluginCapability.notificationShow,
        },
        explicitConsent: false,
        context: context(),
        consentProfileId: 'owner:default',
      );
      expect(
        noConsent.decision,
        HutatsuPluginInstallDecision.updateConsentRequired,
      );
      // Consent eksplisit tetapi kemampuan sensitif baru
      // belum disetujui per kemampuan: gate menolak.
      final missingCapability = await h.manager.updateFromIndex(
        manifest: updatedManifest,
        indexUrl: indexUrl,
        approvedCapabilities: const {
          HutatsuPluginCapability.networkFetch,
        },
        explicitConsent: true,
        context: context(),
        consentProfileId: 'owner:default',
      );
      expect(
        missingCapability.gateDecision,
        HutatsuPluginGateDecision.sensitiveCapabilityNotApproved,
      );
      // Versi lama masih utuh dan aktif sesudah penolakan.
      var state = await h.manager.load();
      expect(state.records.single.manifest.version, '1.2.3');
      expect(
        state.records.single.enabledProfileIds,
        {'owner:default'},
      );

      final ok = await h.manager.updateFromIndex(
        manifest: updatedManifest,
        indexUrl: indexUrl,
        approvedCapabilities: const {
          HutatsuPluginCapability.networkFetch,
          HutatsuPluginCapability.notificationShow,
        },
        explicitConsent: true,
        context: context(),
        consentProfileId: 'owner:default',
      );
      expect(ok.isOk, isTrue);
      expect(ok.record!.manifest.version, '1.3.0');
      expect(ok.record!.enabledProfileIds, isEmpty);
      expect(ok.record!.installedAt, now);
      state = await h.manager.load();
      expect(state.records.single.enabledProfileIds, isEmpty);
    });

    test('update tanpa perubahan dan ganti kind ditolak', () async {
      final h = Harness();
      await h.install();
      final same = await h.manager.updateFromIndex(
        manifest: manifest(),
        indexUrl: indexUrl,
        approvedCapabilities: const {
          HutatsuPluginCapability.networkFetch,
        },
        explicitConsent: true,
        context: context(),
        consentProfileId: 'owner:default',
      );
      expect(same.decision, HutatsuPluginInstallDecision.noChange);

      final kindChanged = await h.manager.updateFromIndex(
        manifest: manifest(
          kind: HutatsuPluginKind.metadata,
          capabilities: const [
            HutatsuPluginCapability.metadataProvide,
          ],
        ),
        indexUrl: indexUrl,
        approvedCapabilities: const {},
        explicitConsent: true,
        context: context(),
        consentProfileId: 'owner:default',
      );
      expect(
        kindChanged.decision,
        HutatsuPluginInstallDecision.updateKindChanged,
      );
    });

    test('uninstall bersih: record dan artefak hilang', () async {
      final h = Harness();
      await h.install();
      await h.manager.setEnabled(
        pluginId: 'contoh.player',
        profileId: 'owner:default',
        enabled: true,
        context: context(),
      );
      final result = await h.manager.uninstall(
        'contoh.player',
        context: context(),
      );
      expect(result.isOk, isTrue);
      expect((await h.manager.load()).records, isEmpty);
      expect(h.artifacts.files, isEmpty);
      final again = await h.manager.uninstall(
        'contoh.player',
        context: context(),
      );
      expect(again.decision, HutatsuPluginInstallDecision.notInstalled);
    });

    test('uninstall gagal hapus artefak: record hilang, yatim disapu',
        () async {
      final h = Harness();
      await h.install();
      h.artifacts.failDelete = true;
      final result = await h.manager.uninstall(
        'contoh.player',
        context: context(),
      );
      // Record sudah terhapus+tersimpan sebelum artefak
      // dihapus; kegagalan hapus dilaporkan jujur dan
      // artefak yatim tidak mengklaim terpasang/aktif.
      expect(result.decision, HutatsuPluginInstallDecision.storeFailed);
      expect((await h.manager.load()).records, isEmpty);
      expect(h.artifacts.files.keys, ['contoh.player']);
      h.artifacts.failDelete = false;
      expect(await h.manager.cleanupOrphanArtifacts(), 1);
      expect(h.artifacts.files, isEmpty);
    });

    test('record tersimpan rusak/pin diubah dibuang saat muat', () async {
      final h = Harness();
      await h.install();
      final decoded =
          jsonDecode(h.store.document!) as Map<String, dynamic>;
      final plugins = decoded['plugins'] as List;
      final record = plugins.single as Map<String, dynamic>;
      (record['manifest'] as Map<String, dynamic>)['name'] = 'Diganti';
      h.store.document = jsonEncode(decoded);
      final state = await h.manager.load();
      expect(state.records, isEmpty);
      expect(state.droppedRecords, 1);

      h.store.document = 'bukan json';
      final corrupt = await h.manager.load();
      expect(corrupt.records, isEmpty);
      expect(corrupt.droppedRecords, 1);
    });

    test('provenance official tidak bisa diklaim dari index pengguna', () async {
      final h = Harness();
      expect(
        h.manager.provenanceForIndex(indexUrl),
        HutatsuPluginProvenance.community,
      );
      // Index resmi bawaan persis satu URL terbitan
      // plugins/official/; hanya URL persis itu yang
      // berprovenance official, varian mirip (query,
      // host/path lain) tetap community.
      expect(hutatsuPluginOfficialIndexUrls, {
        hutatsuPluginOfficialIndexUrl,
      });
      expect(
        hutatsuPluginOfficialIndexUrl,
        'https://hutatsu-assets.njirlah.workers.dev'
        '/ext-index/plugins/index.json',
      );
      expect(
        h.manager.provenanceForIndex(hutatsuPluginOfficialIndexUrl),
        HutatsuPluginProvenance.official,
      );
      expect(
        h.manager.provenanceForIndex(
          '$hutatsuPluginOfficialIndexUrl?x=1',
        ),
        HutatsuPluginProvenance.community,
      );
      // Record tersimpan yang mengklaim official dari
      // index bukan bawaan dibuang saat muat.
      await h.install();
      final decoded =
          jsonDecode(h.store.document!) as Map<String, dynamic>;
      ((decoded['plugins'] as List).single
          as Map<String, dynamic>)['provenance'] = 'official';
      h.store.document = jsonEncode(decoded);
      final state = await h.manager.load();
      expect(state.records, isEmpty);
      expect(state.droppedRecords, 1);
    });

    test('fetch gagal tidak mengubah keadaan', () async {
      final h = Harness();
      h.fetcher.failAll = true;
      final result = await h.install();
      expect(result.decision, HutatsuPluginInstallDecision.fetchFailed);
      expect((await h.manager.load()).records, isEmpty);
      expect(h.artifacts.files, isEmpty);
    });

    test('entry kosong ditolak sebelum tercatat', () async {
      final h = Harness();
      h.fetcher.responses['https://plugins.example.com/contoh.player/entry.json'] =
          const [];
      final result = await h.install();
      expect(result.isOk, isFalse);
      expect((await h.manager.load()).records, isEmpty);
      expect(h.artifacts.files, isEmpty);
    });

    test('simpan record gagal: artefak install baru di-rollback', () async {
      final h = Harness();
      h.store.failWrite = true;
      final result = await h.install();
      expect(result.decision, HutatsuPluginInstallDecision.storeFailed);
      expect(h.artifacts.files, isEmpty);
    });

    test('M1: minAppVersion terlalu baru nol fetch', () async {
      final h = Harness();
      final result = await h.install(
        plugin: manifest(minAppVersion: '9.9.9'),
      );
      expect(
        result.gateDecision,
        HutatsuPluginGateDecision.appVersionTooOld,
      );
      expect(h.fetcher.fetched, isEmpty);
    });

    test('M2: record NSFW tersembunyi di konteks terblokir', () async {
      final h = Harness();
      await h.install();
      final dewasa = manifest(id: 'contoh.dewasa', nsfw: true, sha256: hutatsuPluginSha256Hex(utf8.encode('artefak-dewasa')));
      h.fetcher.responses['https://cdn.example.com/contoh.dewasa.zip'] =
          utf8.encode('artefak-dewasa');
      h.fetcher.responses['https://plugins.example.com/contoh.dewasa/entry.json'] =
          entryBytes;
      final ok = await h.install(
        plugin: dewasa,
        gateContext: context(adultToggle18: true),
      );
      expect(ok.isOk, isTrue);
      final state = await h.manager.load();
      expect(state.records, hasLength(2));
      for (final blocked in [
        context(isIncognito: true),
        context(identityLoaded: false),
      ]) {
        final visible = state.visibleRecords(blocked);
        expect(visible.map((r) => r.id), ['contoh.player']);
      }
      expect(state.visibleRecords(context()), hasLength(2));
      // Siklus112: seam visibleRecords tidak lagi
      // menyembunyikan record NSFW dari isKids.
      expect(
        state.visibleRecords(context(isKids: true)),
        hasLength(2),
      );
      // Uninstall terkunci konteks terblokir, termasuk
      // plugin non-NSFW; record utuh.
      for (final blocked in [
        context(isIncognito: true),
        context(identityLoaded: false),
      ]) {
        final result = await h.manager.uninstall(
          'contoh.dewasa',
          context: blocked,
        );
        expect(
          result.decision,
          HutatsuPluginInstallDecision.gateRejected,
        );
      }
      expect((await h.manager.load()).records, hasLength(2));
      expect(h.artifacts.files, hasLength(2));
      // Siklus112: uninstall tidak lagi terkunci
      // seam isKids.
      final kidsUninstall = await h.manager.uninstall(
        'contoh.dewasa',
        context: context(isKids: true),
      );
      expect(kidsUninstall.isOk, isTrue);
      expect((await h.manager.load()).records, hasLength(1));
      expect(h.artifacts.files, hasLength(1));
    });

    test('dokumen korup: install/update/enable menolak nol fetch, '
        'disable+uninstall sah preserve entri korup mentah', () async {
      final h = Harness();
      await h.install();
      await h.manager.setEnabled(
        pluginId: 'contoh.player',
        profileId: 'owner:default',
        enabled: true,
        context: context(),
      );
      // Entri korup dengan format mentah khas: byte-nya
      // wajib persis sama sesudah rewrite disable/uninstall.
      const corruptRaw = '{ "rusak" : true, "z" : [ 1, 2 ] }';
      final document = h.store.document!;
      h.store.document =
          '${document.substring(0, document.length - 2)},'
          '$corruptRaw]}';
      final state = await h.manager.load();
      expect(state.records, hasLength(1));
      expect(state.records.single.enabledProfileIds, {
        'owner:default',
      });
      expect(state.droppedRecords, 1);

      final other = manifest(id: 'contoh.lain');
      h.fetcher.responses['https://cdn.example.com/contoh.lain.zip'] =
          artifactBytes;
      h.fetcher.responses['https://plugins.example.com/contoh.lain/entry.json'] =
          entryBytes;
      final fetchedBefore = h.fetcher.fetched.length;
      expect(
        (await h.install(plugin: other)).decision,
        HutatsuPluginInstallDecision.storeCorrupt,
      );
      expect(
        (await h.manager.updateFromIndex(
          manifest: manifest(version: '1.3.0'),
          indexUrl: indexUrl,
          approvedCapabilities: const {
            HutatsuPluginCapability.networkFetch,
          },
          explicitConsent: true,
          context: context(),
        )).decision,
        HutatsuPluginInstallDecision.storeCorrupt,
      );
      expect(
        (await h.manager.setEnabled(
          pluginId: 'contoh.player',
          profileId: 'owner:default',
          enabled: true,
          context: context(),
        )).decision,
        HutatsuPluginInstallDecision.storeCorrupt,
      );
      // Nol fetch untuk semua penolakan korup di atas.
      expect(h.fetcher.fetched.length, fetchedBefore);

      // Arah aman: disable record sah aktif tetap boleh,
      // entri korup mentah dipertahankan persis.
      final disabled = await h.manager.setEnabled(
        pluginId: 'contoh.player',
        profileId: 'owner:default',
        enabled: false,
        context: context(),
      );
      expect(disabled.isOk, isTrue);
      expect(disabled.record!.enabledProfileIds, isEmpty);
      expect(h.store.document, contains(corruptRaw));
      final afterDisable = await h.manager.load();
      expect(afterDisable.records, hasLength(1));
      expect(afterDisable.records.single.enabledProfileIds, isEmpty);
      expect(afterDisable.droppedRecords, 1);

      // Install tetap ditolak sesudah disable, nol fetch.
      expect(
        (await h.install(plugin: other)).decision,
        HutatsuPluginInstallDecision.storeCorrupt,
      );
      expect(h.fetcher.fetched.length, fetchedBefore);

      // Uninstall record sah tetap boleh; artefaknya
      // terhapus, entri korup persis tetap ada, artefak
      // yatim tidak disapu selama entri korup masih ada.
      h.artifacts.files['yatim.plugin'] = artifactBytes;
      final uninstalled = await h.manager.uninstall(
        'contoh.player',
        context: context(),
      );
      expect(uninstalled.isOk, isTrue);
      expect(h.store.document, contains(corruptRaw));
      expect(h.artifacts.files.keys, ['yatim.plugin']);
      final afterUninstall = await h.manager.load();
      expect(afterUninstall.records, isEmpty);
      expect(afterUninstall.droppedRecords, 1);
      // Sapuan yatim tetap menolak dokumen korup.
      expect(await h.manager.cleanupOrphanArtifacts(), 0);
      expect(h.artifacts.files.keys, ['yatim.plugin']);
    });

    test('dokumen korup duplikat id sama: uninstall tidak '
        'membangkitkan salinan', () async {
      final h = Harness();
      await h.install();
      final decoded =
          jsonDecode(h.store.document!) as Map<String, dynamic>;
      final plugins = decoded['plugins'] as List;
      plugins.add(jsonDecode(jsonEncode(plugins.single)));
      h.store.document = jsonEncode(decoded);
      final state = await h.manager.load();
      expect(state.records, hasLength(1));
      expect(state.droppedRecords, 1);
      final result = await h.manager.uninstall(
        'contoh.player',
        context: context(),
      );
      expect(result.isOk, isTrue);
      final after = await h.manager.load();
      expect(after.records, isEmpty);
      expect(after.droppedRecords, 0);
      expect(h.artifacts.files, isEmpty);
    });

    test('dokumen >32: disable sah boleh, uninstall yang '
        'mempromosikan entri excess menolak', () async {
      final h = Harness();
      final records = [
        for (var i = 0; i < 33; i++)
          HutatsuPluginInstalledRecord(
            manifest: manifest(id: 'contoh.p$i'),
            manifestSha256:
                hutatsuPluginManifestPin(manifest(id: 'contoh.p$i')),
            entrySha256: hutatsuPluginSha256Hex(entryBytes),
            provenance: HutatsuPluginProvenance.community,
            indexUrl: indexUrl,
            approvedCapabilities: const {
              HutatsuPluginCapability.networkFetch,
            },
            enabledProfileIds: i == 0
                ? const {'owner:default'}
                : const {},
            installedAt: now,
            updatedAt: now,
            sideloadWarningAcknowledged: false,
          ).toJson(),
      ];
      h.store.document = jsonEncode({
        'schemaVersion': 1,
        'plugins': records,
      });
      final state = await h.manager.load();
      expect(state.records, hasLength(hutatsuPluginMaxInstalled));
      expect(state.droppedRecords, 1);
      // Disable tidak menggeser cap: boleh, excess tetap
      // korup terhitung.
      final disabled = await h.manager.setEnabled(
        pluginId: 'contoh.p0',
        profileId: 'owner:default',
        enabled: false,
        context: context(),
      );
      expect(disabled.isOk, isTrue);
      expect((await h.manager.load()).droppedRecords, 1);
      // Uninstall akan memasukkan entri ke-33 yang sah
      // bentuknya ke cap: menolak, dokumen tidak berubah
      // dan entri excess tidak terpromosi diam-diam.
      final preserved = h.store.document;
      final refused = await h.manager.uninstall(
        'contoh.p0',
        context: context(),
      );
      expect(
        refused.decision,
        HutatsuPluginInstallDecision.storeCorrupt,
      );
      expect(h.store.document, preserved);
      expect(
        (await h.manager.load()).records,
        hasLength(hutatsuPluginMaxInstalled),
      );
    });

    test('preview index: NSFW tersembunyi bila toggle 18+ mati',
        () async {
      final h = Harness();
      final indexJson = jsonEncode({
        'schemaVersion': 1,
        'generatedAt': '2026-12-18T11:00:00Z',
        'plugins': [
          hutatsuPluginCanonicalManifestMap(manifest()),
          hutatsuPluginCanonicalManifestMap(
            manifest(id: 'contoh.dewasa', nsfw: true, sha256: hutatsuPluginSha256Hex(utf8.encode('artefak-dewasa'))),
          ),
        ],
      });
      h.fetcher.responses[indexUrl] = utf8.encode(indexJson);
      final hidden = await h.manager.previewIndex(
        indexUrl,
        context(),
      );
      expect(hidden.isOk, isTrue);
      expect(hidden.plugins.map((plugin) => plugin.id), [
        'contoh.player',
      ]);
      final shown = await h.manager.previewIndex(
        indexUrl,
        context(adultToggle18: true),
      );
      expect(shown.plugins.map((plugin) => plugin.id), [
        'contoh.player',
        'contoh.dewasa',
      ]);
    });

    test('M3: muat >32 record = korup terhitung, cap dokumen', () async {
      final h = Harness();
      final records = [
        for (var i = 0; i < 33; i++)
          HutatsuPluginInstalledRecord(
            manifest: manifest(id: 'contoh.p$i'),
            manifestSha256:
                hutatsuPluginManifestPin(manifest(id: 'contoh.p$i')),
            entrySha256: hutatsuPluginSha256Hex(entryBytes),
            provenance: HutatsuPluginProvenance.community,
            indexUrl: indexUrl,
            approvedCapabilities: const {
              HutatsuPluginCapability.networkFetch,
            },
            enabledProfileIds: const {},
            installedAt: now,
            updatedAt: now,
            sideloadWarningAcknowledged: false,
          ).toJson(),
      ];
      h.store.document = jsonEncode({
        'schemaVersion': 1,
        'plugins': records,
      });
      final state = await h.manager.load();
      expect(state.records, hasLength(hutatsuPluginMaxInstalled));
      expect(state.droppedRecords, 1);

      h.store.document =
          'x' * (hutatsuPluginInstallDocumentMaxChars + 1);
      final huge = await h.manager.load();
      expect(huge.records, isEmpty);
      expect(huge.droppedRecords, 1);
    });

    test('M3: artefak yatim disapu sesudah install berhasil', () async {
      final h = Harness();
      h.artifacts.files['yatim.plugin'] = artifactBytes;
      expect((await h.install()).isOk, isTrue);
      expect(h.artifacts.files.keys, ['contoh.player']);
    });

    test('L1: ganti index manifest identik wajib consent eksplisit',
        () async {
      final h = Harness();
      await h.install();
      await h.manager.setEnabled(
        pluginId: 'contoh.player',
        profileId: 'owner:default',
        enabled: true,
        context: context(),
      );
      const otherIndex = 'https://lain.example.com/index.json';
      final fetchedBefore = h.fetcher.fetched.length;
      final refused = await h.manager.updateFromIndex(
        manifest: manifest(),
        indexUrl: otherIndex,
        approvedCapabilities: const {
          HutatsuPluginCapability.networkFetch,
        },
        explicitConsent: false,
        context: context(),
        consentProfileId: 'owner:default',
      );
      expect(
        refused.decision,
        HutatsuPluginInstallDecision.updateConsentRequired,
      );
      expect(h.fetcher.fetched.length, fetchedBefore);
      var state = await h.manager.load();
      expect(state.records.single.indexUrl, indexUrl);
      expect(state.records.single.enabledProfileIds, {'owner:default'});

      final ok = await h.manager.updateFromIndex(
        manifest: manifest(),
        indexUrl: otherIndex,
        approvedCapabilities: const {
          HutatsuPluginCapability.networkFetch,
        },
        explicitConsent: true,
        context: context(),
        consentProfileId: 'owner:default',
      );
      expect(ok.isOk, isTrue);
      state = await h.manager.load();
      expect(state.records.single.indexUrl, otherIndex);
      expect(state.records.single.enabledProfileIds, isEmpty);

      // Pindah provenance ke sideload juga wajib consent.
      final sideloadRefused = await h.manager.updateViaSideload(
        manifest: manifest(),
        approvedCapabilities: const {
          HutatsuPluginCapability.networkFetch,
        },
        context: context(),
        warningAcknowledged: true,
        explicitConsent: false,
        expectedSha256: artifactHash,
        consentProfileId: 'owner:default',
      );
      expect(
        sideloadRefused.decision,
        HutatsuPluginInstallDecision.updateConsentRequired,
      );
    });

    test('L2: uninstall gagal simpan tidak mengubah apa pun', () async {
      final h = Harness();
      await h.install();
      await h.manager.setEnabled(
        pluginId: 'contoh.player',
        profileId: 'owner:default',
        enabled: true,
        context: context(),
      );
      h.store.failWrite = true;
      final result = await h.manager.uninstall(
        'contoh.player',
        context: context(),
      );
      expect(result.decision, HutatsuPluginInstallDecision.storeFailed);
      final state = await h.manager.load();
      expect(state.records, hasLength(1));
      expect(h.artifacts.files['contoh.player'], artifactBytes);
      expect(
        h.manager.isActiveFor(
          state.records.single,
          profileId: 'owner:default',
          context: context(),
        ),
        isTrue,
      );
    });

    test('L2: update gagal simpan mengembalikan artefak lama', () async {
      final h = Harness();
      await h.install();
      await h.manager.setEnabled(
        pluginId: 'contoh.player',
        profileId: 'owner:default',
        enabled: true,
        context: context(),
      );
      final newBytes = utf8.encode('artefak-versi-baru');
      h.fetcher.responses['https://cdn.example.com/contoh.player.zip'] =
          newBytes;
      h.store.failWrite = true;
      final result = await h.manager.updateFromIndex(
        manifest: manifest(
          version: '1.3.0',
          sha256: hutatsuPluginSha256Hex(newBytes),
        ),
        indexUrl: indexUrl,
        approvedCapabilities: const {
          HutatsuPluginCapability.networkFetch,
        },
        explicitConsent: true,
        context: context(),
        consentProfileId: 'owner:default',
      );
      expect(result.decision, HutatsuPluginInstallDecision.storeFailed);
      final state = await h.manager.load();
      expect(state.records.single.manifest.version, '1.2.3');
      expect(h.artifacts.files['contoh.player'], artifactBytes);
      expect(
        h.manager.isActiveFor(
          state.records.single,
          profileId: 'owner:default',
          context: context(),
        ),
        isTrue,
      );
    });
  });
}
