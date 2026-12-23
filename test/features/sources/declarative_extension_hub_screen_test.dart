import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/'
    'declarative_extension_hub_screen.dart';

HutatsuDeclarativeUiRecord _record({
  bool community = false,
}) {
  final manifest = HutatsuPluginManifest(
    schemaVersion: 1,
    id: community ? 'contoh.komunitas' : 'contoh.resmi',
    name: community ? 'Komunitas Contoh' : 'Resmi Contoh',
    version: '1.0.0',
    kind: HutatsuPluginKind.extension,
    capabilities: const [
      HutatsuPluginCapability.catalogProvide,
      HutatsuPluginCapability.networkFetch,
    ],
    entryUrl: 'https://plugins.example.com/entry.json',
    artifactUrl: 'https://cdn.example.com/plugin.zip',
    sha256: hutatsuPluginSha256Hex(
      utf8.encode('artefak-hub'),
    ),
    entrySha256: hutatsuPluginSha256Hex(
      utf8.encode('entry-hub'),
    ),
    nsfw: false,
    minAppVersion: '2.3.0',
  );
  final pin =
      hutatsuPluginSha256Hex(utf8.encode('entry-hub'));
  return HutatsuDeclarativeUiRecord(
    manifest: manifest,
    declaredEntryHooks: manifest.capabilities.toSet(),
    entrySha256Pin: pin,
    entrySha256Actual: pin,
    enabledForProfile: true,
    provenance: community
        ? HutatsuExtensionProvenance.communityUnverified
        : HutatsuExtensionProvenance.official,
    endpointTemplates: const {
      HutatsuPluginCapability.catalogProvide:
          'https://plugins.example.com/catalog?page={page}',
    },
    consentBinding:
        HutatsuPluginConsentBinding.fromManifest(manifest),
    communityExplicitlySelected: community,
    quarantineUntilWallClockMs: community ? 0 : null,
  );
}

HutatsuDeclarativeHubRoute _route({
  required List<HutatsuDeclarativeUiRecord> records,
  bool incognito = false,
  void Function()? onLoader,
}) {
  return HutatsuDeclarativeHubRoute(
    recordsLoader: () async {
      onLoader?.call();
      return records;
    },
    contextProvider: () => HutatsuPluginGateContext(
      identityLoaded: true,
      isKids: false,
      isIncognito: incognito,
      adultToggle18: false,
      currentAppVersion: '2.3.7',
    ),
    hostFactory: (contextProvider) =>
        hutatsuProductionExecutorHost(
      contextProvider: contextProvider,
      nowMs: () => 5000,
      transport: (url,
          {required timeout,
          required maxResponseBytes,
          required abortSignal}) async {
        return HutatsuExecutorHostFetchResponse(
          statusCode: 200,
          body: Stream.fromIterable([
            utf8.encode(
              '{"items":[{"id":"a1",'
              '"title":"Judul Dari Hub"}],'
              '"hasNext":false}',
            ),
          ]),
        );
      },
    ),
    wallClockMs: () => 1000,
  );
}

Widget _app(HutatsuDeclarativeHubRoute route) {
  return MaterialApp(
    home: DeclarativeExtensionHubScreen(route: route),
  );
}

void main() {
  testWidgets(
    'hub: entri resmi + komunitas berlabel, ketuk '
    'membuka katalog deklaratif',
    (tester) async {
      await tester.pumpWidget(
        _app(
          _route(
            records: [
              _record(),
              _record(community: true),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Resmi Contoh'), findsOneWidget);
      expect(
        find.textContaining('Resmi · dikelola otomatis'),
        findsOneWidget,
      );
      expect(find.text('Komunitas Contoh'), findsOneWidget);
      expect(
        find.text('Belum terverifikasi'),
        findsWidgets,
      );
      await tester.tap(find.text('Resmi Contoh'));
      await tester.pumpAndSettle();
      expect(find.text('Judul Dari Hub'), findsOneWidget);
    },
  );

  testWidgets(
    'hub incognito: loader nol dipanggil, nol nama tampil',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        _app(
          _route(
            records: [_record()],
            incognito: true,
            onLoader: () => calls++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(find.text('Resmi Contoh'), findsNothing);
      expect(
        find.textContaining('tidak tersedia untuk profil'),
        findsOneWidget,
      );
    },
  );

  testWidgets('hub kosong jujur tanpa entri karangan',
      (tester) async {
    await tester.pumpWidget(
      _app(_route(records: const [])),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'Belum ada ekstensi deklaratif terpasang',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('tidak dipasang otomatis'),
      findsOneWidget,
    );
  });
}
