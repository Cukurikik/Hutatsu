import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

HutatsuPluginExtCatalogPlanSource official({
  String id = 'resmi.satu',
  String label = 'Situs Resmi Satu',
  bool nsfw = false,
}) {
  return HutatsuPluginExtCatalogPlanSource(
    id: id,
    siteId: id,
    label: label,
    indexUrl: 'https://example.com/index.json',
    categories: const {HutatsuPluginExtCatalogCategory.anime},
    languages: const ['id'],
    trustLabel: HutatsuPluginExtCatalogTrustLabel.officialManaged,
    nsfw: nsfw,
    autoManaged: true,
    autoUpdate: true,
    manualInstallOnly: false,
    refreshIntervalHours: 24,
  );
}

HutatsuPluginExtCatalogPlanSource community({
  String id = 'komunitas.satu',
  String label = 'Situs Komunitas Satu',
  bool nsfw = false,
  bool autoManaged = false,
}) {
  return HutatsuPluginExtCatalogPlanSource(
    id: id,
    siteId: id,
    label: label,
    indexUrl: 'https://example.org/index.json',
    categories: const {HutatsuPluginExtCatalogCategory.manga},
    languages: const ['en'],
    trustLabel:
        HutatsuPluginExtCatalogTrustLabel.unverifiedCommunity,
    nsfw: nsfw,
    autoManaged: autoManaged,
    autoUpdate: autoManaged,
    manualInstallOnly: !autoManaged,
  );
}

const openGate = ManagedExtensionsTvGate(identityLoaded: true);

Widget app({
  required List<HutatsuPluginExtCatalogPlanSource> sources,
  Map<String, ManagedExtensionTvStatus> statuses = const {},
  ManagedExtensionsTvGate gate = openGate,
  ManagedExtensionsTvGate Function()? gateReader,
  ManagedExtensionsTvIndexState indexState =
      ManagedExtensionsTvIndexState.ready,
  void Function(HutatsuPluginExtCatalogPlanSource)? onInstall,
  void Function(HutatsuPluginExtCatalogPlanSource, bool)? onToggle,
  Map<String, Set<HutatsuPluginCapability>> permissions =
      const {},
}) {
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: ManagedExtensionsTvScreen(
      sources: sources,
      statuses: statuses,
      gate: gate,
      gateReader: gateReader,
      indexState: indexState,
      onInstallCommunity: onInstall,
      onToggleEnabled: onToggle,
      permissionsBySourceId: permissions,
    ),
  );
}

Future<void> dpad(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('resmi vs komunitas dibedakan jujur di TV',
      (tester) async {
    await tester.pumpWidget(app(sources: [official(), community()]));
    await tester.pumpAndSettle();
    expect(find.text('Situs Resmi Satu'), findsOneWidget);
    expect(find.text('Situs Komunitas Satu'), findsOneWidget);
    expect(find.textContaining('Official · auto-managed'),
        findsOneWidget);
    expect(find.textContaining('Community · unverified'),
        findsOneWidget);
    expect(
      find.textContaining('nothing to enter'),
      findsOneWidget,
    );
    expect(
      find.textContaining('install it yourself only'),
      findsOneWidget,
    );
    // Select membuka detail+izin dulu, bukan langsung
    // pasang (7.2): kedua baris menawarkan detail.
    expect(
      find.textContaining('Press OK for details'),
      findsNWidgets(2),
    );
  });

  testWidgets(
      'D-pad: baris komunitas -> detail izin -> pasang manual',
      (tester) async {
    final installed = <String>[];
    await tester.pumpWidget(app(
      sources: [community()],
      onInstall: (s) => installed.add(s.id),
      permissions: const {
        'komunitas.satu': {HutatsuPluginCapability.catalogProvide},
      },
    ));
    await tester.pumpAndSettle();
    // Autofokus chip All; turun ke baris, Select membuka
    // detail (belum memasang apa pun).
    await dpad(tester, LogicalKeyboardKey.arrowDown);
    await dpad(tester, LogicalKeyboardKey.select);
    expect(installed, isEmpty);
    expect(
      find.textContaining('Community extension — unverified'),
      findsOneWidget,
    );
    expect(find.textContaining('Provide catalog'), findsOneWidget);
    // Turun ke aksi pasang di detail, Select.
    await dpad(tester, LogicalKeyboardKey.arrowDown);
    await dpad(tester, LogicalKeyboardKey.select);
    expect(installed, ['komunitas.satu']);
  });

  testWidgets('resmi belum terpasang: Select tidak memasang apa pun',
      (tester) async {
    var installs = 0;
    var toggles = 0;
    await tester.pumpWidget(app(
      sources: [official()],
      onInstall: (_) => installs++,
      onToggle: (_, _) => toggles++,
    ));
    await tester.pumpAndSettle();
    await dpad(tester, LogicalKeyboardKey.arrowDown);
    await dpad(tester, LogicalKeyboardKey.select);
    // Detail resmi: transparan, tanpa aksi pasang manual.
    expect(
      find.textContaining('Official per-site extension'),
      findsOneWidget,
    );
    expect(find.textContaining('Install it yourself'),
        findsNothing);
    expect(installs, 0);
    expect(toggles, 0);
  });

  testWidgets('terpasang aktif: Select menonaktifkan',
      (tester) async {
    final toggles = <bool>[];
    await tester.pumpWidget(app(
      sources: [official()],
      statuses: const {
        'resmi.satu': ManagedExtensionTvStatus(
          installState:
              ManagedExtensionTvInstallState.installedEnabled,
          health: ManagedExtensionTvHealth.healthy,
          installedVersion: '1.2.3',
        ),
      },
      onToggle: (_, enable) => toggles.add(enable),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Enabled · Healthy · v1.2.3'),
        findsOneWidget);
    await dpad(tester, LogicalKeyboardKey.arrowDown);
    await dpad(tester, LogicalKeyboardKey.select);
    await dpad(tester, LogicalKeyboardKey.arrowDown);
    await dpad(tester, LogicalKeyboardKey.select);
    expect(toggles, [false]);
  });

  testWidgets('filter komunitas menyembunyikan resmi via D-pad',
      (tester) async {
    await tester.pumpWidget(app(sources: [official(), community()]));
    await tester.pumpAndSettle();
    await dpad(tester, LogicalKeyboardKey.arrowRight);
    await dpad(tester, LogicalKeyboardKey.arrowRight);
    await dpad(tester, LogicalKeyboardKey.select);
    expect(find.text('Situs Resmi Satu'), findsNothing);
    expect(find.text('Situs Komunitas Satu'), findsOneWidget);
  });

  testWidgets('gate tertutup: nama sumber tidak tampil',
      (tester) async {
    for (final gate in const [
      ManagedExtensionsTvGate(),
      ManagedExtensionsTvGate(identityLoaded: true, isKids: true),
      ManagedExtensionsTvGate(identityLoaded: true, incognito: true),
    ]) {
      await tester.pumpWidget(
        app(sources: [official(), community()], gate: gate),
      );
      await tester.pumpAndSettle();
      expect(find.text('Situs Resmi Satu'), findsNothing);
      expect(find.text('Situs Komunitas Satu'), findsNothing);
      expect(
        find.textContaining('not available for this profile'),
        findsOneWidget,
      );
    }
  });

  testWidgets('18+ tersembunyi tanpa toggle, tampil dengan toggle',
      (tester) async {
    await tester.pumpWidget(app(
      sources: [community(nsfw: true, label: 'Situs Dewasa')],
    ));
    await tester.pumpAndSettle();
    expect(find.text('Situs Dewasa'), findsNothing);
    await tester.pumpWidget(app(
      sources: [community(nsfw: true, label: 'Situs Dewasa')],
      gate: const ManagedExtensionsTvGate(
        identityLoaded: true,
        adultToggle: true,
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Situs Dewasa'), findsOneWidget);
    expect(find.textContaining('18+'), findsOneWidget);
  });

  testWidgets('balapan gate: Select sesudah profil berubah ditolak',
      (tester) async {
    var installs = 0;
    await tester.pumpWidget(app(
      sources: [community()],
      gateReader: () => const ManagedExtensionsTvGate(
        identityLoaded: true,
        isKids: true,
      ),
      onInstall: (_) => installs++,
    ));
    await tester.pumpAndSettle();
    await dpad(tester, LogicalKeyboardKey.arrowDown);
    await dpad(tester, LogicalKeyboardKey.select);
    expect(installs, 0);
  });

  testWidgets('id ganda dibuang; komunitas mengaku otomatis tanpa aksi',
      (tester) async {
    var installs = 0;
    await tester.pumpWidget(app(
      sources: [
        official(id: 'sama', label: 'Resmi Sama'),
        community(id: 'sama', label: 'Komunitas Sama'),
        community(
          id: 'nakal',
          label: 'Komunitas Nakal',
          autoManaged: true,
        ),
      ],
      onInstall: (_) => installs++,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Resmi Sama'), findsNothing);
    expect(find.text('Komunitas Sama'), findsNothing);
    expect(find.text('Komunitas Nakal'), findsOneWidget);
    expect(find.textContaining('actions disabled'), findsOneWidget);
    await dpad(tester, LogicalKeyboardKey.arrowDown);
    await dpad(tester, LogicalKeyboardKey.select);
    expect(installs, 0);
  });

  testWidgets('offline + index belum terbit dinyatakan jujur',
      (tester) async {
    await tester.pumpWidget(app(
      sources: const [],
      indexState: ManagedExtensionsTvIndexState.offline,
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Offline:'), findsOneWidget);
    expect(find.textContaining('No extension sources'),
        findsOneWidget);
    await tester.pumpWidget(app(sources: const [], indexState: ManagedExtensionsTvIndexState.notPublished));
    await tester.pumpAndSettle();
    expect(find.textContaining('not published yet'), findsOneWidget);
  });

  testWidgets('update komunitas: Select memperbarui, versi tampil',
      (tester) async {
    final installs = <String>[];
    await tester.pumpWidget(app(
      sources: [community()],
      statuses: const {
        'komunitas.satu': ManagedExtensionTvStatus(
          installState:
              ManagedExtensionTvInstallState.updateAvailable,
          health: ManagedExtensionTvHealth.degraded,
          installedVersion: '1.0.0',
          availableVersion: '1.1.0',
        ),
      },
      onInstall: (s) => installs.add(s.id),
      permissions: const {
        'komunitas.satu': {HutatsuPluginCapability.catalogProvide},
      },
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Update available'), findsOneWidget);
    expect(find.textContaining('v1.0.0'), findsOneWidget);
    expect(find.textContaining('v1.1.0'), findsOneWidget);
    await dpad(tester, LogicalKeyboardKey.arrowDown);
    await dpad(tester, LogicalKeyboardKey.select);
    expect(installs, isEmpty);
    await dpad(tester, LogicalKeyboardKey.arrowDown);
    await dpad(tester, LogicalKeyboardKey.select);
    expect(installs, ['komunitas.satu']);
  });
}
