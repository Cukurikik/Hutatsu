import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';
import 'package:hutatsu/features/sources/film_catalog_screen.dart';

/// P0 RB2 isi ulang 23: katalog film bawaan di TV harus bisa
/// dinavigasi D-pad — sisa isi ulang 22 (D-pad baris terkait/
/// metadata/chip/TextField TV belum diuji). Sebelumnya film
/// satu-satunya katalog bawaan tanpa TvFocusable (novel sudah
/// sejak isi ulang 4): InkWell/ListTile polos, tidak ada
/// autofocus/highlight. Rantai: item pertama autofocus ->
/// kanan item berikut -> atas chip/TextField -> kembali ->
/// OK detail (metadata teks tampil, bukan target fokus) ->
/// server pertama autofocus -> OK server -> bawah kartu Film
/// terkait -> kanan terkait berikut -> OK detail terkait.
/// Fixture meniru bentuk MuviPro lk21 asli (probe nyata isi
/// ulang 21/22); bukti data nyata di laporan ronde itu.
String _card(String slug, String title) =>
    '<article class="gmr-box-content gmr-box-archive">'
    '<a href="https://lk21layarkacafilm.net/trending/$slug/" '
    'title="Permalink to: $title">'
    '<img src="/$slug.jpg" alt="$title"></a></article>';

String _detail(String title, String relatedCards) =>
    '<html><head>'
    '<meta property="og:title" content="$title">'
    '<meta property="og:description" content="Sinopsis $title">'
    '</head><body><h1>$title</h1>'
    '<div class="gmr-moviedata">Duration: 90 Min</div>'
    '<div class="gmr-moviedata">Country: Indonesia</div>'
    '<div class="gmr-moviedata">Director: Sutradara Uji</div>'
    '<div class="gmr-moviedata">Cast: Pemeran Uji</div>'
    '<iframe data-server="Server A" '
    'src="https://embed.example/a"></iframe>'
    '<iframe data-server="Server B" '
    'src="https://embed.example/b"></iframe>'
    '<div class="gmr-grid idmuvi-core">'
    '<h3 class="widget-title gmr-related-title">Related Movies</h3>'
    '<div class="row grid-container">$relatedCards</div></div>'
    '</body></html>';

void main() {
  HutatsuExtCatalogEntry entry() =>
      hutatsuExtClusterCCatalog.firstWhere(
        (e) => e.id == 'lk21layarkacafilm',
      );

  HutatsuExtClient client() => HutatsuExtClient(
        fetch: (url, {formBody, referer}) async {
          final body = switch (url.path) {
            '/trending/film-utama-2026/' => _detail(
                'Film Utama (2026)',
                '${_card('terkait-satu-2026', 'Terkait Satu (2026)')}'
                '${_card('terkait-dua-2026', 'Terkait Dua (2026)')}',
              ),
            '/trending/terkait-dua-2026/' =>
              _detail('Terkait Dua (2026)', ''),
            _ => '<html><body>'
                '${_card('film-utama-2026', 'Film Utama (2026)')}'
                '${_card('film-kedua-2026', 'Film Kedua (2026)')}'
                '${_card('film-ketiga-2026', 'Film Ketiga (2026)')}'
                '</body></html>',
          };
          return HutatsuExtHttpResponse(
            statusCode: 200,
            body: body,
            finalUrl: url,
          );
        },
      );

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

  bool focusInside<T extends Widget>() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    var found = ctx.widget is T;
    ctx.visitAncestorElements((e) {
      if (e.widget is T) {
        found = true;
        return false;
      }
      return true;
    });
    return found;
  }

  testWidgets(
      'TV: katalog film D-pad autofocus chip cari detail '
      'server terkait', (tester) async {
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

    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: FilmCatalogScreen(
          entry: entry(),
          client: client(),
          onOpenSource: (context, source, all) =>
              opened.add(source.label),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Film Utama (2026)'), findsOneWidget);
    expect(focusedTile()?.semanticLabel, 'Film Utama (2026)',
        reason: 'item katalog pertama autofocus di TV');
    expect(focusedTile()?.autofocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(focusedTile()?.semanticLabel, 'Film Kedua (2026)',
        reason: 'D-pad kanan pindah ke item berikut');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(focusedTile()?.semanticLabel, 'Film Utama (2026)');

    // Ke atas dari grid harus bisa mencapai chip facet dan
    // TextField cari (keduanya fokusabel bawaan Material).
    var sawChip = false;
    var sawSearch = false;
    for (var i = 0; i < 8 && !sawSearch; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      sawChip = sawChip || focusInside<ChoiceChip>();
      sawSearch = focusInside<TextField>();
    }
    expect(sawChip, isTrue,
        reason: 'D-pad atas dari grid mencapai chip facet');
    expect(sawSearch, isTrue,
        reason: 'D-pad atas mencapai TextField cari');

    // Turun kembali ke grid katalog (item mana pun menurut
    // geometri traversal), lalu kiri sampai item pertama.
    // Sebelum perbaikan FocusNode, fokus terjebak di TextField
    // dan loop ini tidak pernah mencapai grid.
    for (var i = 0;
        i < 10 &&
            !(focusedTile()?.semanticLabel ?? '')
                .startsWith('Film ');
        i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(focusedTile()?.semanticLabel, startsWith('Film '),
        reason: 'D-pad bawah keluar TextField kembali ke grid');
    for (var i = 0;
        i < 5 &&
            focusedTile()?.semanticLabel != 'Film Utama (2026)';
        i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
    }
    expect(focusedTile()?.semanticLabel, 'Film Utama (2026)');

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Sutradara: Sutradara Uji'), findsOneWidget);
    expect(find.text('Durasi: 90 Min · Negara: Indonesia'),
        findsOneWidget);
    expect(find.text('Film terkait'), findsOneWidget);
    expect(focusedTile()?.semanticLabel, 'Server A',
        reason: 'server pertama autofocus di detail TV');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/film_tv_focus_p0_rb2.png'),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(opened, ['Server A'],
        reason: 'OK di server membuka server terfokus');

    // Bawah dari server melewati metadata/teks ke kartu terkait.
    for (var i = 0;
        i < 6 &&
            !(focusedTile()?.semanticLabel ?? '')
                .startsWith('Terkait ');
        i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(focusedTile()?.semanticLabel, startsWith('Terkait '),
        reason: 'D-pad bawah mencapai kartu Film terkait');
    for (var i = 0;
        i < 3 &&
            focusedTile()?.semanticLabel != 'Terkait Satu (2026)';
        i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
    }
    expect(focusedTile()?.semanticLabel, 'Terkait Satu (2026)');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(focusedTile()?.semanticLabel, 'Terkait Dua (2026)',
        reason: 'D-pad kanan di baris terkait');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Sinopsis Terkait Dua (2026)'),
        findsOneWidget,
        reason: 'OK kartu terkait membuka detail terkait');
    expect(focusedTile()?.semanticLabel, 'Server A');
  });

  testWidgets('HP: katalog film tetap InkWell tanpa TvFocusable',
      (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/tmp',
    );
    await sl.reset();
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    addTearDown(() async => sl.reset());
    await tester.pumpWidget(
      MaterialApp(
        home: FilmCatalogScreen(entry: entry(), client: client()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Film Utama (2026)'), findsOneWidget);
    expect(find.byType(TvFocusable), findsNothing);
  });
}
