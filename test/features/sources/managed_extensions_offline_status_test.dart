import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/managed_extensions_offline_status.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_screen.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_wiring.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

final _now = DateTime.utc(2026, 12, 19, 5);

HutatsuPluginExtCatalogPlanSource _source() {
  return HutatsuPluginExtCatalogPlanSource(
    id: 'komunitas.satu',
    siteId: 'komunitas.satu',
    label: 'Situs Komunitas Satu',
    indexUrl: 'https://example.org/i.json',
    categories: {HutatsuPluginExtCatalogCategory.anime},
    languages: ['id'],
    trustLabel:
        HutatsuPluginExtCatalogTrustLabel.unverifiedCommunity,
    nsfw: false,
    autoManaged: false,
    autoUpdate: false,
    manualInstallOnly: true,
  );
}

Future<void> _pump(
  WidgetTester tester, {
  ManagedExtensionsOfflineStatus status =
      ManagedExtensionsOfflineStatus.unknown,
  ManagedExtensionsTvIndexState indexState =
      ManagedExtensionsTvIndexState.offline,
  List<HutatsuPluginExtCatalogPlanSource> sources = const [],
  ManagedExtensionsTvGate gate =
      const ManagedExtensionsTvGate(identityLoaded: true),
  ManagedExtensionsTvGate Function()? gateReader,
  void Function()? onRetryIndex,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates:
          AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ManagedExtensionsTvScreen(
        sources: sources,
        gate: gate,
        gateReader: gateReader,
        indexState: indexState,
        offlineStatus: status,
        onRetryIndex: onRetryIndex,
        nowReader: () => _now,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('model status offline', () {
    test('umur masa depan tidak diklaim segar', () {
      final status = ManagedExtensionsOfflineStatus(
        provenance: ManagedExtIndexProvenance.cache,
        indexGeneratedAt: _now.add(const Duration(hours: 2)),
      );
      expect(status.ageAt(_now), isNull);
      expect(status.isStaleAt(_now), isTrue);
    });

    test('cache segar tidak basi, cache 3 hari basi', () {
      final fresh = ManagedExtensionsOfflineStatus(
        provenance: ManagedExtIndexProvenance.cache,
        indexGeneratedAt:
            _now.subtract(const Duration(hours: 3)),
      );
      final stale = ManagedExtensionsOfflineStatus(
        provenance: ManagedExtIndexProvenance.bundled,
        indexGeneratedAt: _now.subtract(const Duration(days: 3)),
      );
      expect(fresh.isStaleAt(_now), isFalse);
      expect(stale.isStaleAt(_now), isTrue);
    });

    test('backoff: retry belum due, loading menjeda', () {
      final waiting = ManagedExtensionsOfflineStatus(
        provenance: ManagedExtIndexProvenance.cache,
        retryAt: _now.add(const Duration(minutes: 30)),
      );
      expect(waiting.retryDueAt(_now), isFalse);
      expect(
        waiting.retryWaitAt(_now),
        const Duration(minutes: 30),
      );
      const loading = ManagedExtensionsOfflineStatus(
        provenance: ManagedExtIndexProvenance.cache,
        loading: true,
      );
      expect(loading.retryDueAt(_now), isFalse);
    });
  });

  group('sanitasi wiring', () {
    test('semua gagal membuang klaim katalog seam', () {
      final snap = sanitizeManagedExtensionsTvSnapshot(
        ManagedExtensionsTvCatalogSnapshot(
          sources: [_source()],
          indexState: ManagedExtensionsTvIndexState.ready,
          offlineStatus: const ManagedExtensionsOfflineStatus(
            failure: ManagedExtIndexFailure.network,
          ),
          onInstallCommunity: (_) {},
          onRetryIndex: () {},
        ),
        now: _now,
      );
      expect(snap.sources, isEmpty);
      expect(
        snap.indexState,
        ManagedExtensionsTvIndexState.offline,
      );
      expect(snap.onInstallCommunity, isNull);
      expect(snap.onRetryIndex, isNotNull);
      expect(snap.offlineStatus.allFailed, isTrue);
    });

    test('cache mengaku ready diturunkan offline', () {
      final snap = sanitizeManagedExtensionsTvSnapshot(
        ManagedExtensionsTvCatalogSnapshot(
          sources: [_source()],
          indexState: ManagedExtensionsTvIndexState.ready,
          offlineStatus: const ManagedExtensionsOfflineStatus(
            provenance: ManagedExtIndexProvenance.cache,
          ),
          onInstallCommunity: (_) {},
        ),
        now: _now,
      );
      expect(snap.sources, hasLength(1));
      expect(
        snap.indexState,
        ManagedExtensionsTvIndexState.offline,
      );
      expect(snap.onInstallCommunity, isNull);
    });


    test('klaim live di bawah offline tidak dipercaya', () {
      final snap = sanitizeManagedExtensionsTvSnapshot(
        ManagedExtensionsTvCatalogSnapshot(
          sources: [_source()],
          indexState: ManagedExtensionsTvIndexState.offline,
          offlineStatus: const ManagedExtensionsOfflineStatus(
            provenance: ManagedExtIndexProvenance.livePrimary,
          ),
        ),
        now: _now,
      );
      expect(
        snap.offlineStatus.provenance,
        ManagedExtIndexProvenance.none,
      );
      expect(snap.offlineStatus.allFailed, isFalse);
      expect(snap.sources, hasLength(1));
    });

    test('belum terbit membuang status+retry seam', () {
      final snap = sanitizeManagedExtensionsTvSnapshot(
        const ManagedExtensionsTvCatalogSnapshot(
          offlineStatus: ManagedExtensionsOfflineStatus(
            provenance: ManagedExtIndexProvenance.cache,
            failure: ManagedExtIndexFailure.network,
          ),
        ),
        now: _now,
      );
      expect(snap.offlineStatus.hasNotice, isFalse);
      expect(snap.onRetryIndex, isNull);
    });

    test('retryAt absurd dipotong cap 7 hari, karantina '
        'negatif ditutup nol', () {
      final snap = sanitizeManagedExtensionsTvSnapshot(
        ManagedExtensionsTvCatalogSnapshot(
          indexState: ManagedExtensionsTvIndexState.offline,
          offlineStatus: ManagedExtensionsOfflineStatus(
            provenance: ManagedExtIndexProvenance.cache,
            retryAt: _now.add(const Duration(days: 365)),
            quarantinedCount: -3,
          ),
        ),
        now: _now,
      );
      expect(
        snap.offlineStatus.retryAt,
        _now.add(const Duration(days: 7)),
      );
      expect(snap.offlineStatus.quarantinedCount, 0);
    });
  });

  group('banner TV', () {
    testWidgets('cache basi: asal+umur+basi+karantina jujur',
        (tester) async {
      await _pump(
        tester,
        sources: [_source()],
        status: ManagedExtensionsOfflineStatus(
          provenance: ManagedExtIndexProvenance.cache,
          failure: ManagedExtIndexFailure.network,
          indexGeneratedAt:
              _now.subtract(const Duration(days: 3)),
          quarantinedCount: 2,
        ),
      );
      expect(
        find.textContaining('last verified catalog'),
        findsOneWidget,
      );
      expect(find.textContaining('3 days old'), findsOneWidget);
      expect(
        find.textContaining('may be out of date'),
        findsOneWidget,
      );
      expect(
        find.textContaining('2 entries are quarantined'),
        findsOneWidget,
      );
      expect(find.text('Situs Komunitas Satu'), findsOneWidget);
    });

    testWidgets('semua gagal: bukan layar kosong, retry '
        'autofokus dan Select memicu seam', (tester) async {
      var retries = 0;
      await _pump(
        tester,
        status: const ManagedExtensionsOfflineStatus(
          failure: ManagedExtIndexFailure.invalidIndex,
        ),
        onRetryIndex: () => retries++,
      );
      expect(
        find.textContaining('could not be loaded'),
        findsOneWidget,
      );
      expect(
        find.textContaining('failed verification'),
        findsOneWidget,
      );
      expect(
        find.text('No extension sources here yet.'),
        findsNothing,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(retries, 1);
    });

    testWidgets('backoff belum due: Select tidak menembak',
        (tester) async {
      var retries = 0;
      await _pump(
        tester,
        status: ManagedExtensionsOfflineStatus(
          provenance: ManagedExtIndexProvenance.bundled,
          failure: ManagedExtIndexFailure.network,
          retryAt: _now.add(const Duration(minutes: 30)),
        ),
        onRetryIndex: () => retries++,
      );
      expect(
        find.textContaining('Next retry in about 30 minutes'),
        findsOneWidget,
      );
      expect(
        find.textContaining('retry automatically'),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(retries, 0);
    });

    testWidgets('loading: status memuat, retry dijeda',
        (tester) async {
      var retries = 0;
      await _pump(
        tester,
        sources: [_source()],
        status: const ManagedExtensionsOfflineStatus(
          provenance: ManagedExtIndexProvenance.cache,
          loading: true,
        ),
        onRetryIndex: () => retries++,
      );
      expect(
        find.textContaining('Loading the extension catalog'),
        findsOneWidget,
      );
      await tester.tap(
        find.text('Retry loading the catalog'),
      );
      await tester.pumpAndSettle();
      expect(retries, 0);
    });

    testWidgets('gerbang tertutup: status+retry tidak bocor',
        (tester) async {
      await _pump(
        tester,
        sources: [_source()],
        gate: const ManagedExtensionsTvGate(
          identityLoaded: true,
          isKids: true,
        ),
        status: const ManagedExtensionsOfflineStatus(
          provenance: ManagedExtIndexProvenance.cache,
          quarantinedCount: 5,
        ),
        onRetryIndex: () {},
      );
      expect(find.textContaining('quarantined'), findsNothing);
      expect(
        find.text('Retry loading the catalog'),
        findsNothing,
      );
      expect(find.text('Situs Komunitas Satu'), findsNothing);
    });

    testWidgets('balapan gerbang: retry ditolak saat flip',
        (tester) async {
      var retries = 0;
      var open = true;
      await _pump(
        tester,
        status: const ManagedExtensionsOfflineStatus(
          failure: ManagedExtIndexFailure.network,
        ),
        gateReader: () => ManagedExtensionsTvGate(
          identityLoaded: true,
          incognito: !open,
        ),
        onRetryIndex: () => retries++,
      );
      open = false;
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(retries, 0);
    });

    testWidgets('live cermin dinyatakan, tanpa retry palsu',
        (tester) async {
      await _pump(
        tester,
        sources: [_source()],
        indexState: ManagedExtensionsTvIndexState.ready,
        status: const ManagedExtensionsOfflineStatus(
          provenance: ManagedExtIndexProvenance.liveMirror,
        ),
      );
      expect(
        find.textContaining('backup mirror'),
        findsOneWidget,
      );
      expect(
        find.text('Retry loading the catalog'),
        findsNothing,
      );
    });
  });

  test('subtitle hub: cache/all-failed jujur, gerbang '
      'tertutup generik', () async {
    final l10n = await AppLocalizations.delegate.load(
      const Locale('en'),
    );
    const open = ManagedExtensionsTvGate(identityLoaded: true);
    const closed = ManagedExtensionsTvGate(
      identityLoaded: true,
      isKids: true,
    );
    const cacheSnap = ManagedExtensionsTvCatalogSnapshot(
      indexState: ManagedExtensionsTvIndexState.offline,
      offlineStatus: ManagedExtensionsOfflineStatus(
        provenance: ManagedExtIndexProvenance.cache,
      ),
    );
    const failedSnap = ManagedExtensionsTvCatalogSnapshot(
      indexState: ManagedExtensionsTvIndexState.offline,
      offlineStatus: ManagedExtensionsOfflineStatus(
        failure: ManagedExtIndexFailure.noSource,
      ),
    );
    expect(
      managedExtensionsTvHubSubtitle(l10n, open, cacheSnap),
      contains('last verified catalog'),
    );
    expect(
      managedExtensionsTvHubSubtitle(l10n, open, failedSnap),
      contains('could not be loaded'),
    );
    expect(
      managedExtensionsTvHubSubtitle(l10n, closed, failedSnap),
      l10n.managedExtBlocked,
    );
  });
}
