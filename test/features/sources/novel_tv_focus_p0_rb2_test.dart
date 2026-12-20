import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';
import 'package:hutatsu/features/sources/novel_catalog_screen.dart';

/// P0 RB2 isi ulang 4: katalog novel bawaan di TV harus bisa
/// dinavigasi D-pad — item pertama autofocus, panah pindah fokus,
/// OK membuka detail, chapter pertama autofocus, OK membuka teks.
/// Fixture meniru bentuk NovelBin asli; bukti data nyata di laporan.
void main() {
  testWidgets('TV: katalog novel D-pad autofocus → detail → teks',
      (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/tmp',
    );
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await sl.reset();
    sl.registerSingleton<AppMode>(const AppMode(isTv: true));
    addTearDown(() async => sl.reset());

    final client = HutatsuNovelClient(
      fetch: (url, {formBody, referer}) async {
        final body = switch (url.path) {
          '/' =>
            '<html><body>'
                '<a href="https://novelbin.com/b/buku-a" title="Buku A"></a>'
                '<a href="https://novelbin.com/b/buku-b" title="Buku B"></a>'
                '<a href="https://novelbin.com/b/buku-c" title="Buku C"></a>'
                '</body></html>',
          '/b/buku-a' =>
            '<html><body><h1>Buku A</h1>'
                '<div data-novel-id="buku-a"></div>'
                '<div class="desc-text">Sinopsis buku A.</div>'
                '</body></html>',
          '/ajax/chapter-archive' =>
            '<html><body>'
                '<a href="https://novelbin.com/b/buku-a/chapter-1-awal">'
                '<span class="chapter-title">Chapter 1: Awal</span></a>'
                '<a href="https://novelbin.com/b/buku-a/chapter-2-lanjut">'
                '<span class="chapter-title">Chapter 2: Lanjut</span></a>'
                '</body></html>',
          '/b/buku-a/chapter-1-awal' =>
            '<html><head><title>Chapter 1</title></head><body>'
                '<div id="chr-content"><p>Paragraf pertama buku A.</p>'
                '</div></body></html>',
          _ => '',
        };
        return HutatsuExtHttpResponse(
          statusCode: body.isEmpty ? 404 : 200,
          body: body,
          finalUrl: url,
        );
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelCatalogScreen(
            site: hutatsuNovelSites.single,
            client: client,
            embedded: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Buku A'), findsOneWidget);
    expect(find.byType(TvFocusable), findsWidgets);

    // Item pertama ter-autofocus: fokus primer ada di dalam TvFocusable
    // pertama (bukan TextField pencarian / tidak ada fokus).
    TvFocusable? focusedTile() {
      final ctx = FocusManager.instance.primaryFocus?.context;
      if (ctx == null) return null;
      TvFocusable? found;
      ctx.visitAncestorElements((e) {
        if (e.widget is TvFocusable) {
          found = e.widget as TvFocusable;
          return false;
        }
        return true;
      });
      return found;
    }

    expect(focusedTile()?.autofocus, isTrue,
        reason: 'item katalog pertama harus autofocus di TV');

    // Panah kanan memindahkan fokus ke item berikutnya.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(focusedTile(), isNotNull);
    expect(focusedTile()?.autofocus, isFalse,
        reason: 'D-pad kanan harus memindahkan fokus dari item pertama');

    // Kembali ke item pertama lalu OK membuka detail.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Sinopsis buku A.'), findsOneWidget);
    expect(find.text('Chapter 1: Awal'), findsOneWidget);

    // Chapter pertama autofocus; OK membuka teks chapter.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Paragraf pertama buku A.'), findsOneWidget);
  });

  testWidgets('HP: katalog novel tetap InkWell tanpa TvFocusable',
      (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/tmp',
    );
    await sl.reset();
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    addTearDown(() async => sl.reset());
    final client = HutatsuNovelClient(
      fetch: (url, {formBody, referer}) async => HutatsuExtHttpResponse(
        statusCode: 200,
        body: '<html><body>'
            '<a href="https://novelbin.com/b/buku-a" title="Buku A"></a>'
            '</body></html>',
        finalUrl: url,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelCatalogScreen(
            site: hutatsuNovelSites.single,
            client: client,
            embedded: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Buku A'), findsOneWidget);
    expect(find.byType(TvFocusable), findsNothing);
  });
}
