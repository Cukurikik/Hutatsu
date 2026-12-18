import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/managed_extensions_offline_status.dart';
import 'package:hutatsu/features/sources/managed_extensions_phone_screen.dart';
import 'package:hutatsu/features/sources/managed_extensions_phone_wiring.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_screen.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_wiring.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

final _now = DateTime.utc(2026, 12, 19, 6);

HutatsuPluginExtCatalogPlanSource _source({
  String id = 'komunitas.satu',
  String label = 'Situs Komunitas Satu',
  bool official = false,
  bool nsfw = false,
  bool inconsistent = false,
}) {
  return HutatsuPluginExtCatalogPlanSource(
    id: id,
    siteId: id,
    label: label,
    indexUrl: 'https://example.org/i.json',
    categories: const {HutatsuPluginExtCatalogCategory.anime},
    languages: const ['id'],
    trustLabel: official
        ? HutatsuPluginExtCatalogTrustLabel.officialManaged
        : HutatsuPluginExtCatalogTrustLabel.unverifiedCommunity,
    nsfw: nsfw,
    autoManaged: inconsistent ? !official : official,
    autoUpdate: official,
    manualInstallOnly: inconsistent ? official : !official,
  );
}

Future<void> _pump(
  WidgetTester tester, {
  List<HutatsuPluginExtCatalogPlanSource> sources = const [],
  Map<String, ManagedExtensionTvStatus> statuses = const {},
  Map<String, Set<HutatsuPluginCapability>> permissions = const {},
  ManagedExtensionsTvGate gate =
      const ManagedExtensionsTvGate(identityLoaded: true),
  ManagedExtensionsTvGate Function()? gateReader,
  ManagedExtensionsTvIndexState indexState =
      ManagedExtensionsTvIndexState.ready,
  ManagedExtensionsOfflineStatus status =
      ManagedExtensionsOfflineStatus.unknown,
  void Function()? onRetryIndex,
  void Function(HutatsuPluginExtCatalogPlanSource)? onInstall,
  void Function(HutatsuPluginExtCatalogPlanSource, bool)? onToggle,
  Size size = const Size(390, 1600),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates:
          AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: ManagedExtensionsPhoneScreen(
        sources: sources,
        statuses: statuses,
        permissionsBySourceId: permissions,
        gate: gate,
        gateReader: gateReader,
        indexState: indexState,
        offlineStatus: status,
        onRetryIndex: onRetryIndex,
        nowReader: () => _now,
        onInstallCommunity: onInstall,
        onToggleEnabled: onToggle,
      ),
    ),
  );
  // Bukan pumpAndSettle: indikator loading indeterminate
  // beranimasi terus dan tidak pernah settle.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('cache basi: banner asal+umur+basi+karantina, '
      'pasang komunitas diblokir walau callback ada',
      (tester) async {
    var installs = 0;
    await _pump(
      tester,
      sources: [_source(), _source(id: 'resmi.satu', official: true, label: 'Resmi Satu')],
      permissions: const {
        'komunitas.satu': {HutatsuPluginCapability.catalogProvide},
      },
      // Seam mengaku ready, asal cache menurunkan offline.
      status: ManagedExtensionsOfflineStatus(
        provenance: ManagedExtIndexProvenance.cache,
        failure: ManagedExtIndexFailure.network,
        indexGeneratedAt: _now.subtract(const Duration(days: 3)),
        quarantinedCount: 2,
      ),
      onInstall: (_) => installs++,
    );
    expect(find.textContaining('last verified catalog'), findsWidgets);
    expect(find.textContaining('3 days old'), findsOneWidget);
    expect(find.textContaining('may be out of date'), findsOneWidget);
    expect(find.textContaining('2 entries are quarantined'),
        findsOneWidget);
    expect(find.textContaining('New installs are paused'),
        findsWidgets);
    expect(find.text('Situs Komunitas Satu'), findsOneWidget);
    expect(find.text('Resmi Satu'), findsOneWidget);
    expect(find.text('Install it yourself (unverified)'), findsNothing);
    expect(installs, 0);
  });

  testWidgets('cermin live + loading: banner cermin, retry dijeda',
      (tester) async {
    var retries = 0;
    await _pump(
      tester,
      sources: [_source()],
      status: const ManagedExtensionsOfflineStatus(
        provenance: ManagedExtIndexProvenance.liveMirror,
        failure: ManagedExtIndexFailure.network,
        loading: true,
      ),
      onRetryIndex: () => retries++,
    );
    expect(find.textContaining('backup mirror'), findsWidgets);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    final button = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Retry loading the catalog'),
    );
    expect(button.onPressed, isNull);
    expect(retries, 0);
  });

  testWidgets('semua-gagal: bukan layar kosong, klaim katalog '
      'dibuang, retry hormati backoff lalu boleh', (tester) async {
    var retries = 0;
    var now = _now;
    await _pump(
      tester,
      sources: [_source()],
      indexState: ManagedExtensionsTvIndexState.offline,
      status: ManagedExtensionsOfflineStatus(
        failure: ManagedExtIndexFailure.network,
        retryAt: _now.add(const Duration(minutes: 30)),
        quarantinedCount: 1,
      ),
      onRetryIndex: () => retries++,
    );
    expect(find.textContaining('could not be loaded from any source'),
        findsWidgets);
    expect(find.text('Situs Komunitas Satu'), findsNothing);
    expect(find.text('No extension sources here yet.'), findsNothing);
    expect(find.textContaining('Next retry in about 30 minutes'),
        findsOneWidget);
    await tester.tap(
      find.widgetWithText(OutlinedButton, 'Retry loading the catalog'),
    );
    await tester.pumpAndSettle();
    expect(retries, 0);
    // Backoff lewat: bangun ulang dengan jam baru lewat nowReader
    // tetap _now, jadi status tanpa retryAt membuktikan jalur due.
    now = now.add(const Duration(hours: 1));
    expect(now.isAfter(_now), isTrue);
    await _pump(
      tester,
      indexState: ManagedExtensionsTvIndexState.offline,
      status: const ManagedExtensionsOfflineStatus(
        failure: ManagedExtIndexFailure.invalidIndex,
      ),
      onRetryIndex: () => retries++,
    );
    await tester.tap(
      find.widgetWithText(OutlinedButton, 'Retry loading the catalog'),
    );
    await tester.pumpAndSettle();
    expect(retries, 1);
  });

  testWidgets('retry tanpa seam host: tidak ada tombol pura-pura',
      (tester) async {
    await _pump(
      tester,
      indexState: ManagedExtensionsTvIndexState.offline,
      status: const ManagedExtensionsOfflineStatus(
        failure: ManagedExtIndexFailure.noSource,
      ),
    );
    expect(find.text('Retry loading the catalog'), findsNothing);
    expect(find.textContaining('No catalog source'), findsWidgets);
  });

  testWidgets('klaim live di bawah offline tidak dipercaya',
      (tester) async {
    await _pump(
      tester,
      sources: [_source()],
      permissions: const {
        'komunitas.satu': {HutatsuPluginCapability.catalogProvide},
      },
      indexState: ManagedExtensionsTvIndexState.offline,
      status: const ManagedExtensionsOfflineStatus(
        provenance: ManagedExtIndexProvenance.livePrimary,
      ),
      onInstall: (_) {},
    );
    expect(find.textContaining('up to date from the main index'),
        findsNothing);
    expect(find.textContaining('New installs are paused'),
        findsWidgets);
    expect(find.text('Install it yourself (unverified)'), findsNothing);
  });

  testWidgets('gate Kids/incognito/belum termuat menyembunyikan '
      'asal, karantina, retry, nama', (tester) async {
    for (final gate in [
      const ManagedExtensionsTvGate(identityLoaded: true, isKids: true),
      const ManagedExtensionsTvGate(identityLoaded: true, incognito: true),
      const ManagedExtensionsTvGate(),
    ]) {
      await _pump(
        tester,
        sources: [_source()],
        gate: gate,
        indexState: ManagedExtensionsTvIndexState.offline,
        status: const ManagedExtensionsOfflineStatus(
          provenance: ManagedExtIndexProvenance.cache,
          quarantinedCount: 5,
        ),
        onRetryIndex: () {},
      );
      expect(find.textContaining('not available for this profile'),
          findsOneWidget);
      expect(find.text('Situs Komunitas Satu'), findsNothing);
      expect(find.textContaining('quarantined'), findsNothing);
      expect(find.textContaining('last verified'), findsNothing);
      expect(find.text('Retry loading the catalog'), findsNothing);
    }
  });

  testWidgets('retry memeriksa ulang gate hidup saat tap',
      (tester) async {
    var retries = 0;
    var open = true;
    await _pump(
      tester,
      indexState: ManagedExtensionsTvIndexState.offline,
      status: const ManagedExtensionsOfflineStatus(
        failure: ManagedExtIndexFailure.network,
      ),
      gateReader: () => ManagedExtensionsTvGate(
        identityLoaded: open,
        isKids: !open,
      ),
      onRetryIndex: () => retries++,
    );
    open = false;
    await tester.tap(
      find.widgetWithText(OutlinedButton, 'Retry loading the catalog'),
    );
    await tester.pumpAndSettle();
    expect(retries, 0);
  });

  testWidgets('NSFW tersembunyi tanpa toggle 18+, tampil dengan toggle',
      (tester) async {
    await _pump(
      tester,
      sources: [_source(nsfw: true, label: 'Dewasa Satu')],
    );
    expect(find.text('Dewasa Satu'), findsNothing);
    await _pump(
      tester,
      sources: [_source(nsfw: true, label: 'Dewasa Satu')],
      gate: const ManagedExtensionsTvGate(
        identityLoaded: true,
        adultToggle: true,
      ),
    );
    expect(find.text('Dewasa Satu'), findsOneWidget);
    expect(find.textContaining('18+'), findsWidgets);
  });

  testWidgets('resmi terkelola otomatis tanpa tombol pasang; '
      'komunitas hanya sesudah tap + konfirmasi', (tester) async {
    final installed = <String>[];
    await _pump(
      tester,
      sources: [
        _source(id: 'resmi.satu', official: true, label: 'Resmi Satu'),
        _source(),
      ],
      permissions: const {
        'komunitas.satu': {
          HutatsuPluginCapability.catalogProvide,
          HutatsuPluginCapability.networkFetch,
        },
      },
      status: const ManagedExtensionsOfflineStatus(
        provenance: ManagedExtIndexProvenance.livePrimary,
      ),
      onInstall: (s) => installed.add(s.id),
    );
    expect(find.textContaining('Official · auto-managed'),
        findsWidgets);
    expect(find.textContaining('Community · unverified'),
        findsWidgets);
    expect(
      find.widgetWithText(
        OutlinedButton,
        'Install it yourself (unverified)',
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.widgetWithText(
        OutlinedButton,
        'Install it yourself (unverified)',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Install unverified extension?'), findsOneWidget);
    expect(find.textContaining('has not reviewed it'), findsOneWidget);
    expect(installed, isEmpty);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(installed, isEmpty);
    await tester.tap(
      find.widgetWithText(
        OutlinedButton,
        'Install it yourself (unverified)',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Install'));
    await tester.pumpAndSettle();
    expect(installed, ['komunitas.satu']);
  });

  testWidgets('izin belum diketahui memblokir pasang komunitas',
      (tester) async {
    await _pump(
      tester,
      sources: [_source()],
      onInstall: (_) {},
    );
    expect(find.textContaining('Permissions unknown'), findsOneWidget);
    expect(find.text('Install it yourself (unverified)'), findsNothing);
  });

  testWidgets('gate berbalik selama dialog: seam tidak dipanggil',
      (tester) async {
    var installs = 0;
    var open = true;
    await _pump(
      tester,
      sources: [_source()],
      permissions: const {
        'komunitas.satu': {HutatsuPluginCapability.catalogProvide},
      },
      gateReader: () => ManagedExtensionsTvGate(
        identityLoaded: open,
        isKids: !open,
      ),
      onInstall: (_) => installs++,
    );
    await tester.tap(
      find.widgetWithText(
        OutlinedButton,
        'Install it yourself (unverified)',
      ),
    );
    await tester.pumpAndSettle();
    open = false;
    await tester.tap(find.widgetWithText(FilledButton, 'Install'));
    await tester.pumpAndSettle();
    expect(installs, 0);
  });

  testWidgets('toggle lokal boleh saat offline sesudah konfirmasi',
      (tester) async {
    final toggles = <bool>[];
    await _pump(
      tester,
      sources: [_source()],
      statuses: const {
        'komunitas.satu': ManagedExtensionTvStatus(
          installState:
              ManagedExtensionTvInstallState.installedEnabled,
        ),
      },
      indexState: ManagedExtensionsTvIndexState.offline,
      status: const ManagedExtensionsOfflineStatus(
        provenance: ManagedExtIndexProvenance.bundled,
      ),
      onToggle: (_, enable) => toggles.add(enable),
    );
    expect(find.textContaining('bundled with the app'), findsWidgets);
    await tester.tap(
      find.widgetWithText(OutlinedButton, 'Disable'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Disable'));
    await tester.pumpAndSettle();
    expect(toggles, [false]);
  });

  testWidgets('belum terbit jujur, tanpa daftar/retry/karantina',
      (tester) async {
    await _pump(
      tester,
      sources: [_source()],
      indexState: ManagedExtensionsTvIndexState.notPublished,
      status: const ManagedExtensionsOfflineStatus(
        provenance: ManagedExtIndexProvenance.cache,
        quarantinedCount: 3,
      ),
      onRetryIndex: () {},
    );
    expect(find.textContaining('not published yet'), findsOneWidget);
    expect(find.text('Situs Komunitas Satu'), findsNothing);
    expect(find.text('Retry loading the catalog'), findsNothing);
    expect(find.textContaining('quarantined'), findsNothing);
  });

  testWidgets('pencarian + filter phone menyaring katalog',
      (tester) async {
    await _pump(
      tester,
      sources: [
        _source(id: 'resmi.satu', official: true, label: 'Resmi Satu'),
        _source(),
      ],
    );
    await tester.enterText(find.byType(TextField), 'komunitas');
    await tester.pumpAndSettle();
    expect(find.text('Situs Komunitas Satu'), findsOneWidget);
    expect(find.text('Resmi Satu'), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Official'));
    await tester.pumpAndSettle();
    expect(find.text('Resmi Satu'), findsOneWidget);
    expect(find.text('Situs Komunitas Satu'), findsNothing);
  });

  testWidgets('layout sempit + teks besar tidak overflow, '
      'semantics banner/retry ada', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      sources: [
        _source(label: 'Situs Komunitas Dengan Nama Sangat Panjang Sekali'),
      ],
      indexState: ManagedExtensionsTvIndexState.offline,
      status: ManagedExtensionsOfflineStatus(
        provenance: ManagedExtIndexProvenance.cache,
        failure: ManagedExtIndexFailure.network,
        indexGeneratedAt: _now.subtract(const Duration(days: 2)),
        quarantinedCount: 4,
      ),
      onRetryIndex: () {},
      size: const Size(320, 640),
      textScale: 1.6,
    );
    expect(tester.takeException(), isNull);
    expect(
      find.bySemanticsLabel(RegExp('Retry loading the catalog')),
      findsWidgets,
    );
    handle.dispose();
  });

  group('sanitasi snapshot phone = TV fail-closed', () {
    test('cache mengaku ready diturunkan offline, pasang dijeda', () {
      final snap = sanitizeManagedExtensionsPhoneSnapshot(
        ManagedExtensionsTvCatalogSnapshot(
          sources: [_source()],
          indexState: ManagedExtensionsTvIndexState.ready,
          offlineStatus: const ManagedExtensionsOfflineStatus(
            provenance: ManagedExtIndexProvenance.cache,
          ),
          onInstallCommunity: (_) {},
          onRetryIndex: () {},
        ),
        now: _now,
      );
      expect(snap.indexState, ManagedExtensionsTvIndexState.offline);
      expect(snap.onInstallCommunity, isNull);
      expect(snap.onRetryIndex, isNotNull);
      expect(snap.sources, hasLength(1));
    });

    test('semua-gagal membuang klaim katalog + pasang', () {
      final snap = sanitizeManagedExtensionsPhoneSnapshot(
        ManagedExtensionsTvCatalogSnapshot(
          sources: [_source()],
          indexState: ManagedExtensionsTvIndexState.offline,
          offlineStatus: const ManagedExtensionsOfflineStatus(
            failure: ManagedExtIndexFailure.network,
            quarantinedCount: -3,
          ),
          onInstallCommunity: (_) {},
          onRetryIndex: () {},
        ),
        now: _now,
      );
      expect(snap.sources, isEmpty);
      expect(snap.onInstallCommunity, isNull);
      expect(snap.offlineStatus.quarantinedCount, 0);
      expect(snap.offlineStatus.allFailed, isTrue);
    });

    test('klaim live offline tidak dipercaya; retryAt dipotong cap',
        () {
      final snap = sanitizeManagedExtensionsPhoneSnapshot(
        ManagedExtensionsTvCatalogSnapshot(
          sources: [_source()],
          indexState: ManagedExtensionsTvIndexState.offline,
          offlineStatus: ManagedExtensionsOfflineStatus(
            provenance: ManagedExtIndexProvenance.liveMirror,
            retryAt: _now.add(const Duration(days: 30)),
          ),
        ),
        now: _now,
      );
      expect(snap.offlineStatus.provenance,
          ManagedExtIndexProvenance.none);
      expect(snap.offlineStatus.retryAt,
          _now.add(const Duration(days: 7)));
    });
  });

  testWidgets('subtitle hub phone: gate tertutup generik, '
      'cache/all-failed jujur', (tester) async {
    late AppLocalizations l10n;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates:
            AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            l10n = AppLocalizations.of(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final cacheSnap = sanitizeManagedExtensionsPhoneSnapshot(
      ManagedExtensionsTvCatalogSnapshot(
        sources: [_source()],
        indexState: ManagedExtensionsTvIndexState.ready,
        offlineStatus: const ManagedExtensionsOfflineStatus(
          provenance: ManagedExtIndexProvenance.cache,
          quarantinedCount: 9,
        ),
      ),
      now: _now,
    );
    expect(
      managedExtensionsPhoneHubSubtitle(
        l10n,
        const ManagedExtensionsTvGate(
          identityLoaded: true,
          isKids: true,
        ),
        cacheSnap,
      ),
      l10n.managedExtBlocked,
    );
    expect(
      managedExtensionsPhoneHubSubtitle(
        l10n,
        const ManagedExtensionsTvGate(identityLoaded: true),
        cacheSnap,
      ),
      l10n.managedExtIndexCache,
    );
  });
}
