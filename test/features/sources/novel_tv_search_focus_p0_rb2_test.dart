import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';
import 'package:hutatsu/features/sources/novel_catalog_screen.dart';

/// P0 RB2 isi ulang 24: TextField cari katalog novel TV.
/// Dugaan sisa isi ulang 23 (terbukti di film): fokus D-pad
/// yang naik ke TextField cari terjebak karena EditableText
/// memakan panah vertikal sebagai gerakan kursor, jadi
/// arrowDown tidak pernah keluar field ke chip/grid.
/// Fixture bentuk NovelBin asli; bukti data nyata isi ulang
/// sebelumnya, slice ini murni fokus UI di atas data itu.
void main() {
  HutatsuNovelClient fakeClient() => HutatsuNovelClient(
        fetch: (url, {formBody, referer}) async => HutatsuExtHttpResponse(
          statusCode: 200,
          body: '<html><body>'
              '<a href="https://novelbin.com/b/buku-a" title="Buku A"></a>'
              '<a href="https://novelbin.com/b/buku-b" title="Buku B"></a>'
              '<a href="https://novelbin.com/b/buku-c" title="Buku C"></a>'
              '</body></html>',
          finalUrl: url,
        ),
      );

  bool fieldFocused(WidgetTester tester) {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    var found = false;
    ctx.visitAncestorElements((e) {
      if (e.widget is TextField) {
        found = true;
        return false;
      }
      return true;
    });
    return found;
  }

  testWidgets('TV: D-pad naik ke TextField cari novel lalu turun keluar',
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

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelCatalogScreen(
            site: hutatsuNovelSites.single,
            client: fakeClient(),
            embedded: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Buku A'), findsOneWidget);
    expect(find.byType(TvFocusable), findsWidgets);
    expect(fieldFocused(tester), isFalse);

    // Naik dari grid: chip genre lalu TextField cari.
    var reached = false;
    for (var i = 0; i < 8 && !reached; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      reached = fieldFocused(tester);
    }
    expect(reached, isTrue,
        reason: 'D-pad atas dari grid harus mencapai TextField cari');

    // Turun harus keluar field (sebelum perbaikan terjebak
    // gerakan kursor EditableText selamanya).
    var escaped = false;
    for (var i = 0; i < 8 && !escaped; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      escaped = !fieldFocused(tester);
    }
    expect(escaped, isTrue,
        reason: 'D-pad bawah harus keluar dari TextField cari novel');
    expect(FocusManager.instance.primaryFocus, isNotNull);

    await tester.tap(find.byType(MaterialApp));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/novel_tv_search_focus_p0_rb2.png'),
    );
  });

  testWidgets('HP: TextField cari novel tetap bisa diketik',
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
        home: Scaffold(
          body: NovelCatalogScreen(
            site: hutatsuNovelSites.single,
            client: fakeClient(),
            embedded: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TvFocusable), findsNothing);
    await tester.enterText(find.byType(TextField), 'buku');
    await tester.pumpAndSettle();
    expect(find.text('buku'), findsOneWidget);
  });
}
