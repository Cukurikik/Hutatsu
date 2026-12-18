import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_site_registry/hutatsu_held_site_extractors.dart';
import 'package:hutatsu/core/hutatsu_site_registry/hutatsu_site_registry.dart';

HutatsuSiteGateContext ctx({
  bool identity = true,
  bool kids = false,
  bool incognito = false,
  bool adult = false,
}) =>
    HutatsuSiteGateContext(
      identityLoaded: identity,
      isKids: kids,
      incognito: incognito,
      adultToggleOn: adult,
    );

void main() {
  group('spesifikasi 6 situs ditahan', () {
    test('tepat 6, cocok registry ditahan, mekanisme dan tab teramati', () {
      expect(hutatsuHeldSiteSpecs, hasLength(6));
      final heldIds =
          hutatsuSiteRegistry.where((e) => e.held).map((e) => e.id).toSet();
      expect(hutatsuHeldSiteSpecs.map((s) => s.siteId).toSet(), heldIds);
      expect(hutatsuHeldSiteSpec('lk21')!.maxServerTab, 4);
      expect(hutatsuHeldSiteSpec('klikxxi-app')!.maxServerTab, 5);
      expect(hutatsuHeldSiteSpec('klikxxi-cc')!.maxServerTab, 3);
      expect(hutatsuHeldSiteSpec('indoxxidlix')!.maxServerTab, 3);
      expect(hutatsuHeldSiteSpec('drakorid'), isNull);
      for (final spec in hutatsuHeldSiteSpecs) {
        final entry = hutatsuSiteById(spec.siteId)!;
        expect(entry.video, SiteProof.unproven, reason: spec.siteId);
        expect(
          evaluateHutatsuSiteGate(entry, ctx(adult: true)),
          HutatsuSiteGateDecision.heldUnprovenVideo,
          reason: spec.siteId,
        );
      }
    });
  });

  group('planner MuviPro POST ajax', () {
    test('rencana inert persis bentuk tema untuk 4 situs film', () {
      const hosts = <String, String>{
        'lk21': 'lk21layarkacafilm.net',
        'klikxxi-app': 'klikxxi.app',
        'klikxxi-cc': 'klikxxi.cc',
        'indoxxidlix': 'indoxxidlix.tech',
      };
      hosts.forEach((siteId, host) {
        final result = planMuviProAjax(
          siteId: siteId,
          postId: 106514,
          serverTab: 1,
          context: ctx(),
        );
        expect(result.ok, isTrue, reason: '$siteId ${result.reject}');
        final plan = result.plan!;
        expect(plan.method, 'POST');
        expect(plan.url, Uri.https(host, '/wp-admin/admin-ajax.php'));
        expect(
          plan.body,
          'action=muvipro_player_content&tab=p1&post_id=106514',
        );
        expect(plan.headers.keys, isNot(contains('Cookie')));
        expect(plan.headers.keys, isNot(contains('Authorization')));
        expect(plan.fixtureOnly, isTrue);
        expect(plan.executionAllowed, isFalse);
        expect(plan.playable, isFalse);
        expect(plan.held, isTrue);
        expect(plan.videoProof, SiteProof.unproven);
        expect(plan.maxAttempts, 1);
        expect(() => plan.headers['X'] = 'y', throwsUnsupportedError);
      });
    });

    test('tab melebihi teramati, postId rusak, situs salah ditolak', () {
      expect(
        planMuviProAjax(siteId: 'lk21', postId: 1, serverTab: 5, context: ctx())
            .reject,
        HeldSiteReject.badInput,
      );
      expect(
        planMuviProAjax(
          siteId: 'klikxxi-app',
          postId: 1,
          serverTab: 5,
          context: ctx(),
        ).ok,
        isTrue,
      );
      expect(
        planMuviProAjax(siteId: 'lk21', postId: 0, serverTab: 1, context: ctx())
            .reject,
        HeldSiteReject.badInput,
      );
      expect(
        planMuviProAjax(
          siteId: 'animesub',
          postId: 1,
          serverTab: 1,
          context: ctx(adult: true),
        ).reject,
        HeldSiteReject.wrongMechanism,
      );
      expect(
        planMuviProAjax(
          siteId: 'drakorid',
          postId: 1,
          serverTab: 1,
          context: ctx(),
        ).reject,
        HeldSiteReject.notHeldSite,
      );
      expect(
        planMuviProAjax(
          siteId: 'animeindo-cloud',
          postId: 1,
          serverTab: 1,
          context: ctx(),
        ).reject,
        HeldSiteReject.unknownSite,
      );
    });
  });

  group('planner discovery animesub', () {
    test('detail same-host, langkah inert, firestore bukan target', () {
      final result = planAnimeSubDiscovery(
        slug: 'judul-contoh',
        episode: 3,
        context: ctx(adult: true),
      );
      expect(result.ok, isTrue, reason: '${result.reject}');
      final plan = result.plan!;
      expect(plan.method, 'GET');
      expect(
        plan.url,
        Uri.https('animesub.web.id', '/anime/judul-contoh-sub-indo'),
      );
      expect(plan.body, isNull);
      expect(plan.steps.join(' '), contains('firestore'));
      expect(plan.steps.join(' '), contains('bukan target'));
      expect(plan.url.host, isNot('firestore.googleapis.com'));
      expect(plan.playable, isFalse);
      expect(plan.executionAllowed, isFalse);
    });

    test('slug/episode bebas dan tanpa toggle 18+ ditolak', () {
      expect(
        planAnimeSubDiscovery(slug: '../etc', episode: 1, context: ctx(adult: true))
            .reject,
        HeldSiteReject.badInput,
      );
      expect(
        planAnimeSubDiscovery(slug: 'ok', episode: 0, context: ctx(adult: true))
            .reject,
        HeldSiteReject.badInput,
      );
      // Anime belum dinilai NSFW: wajib toggle 18+ profil dewasa.
      expect(
        planAnimeSubDiscovery(slug: 'ok', episode: 1, context: ctx()).reject,
        HeldSiteReject.adultToggleRequired,
      );
    });
  });

  group('planner host embed animeplay', () {
    test('embed allowlist persis, referer terstruktur, satu percobaan', () {
      final result = planAnimePlayEmbed(
        embedId: 'AbC_123-xy',
        episodeSlug: 'judul-contoh',
        season: 1,
        episode: 2,
        context: ctx(adult: true),
      );
      expect(result.ok, isTrue, reason: '${result.reject}');
      final plan = result.plan!;
      expect(plan.url, Uri.https('byseqekaho.com', '/e/AbC_123-xy'));
      expect(
        plan.headers['Referer'],
        'https://animeplay.org/eps/judul-contoh-season-1-episode-2/',
      );
      expect(plan.maxAttempts, 1);
      expect(plan.timeoutSeconds, 10);
      expect(plan.playable, isFalse);
      expect(plan.held, isTrue);
    });

    test('embedId/slug bebas dan tanpa toggle 18+ ditolak', () {
      expect(
        planAnimePlayEmbed(
          embedId: '../../x',
          episodeSlug: 'ok',
          season: 1,
          episode: 1,
          context: ctx(adult: true),
        ).reject,
        HeldSiteReject.badInput,
      );
      expect(
        planAnimePlayEmbed(
          embedId: 'abcd',
          episodeSlug: 'ok',
          season: 1,
          episode: 1,
          context: ctx(),
        ).reject,
        HeldSiteReject.adultToggleRequired,
      );
    });
  });

  group('gate global fail-closed semua planner/parser', () {
    test('identitas/Kids/incognito paling dulu, bahkan situs asing', () {
      for (final context in <HutatsuSiteGateContext>[
        ctx(identity: false),
        ctx(kids: true, adult: true),
        ctx(incognito: true, adult: true),
      ]) {
        expect(
          planMuviProAjax(
            siteId: 'tidak-ada',
            postId: 1,
            serverTab: 1,
            context: context,
          ).ok,
          isFalse,
        );
        expect(
          planAnimeSubDiscovery(slug: 'ok', episode: 1, context: context).ok,
          isFalse,
        );
        expect(
          parseMuviProAjaxFixture(siteId: 'lk21', raw: '<iframe></iframe>', context: context)
              .ok,
          isFalse,
        );
        expect(
          parseAnimeSubDiscoveryFixture(raw: 'x', context: context).ok,
          isFalse,
        );
        expect(
          parseAnimePlayEmbedFixture(raw: 'x', context: context).ok,
          isFalse,
        );
      }
      expect(
        planMuviProAjax(
          siteId: 'lk21',
          postId: 1,
          serverTab: 1,
          context: ctx(kids: true, adult: true),
        ).reject,
        HeldSiteReject.kidsProfile,
      );
      expect(
        planMuviProAjax(
          siteId: 'lk21',
          postId: 1,
          serverTab: 1,
          context: ctx(incognito: true),
        ).reject,
        HeldSiteReject.incognitoMode,
      );
      expect(
        planMuviProAjax(
          siteId: 'lk21',
          postId: 1,
          serverTab: 1,
          context: ctx(identity: false),
        ).reject,
        HeldSiteReject.identityNotLoaded,
      );
    });
  });

  group('parser fixture MuviPro ketat', () {
    const good =
        '<div class="player"><iframe src="https://embed.example/e/abc123" '
        'allowfullscreen></iframe></div>';

    test('satu iframe https aman jadi kandidat embed belum terbukti', () {
      final result = parseMuviProAjaxFixture(
        siteId: 'klikxxi-cc',
        raw: good,
        context: ctx(),
      );
      expect(result.ok, isTrue, reason: '${result.reject}');
      final candidate = result.candidates.single;
      expect(candidate.kind, 'embed');
      expect(candidate.url.host, 'embed.example');
      expect(candidate.playable, isFalse);
      expect(candidate.held, isTrue);
      expect(candidate.videoProof, SiteProof.unproven);
    });

    test('kosong 0 byte, JSON, banyak iframe, src ganda ditolak', () {
      for (final raw in <String>[
        '',
        '   ',
        '{"embed":"https://embed.example/e/x"}',
        '$good$good',
        '<iframe src="https://a.example/e/1" src="https://b.example/e/2">'
            '</iframe>',
        '<div>tanpa iframe</div>',
      ]) {
        expect(
          parseMuviProAjaxFixture(siteId: 'lk21', raw: raw, context: ctx()).ok,
          isFalse,
          reason: raw,
        );
      }
    });

    test('markup berbahaya dan src tidak aman ditolak', () {
      for (final raw in <String>[
        '<script>alert(1)</script>$good',
        '<iframe src="javascript:alert(1)"></iframe>',
        '<iframe src="http://embed.example/e/x"></iframe>',
        '<iframe src="//embed.example/e/x"></iframe>',
        '<iframe src="https://user:pass@embed.example/e/x"></iframe>',
        '<iframe src="https://127.0.0.1/e/x"></iframe>',
        '<iframe src="https://embed.example:8443/e/x"></iframe>',
        '<iframe src="https://sub.animeindo.cloud/e/x"></iframe>',
        '<iframe src="https://x.myanimeku.com/e/x"></iframe>',
        '<iframe srcdoc="<p>x</p>"></iframe>',
        '<iframe src="https://embed.example/e/x" onload="x()"></iframe>',
      ]) {
        expect(
          parseMuviProAjaxFixture(siteId: 'lk21', raw: raw, context: ctx()).ok,
          isFalse,
          reason: raw,
        );
      }
      expect(
        parseMuviProAjaxFixture(
          siteId: 'lk21',
          raw: 'x' * (heldSiteFixtureMaxBytes + 1),
          context: ctx(),
        ).reject,
        HeldSiteReject.tooLarge,
      );
    });
  });

  group('parser fixture discovery animesub', () {
    test('chunk same-host, kandidat API, hint video; pihak ketiga abaikan',
        () {
      const raw = '''
<html><head>
<link rel="dns-prefetch" href="//video.animesub.web.id">
<script src="/_next/static/chunks/main-abc.js"></script>
<script src="https://animesub.web.id/_next/static/chunks/page-def.js"></script>
<script src="https://firestore.googleapis.com/v1/projects/x"></script>
<script src="https://evil.example/_next/static/chunks/x.js"></script>
</head><body>
<script>fetch("/api/anime/detail"); fetch("https://firestore.googleapis.com/v1/x")</script>
</body></html>''';
      final result = parseAnimeSubDiscoveryFixture(
        raw: raw,
        context: ctx(adult: true),
      );
      expect(result.ok, isTrue, reason: '${result.reject}');
      final kinds = result.candidates.map((c) => c.kind).toList();
      expect(kinds, containsAll(<String>['scriptChunk', 'apiCandidate', 'videoHostHint']));
      expect(
        result.candidates.any((c) => c.url.host == 'firestore.googleapis.com'),
        isFalse,
      );
      expect(
        result.candidates.any((c) => c.url.host == 'evil.example'),
        isFalse,
      );
      expect(result.candidates.every((c) => !c.playable && c.held), isTrue);
    });

    test('fixture kosong/tanpa kandidat dan tanpa 18+ ditolak', () {
      expect(
        parseAnimeSubDiscoveryFixture(raw: '', context: ctx(adult: true))
            .reject,
        HeldSiteReject.malformedFixture,
      );
      expect(
        parseAnimeSubDiscoveryFixture(
          raw: '<html><body>halo</body></html>',
          context: ctx(adult: true),
        ).reject,
        HeldSiteReject.noCandidate,
      );
      expect(
        parseAnimeSubDiscoveryFixture(raw: 'x', context: ctx()).reject,
        HeldSiteReject.adultToggleRequired,
      );
    });
  });

  group('parser fixture embed animeplay', () {
    test('kandidat stream di script dibaca teks, dedupe, belum terbukti', () {
      const raw = '''
<html><body><script>
var src = "https://cdn.example/hls/master.m3u8?token=fixture";
var again = "https://cdn.example/hls/master.m3u8?token=fixture";
var mp4 = 'https://cdn.example/v/ep1.mp4';
</script></body></html>''';
      final result = parseAnimePlayEmbedFixture(
        raw: raw,
        context: ctx(adult: true),
      );
      expect(result.ok, isTrue, reason: '${result.reject}');
      expect(result.candidates, hasLength(2));
      expect(result.candidates.every((c) => c.kind == 'stream'), isTrue);
      expect(result.candidates.every((c) => !c.playable && c.held), isTrue);
    });

    test('tanpa kandidat, markup aktif, host tidak aman ditolak', () {
      expect(
        parseAnimePlayEmbedFixture(
          raw: '<html><body>putus</body></html>',
          context: ctx(adult: true),
        ).reject,
        HeldSiteReject.noCandidate,
      );
      expect(
        parseAnimePlayEmbedFixture(
          raw: '<form action="https://x.example"></form>'
              'https://cdn.example/a.m3u8',
          context: ctx(adult: true),
        ).reject,
        HeldSiteReject.unsafeFixture,
      );
      // IP mentah dan blacklist tidak pernah jadi kandidat.
      final result = parseAnimePlayEmbedFixture(
        raw: 'https://127.0.0.1/a.m3u8 https://sub.animeindo.cloud/b.mp4',
        context: ctx(adult: true),
      );
      expect(result.reject, HeldSiteReject.noCandidate);
      expect(
        parseAnimePlayEmbedFixture(raw: 'x', context: ctx()).reject,
        HeldSiteReject.adultToggleRequired,
      );
      // Ekstensi semu dan kandidat dalam komentar bukan kandidat.
      expect(
        parseAnimePlayEmbedFixture(
          raw: 'https://cdn.example/a.m3u8x https://cdn.example/b.mp4.exe',
          context: ctx(adult: true),
        ).reject,
        HeldSiteReject.noCandidate,
      );
      expect(
        parseAnimePlayEmbedFixture(
          raw: '<!-- https://cdn.example/a.m3u8 -->',
          context: ctx(adult: true),
        ).reject,
        HeldSiteReject.noCandidate,
      );
      expect(
        parseMuviProAjaxFixture(
          siteId: 'lk21',
          raw: '<!-- <iframe src="https://embed.example/e/x"></iframe> -->',
          context: ctx(),
        ).reject,
        HeldSiteReject.malformedFixture,
      );
    });
  });
}
