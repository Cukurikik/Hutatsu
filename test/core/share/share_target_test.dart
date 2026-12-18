import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/environment.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/share/share_inbox.dart';
import 'package:hutatsu/core/share/share_link.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MediaItem _item({
  ProviderType type = ProviderType.anime,
  bool isAdult = false,
  String title = 'Frieren',
}) => MediaItem(
  id: EntityId('https://example.com/frieren'),
  title: title,
  url: WebUrl('https://example.com/frieren'),
  type: type,
  sourceId: SourceId('cs:Example'),
  cover: ImageUrl('https://example.com/cover.jpg'),
  isAdult: isAdult,
);

void main() {
  group('exact-episode round trip', () {
    test('https link and QR deep link parse to the same target', () {
      final item = _item();
      final https = ShareLink.forItem(
        item,
        season: 2,
        episodeId: 'ep-42',
        episodeNumber: 7,
      );
      final qr = ShareLink.deepLinkForItem(
        item,
        season: 2,
        episodeId: 'ep-42',
        episodeNumber: 7,
      );
      expect(qr, startsWith('hutatsu://open?'));
      // The https envelope reaches the parser as the deep link
      // the site redirects to; both must mean the same thing.
      final fromQr = ShareLink.parseTarget(Uri.parse(qr))!;
      final fromHttps = ShareLink.parseTarget(
        Uri.parse(qr.replaceFirst('hutatsu://open', 'hutatsu://open')),
      )!;
      // Identical identity/episode parameters; the QR omits
      // only the cosmetic cover (denser QR, harder scan).
      final httpsParams = Uri.parse(https).queryParameters;
      final qrParams = Uri.parse(qr).queryParameters;
      expect(httpsParams['c'], isNotNull);
      expect(qrParams.containsKey('c'), isFalse);
      expect(
        {...httpsParams}..remove('c'),
        qrParams,
      );
      for (final target in [fromQr, fromHttps]) {
        expect(target.item.title, 'Frieren');
        expect(target.item.type, ProviderType.anime);
        expect(target.season, 2);
        expect(target.episodeId, 'ep-42');
        expect(target.episodeNumber, 7);
        expect(target.hasEpisode, isTrue);
        expect(target.adult, isFalse);
      }
    });

    test('manga/novel types survive (pre-v2 they fell to anime)', () {
      for (final (type, code) in [
        (ProviderType.manga, 'g'),
        (ProviderType.novel, 'n'),
        (ProviderType.movie, 'm'),
        (ProviderType.anime, 'a'),
      ]) {
        final link = ShareLink.deepLinkForItem(
          _item(type: type),
          episodeNumber: 12.5,
        );
        expect(Uri.parse(link).queryParameters['y'], code);
        final target = ShareLink.parseTarget(Uri.parse(link))!;
        expect(target.item.type, type);
        expect(target.episodeNumber, 12.5);
      }
    });

    test('old links without episode/adult still parse as title-only', () {
      final target = ShareLink.parseTarget(
        Uri.parse(
          'hutatsu://open?s=cs%3AExample&u=https%3A%2F%2Fexample.com%2Fx&t=Old&y=m',
        ),
      )!;
      expect(target.item.type, ProviderType.movie);
      expect(target.hasEpisode, isFalse);
      expect(target.season, isNull);
      expect(target.adult, isFalse);
      // Legacy scheme still accepted.
      expect(
        ShareLink.parse(
          Uri.parse(
            '${Environment.trackerRedirectScheme}://open?s=a&u=https%3A%2F%2Fexample.com%2Fx',
          ),
        ),
        isNotNull,
      );
    });

    test('share text names the exact episode', () {
      final text = ShareLink.shareText(
        _item(),
        season: 2,
        episodeId: 'ep-42',
        episodeNumber: 7,
      );
      expect(text, contains('Frieren — S2 Episode 7'));
      expect(text, contains('ep=7'));
    });
  });

  group('strict parse (forged links refuse whole)', () {
    Uri link(String query) => Uri.parse('hutatsu://open?$query');
    const base = 's=cs%3AExample&u=https%3A%2F%2Fexample.com%2Fx&t=X';

    test('dangerous title URLs refuse', () {
      for (final u in [
        'javascript%3Aalert(1)',
        'file%3A%2F%2F%2Fetc%2Fpasswd',
        'intent%3A%2F%2Fx',
        'data%3Atext%2Fhtml%2Cx',
      ]) {
        expect(ShareLink.parseTarget(link('s=a&u=$u')), isNull, reason: u);
      }
    });

    test('userinfo, port, path and fragment refuse', () {
      expect(
        ShareLink.parseTarget(
          Uri.parse('hutatsu://user@open?$base'),
        ),
        isNull,
      );
      expect(
        ShareLink.parseTarget(Uri.parse('hutatsu://open:8443?$base')),
        isNull,
      );
      expect(
        ShareLink.parseTarget(Uri.parse('hutatsu://open/evil?$base')),
        isNull,
      );
      expect(
        ShareLink.parseTarget(Uri.parse('hutatsu://open?$base#frag')),
        isNull,
      );
      expect(
        ShareLink.parseTarget(Uri.parse('https://open?$base')),
        isNull,
      );
    });

    test('duplicated identity parameters refuse', () {
      expect(ShareLink.parseTarget(link('$base&s=other')), isNull);
      expect(ShareLink.parseTarget(link('$base&ep=1&ep=2')), isNull);
      expect(ShareLink.parseTarget(link('$base&ad=1&ad=0')), isNull);
    });

    test('out-of-range season/episode refuse', () {
      for (final q in ['se=0', 'se=101', 'se=x', 'ep=0', 'ep=-3', 'ep=NaN', 'ep=1e9']) {
        expect(ShareLink.parseTarget(link('$base&$q')), isNull, reason: q);
      }
    });

    test('relative and zm:// title URLs still open', () {
      expect(
        ShareLink.parseTarget(link('s=ani%3Ax&u=%2Fanime%2Ffrieren')),
        isNotNull,
      );
      expect(
        ShareLink.parseTarget(link('s=zm&u=zm%3A%2F%2Fanime%2Fmal%3A123')),
        isNotNull,
      );
    });

    test('broken cover degrades, title still opens', () {
      final target = ShareLink.parseTarget(
        link('$base&c=javascript%3Aalert(1)'),
      )!;
      expect(target.item.cover, isNull);
      expect(target.item.title, 'X');
    });
  });

  group('adult marker + gate', () {
    test('ad=1 round-trips and marks the item adult', () {
      final link = ShareLink.deepLinkForItem(_item(), adult: true);
      expect(Uri.parse(link).queryParameters['ad'], '1');
      final target = ShareLink.parseTarget(Uri.parse(link))!;
      expect(target.adult, isTrue);
      expect(target.item.isAdult, isTrue);
    });

    test('adult title spelling gates even without ad=1', () {
      final target = ShareLink.parseTarget(
        Uri.parse(
          'hutatsu://open?s=a&u=https%3A%2F%2Fexample.com%2Fx&t=Hentai%20Show',
        ),
      )!;
      expect(target.adult, isTrue);
    });

    test('gate: Kids/incognito/unloaded block everything', () {
      for (final (loaded, kids, incognito) in [
        (false, false, false),
        (true, true, false),
        (true, false, true),
      ]) {
        expect(
          shareOpenGate(
            identityLoaded: loaded,
            isKids: kids,
            incognito: incognito,
            adultToggle18: true,
            titleAdult: false,
          ),
          ShareOpenVerdict.blockedSensitive,
        );
      }
    });

    test('gate: adult needs the 18+ toggle, sensitive wins wording', () {
      expect(
        shareOpenGate(
          identityLoaded: true,
          isKids: false,
          incognito: false,
          adultToggle18: false,
          titleAdult: true,
        ),
        ShareOpenVerdict.blockedAdult,
      );
      expect(
        shareOpenGate(
          identityLoaded: true,
          isKids: true,
          incognito: false,
          adultToggle18: false,
          titleAdult: true,
        ),
        ShareOpenVerdict.blockedSensitive,
      );
      expect(
        shareOpenGate(
          identityLoaded: true,
          isKids: false,
          incognito: false,
          adultToggle18: true,
          titleAdult: true,
        ),
        ShareOpenVerdict.allow,
      );
      expect(
        shareOpenGate(
          identityLoaded: true,
          isKids: false,
          incognito: false,
          adultToggle18: false,
          titleAdult: false,
        ),
        ShareOpenVerdict.allow,
      );
    });
  });

  group('share inbox keeps the exact episode', () {
    test('site /open/ URL classifies to the pinned target', () {
      final https = ShareLink.forItem(
        _item(),
        season: 2,
        episodeId: 'ep-42',
        episodeNumber: 7,
        adult: true,
      );
      final decision = classifyShareItem(
        ShareInboxItem(
          id: '1',
          value: https,
          action: ShareAction.search,
          createdAtMs: 0,
        ),
        const ShareGate(identityLoaded: true, identityKey: 'k'),
      );
      expect(decision, isA<ShareOpenDetail>());
      final target = (decision as ShareOpenDetail).target;
      expect(target.season, 2);
      expect(target.episodeId, 'ep-42');
      expect(target.episodeNumber, 7);
      expect(target.adult, isTrue);
    });

    test('duplicated parameter in a site URL refuses', () {
      expect(
        hutatsuLinkTarget(
          '${Environment.siteOpenUrl}?s=a&s=b&u=https%3A%2F%2Fexample.com%2Fx',
        ),
        isNull,
      );
    });
  });

  group('resolveLinkedEpisode', () {
    Episode ep(String id, double number) => Episode(
      id: EntityId(id),
      title: 'Episode $number',
      number: number,
      url: WebUrl('https://example.com/$id'),
    );
    final eps = [ep('a1', 1), ep('a2', 2), ep('a3', 3)];

    test('exact id wins over number', () {
      expect(
        resolveLinkedEpisode(eps, episodeId: 'a3', episodeNumber: 1)?.id,
        'a3',
      );
    });

    test('number resolves when ids belong to another source', () {
      expect(
        resolveLinkedEpisode(eps, episodeId: 'other-2', episodeNumber: 2)?.id,
        'a2',
      );
    });

    test('no match never guesses a nearest episode', () {
      expect(resolveLinkedEpisode(eps, episodeNumber: 99), isNull);
      expect(resolveLinkedEpisode(eps, episodeId: 'nope'), isNull);
      expect(resolveLinkedEpisode(const [], episodeNumber: 1), isNull);
    });
  });
}
