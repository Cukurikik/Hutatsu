import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart' show Box;
import 'package:hutatsu/core/hutatsu_plugin/'
    'hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/'
    'managed_extension_install_wiring.dart';

const _profileA = 'owner-a:default';

HutatsuInstallCandidate _candidate({
  List<String> capabilities = const [
    'catalogProvide',
    'networkFetch',
  ],
}) {
  final entryBytes = utf8.encode(
    jsonEncode({
      'schemaVersion': 1,
      'runtime': 'declarative',
      'hooks': {
        'catalogProvide': {
          'endpoint':
              'https://plugins.example.com/catalog'
                  '?page={page}',
        },
      },
    }),
  );
  final manifestBytes = utf8.encode(
    jsonEncode({
      'schemaVersion': 1,
      'entrySha256': hutatsuPluginSha256Hex(entryBytes),
      'id': 'contoh.resmi',
      'name': 'Contoh Resmi',
      'version': '1.0.0',
      'kind': 'extension',
      'capabilities': capabilities,
      'entry': 'https://plugins.example.com/entry.json',
      'artifact': 'https://cdn.example.com/plugin.zip',
      'sha256': hutatsuPluginSha256Hex(
        utf8.encode('artefak'),
      ),
      'nsfw': false,
      'minAppVersion': '2.3.0',
    }),
  );
  return HutatsuInstallCandidate(
    manifestBytes: manifestBytes,
    entryBytes: entryBytes,
    entrySha256Pin: hutatsuPluginSha256Hex(entryBytes),
    provenance: HutatsuExtensionProvenance.official,
  );
}


// Store memori untuk widget test: Hive IO nyata di
// bawah fake-async testWidgets menggantung
// pumpAndSettle; atomisitas Hive store sudah teruji
// di test penulis/manager inti. Writer+manager+layar
// consent di sini tetap produksi nyata.
class _MemoryStore extends HutatsuInstalledRecordStore {
  _MemoryStore()
      : super(
          _UnusedBox(),
          profileKeyProvider: () => _profileA,
        );

  final Map<String, HutatsuManagedInstalledEntry>
      entries = {};

  @override
  HutatsuManagedInstalledEntry? readEntry(
    String pluginId,
  ) =>
      entries[pluginId];

  @override
  Future<bool> putAtomically(
    String pluginId,
    HutatsuManagedInstalledEntry entry, {
    bool Function()? commitGuard,
  }) async {
    if (commitGuard != null && !commitGuard()) {
      return false;
    }
    entries[pluginId] = entry;
    return true;
  }

  @override
  Future<bool> revokeProfileConsent(
    String pluginId,
    String profileKey,
  ) async {
    final entry = entries[pluginId];
    if (entry == null) return false;
    entries[pluginId] = HutatsuManagedInstalledEntry(
      manifestBytes: entry.manifestBytes,
      entryBytes: entry.entryBytes,
      entrySha256Pin: entry.entrySha256Pin,
      provenance: entry.provenance,
      enabledProfileKeys: {...entry.enabledProfileKeys}
        ..remove(profileKey),
      communitySelectedProfileKeys:
          entry.communitySelectedProfileKeys,
      consentBindingsByProfile: {
        ...entry.consentBindingsByProfile,
      }..remove(profileKey),
      quarantineUntilWallClockMs:
          entry.quarantineUntilWallClockMs,
    );
    return true;
  }

  @override
  Future<void> purgeProfileApprovals(
    String profileKey,
  ) async {}
}

// Kotak tidak pernah disentuh override di atas;
// konstruktor store hanya menyimpannya.
class _UnusedBox implements Box<String> {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('kotak memori test');
}

void main() {
  late _MemoryStore memoryStore;
  var isKids = false;

  HutatsuPluginGateContext context() {
    return HutatsuPluginGateContext(
      identityLoaded: true,
      isKids: isKids,
      isIncognito: false,
      adultToggle18: false,
      currentAppVersion: '2.3.7',
    );
  }

  Widget app({
    required HutatsuInstallCandidate candidate,
    required void Function(HutatsuInstallManagerResult)
        onResult,
    HutatsuSensitiveConsentSessionStore? sessionStore,
  }) {
    final s = memoryStore;
    final manager = HutatsuInstallManager(
      writer: HutatsuInstallStoreWriter(
        store: s,
        contextProvider: context,
        profileKeyProvider: () => _profileA,
      ),
      store: s,
      sessionStore: sessionStore ??
          HutatsuSensitiveConsentSessionStore(),
      contextProvider: context,
      profileKeyProvider: () => _profileA,
    );
    return MaterialApp(
      home: Builder(
        builder: (buildContext) => Scaffold(
          body: FilledButton(
            onPressed: () async {
              final result = await installManagedExtension(
                buildContext,
                candidate: candidate,
                manager: manager,
                contextProvider: context,
                profileKeyProvider: () => _profileA,
                sessionStore: sessionStore,
                isTv: false,
                gateListenable: ValueNotifier<int>(0),
              );
              onResult(result);
            },
            child: const Text('Pasang'),
          ),
        ),
      ),
    );
  }

  setUp(() {
    memoryStore = _MemoryStore();
    isKids = false;
  });

  testWidgets(
      'sensitif: layar consent nyata dulu, setujui '
      'per izin, baru terpasang', (tester) async {
    HutatsuInstallManagerResult? result;
    final sessionStore =
        HutatsuSensitiveConsentSessionStore();
    await tester.pumpWidget(
      app(
        candidate: _candidate(),
        onResult: (r) => result = r,
        sessionStore: sessionStore,
      ),
    );
    await tester.tap(find.text('Pasang'));
    await tester.pumpAndSettle();
    // Consent dulu: nama + izin spesifik tampil,
    // belum ada yang terpasang.
    expect(find.text('Contoh Resmi'), findsOneWidget);
    expect(
      find.text('Mengambil data dari jaringan'),
      findsOneWidget,
    );
    expect(memoryStore.entries, isEmpty);
    expect(result, isNull);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Setujui & lanjutkan'));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.isInstalled, isTrue);
    expect(result!.consentRequested, isTrue);
    expect(memoryStore.entries.keys, ['contoh.resmi']);
    expect(sessionStore.length, 1);
  });

  testWidgets(
      'tolak di layar consent = nol terpasang',
      (tester) async {
    HutatsuInstallManagerResult? result;
    await tester.pumpWidget(
      app(
        candidate: _candidate(),
        onResult: (r) => result = r,
      ),
    );
    await tester.tap(find.text('Pasang'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tolak'));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(
      result!.decision,
      HutatsuInstallManagerDecision.consentRejected,
    );
    expect(memoryStore.entries, isEmpty);
  });

  testWidgets(
      'tanpa sensitif: tanpa layar consent langsung '
      'terpasang', (tester) async {
    HutatsuInstallManagerResult? result;
    await tester.pumpWidget(
      app(
        candidate: _candidate(
          capabilities: const ['catalogProvide'],
        ),
        onResult: (r) => result = r,
      ),
    );
    await tester.tap(find.text('Pasang'));
    await tester.pumpAndSettle();
    expect(find.text('Izin sensitif'), findsNothing);
    expect(result, isNotNull);
    expect(result!.isInstalled, isTrue);
    expect(result!.consentRequested, isFalse);
    expect(memoryStore.entries.keys, ['contoh.resmi']);
  });

  testWidgets(
      'Kids lama: gate umur dicabut, layar consent '
      'tampil; tolak = nol terpasang', (tester) async {
    isKids = true;
    HutatsuInstallManagerResult? result;
    await tester.pumpWidget(
      app(
        candidate: _candidate(),
        onResult: (r) => result = r,
      ),
    );
    await tester.tap(find.text('Pasang'));
    await tester.pumpAndSettle();
    expect(find.text('Contoh Resmi'), findsOneWidget);
    expect(
      find.text('Mengambil data dari jaringan'),
      findsOneWidget,
    );
    await tester.tap(find.text('Tolak'));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(
      result!.decision,
      HutatsuInstallManagerDecision.consentRejected,
    );
    expect(memoryStore.entries, isEmpty);
  });
}
