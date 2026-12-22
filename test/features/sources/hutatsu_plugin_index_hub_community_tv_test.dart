import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/community/hutatsu_plugin_community_hub_seam.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_gate.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_index.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_index_fetch.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_manifest.dart';
import 'package:hutatsu/core/hutatsu_plugin/install/hutatsu_plugin_install_wiring.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/features/sources/hutatsu_plugin_index_hub_screen.dart';

HutatsuPluginManifest _plugin({
  required String id,
  required String name,
  bool nsfw = false,
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: id,
    name: name,
    version: '1.2.3',
    kind: HutatsuPluginKind.extension,
    capabilities: const [
      HutatsuPluginCapability.catalogProvide,
      HutatsuPluginCapability.networkFetch,
    ],
    entryUrl: 'https://example.com/$id/entry.json',
    artifactUrl: 'https://example.com/$id/artifact.zip',
    sha256: 'a' * 64,
    entrySha256: 'b' * 64,
    nsfw: nsfw,
    minAppVersion: '2.0.0',
    author: 'Komunitas',
  );
}

HutatsuCommunityHubEntry _entry({
  String id = 'komunitas.satu',
  String name = 'Komunitas Satu',
  bool nsfw = false,
  HutatsuPluginSource source =
      HutatsuPluginSource.communityVerified,
  HutatsuCommunityEcosystem ecosystem =
      HutatsuCommunityEcosystem.aniyomiMihon,
  HutatsuCommunitySignerStatus signerStatus =
      HutatsuCommunitySignerStatus.consistent,
  HutatsuCommunityScanStatus scanStatus =
      HutatsuCommunityScanStatus.passed,
  HutatsuCommunityNsfwDeclaration? nsfwDeclaration,
  DateTime? quarantineUntil,
}) {
  return HutatsuCommunityHubEntry(
    candidate: HutatsuPluginCatalogCandidate(
      manifest: _plugin(id: id, name: name, nsfw: nsfw),
      source: source,
      entrySha256Pin: 'b' * 64,
    ),
    ecosystem: ecosystem,
    signerStatus: signerStatus,
    signerFingerprint: 'AA:BB:CC',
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

HutatsuPluginIndexFetchResult _officialOk() {
  return HutatsuPluginIndexFetchResult(
    status: HutatsuPluginIndexFetchStatus.ok,
    source: HutatsuPluginIndexSource.cache,
    index: HutatsuPluginIndex(
      generatedAt: DateTime.utc(2026, 12, 19),
      plugins: [_plugin(id: 'resmi.satu', name: 'Resmi Satu')],
    ),
  );
}

HutatsuPluginGateContext _context({
  bool isKids = false,
  bool isIncognito = false,
  bool identityLoaded = true,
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

Widget _app({
  HutatsuPluginGateContext Function()? contextProvider,
  HutatsuPluginCommunityLoader? communityLoader,
  HutatsuPluginCommunityInstaller? communityInstaller,
  bool isTv = false,
}) {
  return MaterialApp(
    home: HutatsuPluginIndexHubScreen(
      loader: () async => _officialOk(),
      contextProvider: contextProvider ?? _context,
      isTv: isTv,
      communityLoader: communityLoader,
      communityInstaller: communityInstaller,
      profileKeyProvider: () => 'owner:default',
    ),
  );
}

HutatsuPluginInstallWiringResult _installed() {
  return const HutatsuPluginInstallWiringResult(
    HutatsuPluginInstallWiringDecision.installed,
    planDecision:
        HutatsuPluginInstallPlanDecision.readyCommunityManual,
  );
}

void main() {
  testWidgets(
    'komunitas berlabel belum terverifikasi; pasang hanya '
    'sesudah ketukan + pengakuan dialog',
    (tester) async {
      var installs = 0;
      HutatsuPluginInstallConfirmation? seen;
      await tester.pumpWidget(
        _app(
          communityLoader: () async => [_entry()],
          communityInstaller: (candidate, confirmation) async {
            installs++;
            seen = confirmation;
            return _installed();
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Resmi Satu'), findsOneWidget);
      expect(find.text('Komunitas Satu'), findsOneWidget);
      expect(
        find.textContaining('belum terverifikasi'),
        findsWidgets,
      );
      // Memuat katalog tidak pernah memasang.
      expect(installs, 0);

      // Batal di dialog: tetap tidak memasang.
      await tester.tap(find.text('Pasang'));
      await tester.pumpAndSettle();
      expect(
        find.text('Pasang ekstensi komunitas?'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Pin entry SHA-256'),
        findsOneWidget,
      );
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(installs, 0);

      // Pengakuan eksplisit + consent sensitif per
      // izin: installer sekali, pin persis, grant
      // terikat profil.
      await tester.tap(find.text('Pasang'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saya paham, pasang'));
      await tester.pumpAndSettle();
      expect(find.text('Izin sensitif'), findsOneWidget);
      expect(installs, 0);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Setujui & lanjutkan'));
      await tester.pumpAndSettle();
      expect(installs, 1);
      expect(seen?.consentProfileKey, 'owner:default');
      expect(
        seen?.approvedSensitiveCapabilities,
        {HutatsuPluginCapability.networkFetch},
      );
      expect(seen?.unverifiedAcknowledged, isTrue);
      expect(seen?.approvedEntrySha256, 'b' * 64);
      expect(
        find.textContaining('terpasang'),
        findsWidgets,
      );
    },
  );

  testWidgets(
    'gate Kids/incognito/belum termuat: loader komunitas '
    'tidak dipanggil, nama tidak dirender',
    (tester) async {
      for (final blocked in [
        _context(isKids: true),
        _context(isIncognito: true),
        _context(identityLoaded: false),
      ]) {
        var communityLoads = 0;
        await tester.pumpWidget(
          _app(
            contextProvider: () => blocked,
            communityLoader: () async {
              communityLoads++;
              return [_entry()];
            },
            communityInstaller: (_, _) async => _installed(),
          ),
        );
        await tester.pumpAndSettle();
        expect(communityLoads, 0);
        expect(find.text('Komunitas Satu'), findsNothing);
        expect(find.text('Resmi Satu'), findsNothing);
        expect(find.text('Pasang'), findsNothing);
        expect(
          find.textContaining('tidak tersedia untuk profil'),
          findsOneWidget,
        );
      }
    },
  );

  testWidgets(
    'komunitas NSFW tersembunyi tanpa toggle 18+, tampil '
    'berlabel 18+ dengan toggle',
    (tester) async {
      var adult = false;
      await tester.pumpWidget(
        _app(
          contextProvider: () =>
              _context(adultToggle18: adult),
          communityLoader: () async => [
            _entry(
              id: 'komunitas.dewasa',
              name: 'Komunitas Dewasa',
              nsfw: true,
            ),
          ],
          communityInstaller: (_, _) async => _installed(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Komunitas Dewasa'), findsNothing);
      adult = true;
      await tester.pumpWidget(
        _app(
          contextProvider: () =>
              _context(adultToggle18: adult),
          communityLoader: () async => [
            _entry(
              id: 'komunitas.dewasa',
              name: 'Komunitas Dewasa',
              nsfw: true,
            ),
          ],
          communityInstaller: (_, _) async => _installed(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Komunitas Dewasa'), findsOneWidget);
      expect(find.textContaining('18+'), findsWidgets);
    },
  );

  testWidgets(
    'tanpa loader komunitas: jujur belum terhubung, '
    'resmi tetap tampil',
    (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      expect(find.text('Resmi Satu'), findsOneWidget);
      expect(
        find.textContaining('Katalog komunitas belum terhubung'),
        findsOneWidget,
      );
      expect(find.text('Pasang'), findsNothing);
    },
  );

  testWidgets(
    'loader komunitas melempar: gagal jujur bukan kosong, '
    'resmi tetap tampil',
    (tester) async {
      await tester.pumpWidget(
        _app(
          communityLoader: () async =>
              throw StateError('fixture rahasia'),
          communityInstaller: (_, _) async => _installed(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Resmi Satu'), findsOneWidget);
      expect(
        find.textContaining('Katalog komunitas tidak dapat dimuat'),
        findsOneWidget,
      );
      expect(find.textContaining('rahasia'), findsNothing);
    },
  );

  testWidgets(
    'installer melempar: gagal jujur, tombol pasang hidup lagi',
    (tester) async {
      await tester.pumpWidget(
        _app(
          communityLoader: () async => [_entry()],
          communityInstaller: (_, _) async =>
              throw StateError('fixture rahasia'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pasang'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saya paham, pasang'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Setujui & lanjutkan'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('gagal; belum terpasang'),
        findsOneWidget,
      );
      expect(find.textContaining('rahasia'), findsNothing);
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Pasang'),
      );
      expect(button.onPressed, isNotNull);
    },
  );

  testWidgets(
    'kandidat resmi di loader komunitas tidak dilabel '
    'ulang dan tidak ditawarkan pasang manual',
    (tester) async {
      await tester.pumpWidget(
        _app(
          communityLoader: () async => [
            _entry(
              id: 'resmi.samaran',
              name: 'Resmi Samaran',
              source: HutatsuPluginSource.officialIndex,
            ),
          ],
          communityInstaller: (_, _) async => _installed(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Resmi Samaran'), findsNothing);
      expect(
        find.textContaining(
          'Tidak ada entri komunitas yang tampil',
        ),
        findsOneWidget,
      );
      expect(find.text('Pasang'), findsNothing);
    },
  );

  testWidgets(
    'TV D-pad: autofocus tile pertama, bawah ke komunitas, '
    'OK membuka dialog, Batal fokus aman',
    (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      var installs = 0;
      await tester.pumpWidget(
        _app(
          isTv: true,
          communityLoader: () async => [_entry()],
          communityInstaller: (_, _) async {
            installs++;
            return _installed();
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Resmi Satu'), findsOneWidget);
      expect(find.text('Komunitas Satu'), findsOneWidget);
      final firstFocus =
          tester.binding.focusManager.primaryFocus;
      expect(firstFocus, isNotNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      final secondFocus =
          tester.binding.focusManager.primaryFocus;
      expect(secondFocus, isNotNull);
      expect(secondFocus, isNot(same(firstFocus)));
      expect(installs, 0);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        find.text('Pasang ekstensi komunitas?'),
        findsOneWidget,
      );
      // Fokus awal dialog di Batal: OK menutup tanpa pasang.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        find.text('Pasang ekstensi komunitas?'),
        findsNothing,
      );
      expect(installs, 0);
    },
  );

  testWidgets(
    'TV gate terblokir: status generik, nama tidak '
    'dirender, fokus tidak terjebak',
    (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          isTv: true,
          contextProvider: () => _context(isKids: true),
          communityLoader: () async => [_entry()],
          communityInstaller: (_, _) async => _installed(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Komunitas Satu'), findsNothing);
      expect(find.text('Resmi Satu'), findsNothing);
      expect(
        find.textContaining('tidak tersedia untuk profil'),
        findsOneWidget,
      );
      expect(
        tester.binding.focusManager.primaryFocus,
        isNotNull,
      );
    },
  );

  testWidgets(
    'flip incognito tutup lalu buka: komunitas dibersihkan '
    'lalu dimuat ulang, tidak macet memuat',
    (tester) async {
      addTearDown(() => IncognitoMode.notifier.value = false);
      var communityLoads = 0;
      await tester.pumpWidget(
        _app(
          contextProvider: () => _context(
            isIncognito: IncognitoMode.notifier.value,
          ),
          communityLoader: () async {
            communityLoads++;
            return [_entry()];
          },
          communityInstaller: (_, _) async => _installed(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Komunitas Satu'), findsOneWidget);
      IncognitoMode.notifier.value = true;
      await tester.pumpAndSettle();
      expect(find.text('Komunitas Satu'), findsNothing);
      IncognitoMode.notifier.value = false;
      await tester.pumpAndSettle();
      expect(find.text('Komunitas Satu'), findsOneWidget);
      expect(communityLoads, 2);
    },
  );

  testWidgets(
    'seam komunitas: ekosistem berlabel belum '
    'terverifikasi, entri karantina/pindai gagal '
    'ditahan tanpa nama dan tanpa tombol pasang',
    (tester) async {
      var installs = 0;
      await tester.pumpWidget(
        _app(
          communityLoader: () async => [
            _entry(
              ecosystem:
                  HutatsuCommunityEcosystem.cloudStream,
            ),
            _entry(
              id: 'komunitas.karantina',
              name: 'Komunitas Karantina',
              scanStatus:
                  HutatsuCommunityScanStatus.quarantined,
            ),
            _entry(
              id: 'komunitas.gagal',
              name: 'Komunitas Gagal Pindai',
              signerStatus:
                  HutatsuCommunitySignerStatus.changed,
            ),
          ],
          communityInstaller: (_, _) async {
            installs++;
            return _installed();
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Komunitas Satu'), findsOneWidget);
      expect(
        find.textContaining(
          'CloudStream · Komunitas · belum terverifikasi',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('Pindai dasar lolos'),
        findsOneWidget,
      );
      expect(
        find.text('Komunitas Karantina'),
        findsNothing,
      );
      expect(
        find.text('Komunitas Gagal Pindai'),
        findsNothing,
      );
      expect(
        find.textContaining('2 entri komunitas ditahan'),
        findsOneWidget,
      );
      expect(find.text('Pasang'), findsOneWidget);
      expect(installs, 0);
    },
  );

  testWidgets(
    'seam komunitas: tidak terdeklarasi NSFW '
    'disembunyikan tanpa toggle 18+',
    (tester) async {
      await tester.pumpWidget(
        _app(
          communityLoader: () async => [
            _entry(
              id: 'komunitas.tanpa-deklarasi',
              name: 'Komunitas Tanpa Deklarasi',
              nsfwDeclaration:
                  HutatsuCommunityNsfwDeclaration
                      .undeclared,
            ),
          ],
          communityInstaller: (_, _) async =>
              _installed(),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Komunitas Tanpa Deklarasi'),
        findsNothing,
      );
      expect(
        find.textContaining(
          '1 entri komunitas 18+/tidak terdeklarasi',
        ),
        findsOneWidget,
      );
      expect(find.text('Pasang'), findsNothing);
    },
  );
}
