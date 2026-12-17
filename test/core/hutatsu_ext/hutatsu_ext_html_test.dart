import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';

// Fixture HTML buatan sendiri meniru BENTUK halaman klaster C
// (daftar/detail/episode/MuviPro/drakor) dengan judul dan domain
// contoh. Nol network, nol konten situs nyata.
String b64(String value) => base64Encode(utf8.encode(value));

void main() {
  final base = Uri.parse('https://fixture.example/');

  group('halaman daftar/cari', () {
    const html = '''
<html><body>
<nav><a href="/">Beranda</a><a href="/genre/drama/">Drama</a></nav>
<article>
  <a href="/film-contoh-satu-2026/">
    <img src="/poster/satu.jpg" alt="Film Contoh Satu">
    <h3>Film Contoh Satu (2026)</h3>
  </a>
</article>
<article>
  <a href="https://fixture.example/tv/drama-contoh-dua/">
    <img data-src="https://img.example/dua.jpg" alt="">
    <h3>Drama Contoh Dua</h3>
  </a>
</article>
<article>
  <a href="/film-contoh-satu-2026/"><img src="/poster/satu.jpg" alt="Duplikat"></a>
</article>
<a href="javascript:void(0)"><img src="/poster/x.jpg" alt="Jahat"></a>
</body></html>
''';

    test('item judul + cover + detail, nav dan duplikat dibuang', () {
      final items = parseHutatsuExtListPage(html, base);
      expect(items, hasLength(2));
      expect(items[0].title, 'Film Contoh Satu');
      expect(
        items[0].detailUrl,
        Uri.parse('https://fixture.example/film-contoh-satu-2026/'),
      );
      expect(
        items[0].coverUrl,
        Uri.parse('https://fixture.example/poster/satu.jpg'),
      );
      expect(items[1].title, 'Drama Contoh Dua');
      expect(items[1].coverUrl, Uri.parse('https://img.example/dua.jpg'));
    });

    test('halaman kosong menghasilkan daftar kosong', () {
      expect(parseHutatsuExtListPage('<html></html>', base), isEmpty);
    });
  });

  group('halaman detail', () {
    const html = '''
<html><head>
<title>Judul Tab Kotor Episode 1</title>
<meta property="og:title" content="Drama Contoh Dua (2026)">
<meta property="og:image" content="https://img.example/dua-besar.jpg">
<meta property="og:description" content="Sinopsis contoh dua.">
</head><body>
<h1>Drama Contoh Dua</h1>
<span class="year">2026</span>
<a rel="tag" href="/genre/drama/">Drama</a>
<a href="/category/romance/">Romance</a>
<a href="/eps/drama-contoh-dua-season-1-episode-1/">S1 Eps1</a>
<a href="/eps/drama-contoh-dua-season-1-episode-2/">S1 Eps2</a>
<button data-episode="2">2</button>
<button data-episode="1">1</button>
<button data-episode="2">2 lagi</button>
</body></html>
''';

    test('metadata + cover + genre + episode', () {
      final detail = parseHutatsuExtDetailPage(html, base);
      expect(detail.title, 'Drama Contoh Dua (2026)');
      expect(
        detail.coverUrl,
        Uri.parse('https://img.example/dua-besar.jpg'),
      );
      expect(detail.synopsis, 'Sinopsis contoh dua.');
      expect(detail.year, 2026);
      expect(detail.genres, containsAll(<String>['Drama', 'Romance']));
      expect(detail.episodeUrls, hasLength(2));
      expect(detail.episodeNumbers, <int>[1, 2]);
    });

    test('detail tanpa metadata tidak mengarang', () {
      final detail = parseHutatsuExtDetailPage('<html></html>', base);
      expect(detail.title, isNull);
      expect(detail.coverUrl, isNull);
      expect(detail.synopsis, isNull);
      expect(detail.year, isNull);
      expect(detail.genres, isEmpty);
      expect(detail.episodeUrls, isEmpty);
    });
  });

  group('halaman episode/server', () {
    test('iframe embed langsung (varian idlix)', () {
      const html = '<iframe src="https://embed.example/e/contoh1"></iframe>';
      final sources = parseHutatsuExtSources(html, base);
      expect(sources, hasLength(1));
      expect(sources.single.kind, HutatsuExtSourceKind.embed);
      expect(sources.single.url.host, 'embed.example');
    });

    test('data-embed (bioskopkeren) dan data-iframe base64 (kitanonton)',
        () {
      final html = '''
<div data-embed="https://embed.example/e/putarin-contoh"></div>
<button data-iframe="${b64('https://embed.example/e/abyss-contoh')}">720P</button>
<button data-iframe="${b64('bukan url')}">rusak</button>
<button data-iframe="!!!bukan-base64!!!">rusak2</button>
''';
      final sources = parseHutatsuExtSources(html, base);
      expect(sources, hasLength(2));
      expect(
        sources.map((s) => s.url.toString()),
        containsAll(<String>[
          'https://embed.example/e/putarin-contoh',
          'https://embed.example/e/abyss-contoh',
        ]),
      );
      expect(
        sources.singleWhere((s) => s.url.path.endsWith('abyss-contoh')).label,
        '720P',
      );
    });

    test('sumber duplikat digabung, HLS dikenali', () {
      const html = '''
<iframe src="https://hls.example/contoh/mono.m3u8?token=fixture"></iframe>
<video src="https://hls.example/contoh/mono.m3u8?token=fixture"></video>
''';
      final sources = parseHutatsuExtSources(html, base);
      expect(sources, hasLength(1));
      expect(sources.single.kind, HutatsuExtSourceKind.directHls);
    });
  });

  group('penanda MuviPro ajax', () {
    const html = '''
<div id="muvipro_player_content_id" data-id="106514"></div>
<a href="#p1">Server 1</a><a href="#p2">Server 2</a><a href="#p3">Server 3</a>
<div class="tab-content-ajax" id="p1"></div>
<div class="tab-content-ajax" id="p2"></div>
<div class="tab-content-ajax" id="p3"></div>
''';

    test('post id + tab server terbaca, body ajax terbentuk', () {
      final markers = parseHutatsuExtMuviProMarkers(html);
      expect(markers, hasLength(1));
      expect(markers.single.postId, '106514');
      expect(markers.single.tabs, <String>['p1', 'p2', 'p3']);
      expect(
        markers.single.ajaxBody('p2'),
        <String, String>{
          'action': 'muvipro_player_content',
          'tab': 'p2',
          'post_id': '106514',
        },
      );
      expect(
        HutatsuExtMuviProMarker.ajaxEndpointPath,
        '/wp-admin/admin-ajax.php',
      );
    });

    test('varian data-post/data-type terbaca', () {
      const variant =
          '<div data-post="97494" data-type="movie"></div>'
          '<div class="tab-content-ajax" id="p1"></div>';
      final markers = parseHutatsuExtMuviProMarkers(variant);
      expect(markers.single.postId, '97494');
      expect(markers.single.dataType, 'movie');
      expect(markers.single.tabs, <String>['p1']);
    });

    test('halaman bukan MuviPro menghasilkan kosong', () {
      expect(
        parseHutatsuExtMuviProMarkers(
          '<iframe src="https://embed.example/e/x"></iframe>',
        ),
        isEmpty,
      );
      // Sumber MuviPro memang belum ada di HTML: parser sumber jujur kosong.
      expect(parseHutatsuExtSources(html, base), isEmpty);
    });
  });

  group('HLS drakor base64', () {
    test('iframe bunny v=base64 terdecode jadi m3u8 bertoken', () {
      const hls =
          'https://hls.example/drama-contoh/720p/mono.m3u8'
          '?token=fixture&expires=1893456000';
      final html = '<iframe src="https://fixture.example/player/bunny.php'
          '?c=${b64('https://poster.example/contoh.jpg')}'
          '&v=${b64(hls)}"></iframe>';
      final sources = extractHutatsuExtDrakorHlsSources(html, base);
      expect(sources, <Uri>[Uri.parse(hls)]);
    });

    test('base64 rusak / bukan m3u8 tidak mengarang sumber', () {
      final html = '<iframe src="https://fixture.example/player/bunny.php'
          '?v=${b64('https://embed.example/bukan-hls')}"></iframe>'
          '<iframe src="https://fixture.example/player/bunny.php'
          '?v=!!!rusak!!!"></iframe>';
      expect(extractHutatsuExtDrakorHlsSources(html, base), isEmpty);
    });
  });

  group('subtitle tidak dikarang', () {
    test('tanpa track = kosong (hardsub/softsub-ui)', () {
      const html = '<video src="https://hls.example/x/mono.m3u8"></video>'
          '<div id="pilsub"><button>SUB</button></div>';
      expect(parseHutatsuExtSubtitleTrackUrls(html, base), isEmpty);
    });

    test('track nyata dikembalikan apa adanya', () {
      const html = '<video><track src="/sub/contoh-id.vtt" srclang="id">'
          '</video>';
      expect(
        parseHutatsuExtSubtitleTrackUrls(html, base),
        <Uri>[Uri.parse('https://fixture.example/sub/contoh-id.vtt')],
      );
    });
  });

  group('decode base64 toleran', () {
    test('url-safe tanpa padding terbaca, sampah null', () {
      final encoded = base64UrlEncode(utf8.encode('https://embed.example/x'))
          .replaceAll('=', '');
      expect(
        hutatsuExtTryDecodeBase64(encoded),
        'https://embed.example/x',
      );
      expect(hutatsuExtTryDecodeBase64(''), isNull);
      expect(hutatsuExtTryDecodeBase64('a'), isNull);
      expect(hutatsuExtTryDecodeBase64('!!!'), isNull);
    });
  });
}
