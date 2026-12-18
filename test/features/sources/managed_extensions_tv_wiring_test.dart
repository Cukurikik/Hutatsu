import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_screen.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_wiring.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

HutatsuPluginExtCatalogPlanSource source({
  String id = 'komunitas.satu',
  String label = 'Situs Komunitas Satu',
  bool official = false,
}) {
  return HutatsuPluginExtCatalogPlanSource(
    id: id,
    siteId: id,
    label: label,
    indexUrl:
        official ? 'https://example.com/i.json' : 'https://example.org/i.json',
    categories: const {HutatsuPluginExtCatalogCategory.anime},
    languages: const ['id'],
    trustLabel: official
        ? HutatsuPluginExtCatalogTrustLabel.officialManaged
        : HutatsuPluginExtCatalogTrustLabel.unverifiedCommunity,
    nsfw: false,
    autoManaged: official,
    autoUpdate: official,
    manualInstallOnly: !official,
  );
}

class _FakeSource implements ManagedExtensionsTvCatalogSource {
  _FakeSource(this.value);
  final ManagedExtensionsTvCatalogSnapshot value;
  @override
  ManagedExtensionsTvCatalogSnapshot snapshot() => value;
}

class _ThrowingSource implements ManagedExtensionsTvCatalogSource {
  @override
  ManagedExtensionsTvCatalogSnapshot snapshot() =>
      throw StateError('index rusak');
}

void main() {
  tearDown(() async => GetIt.I.reset());

  test('seam belum terdaftar: kosong jujur belum terbit', () {
    final snap = managedExtensionsTvCatalogSnapshot();
    expect(snap.sources, isEmpty);
    expect(
      snap.indexState,
      ManagedExtensionsTvIndexState.notPublished,
    );
    expect(snap.onInstallCommunity, isNull);
  });

  test('seam melempar: fail-closed kosong, tidak mengarang', () {
    GetIt.I.registerSingleton<ManagedExtensionsTvCatalogSource>(
      _ThrowingSource(),
    );
    expect(managedExtensionsTvCatalogSnapshot().sources, isEmpty);
  });

  test('belum terbit membuang klaim sumber+callback seam', () {
    final snap = sanitizeManagedExtensionsTvSnapshot(
      ManagedExtensionsTvCatalogSnapshot(
        sources: [source()],
        onInstallCommunity: (_) {},
      ),
    );
    expect(snap.sources, isEmpty);
    expect(snap.onInstallCommunity, isNull);
  });

  test('offline: katalog tampil, callback pasang dicabut', () {
    var toggled = false;
    final snap = sanitizeManagedExtensionsTvSnapshot(
      ManagedExtensionsTvCatalogSnapshot(
        sources: [source()],
        indexState: ManagedExtensionsTvIndexState.offline,
        onInstallCommunity: (_) {},
        onToggleEnabled: (_, _) => toggled = true,
      ),
    );
    expect(snap.sources, hasLength(1));
    expect(snap.onInstallCommunity, isNull);
    snap.onToggleEnabled?.call(source(), true);
    expect(toggled, isTrue);
  });

  test('id ganda + status/izin yatim dibuang', () {
    final snap = sanitizeManagedExtensionsTvSnapshot(
      ManagedExtensionsTvCatalogSnapshot(
        sources: [
          source(),
          source(label: 'Penyamar'),
          source(id: 'resmi.satu', official: true),
        ],
        statuses: const {
          'komunitas.satu': ManagedExtensionTvStatus(),
          'hantu': ManagedExtensionTvStatus(),
        },
        permissionsBySourceId: const {
          'hantu': {HutatsuPluginCapability.catalogProvide},
        },
        indexState: ManagedExtensionsTvIndexState.ready,
      ),
    );
    expect(snap.sources.map((s) => s.id), ['resmi.satu']);
    expect(snap.statuses, isEmpty);
    expect(snap.permissionsBySourceId, isEmpty);
  });

  test('melebihi cap: ditutup belum terbit, bukan dipotong', () {
    final snap = sanitizeManagedExtensionsTvSnapshot(
      ManagedExtensionsTvCatalogSnapshot(
        sources: [
          for (var i = 0; i <= managedExtensionsTvMaxSources; i++)
            source(id: 's$i'),
        ],
        indexState: ManagedExtensionsTvIndexState.ready,
      ),
    );
    expect(snap.sources, isEmpty);
    expect(
      snap.indexState,
      ManagedExtensionsTvIndexState.notPublished,
    );
  });

  testWidgets('subtitle hub: gate tertutup tidak bocorkan katalog',
      (tester) async {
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
    final ready = ManagedExtensionsTvCatalogSnapshot(
      sources: [source(), source(id: 'resmi.satu', official: true)],
      indexState: ManagedExtensionsTvIndexState.ready,
    );
    expect(
      managedExtensionsTvHubSubtitle(
        l10n,
        const ManagedExtensionsTvGate(isKids: true),
        ready,
      ),
      l10n.managedExtBlocked,
    );
    expect(
      managedExtensionsTvHubSubtitle(
        l10n,
        const ManagedExtensionsTvGate(identityLoaded: true),
        ready,
      ),
      '2 extension sources',
    );
    expect(
      managedExtensionsTvHubSubtitle(
        l10n,
        const ManagedExtensionsTvGate(identityLoaded: true),
        ManagedExtensionsTvCatalogSnapshot.empty,
      ),
      l10n.managedExtNotPublished,
    );
  });

  testWidgets(
      'route seam ready tapi gate tertutup: nama tidak bocor',
      (tester) async {
    final installed = <String>[];
    GetIt.I.registerSingleton<ManagedExtensionsTvCatalogSource>(
      _FakeSource(
        ManagedExtensionsTvCatalogSnapshot(
          sources: [source()],
          permissionsBySourceId: const {
            'komunitas.satu': {
              HutatsuPluginCapability.catalogProvide,
            },
          },
          indexState: ManagedExtensionsTvIndexState.ready,
          onInstallCommunity: (s) => installed.add(s.id),
        ),
      ),
    );
    // Tanpa ViewerProfileStore gate tertutup: nama tidak
    // bocor walau seam ready (Kids/identitas fail-closed).
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates:
            AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context)
                .push(managedExtensionsTvRoute()),
            child: const Text('buka'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
    expect(find.text('Situs Komunitas Satu'), findsNothing);
    expect(installed, isEmpty);
  });

  testWidgets('offline detail: banner jeda, aksi pasang absen',
      (tester) async {
    final installed = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates:
            AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ManagedExtensionsTvScreen(
          sources: [source()],
          gate: const ManagedExtensionsTvGate(identityLoaded: true),
          indexState: ManagedExtensionsTvIndexState.offline,
          permissionsBySourceId: const {
            'komunitas.satu': {
              HutatsuPluginCapability.catalogProvide,
            },
          },
          onInstallCommunity: (s) => installed.add(s.id),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.textContaining('New installs are paused'),
        findsWidgets);
    expect(find.textContaining('Install it yourself'), findsNothing);
    expect(installed, isEmpty);
  });
}
