import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_artifact.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_gate.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_index.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_index_fetch.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_manifest.dart';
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
    capabilities: const [HutatsuPluginCapability.catalogProvide],
    entryUrl: 'https://example.com/$id/entry.json',
    artifactUrl: 'https://example.com/$id/artifact.zip',
    sha256: hutatsuPluginSha256Hex(utf8.encode('$id-artefak')),
    entrySha256: hutatsuPluginSha256Hex(utf8.encode('$id-entry')),
    nsfw: nsfw,
    minAppVersion: '2.0.0',
    author: 'Hutatsu',
  );
}

HutatsuPluginIndexFetchResult _ok({
  HutatsuPluginIndexSource source = HutatsuPluginIndexSource.cache,
  DateTime? retryAt,
}) {
  return HutatsuPluginIndexFetchResult(
    status: HutatsuPluginIndexFetchStatus.ok,
    source: source,
    retryAt: retryAt,
    index: HutatsuPluginIndex(
      generatedAt: DateTime.utc(2026, 12, 19),
      plugins: [
        _plugin(id: 'resmi.satu', name: 'Resmi Satu'),
        _plugin(id: 'resmi.dewasa', name: 'Resmi Dewasa', nsfw: true),
      ],
    ),
  );
}

HutatsuPluginGateContext _context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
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
  required HutatsuPluginIndexHubLoader loader,
  required HutatsuPluginGateContext Function() contextProvider,
  DateTime Function()? now,
}) {
  return MaterialApp(
    home: HutatsuPluginIndexHubScreen(
      loader: loader,
      contextProvider: contextProvider,
      now: now,
    ),
  );
}

void main() {
  testWidgets(
    'cache tampil jujur: label resmi otomatis, tanpa tombol '
    'pasang, nsfw tersembunyi tanpa toggle 18+',
    (tester) async {
      await tester.pumpWidget(
        _app(loader: () async => _ok(), contextProvider: _context),
      );
      await tester.pumpAndSettle();
      expect(find.text('Katalog Ekstensi Terkelola'), findsOneWidget);
      expect(
        find.textContaining('Cache terakhir bagus (offline)'),
        findsOneWidget,
      );
      expect(find.text('Resmi Satu'), findsOneWidget);
      expect(find.text('Resmi Dewasa'), findsNothing);
      expect(
        find.text('Resmi · dikelola otomatis'),
        findsOneWidget,
      );
      expect(find.text('Pasang'), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
    },
  );

  testWidgets('toggle 18+ menampilkan entri nsfw berlabel 18+', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        loader: () async => _ok(
          source: HutatsuPluginIndexSource.primary,
        ),
        contextProvider: () => _context(adultToggle18: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Index resmi terbaru'), findsOneWidget);
    expect(find.text('Resmi Dewasa'), findsOneWidget);
    expect(find.textContaining('18+'), findsWidgets);
  });

  testWidgets(
    'gate Kids/incognito/belum termuat: nama tidak dirender',
    (tester) async {
      for (final blocked in [
        _context(isKids: true),
        _context(isIncognito: true),
        _context(identityLoaded: false),
      ]) {
        await tester.pumpWidget(
          _app(loader: () async => _ok(), contextProvider: () => blocked),
        );
        await tester.pumpAndSettle();
        expect(find.text('Resmi Satu'), findsNothing);
        expect(find.text('Resmi Dewasa'), findsNothing);
        expect(
          find.textContaining('tidak tersedia untuk profil'),
          findsOneWidget,
        );
      }
    },
  );

  testWidgets(
    'flip konteks sesudah load langsung menyembunyikan nama '
    'tanpa fetch baru',
    (tester) async {
      var loads = 0;
      var incognito = false;
      await tester.pumpWidget(
        _app(
          loader: () async {
            loads++;
            return _ok();
          },
          contextProvider: () => _context(isIncognito: incognito),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Resmi Satu'), findsOneWidget);
      incognito = true;
      // Picu rebuild lewat tombol muat ulang tidak dipakai;
      // rebuild paksa dengan pumpWidget pohon yang sama.
      await tester.pumpWidget(
        _app(
          loader: () async {
            loads++;
            return _ok();
          },
          contextProvider: () => _context(isIncognito: incognito),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Resmi Satu'), findsNothing);
      expect(loads, 1);
    },
  );

  testWidgets(
    '429 jujur: pesan + retryAt, tombol muat ulang nonaktif '
    'sebelum retryAt',
    (tester) async {
      final retryAt = DateTime.utc(2026, 12, 19, 12);
      await tester.pumpWidget(
        _app(
          loader: () async => HutatsuPluginIndexFetchResult(
            status: HutatsuPluginIndexFetchStatus.rateLimited,
            retryAt: retryAt,
          ),
          contextProvider: _context,
          now: () => DateTime.utc(2026, 12, 19, 11),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('membatasi permintaan'),
        findsOneWidget,
      );
      expect(find.textContaining('Coba lagi sesudah'), findsOneWidget);
      final button = tester.widget<IconButton>(
        find.byType(IconButton),
      );
      expect(button.onPressed, isNull);
    },
  );

  testWidgets(
    'cache disajikan saat jaringan gagal: retryAt jujur tetap '
    'tampil bersama daftar',
    (tester) async {
      await tester.pumpWidget(
        _app(
          loader: () async =>
              _ok(retryAt: DateTime.utc(2026, 12, 19, 12)),
          contextProvider: _context,
          now: () => DateTime.utc(2026, 12, 19, 11),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Resmi Satu'), findsOneWidget);
      expect(
        find.textContaining('sumber lokal'),
        findsOneWidget,
      );
    },
  );

  testWidgets('muat ulang memanggil loader lagi', (tester) async {
    var loads = 0;
    await tester.pumpWidget(
      _app(
        loader: () async {
          loads++;
          return _ok();
        },
        contextProvider: _context,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.refresh_rounded));
    await tester.pumpAndSettle();
    expect(loads, 2);
  });

  testWidgets('tanpa loader: jujur belum tersedia, nol daftar', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HutatsuPluginIndexHubScreen(contextProvider: _context),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('belum tersedia'),
      findsWidgets,
    );
    expect(find.text('Resmi Satu'), findsNothing);
  });

  testWidgets('loader melempar: gagal jujur, nol daftar karangan', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        loader: () async => throw StateError('fixture'),
        contextProvider: _context,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('tidak dapat dihubungi'),
      findsOneWidget,
    );
    expect(find.text('Resmi Satu'), findsNothing);
  });
  testWidgets(
    'gate terblokir: loader tidak dipanggil sama sekali',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        _app(
          loader: () async {
            calls++;
            return _ok();
          },
          contextProvider: () => _context(isKids: true),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(find.text('Resmi Satu'), findsNothing);
    },
  );
}
