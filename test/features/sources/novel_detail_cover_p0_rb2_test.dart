import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/novel_catalog_screen.dart';

/// Cover detail novel bawaan P0 RB2 siklus 30: `detail.coverUrl`
/// (og:image halaman detail) terparse sejak lama tapi header
/// detail tidak pernah merendernya. Probe live 21 Des 2026 dari
/// lime: novelbin.com /b/shadow-slave 200, og:image dan
/// div.book > img sama-sama
/// https://images.novelbin.com/novel/shadow-slave.jpg;
/// /b/reverend-insanity pola sama. Fixture meniru bentuk itu;
/// bukti data nyata di laporan, bukan di fixture ini.
///
/// Siklus 32 (jarum review silang 31): og:image gagal dimuat
/// harus fallback ke cover katalog beda URL sebelum
/// placeholder, dan header tanpa cover + metadata
/// kosong/detail error tidak merender ruang cover kosong.
/// Jalur gagal digerakkan langsung lewat errorWidget (pola
/// poster_card_customization_test): fetch gambar nyata di
/// lingkungan test menggantung di placeholder, tidak error.
String _detailHtml({
  required bool withOg,
  bool withMetadata = false,
  String ogUrl = 'https://images.novelbin.com/novel/buku-a.jpg',
}) => '''
<html><head>
${withOg ? '<meta property="og:image" content="$ogUrl">' : ''}
</head><body>
<h1><a href="https://novelbin.com/b/buku-a"><span>Buku A</span></a></h1>
<div data-novel-id="buku-a"></div>
${withMetadata ? '<ul class="info info-meta"><li><h3>Author:</h3> <a href="https://novelbin.com/a/Suiyan">Suiyan</a></li></ul>' : ''}
<div class="desc-text">Sinopsis buku A.</div>
</body></html>''';

Future<void> _openDetail(
  WidgetTester tester, {
  required bool catalogCover,
  required bool detailOg,
  bool detailError = false,
  bool withMetadata = false,
  String catalogCoverUrl =
      'https://images.novelbin.com/novel_150_223/buku-a.jpg',
  String detailCoverUrl = 'https://images.novelbin.com/novel/buku-a.jpg',
}) async {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (call) async => '/tmp',
  );
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final client = HutatsuNovelClient(
    fetch: (url, {formBody, referer}) async {
      final body = switch (url.path) {
        '/' =>
          '<html><body>'
              '<a href="https://novelbin.com/b/buku-a" title="Buku A">'
              '${catalogCover ? '<img src="$catalogCoverUrl" alt="Buku A">' : 'Buku A'}'
              '</a>'
              '</body></html>',
        '/b/buku-a' =>
          _detailHtml(
            withOg: detailOg,
            withMetadata: withMetadata,
            ogUrl: detailCoverUrl,
          ),
        '/ajax/chapter-archive' =>
          '<html><body>'
              '<a href="https://novelbin.com/b/buku-a/chapter-1-awal">'
              '<span class="chapter-title">Chapter 1: Awal</span></a>'
              '</body></html>',
        _ => '',
      };
      return HutatsuExtHttpResponse(
        statusCode: detailError && url.path == '/b/buku-a'
            ? 500
            : body.isEmpty
            ? 404
            : 200,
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
  await tester.tap(find.text('Buku A').last);
  await tester.pumpAndSettle();
}

Finder _coverImage() => find.descendant(
  of: find.byKey(const ValueKey('novel-detail-cover')),
  matching: find.byType(CachedNetworkImage),
);

/// Siklus 33 jarum #1: fetch gambar nyata di pohon detail hanya
/// maju bila IO asli diberi waktu (runAsync) diselingi pump —
/// di fake-async zone saja gambar menggantung di placeholder
/// (temuan siklus 32). Kondisi dicek tiap langkah, bukan tidur
/// buta; batas langkah mencegah gantung selamanya.
Future<bool> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  int maxSteps = 40,
}) async {
  for (var i = 0; i < maxSteps; i++) {
    if (condition()) return true;
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump(const Duration(milliseconds: 100));
  }
  return condition();
}

List<String> _coverUrls(WidgetTester tester) => [
  for (final e in _coverImage().evaluate())
    (e.widget as CachedNetworkImage).imageUrl,
];

bool _coverHasPlaceholderIcon() => find
    .descendant(
      of: find.byKey(const ValueKey('novel-detail-cover')),
      matching: find.byIcon(Icons.menu_book_outlined),
    )
    .evaluate()
    .isNotEmpty;

void main() {
  // Pola manga_reader_test: kegagalan satu-kali databaseFactory
  // flutter_cache_manager diserap di setUpAll (zona async asli)
  // supaya gambar berikutnya jatuh ke fetch jaringan — di test
  // ini fetch itu dijawab 400 oleh HttpClient bawaan test,
  // persis jalur gagal yang diuji jarum #1.
  setUpAll(() async {
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => '/tmp',
        );
    final completer = Completer<void>();
    runZonedGuarded(
      () {
        final stream = const CachedNetworkImageProvider(
          'https://example.com/warmup.jpg',
        ).resolve(ImageConfiguration.empty);
        late ImageStreamListener listener;
        listener = ImageStreamListener(
          (image, sync) {
            stream.removeListener(listener);
            if (!completer.isCompleted) completer.complete();
          },
          onError: (error, stack) {
            stream.removeListener(listener);
            if (!completer.isCompleted) completer.complete();
          },
        );
        stream.addListener(listener);
      },
      (error, stack) {
        if (!completer.isCompleted) completer.complete();
      },
    );
    await completer.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () {},
    );
  });
  testWidgets('cover detail dari og:image tampil di header + golden', (
    tester,
  ) async {
    await _openDetail(tester, catalogCover: true, detailOg: true);

    expect(find.byKey(const ValueKey('novel-detail-cover')), findsOneWidget);
    final image = tester.widget<CachedNetworkImage>(_coverImage().first);
    expect(image.imageUrl, 'https://images.novelbin.com/novel/buku-a.jpg');
    expect(find.text('Sinopsis buku A.'), findsOneWidget);
    expect(find.text('Chapter (1)'), findsOneWidget);
    await expectLater(
      find.byType(Scaffold).last,
      matchesGoldenFile('goldens/novel_detail_cover_p0_rb2.png'),
    );
  });

  testWidgets('detail tanpa og:image fallback cover kartu katalog', (
    tester,
  ) async {
    await _openDetail(tester, catalogCover: true, detailOg: false);

    final image = tester.widget<CachedNetworkImage>(_coverImage());
    expect(
      image.imageUrl,
      'https://images.novelbin.com/novel_150_223/buku-a.jpg',
    );
  });

  testWidgets('cover kosong tapi metadata ada placeholder jujur', (
    tester,
  ) async {
    await _openDetail(
      tester,
      catalogCover: false,
      detailOg: false,
      withMetadata: true,
    );

    expect(find.byKey(const ValueKey('novel-detail-cover')), findsOneWidget);
    expect(_coverImage(), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('novel-detail-cover')),
        matching: find.byIcon(Icons.menu_book_outlined),
      ),
      findsOneWidget,
    );
    expect(find.text('Penulis: Suiyan'), findsOneWidget);
    expect(find.text('Chapter (1)'), findsOneWidget);
  });

  testWidgets(
    'og:image gagal fallback cover katalog beda URL lalu placeholder',
    (tester) async {
      await _openDetail(tester, catalogCover: true, detailOg: true);

      final outer = tester.widget<CachedNetworkImage>(_coverImage().first);
      expect(outer.imageUrl, 'https://images.novelbin.com/novel/buku-a.jpg');
      final fallback = outer.errorWidget!(
        tester.element(_coverImage().first),
        outer.imageUrl,
        Exception('og:image 404'),
      );
      expect(fallback, isA<CachedNetworkImage>());
      final inner = fallback as CachedNetworkImage;
      expect(
        inner.imageUrl,
        'https://images.novelbin.com/novel_150_223/buku-a.jpg',
      );
      final placeholder = inner.errorWidget!(
        tester.element(_coverImage().first),
        inner.imageUrl,
        Exception('cover katalog 404'),
      );
      await tester.pumpWidget(MaterialApp(home: placeholder));
      expect(find.byIcon(Icons.menu_book_outlined), findsOneWidget);
    },
  );

  testWidgets('tanpa cover dan metadata kosong header cover absen', (
    tester,
  ) async {
    await _openDetail(tester, catalogCover: false, detailOg: false);

    expect(find.byKey(const ValueKey('novel-detail-cover')), findsNothing);
    expect(find.text('Sinopsis buku A.'), findsOneWidget);
    expect(find.text('Chapter (1)'), findsOneWidget);
  });

  testWidgets('detail error tanpa cover header cover absen error jujur', (
    tester,
  ) async {
    await _openDetail(
      tester,
      catalogCover: false,
      detailOg: false,
      detailError: true,
    );

    expect(find.byKey(const ValueKey('novel-detail-cover')), findsNothing);
    expect(find.text('Chapter (0)'), findsOneWidget);
    expect(
      find.text('Detail menjawab HTTP 500 dari novelbin.com.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'pohon detail nyata og:image gagal fallback katalog lalu placeholder',
    (tester) async {
      // URL unik: URL yang sudah dipakai test sebelumnya
      // completer-nya menggantung di ImageCache fake-async.
      await _openDetail(
        tester,
        catalogCover: true,
        detailOg: true,
        catalogCoverUrl:
            'https://images.novelbin.com/novel_150_223/buku-pohon.jpg',
        detailCoverUrl: 'https://images.novelbin.com/novel/buku-pohon.jpg',
      );
      expect(_coverUrls(tester), [
        'https://images.novelbin.com/novel/buku-pohon.jpg',
      ]);

      // og:image beda URL gagal dimuat (400 test) -> fallback
      // cover katalog muncul di pohon detail yang sama.
      final fallbackShown = await _pumpUntil(
        tester,
        () => _coverUrls(tester).length == 2,
      );
      expect(fallbackShown, isTrue, reason: 'fallback katalog tidak muncul');
      expect(_coverUrls(tester), [
        'https://images.novelbin.com/novel/buku-pohon.jpg',
        'https://images.novelbin.com/novel_150_223/buku-pohon.jpg',
      ]);
      expect(find.text('Sinopsis buku A.'), findsOneWidget);

      // Fallback ikut gagal -> placeholder ikon di pohon sama,
      // bukan MaterialApp baru seperti test siklus 32.
      final placeholderShown = await _pumpUntil(
        tester,
        _coverHasPlaceholderIcon,
      );
      expect(placeholderShown, isTrue, reason: 'placeholder tidak muncul');
      expect(find.text('Chapter (1)'), findsOneWidget);
      expect(tester.takeException(), isNull);
      // Timer cleanup CacheStore (10 dtk) jangan tertinggal pending.
      await tester.pump(const Duration(seconds: 11));
    },
  );

  testWidgets(
    'pohon detail nyata URL sama gagal langsung placeholder tanpa fallback',
    (tester) async {
      const sameUrl = 'https://images.novelbin.com/novel/buku-sama.jpg';
      await _openDetail(
        tester,
        catalogCover: true,
        detailOg: true,
        catalogCoverUrl: sameUrl,
        detailCoverUrl: sameUrl,
      );
      expect(_coverUrls(tester), [sameUrl]);

      final placeholderShown = await _pumpUntil(
        tester,
        _coverHasPlaceholderIcon,
      );
      expect(placeholderShown, isTrue, reason: 'placeholder tidak muncul');
      // URL sama tidak di-fetch ulang: tidak ada widget fallback
      // kedua di dalam header cover.
      expect(_coverUrls(tester), [sameUrl]);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 11));
    },
  );
}
