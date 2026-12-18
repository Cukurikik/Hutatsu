import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/'
    'declarative_extension_catalog_screen.dart';

void main() {
  testWidgets(
    'layar katalog deklaratif: item + label komunitas',
    (tester) async {
      final fixtureHash =
          hutatsuPluginSha256Hex(utf8.encode('artefak-ui'));
      final entryPin =
          hutatsuPluginSha256Hex(utf8.encode('entry-ui'));
      final plugin = HutatsuPluginManifest(
        schemaVersion: 1,
        id: 'contoh.ui',
        name: 'Contoh UI',
        version: '1.0.0',
        kind: HutatsuPluginKind.extension,
        capabilities: const [
          HutatsuPluginCapability.catalogProvide,
          HutatsuPluginCapability.searchProvide,
          HutatsuPluginCapability.networkFetch,
        ],
        entryUrl: 'https://plugins.example.com/entry.json',
        artifactUrl: 'https://cdn.example.com/plugin.zip',
        sha256: fixtureHash,
        entrySha256: entryPin,
        nsfw: false,
        minAppVersion: '2.3.0',
      );
      final host = hutatsuProductionExecutorHost(
        contextProvider: () => HutatsuPluginGateContext(
          identityLoaded: true,
          isKids: false,
          isIncognito: false,
          adultToggle18: false,
          currentAppVersion: '2.3.7',
          approvedCapabilities: const {
            HutatsuPluginCapability.networkFetch,
      HutatsuPluginCapability.catalogProvide,
      HutatsuPluginCapability.searchProvide,
      HutatsuPluginCapability.metadataProvide,
      HutatsuPluginCapability.chapterProvide,
      HutatsuPluginCapability.pageProvide,
      HutatsuPluginCapability.subtitleProvide,
          },
        ),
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
                '"title":"Judul Layar","number":3}],'
                '"hasNext":false}',
              ),
            ]),
          );
        },
      );
      final caller = HutatsuDeclarativeUiCaller(
        host: host,
        record: HutatsuDeclarativeUiRecord(
          manifest: plugin,
          declaredEntryHooks: plugin.capabilities.toSet(),
          entrySha256Pin: entryPin,
          entrySha256Actual: entryPin,
          enabledForProfile: true,
          provenance: HutatsuExtensionProvenance
              .communityUnverified,
          endpointTemplates: const {
            HutatsuPluginCapability.catalogProvide:
                'https://plugins.example.com/catalog'
                    '?page={page}',
            HutatsuPluginCapability.searchProvide:
                'https://plugins.example.com/search'
                    '?q={query}&page={page}',
          },
          consentBinding:
              HutatsuPluginConsentBinding.fromManifest(
            plugin,
          ),
          communityExplicitlySelected: true,
          quarantineUntilWallClockMs: 0,
        ),
        wallClockMs: () => 1000,
      );
      HutatsuDeclarativeCatalogItem? tapped;
      await tester.pumpWidget(
        MaterialApp(
          home: DeclarativeExtensionCatalogScreen(
            caller: caller,
            title: 'Contoh UI',
            onItemTap: (item) => tapped = item,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Judul Layar'), findsOneWidget);
      expect(find.text('Belum terverifikasi'), findsOneWidget);
      await tester.tap(find.text('Judul Layar'));
      expect(tapped?.id, 'a1');
      caller.dispose();
      host.dispose();
    },
  );
}
