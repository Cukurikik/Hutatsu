import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/novel_catalog_screen.dart';

/// Gelombang B #7-sisa RB2 siklus38: baris katalog novel tanpa
/// cover (coverUrl null) render placeholder ikon jujur, bukan
/// ruang kosong dan bukan fetch URL kosong.
void main() {
  testWidgets('katalog cover null placeholder ikon, cover ada tetap gambar',
      (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/tmp',
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final client = HutatsuNovelClient(
      fetch: (url, {formBody, referer}) async {
        final body = url.path == '/'
            ? '<html><body>'
                '<a href="https://novelbin.com/b/buku-a" title="Buku A">'
                '<img src="https://images.novelbin.com/novel_150_223/buku-a.jpg" alt="Buku A"></a>'
                '<a href="https://novelbin.com/b/buku-b" title="Buku B"></a>'
                '</body></html>'
            : '';
        return HutatsuExtHttpResponse(
          statusCode: body.isEmpty ? 404 : 200,
          body: body,
          finalUrl: url,
        );
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: NovelCatalogScreen(site: hutatsuNovelSites.single, client: client),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Buku A'), findsOneWidget);
    expect(find.text('Buku B'), findsOneWidget);
    // Hanya Buku A yang fetch gambar; Buku B cover null = ikon.
    expect(find.byType(CachedNetworkImage), findsOneWidget);
    expect(
      find.byIcon(Icons.menu_book_outlined),
      findsOneWidget,
      reason: 'cover katalog null placeholder ikon jujur',
    );
  });
}
