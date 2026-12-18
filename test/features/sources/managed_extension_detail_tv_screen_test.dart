import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/managed_extension_detail_tv_screen.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

HutatsuPluginExtCatalogPlanSource source({
  bool official = false,
  bool nsfw = false,
  bool inconsistent = false,
}) {
  return HutatsuPluginExtCatalogPlanSource(
    id: official ? 'resmi.satu' : 'komunitas.satu',
    siteId: 'situs.satu',
    label: official ? 'Situs Resmi Satu' : 'Situs Komunitas Satu',
    indexUrl: official
        ? 'https://example.com/index.json'
        : 'https://example.org/index.json',
    categories: const {HutatsuPluginExtCatalogCategory.anime},
    languages: const ['id', 'en'],
    trustLabel: official
        ? HutatsuPluginExtCatalogTrustLabel.officialManaged
        : HutatsuPluginExtCatalogTrustLabel.unverifiedCommunity,
    nsfw: nsfw,
    autoManaged: official || inconsistent,
    autoUpdate: official,
    manualInstallOnly: !official && !inconsistent,
    refreshIntervalHours: official ? 24 : null,
  );
}

const openGate = ManagedExtensionsTvGate(identityLoaded: true);

Widget app({
  required HutatsuPluginExtCatalogPlanSource src,
  ManagedExtensionTvStatus status = const ManagedExtensionTvStatus(),
  ManagedExtensionsTvGate gate = openGate,
  ManagedExtensionsTvGate Function()? gateReader,
  Set<HutatsuPluginCapability>? permissions,
  void Function(HutatsuPluginExtCatalogPlanSource)? onInstall,
  void Function(HutatsuPluginExtCatalogPlanSource, bool)? onToggle,
}) {
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: ManagedExtensionDetailTvScreen(
      source: src,
      status: status,
      gate: gate,
      gateReader: gateReader,
      permissions: permissions,
      onInstallCommunity: onInstall,
      onToggleEnabled: onToggle,
    ),
  );
}

Future<void> dpad(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('detail transparan: id, host, URL index persis',
      (tester) async {
    await tester.pumpWidget(app(
      src: source(),
      permissions: const {HutatsuPluginCapability.catalogProvide},
    ));
    await tester.pumpAndSettle();
    expect(find.text('Situs Komunitas Satu'), findsOneWidget);
    expect(find.text('komunitas.satu'), findsOneWidget);
    expect(find.text('situs.satu'), findsOneWidget);
    expect(find.text('example.org'), findsOneWidget);
    expect(
      find.text('https://example.org/index.json'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Community extension — unverified'),
      findsOneWidget,
    );
  });

  testWidgets('izin sensitif: peringatan + tanda + urut pertama',
      (tester) async {
    await tester.pumpWidget(app(
      src: source(),
      permissions: const {
        HutatsuPluginCapability.catalogProvide,
        HutatsuPluginCapability.networkFetch,
        HutatsuPluginCapability.syncRead,
      },
    ));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('requests sensitive permissions'),
      findsOneWidget,
    );
    expect(find.text('Sensitive'), findsNWidgets(2));
    final catalogY =
        tester.getTopLeft(find.text('Provide catalog')).dy;
    final networkY =
        tester.getTopLeft(find.text('Network access')).dy;
    final syncY =
        tester.getTopLeft(find.text('Read your sync data')).dy;
    expect(networkY, lessThan(catalogY));
    expect(syncY, lessThan(catalogY));
  });

  testWidgets('izin tak diketahui: jujur + pasang diblokir',
      (tester) async {
    var installs = 0;
    await tester.pumpWidget(app(
      src: source(),
      onInstall: (_) => installs++,
    ));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Permissions unknown'),
      findsOneWidget,
    );
    expect(find.textContaining('Install it yourself'),
        findsNothing);
    await dpad(tester, LogicalKeyboardKey.arrowDown);
    await dpad(tester, LogicalKeyboardKey.select);
    expect(installs, 0);
  });

  testWidgets('izin kosong terdeklarasi: pasang boleh eksplisit',
      (tester) async {
    final installed = <String>[];
    await tester.pumpWidget(app(
      src: source(),
      permissions: const {},
      onInstall: (s) => installed.add(s.id),
    ));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('No permissions declared'),
      findsOneWidget,
    );
    await dpad(tester, LogicalKeyboardKey.arrowDown);
    await dpad(tester, LogicalKeyboardKey.select);
    expect(installed, ['komunitas.satu']);
  });

  testWidgets('resmi: tanpa pasang manual walau izin diketahui',
      (tester) async {
    var installs = 0;
    await tester.pumpWidget(app(
      src: source(official: true),
      permissions: const {HutatsuPluginCapability.catalogProvide},
      onInstall: (_) => installs++,
    ));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Official per-site extension'),
      findsOneWidget,
    );
    expect(find.text('24'), findsOneWidget);
    expect(find.textContaining('Install it yourself'),
        findsNothing);
    await dpad(tester, LogicalKeyboardKey.arrowDown);
    await dpad(tester, LogicalKeyboardKey.select);
    expect(installs, 0);
  });

  testWidgets('gate tertutup: nama dan URL tidak bocor',
      (tester) async {
    for (final gate in const [
      ManagedExtensionsTvGate(),
      ManagedExtensionsTvGate(identityLoaded: true, isKids: true),
      ManagedExtensionsTvGate(identityLoaded: true, incognito: true),
    ]) {
      await tester.pumpWidget(app(
        src: source(),
        gate: gate,
        permissions: const {HutatsuPluginCapability.networkFetch},
      ));
      await tester.pumpAndSettle();
      expect(find.text('Situs Komunitas Satu'), findsNothing);
      expect(find.text('example.org'), findsNothing);
      expect(find.textContaining('Network access'), findsNothing);
      expect(
        find.textContaining('not available for this profile'),
        findsOneWidget,
      );
    }
  });

  testWidgets('18+ tanpa toggle tertutup, dengan toggle terbuka',
      (tester) async {
    await tester.pumpWidget(app(
      src: source(nsfw: true),
      permissions: const {},
    ));
    await tester.pumpAndSettle();
    expect(find.text('Situs Komunitas Satu'), findsNothing);
    await tester.pumpWidget(app(
      src: source(nsfw: true),
      gate: const ManagedExtensionsTvGate(
        identityLoaded: true,
        adultToggle: true,
      ),
      permissions: const {},
    ));
    await tester.pumpAndSettle();
    expect(find.text('Situs Komunitas Satu'), findsOneWidget);
  });

  testWidgets('balapan gate saat aksi: pasang ditolak',
      (tester) async {
    var live = openGate;
    var installs = 0;
    await tester.pumpWidget(app(
      src: source(),
      gateReader: () => live,
      permissions: const {},
      onInstall: (_) => installs++,
    ));
    await tester.pumpAndSettle();
    // Profil berubah sesudah build, sebelum aksi.
    live = const ManagedExtensionsTvGate(
      identityLoaded: true,
      isKids: true,
    );
    await tester.tap(find.textContaining('Install it yourself'));
    await tester.pumpAndSettle();
    expect(installs, 0);
  });

  testWidgets(
      'izin tak diketahui: enable diblokir, disable boleh',
      (tester) async {
    final toggles = <bool>[];
    await tester.pumpWidget(app(
      src: source(),
      status: const ManagedExtensionTvStatus(
        installState:
            ManagedExtensionTvInstallState.installedDisabled,
      ),
      onToggle: (_, enable) => toggles.add(enable),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Enable'), findsNothing);
    await tester.pumpWidget(app(
      src: source(),
      status: const ManagedExtensionTvStatus(
        installState:
            ManagedExtensionTvInstallState.installedEnabled,
      ),
      onToggle: (_, enable) => toggles.add(enable),
    ));
    await tester.pumpAndSettle();
    await dpad(tester, LogicalKeyboardKey.arrowDown);
    await dpad(tester, LogicalKeyboardKey.select);
    expect(toggles, [false]);
  });

  testWidgets('tidak konsisten: detail tampil tanpa aksi',
      (tester) async {
    var installs = 0;
    await tester.pumpWidget(app(
      src: source(inconsistent: true),
      permissions: const {},
      onInstall: (_) => installs++,
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('actions disabled'), findsOneWidget);
    expect(find.textContaining('Install it yourself'),
        findsNothing);
    await dpad(tester, LogicalKeyboardKey.arrowDown);
    await dpad(tester, LogicalKeyboardKey.select);
    expect(installs, 0);
  });
}
