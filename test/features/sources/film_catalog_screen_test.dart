import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/film_catalog_screen.dart';

void main() {
  testWidgets('katalog film bawaan tampil + screenshot', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/tmp',
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async => HutatsuExtHttpResponse(
        statusCode: 200,
        body: '<html><body>'
            '<article><a href="https://lk21layarkaca21film.com/trending/film-a-2026/" '
            'title="Permalink to: Film A (2026)"><img src="/a.jpg" alt="Film A"></a></article>'
            '<article><a href="https://lk21layarkaca21film.com/trending/film-b-2026/" '
            'title="Film B (2026)"><img src="/b.jpg" alt="Film B"></a></article>'
            '</body></html>',
        finalUrl: Uri.parse('https://lk21layarkaca21film.com/'),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: FilmCatalogScreen(
          entry: hutatsuExtClusterCCatalog.first,
          client: client,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Film A (2026)'), findsOneWidget);
    expect(find.text('Film B (2026)'), findsOneWidget);
    await expectLater(
      find.byType(FilmCatalogScreen),
      matchesGoldenFile('goldens/film_catalog_p0_rb2.png'),
    );
  });
}
