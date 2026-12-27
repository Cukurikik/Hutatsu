import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/provider/cloudflare_ext_index.dart';
import 'package:hutatsu/core/provider/cloudflare_ext_index_signature.dart';
import 'package:hutatsu/features/sources/cloudflare_ext_catalog_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

CloudflareExtPackage _pkg({
  required String key,
  required String? source,
  required String batch,
  required String ext,
  String? origin,
}) {
  return CloudflareExtPackage(
    key: key,
    url: Uri.parse('https://hutatsu-ext.njirlah.workers.dev/$key'),
    sha256: 'a' * 64,
    bytes: 2048,
    source: source,
    origin: Uri.parse(origin ?? 'https://example.com/$key'),
    batch: batch,
    ext: ext,
  );
}

CloudflareExtVerifiedCatalog _catalog({bool verified = true}) {
  final index = CloudflareExtIndex(
    schemaVersion: 1,
    generatedAt: DateTime.parse('2026-12-23T15:31:00+09:00'),
    count: 4,
    uniqueHashes: 1,
    signatureVerified: verified,
    packages: [
      _pkg(
        key: 'packages/batch2/00921fb8-readfrom.js',
        source: 'lnreader',
        batch: 'batch2',
        ext: 'js',
        origin:
            'https://raw.githubusercontent.com/lnreader/'
            'lnreader-plugins/plugins/v3.0.0/.js/src/plugins/english/'
            'readfrom.js',
      ),
      _pkg(
        key:
            'packages/batch1-extra/cdn.jsdelivr.net/'
            '00e6ad63-aniyomi-es.azanimex-v16.6.apk',
        source:
            'https://cdn.jsdelivr.net/gh/yuzono/anime-repo@repo/index.min.json',
        batch: 'batch1',
        ext: 'apk',
        origin:
            'https://cdn.jsdelivr.net/gh/yuzono/anime-repo@repo/apk/'
            'aniyomi-es.azanimex-v16.6.apk',
      ),
      _pkg(
        key: 'packages/batch5/0b659a82-Chikianimation-v18.cs3',
        source:
            'https://raw.githubusercontent.com/RVRBEAST76/allforu-repo/'
            'builds/plugins.json',
        batch: 'batch5',
        ext: 'cs3',
        origin:
            'https://raw.githubusercontent.com/RVRBEAST76/'
            'allforu-repo/builds/Chikianimation-v18.cs3',
      ),
      _pkg(
        key: 'packages/aidoku/en.aquamanga-v2.aix',
        source: 'aidoku',
        batch: 'batch1',
        ext: 'aix',
      ),
    ],
  );
  return CloudflareExtVerifiedCatalog(
    index: index,
    builtinKeys: const {
      'packages/batch1-extra/cdn.jsdelivr.net/'
          '00e6ad63-aniyomi-es.azanimex-v16.6.apk',
    },
    builtinDropped: 0,
  );
}

Widget _app(
  Future<CloudflareExtVerifiedCatalog> Function() loader, {
  CloudflareExtInstaller? installer,
}) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: CloudflareExtCatalogScreen(loader: loader, installer: installer),
  );
}

void main() {
  testWidgets('metadata bersih: hash/URL mentah tidak tampil, builtin dulu', (
    tester,
  ) async {
    await tester.pumpWidget(_app(() async => _catalog()));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Tanda tangan Ed25519 terverifikasi'),
      findsOneWidget,
    );
    expect(find.text('Azanimex'), findsOneWidget);
    expect(find.text('Bawaan'), findsOneWidget);
    expect(
      find.textContaining('Anime · Aniyomi · Spanyol · yuzono/anime-repo'),
      findsOneWidget,
    );
    // Nama hash + URL jsdelivr/raw mentah tidak ada di permukaan.
    expect(find.textContaining('00e6ad63'), findsNothing);
    expect(find.textContaining('jsdelivr'), findsNothing);
    expect(find.textContaining('raw.githubusercontent'), findsNothing);
    expect(find.textContaining('.apk'), findsNothing);
    // Builtin diprioritaskan di atas paket non-builtin.
    final builtinY = tester.getTopLeft(find.text('Azanimex')).dy;
    final otherY = tester.getTopLeft(find.text('Readfrom')).dy;
    expect(builtinY, lessThan(otherY));
    // Tanpa installer suntikan tidak ada tombol Pasang karangan.
    expect(find.widgetWithText(TextButton, 'Pasang'), findsNothing);
    expect(find.widgetWithText(TextButton, 'Info'), findsWidgets);
  });

  testWidgets('gagal verifikasi = error jujur, bukan kosong', (tester) async {
    await tester.pumpWidget(
      _app(
        () async => throw const CloudflareExtSignatureException(
          CloudflareExtSignatureReject.badSignature,
          'tanda tangan tidak sah',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('verifikasi tanda tangan gagal'),
      findsOneWidget,
    );
    expect(find.textContaining('Tidak ada paket'), findsNothing);
    expect(find.widgetWithText(TextButton, 'Coba lagi'), findsOneWidget);
  });

  testWidgets('search nama bersih + chip format/batch/sumber menyaring', (
    tester,
  ) async {
    await tester.pumpWidget(_app(() async => _catalog()));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('cf-catalog-search')),
      'spanyol',
    );
    await tester.pumpAndSettle();
    expect(find.text('Azanimex'), findsOneWidget);
    expect(find.text('Readfrom'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('cf-reset-filter')));
    await tester.pumpAndSettle();
    expect(find.text('Readfrom'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('cf-ext-js')));
    await tester.pumpAndSettle();
    expect(find.text('Readfrom'), findsOneWidget);
    expect(find.text('Azanimex'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('cf-ext-semua')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cf-batch-batch5')));
    await tester.pumpAndSettle();
    expect(find.text('Chikianimation'), findsOneWidget);
    expect(find.text('Readfrom'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('cf-batch-semua')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cf-source-aidoku')));
    await tester.pumpAndSettle();
    expect(find.text('Aquamanga'), findsOneWidget);
    expect(find.text('Readfrom'), findsNothing);
  });

  testWidgets('0 hasil: empty state + reset filter mengembalikan katalog', (
    tester,
  ) async {
    await tester.pumpWidget(_app(() async => _catalog()));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('cf-catalog-search')),
      'tidak-ada-paket-ini',
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Tidak ada paket cocok'), findsOneWidget);
    expect(find.byKey(const ValueKey('cf-empty-reset-filter')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('cf-empty-reset-filter')));
    await tester.pumpAndSettle();
    expect(find.text('Azanimex'), findsOneWidget);
    expect(find.textContaining('Tidak ada paket cocok'), findsNothing);
  });

  testWidgets('chip Wrap tidak kepotong di lebar sempit', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(() async => _catalog()));
    await tester.pumpAndSettle();
    // Overflow layout melempar exception di widget test.
    expect(tester.takeException(), isNull);
    expect(find.byType(Wrap), findsWidgets);
  });

  testWidgets('Pasang cs3: peringatan komunitas lalu installer existing', (
    tester,
  ) async {
    final installed = <String>[];
    await tester.pumpWidget(
      _app(
        () async => _catalog(),
        installer: (pkg, confirm) async => installed.add(pkg.key),
      ),
    );
    await tester.pumpAndSettle();

    // Hanya cs3 yang punya tombol Pasang; APK/JS/AIX tombol Info.
    expect(find.widgetWithText(TextButton, 'Pasang'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Pasang'));
    await tester.pumpAndSettle();
    // Peringatan wajib tampil dulu, belum ada yang dipasang.
    expect(installed, isEmpty);
    expect(find.textContaining('Chikianimation'), findsWidgets);

    // Continue = tombol konfirmasi dialog peringatan (locale en).
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(installed, hasLength(1));
    expect(find.text('Terpasang'), findsOneWidget);
  });

  testWidgets('Info paket APK jujur: belum bisa dipasang dari katalog', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(() async => _catalog(), installer: (pkg, confirm) async {}),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(
        const ValueKey(
          'cf-info-packages/batch1-extra/cdn.jsdelivr.net/'
          '00e6ad63-aniyomi-es.azanimex-v16.6.apk',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('belum bisa dipasang langsung dari katalog'),
      findsOneWidget,
    );
    expect(find.textContaining('jsdelivr'), findsNothing);
  });
}
