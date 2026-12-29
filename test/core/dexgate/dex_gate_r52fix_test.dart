import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_extension_service.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_repo.dart';
import 'package:hutatsu/core/dexgate/dex_install.dart';
import 'package:hutatsu/core/dexgate/dex_trust.dart';
import 'package:hutatsu/core/mihon/mihon_extension_service.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/sources/dex_trust_dialog.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

// Regression tests for the R52 independent-review FAIL (2 HIGH + MEDIUMs).
// Fixtures are our own deterministic zip-magic payloads; hashes are known
// answers computed outside the production code.
const apkV1 = <int>[
  0x50, 0x4B, 0x03, 0x04,
  72, 85, 84, 65, 84, 83, 85, 45, 70, 73, 88, 84, 85, 82, 69, 45,
  65, 80, 75, 45, 86, 49,
];
const apkV1Hash =
    '54a9f25349deaad5a66ac3bb0b596a699b421216146f1881e6747fa002ce0c57';
const apkV2 = <int>[
  0x50, 0x4B, 0x03, 0x04,
  72, 85, 84, 65, 84, 83, 85, 45, 70, 73, 88, 84, 85, 82, 69, 45,
  65, 80, 75, 45, 86, 50,
];
final signerA = 'aa' * 32;

DexTrustPin makePin(String identity, {String hash = apkV1Hash}) => DexTrustPin(
  identity: identity,
  hash: hash,
  signers: [signerA],
  code: 1,
  origin: DexTrustOrigin.tofu,
  pinnedAtMs: 1000,
);

class RecordingPinStore extends DexTrustPinStore {
  RecordingPinStore({required super.box, required super.mirrorFile});
  int putCalls = 0;
  @override
  Future<void> putPin(DexTrustPin pin) {
    putCalls++;
    return super.putPin(pin);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late Box<dynamic> pinBox;
  late DexTrustPinStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dex_r52fix_');
    Hive.init(dir.path);
    pinBox = await Hive.openBox<dynamic>(
      'dex_r52fix_pins_${DateTime.now().microsecondsSinceEpoch}',
    );
    store = DexTrustPinStore(
      box: pinBox,
      mirrorFile: File('${dir.path}/dex_trust_pins.json'),
    );
    DexQuarantine.debugReset();
  });

  tearDown(() async {
    DexQuarantine.debugReset();
    DexTrustPinStore.debugSetShared(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test(
    'HIGH-2 concurrent boot callers share one pin load, mirror keeps pins',
    () async {
      // Boot pattern from the review: the pin box is NOT opened first and
      // the Aniyomi/Mihon/CloudStream microtasks share one store. Seed the
      // real box, close it, then race three pinFor calls + a mirror write.
      final seedBox = await Hive.openBox<dynamic>(DexTrustPinStore.boxName);
      await seedBox.put(
        'aniyomi:com.example.ext',
        makePin('aniyomi:com.example.ext').toJson(),
      );
      await seedBox.close();

      final bootStore = DexTrustPinStore(
        mirrorFile: File('${dir.path}/boot_mirror.json'),
      );
      final results = await Future.wait<Object?>([
        bootStore.pinFor('aniyomi:com.example.ext'),
        bootStore.pinFor('aniyomi:com.example.ext'),
        bootStore.pinFor('aniyomi:com.example.ext'),
        bootStore.writeMirror().then((_) => null),
      ]);
      for (final pin in results.take(3)) {
        expect(
          (pin as DexTrustPin?)?.hash,
          apkV1Hash,
          reason: 'concurrent caller must not see an empty cache',
        );
      }
      final mirror = jsonDecode(
        await File('${dir.path}/boot_mirror.json').readAsString(),
      ) as Map;
      expect(
        (mirror['pins'] as Map).keys,
        contains('aniyomi:com.example.ext'),
        reason: 'boot mirror write must not wipe the native pins',
      );
    },
  );

  test('HIGH-1 every Aniyomi uninstall path deletes file and pin', () {
    // All four UI paths must funnel through the one service uninstall that
    // removes box entry + APK file + trust pin. The TV path used to delete
    // only the box entry, resurrecting the extension at boot.
    const paths = [
      'lib/features/sources/aniyomi_sources_screen_tv.dart',
      'lib/features/sources/aniyomi_sources_screen_phone.dart',
      'lib/features/sources/aniyomi_repo_tab.dart',
      'lib/features/sources/sources_screen.dart',
    ];
    for (final path in paths) {
      final source = File(path).readAsStringSync();
      expect(
        source,
        contains('AniyomiExtensionService.uninstallExtension('),
        reason: '$path must use the shared uninstall',
      );
      expect(
        source,
        isNot(contains('.delete(widget.entry.pkg)')),
        reason: '$path must not box-only delete',
      );
      expect(
        source,
        isNot(contains('box.delete(pkg)')),
        reason: '$path must not hand-roll box/file uninstall',
      );
    }
  });

  test(
    'HIGH-1/MEDIUM-1 uninstall falls back to conventional APK path when '
    'the box lost the entry, and removes file, backup and pin',
    () async {
      final support = Directory('${dir.path}/support')..createSync();
      final aniDir = Directory('${support.path}/aniyomi')..createSync();
      final apk = File('${aniDir.path}/com.example.ext.apk')
        ..writeAsBytesSync(apkV1);
      final bak = File('${apk.path}.bak')..writeAsBytesSync(apkV1);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => support.path,
          );
      await Hive.openBox<dynamic>(AniyomiExtensionService.installedBoxName);
      await store.putPin(makePin('aniyomi:com.example.ext'));

      // No apkDirectory seam: the real callers pass none, so the service
      // itself must find <support>/aniyomi/<pkg>.apk.
      await AniyomiExtensionService.uninstallExtension(
        'com.example.ext',
        pinStore: store,
      );

      expect(apk.existsSync(), isFalse, reason: 'APK must not resurrect');
      expect(bak.existsSync(), isFalse, reason: '.bak must not resurrect');
      expect(await store.pinFor('aniyomi:com.example.ext'), isNull);
    },
  );

  test('MEDIUM-1 Mihon uninstall removes the pin even when no APK found',
      () async {
    await Hive.openBox<dynamic>(MihonExtensionService.installedBoxName);
    await store.putPin(makePin('mihon:com.example.ext'));
    DexTrustPinStore.debugSetShared(store);

    final failure = await MihonExtensionService.uninstall(
      'com.example.ext',
      mihonDir: dir,
    );

    expect(failure, isNotNull, reason: 'missing APK is still reported');
    expect(
      await store.pinFor('mihon:com.example.ext'),
      isNull,
      reason: 'a stale pin must not block the explicit reset path',
    );
  });

  test('MEDIUM-2 empty integrity field is malformed, never absent', () {
    expect(IntegrityField.parse('').malformed, isTrue);
    expect(IntegrityField.parse('   ').malformed, isTrue);
    expect(IntegrityField.parse(null).malformed, isFalse);
  });

  test('MEDIUM-2 legacy index.min.json hash and signingKey are read', () {
    final entries = AniyomiRepo.parseIndex(
      jsonEncode([
        {
          'name': 'Ext',
          'pkg': 'com.example.ext',
          'apk': 'ext.apk',
          'lang': 'en',
          'code': 1,
          'version': '1.0',
          'nsfw': 0,
          'sources': [],
          'sha256': apkV1Hash,
          'signingKey': signerA.toUpperCase(),
        },
        {
          'name': 'Bad',
          'pkg': 'com.example.bad',
          'apk': 'bad.apk',
          'lang': 'en',
          'code': 1,
          'version': '1.0',
          'nsfw': 0,
          'sources': [],
          'sha256': '',
        },
      ]),
      repoBaseUrl: const RepoUrl('https://example.com'),
    );
    expect(entries[0].apkHash.value, apkV1Hash);
    expect(entries[0].signingKey.value, signerA);
    expect(entries[1].apkHash.malformed, isTrue);
  });

  test('MEDIUM-2 CloudStream malformed hash survives catalog persistence',
      () {
    final malformed = CsPluginMeta.fromMap({
      'internalName': 'Plugin',
      'name': 'Plugin',
      'version': 1,
      'url': 'https://example.com/plugin.cs3',
      'sha256': 'bogus',
    });
    expect(malformed.integrityHash.malformed, isTrue);
    final roundTripped = CsPluginMeta.fromMap(malformed.toJson());
    expect(
      roundTripped.integrityHash.malformed,
      isTrue,
      reason: 'persisting the catalog must not launder malformed to absent',
    );
    final valid = CsPluginMeta.fromMap({
      'internalName': 'Plugin',
      'name': 'Plugin',
      'version': 1,
      'url': 'https://example.com/plugin.cs3',
      'checksum': apkV1Hash,
    });
    expect(valid.integrityHash.value, apkV1Hash);
    expect(
      CsPluginMeta.fromMap(valid.toJson()).integrityHash.value,
      apkV1Hash,
    );
  });

  test('MEDIUM-6 cs3 crash recovery restores pinned .bak', () async {
    final csDir = Directory('${dir.path}/cs3')..createSync();
    await store.putPin(
      const DexTrustPin(
        identity: 'cloudstream:tag:Plugin',
        hash: apkV1Hash,
        signers: [],
        code: 1,
        origin: DexTrustOrigin.tofu,
        pinnedAtMs: 1,
      ),
    );
    // Crash after the old file moved to .bak, before the new one landed.
    await File('${csDir.path}/Plugin@1@tag.cs3.bak').writeAsBytes(apkV1);
    var verified = await verifyInstalledCs3Dir(dir: csDir, store: store);
    expect(verified.map((f) => f.path.split('/').last), ['Plugin@1@tag.cs3']);
    expect(
      await File('${csDir.path}/Plugin@1@tag.cs3').readAsBytes(),
      apkV1,
    );

    // Crash after a wrong final landed but before its pin was written.
    await File('${csDir.path}/Plugin@1@tag.cs3').writeAsBytes(apkV2);
    await File('${csDir.path}/Plugin@1@tag.cs3.bak').writeAsBytes(apkV1);
    verified = await verifyInstalledCs3Dir(dir: csDir, store: store);
    expect(verified, hasLength(1));
    expect(
      await File('${csDir.path}/Plugin@1@tag.cs3').readAsBytes(),
      apkV1,
    );
  });

  test('MEDIUM-6 apk .bak with no pin becomes visible quarantine, not lost',
      () async {
    final extDir = Directory('${dir.path}/aniyomi')..createSync();
    await File('${extDir.path}/com.legacy.ext.apk.bak').writeAsBytes(apkV1);
    final verified = await verifyInstalledApkDir(
      ecosystem: DexEcosystem.aniyomi,
      dir: extDir,
      store: store,
      trustInfoFetcher: (_) async => ApkTrustInfo(
        packageName: 'com.legacy.ext',
        code: 1,
        signers: [signerA],
        permissions: const [],
      ),
    );
    expect(verified, isEmpty);
    expect(
      File('${extDir.path}/com.legacy.ext.apk').existsSync(),
      isTrue,
      reason: 'interrupted swap must restore the file for quarantine',
    );
    expect(
      DexQuarantine.entriesFor(DexEcosystem.aniyomi).single.reason,
      DexTrustReason.legacyUnpinned,
    );
  });

  test('MEDIUM-3 acceptQuarantined refuses unreadable without pinning',
      () async {
    final recording = RecordingPinStore(
      box: pinBox,
      mirrorFile: File('${dir.path}/recording_mirror.json'),
    );
    final entry = DexQuarantineEntry(
      identity: 'aniyomi:com.example.ext',
      ecosystem: DexEcosystem.aniyomi,
      displayName: 'com.example.ext',
      filePath: '${dir.path}/com.example.ext.apk',
      reason: DexTrustReason.unreadable,
      hash: '',
      signers: const [],
      code: 0,
      permissions: const [],
    );
    final providers = await AniyomiExtensionService().acceptQuarantined(
      entry,
      pinStore: recording,
    );
    expect(providers, isEmpty);
    expect(
      recording.putCalls,
      0,
      reason: 'an unreadable file must never be pinned, even briefly',
    );
  });

  testWidgets('MEDIUM-3 unreadable quarantine has no Verify button and a '
      'localized subtitle', (tester) async {
    DexQuarantine.put(
      DexQuarantineEntry(
        identity: 'aniyomi:com.example.ext',
        ecosystem: DexEcosystem.aniyomi,
        displayName: 'com.example.ext',
        filePath: '/tmp/com.example.ext.apk',
        reason: DexTrustReason.unreadable,
        hash: '',
        signers: const [],
        code: 0,
        permissions: const [],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: DexQuarantineSection(
            ecosystem: DexEcosystem.aniyomi,
            onAccept: (_) async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('com.example.ext'), findsOneWidget);
    expect(find.text('Verify'), findsNothing);
    expect(
      find.text('unreadable'),
      findsNothing,
      reason: 'subtitle must not be the raw enum name',
    );
  });

  test('MEDIUM-4 dex screens map refusals per reason, not raw exception',
      () {
    const screens = [
      'lib/features/sources/aniyomi_sources_screen_tv.dart',
      'lib/features/sources/aniyomi_sources_screen_phone.dart',
      'lib/features/sources/aniyomi_repo_tab.dart',
      'lib/features/sources/mihon_repo_tab.dart',
      'lib/features/sources/mihon_sources_screen.dart',
      'lib/features/sources/cloudstream_sources_screen_phone.dart',
      'lib/features/sources/cloudstream_sources_screen_tv.dart',
      'lib/features/sources/sources_screen.dart',
      'lib/features/sources/sources_ui.dart',
    ];
    for (final path in screens) {
      final source = File(path).readAsStringSync();
      // The raw message may only appear as the helper's fallback, never
      // as the snackbar text itself.
      expect(
        source,
        isNot(contains("Text(l10n.installFailed")),
        reason: '$path install catch must map DexTrustRefused per reason',
      );
      expect(
        source,
        isNot(contains("Text(l10n.updateFailed")),
        reason: '$path update catch must map DexTrustRefused per reason',
      );
      expect(
        source,
        isNot(contains("Text(context.l10n.updateFailed")),
        reason: '$path update catch must map DexTrustRefused per reason',
      );
      expect(
        source,
        isNot(contains("Couldn't update \$name: \$e")),
        reason: '$path updates tab must map DexTrustRefused per reason',
      );
    }
    // Update-all loops must surface a refusal instead of swallowing it.
    for (final path in [
      'lib/features/sources/aniyomi_repo_tab.dart',
      'lib/features/sources/mihon_repo_tab.dart',
    ]) {
      expect(
        File(path).readAsStringSync(),
        contains('dexTrustRefusalMessage'),
        reason: '$path update-all must report the refusal reason',
      );
    }
  });

  test('MEDIUM-7 signer set is current signers only, not lineage history',
      () {
    final source = File(
      'android/app/src/main/kotlin/com/hutatsu/app/dexgate/DexTrust.kt',
    ).readAsStringSync();
    expect(source, contains('apkContentsSigners'));
    // Single-signer archive fallback may read history, but only its
    // LAST entry (active signer), never the whole lineage.
    expect(source, contains('signingCertificateHistory.last()'));
  });

  test('Mihon installs into the mihon directory boot verification reads', () {
    final source = File(
      'lib/core/mihon/mihon_extension_service.dart',
    ).readAsStringSync();
    expect(source, contains(r"'${support.path}/mihon'"));
    expect(
      source,
      isNot(contains(r"'${support.path}/aniyomi'")),
      reason: 'R52 copied the Aniyomi dir into Mihon install; boot reads '
          'the mihon dir, so installs would vanish/quarantine wrongly',
    );
  });

  group('MEDIUM-5 capped streaming download', () {
    Dio dioWith(ResponseBody Function() make) {
      final dio = Dio();
      dio.httpClientAdapter = _FakeAdapter(make);
      return dio;
    }

    test('over-cap stream aborts and leaves no partial file', () async {
      final save = '${dir.path}/big.apk.part';
      await expectLater(
        downloadDexFileCapped(
          dioWith(
            () => ResponseBody(
              Stream.fromIterable([
                Uint8List.fromList(List<int>.filled(600, 1)),
                Uint8List.fromList(List<int>.filled(600, 2)),
              ]),
              200,
            ),
          ),
          'https://example.com/big.apk',
          save,
          maxBytes: 1000,
        ),
        throwsA(
          predicate<DexTrustRefused>(
            (e) => e.reason == DexTrustReason.fileTooLarge,
          ),
        ),
      );
      expect(File(save).existsSync(), isFalse);
    });

    test('non-https URL and redirect are refused before writing', () async {
      final save = '${dir.path}/x.apk.part';
      await expectLater(
        downloadDexFileCapped(
          dioWith(() => ResponseBody(Stream.value(Uint8List.fromList(apkV1)), 200)),
          'http://example.com/x.apk',
          save,
        ),
        throwsA(isA<DioException>()),
      );
      await expectLater(
        downloadDexFileCapped(
          dioWith(
            () => ResponseBody(
              Stream.value(Uint8List.fromList(apkV1)),
              200,
              redirects: [
                RedirectRecord(302, 'GET', Uri.parse('http://example.com/x')),
              ],
            ),
          ),
          'https://example.com/x.apk',
          save,
        ),
        throwsA(isA<DioException>()),
      );
      expect(File(save).existsSync(), isFalse);
    });

    test('under-cap https download writes the bytes', () async {
      final save = '${dir.path}/ok.apk.part';
      await downloadDexFileCapped(
        dioWith(() => ResponseBody(Stream.value(Uint8List.fromList(apkV1)), 200)),
        'https://example.com/ok.apk',
        save,
      );
      expect(await File(save).readAsBytes(), apkV1);
    });
  });
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.make);
  final ResponseBody Function() make;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async => make();
  @override
  void close({bool force = false}) {}
}
