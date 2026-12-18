import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/settings/plugin_settings_screen.dart';

final artifactBytes = utf8.encode('artefak-plugin-widget');
final artifactHash = hutatsuPluginSha256Hex(artifactBytes);
final entryBytes = utf8.encode('entry-plugin-widget');
const indexUrl = 'https://plugins.example.com/index.json';

HutatsuPluginManifest pluginManifest({
  String id = 'contoh.player',
  String name = 'Contoh Player',
  bool nsfw = false,
}) => HutatsuPluginManifest(
  schemaVersion: 1,
  id: id,
  name: name,
  version: '1.2.3',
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
  author: 'Penulis Contoh',
  homepageUrl: 'https://example.com/contoh-player',
);

class FakeStore implements HutatsuPluginInstallStore {
  String? document;

  @override
  Future<String?> read() async => document;

  @override
  Future<void> write(String value) async => document = value;
}

class FakeArtifacts implements HutatsuPluginArtifactStore {
  final Map<String, List<int>> files = {};

  @override
  Future<void> write(String pluginId, List<int> bytes) async {
    files[pluginId] = [...bytes];
  }

  @override
  Future<List<int>?> read(String pluginId) async => files[pluginId];

  @override
  Future<void> delete(String pluginId) async => files.remove(pluginId);

  @override
  String keyFor(String pluginId) => pluginId;

  @override
  Future<List<String>> listKeys() async => files.keys.toList();

  @override
  Future<void> deleteKey(String key) async => files.remove(key);
}

class FakeFetcher implements HutatsuPluginFetcher {
  final Map<String, List<int>> responses = {
    'https://cdn.example.com/contoh.player.zip': artifactBytes,
    'https://plugins.example.com/contoh.player/entry.json': entryBytes,
    indexUrl: utf8.encode(
      jsonEncode({
        'schemaVersion': 1,
        'generatedAt': DateTime.now().toUtc().toIso8601String(),
        'plugins': [hutatsuPluginCanonicalManifestMap(pluginManifest())],
      }),
    ),
  };

  @override
  Future<List<int>> fetch(String url, {required int maxBytes}) async {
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

HutatsuPluginManifest officialManifest() => HutatsuPluginManifest(
  schemaVersion: 1,
  id: 'app.hutatsu.metadata.basic',
  name: 'Metadata Dasar Hutatsu',
  version: '1.0.0',
  kind: HutatsuPluginKind.metadata,
  capabilities: const [HutatsuPluginCapability.metadataProvide],
  entryUrl:
      'https://hutatsu-assets.njirlah.workers.dev/ext-index/plugins'
      '/metadata-basic/1.0.0/entry.json',
  artifactUrl:
      'https://hutatsu-assets.njirlah.workers.dev/ext-index/plugins'
      '/metadata-basic/1.0.0/artifact.json',
  sha256: artifactHash,
  entrySha256: hutatsuPluginSha256Hex(entryBytes),
  nsfw: false,
  minAppVersion: '2.3.7',
  author: 'Hutatsu',
  homepageUrl: 'https://hutatsu.vercel.app/',
);

HutatsuPluginInstallManager fakeManager() => HutatsuPluginInstallManager(
  store: FakeStore(),
  artifacts: FakeArtifacts(),
  fetcher: FakeFetcher(),
);

PluginSettingsContext settingsContext({
  bool isKids = false,
  bool isIncognito = false,
  bool identityLoaded = true,
  bool adultToggle18 = false,
}) {
  return PluginSettingsContext(
    gateContext: HutatsuPluginGateContext(
      identityLoaded: identityLoaded,
      isKids: isKids,
      isIncognito: isIncognito,
      adultToggle18: adultToggle18,
      currentAppVersion: '2.3.7',
    ),
    profileKey: 'owner:default',
  );
}

Future<void> pumpScreen(
  WidgetTester tester, {
  required HutatsuPluginInstallManager manager,
  PluginSettingsContext? context,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: PluginSettingsScreen(
        manager: manager,
        contextProvider: () => context ?? settingsContext(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('daftar kosong jujur: belum dijalankan, bisa tambah', (
    tester,
  ) async {
    await pumpScreen(tester, manager: fakeManager());
    expect(find.text('No plugins installed yet.'), findsOneWidget);
    expect(
      find.textContaining('Installed plugins do not run yet'),
      findsOneWidget,
    );
    expect(find.text('Official Hutatsu repository'), findsOneWidget);
    expect(
      find.text('Plugins published by Hutatsu'),
      findsOneWidget,
    );
    expect(find.text('Add from index'), findsOneWidget);
    expect(find.text('Install manually (sideload)'), findsOneWidget);
  });

  testWidgets('tile repo resmi: satu ketuk preview official, '
      'install provenance official', (tester) async {
    final fetcher = FakeFetcher();
    fetcher.responses[hutatsuPluginOfficialIndexUrl] = utf8.encode(
      jsonEncode({
        'schemaVersion': 1,
        'generatedAt': DateTime.now().toUtc().toIso8601String(),
        'plugins': [
          hutatsuPluginCanonicalManifestMap(officialManifest()),
        ],
      }),
    );
    fetcher.responses[officialManifest().artifactUrl] = artifactBytes;
    fetcher.responses[officialManifest().entryUrl] = entryBytes;
    final manager = HutatsuPluginInstallManager(
      store: FakeStore(),
      artifacts: FakeArtifacts(),
      fetcher: fetcher,
    );
    await pumpScreen(tester, manager: manager);
    await tester.tap(find.text('Official Hutatsu repository'));
    await tester.pumpAndSettle();
    // Langsung preview index resmi tanpa dialog URL;
    // provenance tampil official.
    expect(find.text('Fetch index'), findsNothing);
    expect(find.text('Choose a plugin'), findsOneWidget);
    expect(find.textContaining('Official index'), findsOneWidget);
    expect(
      find.textContaining(hutatsuPluginOfficialIndexUrl),
      findsOneWidget,
    );
    await tester.tap(find.text('Metadata Dasar Hutatsu'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Plugin permissions'), findsOneWidget);
    expect(find.text('Official index'), findsOneWidget);
    expect(find.text(hutatsuPluginOfficialIndexUrl), findsOneWidget);
    final installButton = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Install'),
    );
    expect(installButton.onPressed, isNotNull);
    await tester.tap(find.text('Install'));
    await tester.pumpAndSettle();
    expect(find.text('Metadata Dasar Hutatsu'), findsOneWidget);
    expect(find.textContaining('Official index'), findsOneWidget);
    final state = await manager.load();
    expect(
      state.records.single.provenance,
      HutatsuPluginProvenance.official,
    );
    expect(state.records.single.enabledProfileIds, isEmpty);
  });

  testWidgets('Kids fail-closed: banner tampil, tambah nonaktif', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      manager: fakeManager(),
      context: settingsContext(isKids: true),
    );
    expect(
      find.text('Plugins are not available for Kids profiles.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Official Hutatsu repository'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a plugin'), findsNothing);
    await tester.tap(find.text('Add from index'));
    await tester.pumpAndSettle();
    expect(find.text('Fetch index'), findsNothing);
    await tester.tap(find.text('Install manually (sideload)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Manual installs come from'), findsNothing);
  });

  testWidgets('incognito fail-closed', (tester) async {
    await pumpScreen(
      tester,
      manager: fakeManager(),
      context: settingsContext(isIncognito: true),
    );
    expect(
      find.text(
        'Plugins cannot be installed or switched on in incognito mode.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Add from index'));
    await tester.pumpAndSettle();
    expect(find.text('Fetch index'), findsNothing);
  });

  testWidgets('consent izin: sensitif wajib dicentang sebelum install', (
    tester,
  ) async {
    final manager = fakeManager();
    await pumpScreen(tester, manager: manager);
    await tester.tap(find.text('Add from index'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), indexUrl);
    await tester.tap(find.text('Fetch index'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a plugin'), findsOneWidget);
    // Chooser menampilkan identitas sumber: provenance,
    // URL index, author, host artefak.
    expect(find.textContaining(indexUrl), findsOneWidget);
    expect(find.textContaining('Penulis Contoh'), findsOneWidget);
    expect(find.textContaining('cdn.example.com'), findsOneWidget);
    await tester.tap(find.text('Contoh Player'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Plugin permissions'), findsOneWidget);
    // Consent menampilkan author+provenance+index URL+
    // host artefak/entry persis yang disetujui.
    expect(find.text('Penulis Contoh'), findsOneWidget);
    expect(find.text('Community index'), findsOneWidget);
    expect(find.text(indexUrl), findsOneWidget);
    expect(find.text('cdn.example.com'), findsOneWidget);
    expect(find.text('plugins.example.com'), findsOneWidget);
    // Consent juga menampilkan homepage + path
    // artefak/entry persis, bukan host saja.
    expect(
      find.text('https://example.com/contoh-player'),
      findsOneWidget,
    );
    expect(find.text('/contoh.player.zip'), findsOneWidget);
    expect(find.text('/contoh.player/entry.json'), findsOneWidget);
    // Fokus awal D-pad di Batal.
    final cancelButton = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Cancel'),
    );
    expect(cancelButton.autofocus, isTrue);
    expect(
      find.text('Fetch data from the network (Sensitive)'),
      findsOneWidget,
    );
    final installButton = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Install'),
    );
    expect(installButton.onPressed, isNull);
    await tester.ensureVisible(
      find.text('Fetch data from the network (Sensitive)'),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.text('Fetch data from the network (Sensitive)'),
    );
    await tester.pumpAndSettle();
    final enabledButton = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Install'),
    );
    expect(enabledButton.onPressed, isNotNull);
    await tester.tap(find.text('Install'));
    await tester.pumpAndSettle();
    // Terpasang, provenance community, nonaktif bawaan.
    expect(find.text('Contoh Player'), findsOneWidget);
    expect(find.textContaining('Community index'), findsOneWidget);
    expect(find.textContaining('v1.2.3'), findsOneWidget);
    final state = await manager.load();
    expect(state.records.single.enabledProfileIds, isEmpty);
  });

  testWidgets('sideload: peringatan tampil, ack wajib sebelum lanjut', (
    tester,
  ) async {
    await pumpScreen(tester, manager: fakeManager());
    await tester.tap(find.text('Install manually (sideload)'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Manual installs come from outside'),
      findsOneWidget,
    );
    final nextButton = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Next'),
    );
    expect(nextButton.onPressed, isNull);
    await tester.tap(
      find.text('I understand the risk of manual installation'),
    );
    await tester.pumpAndSettle();
    final enabledNext = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Next'),
    );
    expect(enabledNext.onPressed, isNotNull);
  });

  testWidgets('sakelar per profil mengaktifkan sesudah gate', (
    tester,
  ) async {
    final manager = fakeManager();
    await manager.installFromIndex(
      manifest: pluginManifest(),
      indexUrl: indexUrl,
      approvedCapabilities: const {
        HutatsuPluginCapability.networkFetch,
      },
      context: settingsContext().gateContext,
    );
    await pumpScreen(tester, manager: manager);
    expect(find.text('Contoh Player'), findsOneWidget);
    expect(find.byType(Switch), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    final state = await manager.load();
    expect(
      state.records.single.enabledProfileIds,
      {'owner:default'},
    );
    expect(find.textContaining('Enabled for this profile'), findsOneWidget);
  });

  testWidgets('M2: NSFW tersembunyi Kids/incognito/identitas, '
      'uninstall terkunci', (tester) async {
    final fetcher = FakeFetcher();
    fetcher.responses['https://cdn.example.com/contoh.dewasa.zip'] =
        artifactBytes;
    fetcher.responses['https://plugins.example.com/contoh.dewasa/entry.json'] =
        entryBytes;
    final manager = HutatsuPluginInstallManager(
      store: FakeStore(),
      artifacts: FakeArtifacts(),
      fetcher: fetcher,
    );
    final adult = settingsContext(adultToggle18: true).gateContext;
    await manager.installFromIndex(
      manifest: pluginManifest(),
      indexUrl: indexUrl,
      approvedCapabilities: const {
        HutatsuPluginCapability.networkFetch,
      },
      context: adult,
    );
    await manager.installFromIndex(
      manifest: pluginManifest(
        id: 'contoh.dewasa',
        name: 'Plugin Dewasa Rahasia',
        nsfw: true,
      ),
      indexUrl: indexUrl,
      approvedCapabilities: const {
        HutatsuPluginCapability.networkFetch,
      },
      context: adult,
    );

    for (final blocked in [
      settingsContext(isKids: true),
      settingsContext(isIncognito: true),
      settingsContext(identityLoaded: false),
    ]) {
      await pumpScreen(tester, manager: manager, context: blocked);
      expect(find.text('Plugin Dewasa Rahasia'), findsNothing);
      expect(find.text('Contoh Player'), findsOneWidget);
      // Banner plugin tersembunyi tidak tampil: itu
      // membocorkan keberadaan plugin NSFW.
      expect(
        find.textContaining('hidden in this profile'),
        findsNothing,
      );
      // Detail non-NSFW boleh dilihat, uninstall terkunci.
      await tester.tap(find.text('Contoh Player'));
      await tester.pumpAndSettle();
      final uninstallButton = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Uninstall'),
      );
      expect(uninstallButton.onPressed, isNull);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    }
    // Record utuh sesudah semua konteks terblokir.
    expect((await manager.load()).records, hasLength(2));
  });

  testWidgets('hanya NSFW terpasang + Kids: daftar kosong biasa, '
      'tanpa bocoran keberadaan', (tester) async {
    final fetcher = FakeFetcher();
    fetcher.responses['https://cdn.example.com/contoh.dewasa.zip'] =
        artifactBytes;
    fetcher.responses['https://plugins.example.com/contoh.dewasa/entry.json'] =
        entryBytes;
    final manager = HutatsuPluginInstallManager(
      store: FakeStore(),
      artifacts: FakeArtifacts(),
      fetcher: fetcher,
    );
    await manager.installFromIndex(
      manifest: pluginManifest(
        id: 'contoh.dewasa',
        name: 'Plugin Dewasa Rahasia',
        nsfw: true,
      ),
      indexUrl: indexUrl,
      approvedCapabilities: const {
        HutatsuPluginCapability.networkFetch,
      },
      context: settingsContext(adultToggle18: true).gateContext,
    );
    for (final blocked in [
      settingsContext(isKids: true),
      settingsContext(isIncognito: true),
      settingsContext(identityLoaded: false),
    ]) {
      await pumpScreen(tester, manager: manager, context: blocked);
      expect(find.text('Plugin Dewasa Rahasia'), findsNothing);
      expect(find.textContaining('hidden'), findsNothing);
      expect(find.text('No plugins installed yet.'), findsOneWidget);
    }
  });
}
