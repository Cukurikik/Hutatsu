import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/provider/cloudflare_ext_index.dart';
import 'package:hutatsu/core/provider/cloudflare_ext_index_signature.dart';
import 'package:hutatsu/features/sources/cloudflare_ext_catalog_screen.dart';

CloudflareExtPackage _pkg({
  required String key,
  required String source,
  required String batch,
  required String ext,
}) {
  return CloudflareExtPackage(
    key: key,
    url: Uri.parse('https://hutatsu-ext.njirlah.workers.dev/$key'),
    sha256: 'a' * 64,
    bytes: 2048,
    source: source,
    origin: Uri.parse('https://example.com/$key'),
    batch: batch,
    ext: ext,
  );
}

CloudflareExtVerifiedCatalog _catalog({bool verified = true}) {
  final index = CloudflareExtIndex(
    schemaVersion: 1,
    generatedAt: DateTime.parse('2026-12-23T15:31:00+09:00'),
    count: 3,
    uniqueHashes: 1,
    signatureVerified: verified,
    packages: [
      _pkg(
        key: 'packages/ln/buku.js',
        source: 'lnreader',
        batch: 'batch2',
        ext: 'js',
      ),
      _pkg(
        key: 'packages/aidoku/kuramanime.apk',
        source: 'aidoku',
        batch: 'batch1',
        ext: 'apk',
      ),
      _pkg(
        key: 'packages/aidoku/nimegami.apk',
        source: 'aidoku',
        batch: 'batch1',
        ext: 'apk',
      ),
    ],
  );
  return CloudflareExtVerifiedCatalog(
    index: index,
    builtinKeys: const {'packages/aidoku/kuramanime.apk'},
    builtinDropped: 0,
  );
}

Widget _app(Future<CloudflareExtVerifiedCatalog> Function() loader) {
  return MaterialApp(home: CloudflareExtCatalogScreen(loader: loader));
}

void main() {
  testWidgets('katalog terverifikasi tampil, builtin badge + prioritas',
      (tester) async {
    await tester.pumpWidget(_app(() async => _catalog()));
    await tester.pumpAndSettle();

    expect(find.textContaining('Tanda tangan Ed25519 terverifikasi'),
        findsOneWidget);
    expect(find.text('kuramanime.apk'), findsOneWidget);
    expect(find.text('Bawaan'), findsOneWidget);
    // Builtin diprioritaskan di atas paket non-builtin.
    final builtinY = tester.getTopLeft(find.text('kuramanime.apk')).dy;
    final otherY = tester.getTopLeft(find.text('buku.js')).dy;
    expect(builtinY, lessThan(otherY));
    // Install belum tersedia: tombol disabled jujur, bukan karangan.
    final install = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Pasang').first,
    );
    expect(install.onPressed, isNull);
  });

  testWidgets('gagal verifikasi = error jujur, bukan kosong', (tester) async {
    await tester.pumpWidget(_app(
      () async => throw const CloudflareExtSignatureException(
        CloudflareExtSignatureReject.badSignature,
        'tanda tangan tidak sah',
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('verifikasi tanda tangan gagal'),
        findsOneWidget);
    expect(find.textContaining('Tidak ada paket'), findsNothing);
    expect(find.widgetWithText(TextButton, 'Coba lagi'), findsOneWidget);
  });

  testWidgets('search + filter ext menyaring katalog', (tester) async {
    await tester.pumpWidget(_app(() async => _catalog()));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('cf-catalog-search')),
      'nimegami',
    );
    await tester.pumpAndSettle();
    expect(find.text('nimegami.apk'), findsOneWidget);
    expect(find.text('kuramanime.apk'), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('cf-catalog-search')),
      '',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cf-ext-js')));
    await tester.pumpAndSettle();
    expect(find.text('buku.js'), findsOneWidget);
    expect(find.text('kuramanime.apk'), findsNothing);
  });

  testWidgets('filter batch + source menyaring katalog', (tester) async {
    await tester.pumpWidget(_app(() async => _catalog()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('cf-batch-batch2')));
    await tester.pumpAndSettle();
    expect(find.text('buku.js'), findsOneWidget);
    expect(find.text('nimegami.apk'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('cf-batch-semua')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cf-source-aidoku')));
    await tester.pumpAndSettle();
    expect(find.text('kuramanime.apk'), findsOneWidget);
    expect(find.text('buku.js'), findsNothing);
  });

  testWidgets('hasil saringan kosong dinyatakan jujur', (tester) async {
    await tester.pumpWidget(_app(() async => _catalog()));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('cf-catalog-search')),
      'tidak-ada-paket-ini',
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Tidak ada paket cocok'), findsOneWidget);
  });
}
