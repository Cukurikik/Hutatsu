import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/features/sources/film_catalog_screen.dart';
import 'package:hutatsu/features/sources/film_embed_player_screen.dart';

void main() {
  group('filmEmbedNavigationAllowed', () {
    test('https embed boleh, skema keluar aplikasi ditolak', () {
      expect(
        filmEmbedNavigationAllowed('https://streamasia.live/e/abc'),
        isTrue,
      );
      expect(filmEmbedNavigationAllowed('about:blank'), isTrue);
      expect(filmEmbedNavigationAllowed('intent://x#Intent;end'), isFalse);
      expect(filmEmbedNavigationAllowed('market://details?id=x'), isFalse);
      expect(filmEmbedNavigationAllowed('javascript:alert(1)'), isFalse);
      expect(filmEmbedNavigationAllowed('file:///etc/passwd'), isFalse);
    });
  });

  group('filmDirectVideoSources', () {
    test('hanya stream langsung yang ke player internal, embed tidak', () {
      final sources = <HutatsuExtSource>[
        HutatsuExtSource(
          label: 'Server 1',
          url: Uri.parse('https://streamasia.live/e/abc'),
          kind: HutatsuExtSourceKind.embed,
        ),
        HutatsuExtSource(
          label: 'Server 2',
          url: Uri.parse('https://cdn.example/v.m3u8'),
          kind: HutatsuExtSourceKind.directHls,
        ),
        HutatsuExtSource(
          label: 'Server 3',
          url: Uri.parse('https://cdn.example/v.mp4'),
          kind: HutatsuExtSourceKind.directStream,
        ),
      ];
      final direct = filmDirectVideoSources(
        sources,
        referer: Uri.parse('https://klikxxi.app/warak-2026/'),
      );
      expect(direct, hasLength(2));
      expect(direct.first.container, SourceContainer.hls);
      expect(direct.first.headers?['Referer'], 'https://klikxxi.app/warak-2026/');
      expect(direct.first.headers?['User-Agent'], HutatsuExtClient.userAgent);
      expect(
        direct.any((v) => v.url.toString().contains('streamasia')),
        isFalse,
      );
    });
  });

  testWidgets('Detail film: ketuk server embed membuka opener + screenshot', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/tmp',
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    HutatsuExtSource? opened;
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async {
        if (formBody != null) {
          return HutatsuExtHttpResponse(
            statusCode: 200,
            body:
                '<iframe src="https://streamasia.live/e/vid_abc"></iframe>',
            finalUrl: url,
          );
        }
        if (url.path.contains('warak')) {
          return HutatsuExtHttpResponse(
            statusCode: 200,
            body:
                '<html><body><div class="entry-content">'
                '<p>Sinopsis film uji.</p></div>'
                '<div class="gmr-server-wrap muvipro_player_content" '
                'id="muvipro_player_content_id" data-id="42">'
                '<div id="p1" class="tab-content-ajax"></div></div>'
                '</body></html>',
            finalUrl: url,
          );
        }
        return HutatsuExtHttpResponse(
          statusCode: 200,
          body:
              '<html><body><article>'
              '<a href="https://klikxxi.app/warak-2026/" '
              'title="Warak 2026"><img src="/a.jpg" alt="Warak"></a>'
              '</article></body></html>',
          finalUrl: Uri.parse('https://klikxxi.app/'),
        );
      },
    );
    final entry = hutatsuExtClusterCCatalog.firstWhere(
      (e) => e.id == 'klikxxi-app',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: FilmCatalogScreen(
          entry: entry,
          client: client,
          onOpenSource: (context, source, all) => opened = source,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Warak 2026'), findsOneWidget);
    await tester.tap(find.text('Warak 2026'));
    await tester.pumpAndSettle();
    // Detail: daftar server nyata tampil dan bisa diketuk (sebelumnya
    // ListTile tanpa onTap = tombol mati).
    expect(find.text('Server putar'), findsOneWidget);
    expect(find.textContaining('streamasia.live'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/film_detail_server_p0_rb2.png'),
    );
    await tester.tap(find.textContaining('streamasia.live'));
    await tester.pumpAndSettle();
    expect(opened, isNotNull);
    expect(opened!.kind, HutatsuExtSourceKind.embed);
    expect(opened!.url.host, 'streamasia.live');
  });

  testWidgets('layar player embed jujur: judul + host + screenshot', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: FilmEmbedPlayerScreen(
          title: 'Warak 2026',
          source: HutatsuExtSource(
            label: 'Server 1',
            url: Uri.parse('https://streamasia.live/e/vid_abc'),
            kind: HutatsuExtSourceKind.embed,
          ),
          referer: Uri.parse('https://klikxxi.app/warak-2026/'),
          bodyBuilder: (_) => const ColoredBox(
            color: Colors.black,
            child: Center(
              child: Icon(
                Icons.play_circle_fill,
                color: Colors.white,
                size: 72,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Warak 2026'), findsOneWidget);
    expect(find.textContaining('streamasia.live · embed'), findsOneWidget);
    await expectLater(
      find.byType(FilmEmbedPlayerScreen),
      matchesGoldenFile('goldens/film_embed_player_p0_rb2.png'),
    );
  });
}
