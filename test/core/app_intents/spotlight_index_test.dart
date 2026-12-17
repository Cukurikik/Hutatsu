import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_intents/app_intent_link.dart';
import 'package:hutatsu/core/app_intents/spotlight_index.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MediaItem item({
  String title = 'Frieren',
  String? englishTitle,
  List<String> genres = const ['Fantasy', 'Adventure'],
  bool isAdult = false,
  String sourceId = 'src1',
  String url = 'https://example.com/frieren',
  String? savedFrom,
  int? savedAtMs,
}) => MediaItem(
  id: EntityId(url),
  title: title,
  englishTitle: englishTitle,
  genres: genres,
  isAdult: isAdult,
  url: WebUrl(url),
  type: ProviderType.anime,
  sourceId: SourceId(sourceId),
  savedFrom: savedFrom,
  savedAtMs: savedAtMs,
);

const openGate = SpotlightGate(supported: true, identityLoaded: true);

List<SpotlightItem> build(List<MediaItem> items, [SpotlightGate gate = openGate]) =>
    buildSpotlightItems(items, gate: gate, description: 'In your library');

void main() {
  group('spotlight gate', () {
    test('clean library item is indexed with deep link + keywords', () {
      final out = build([item(englishTitle: 'Frieren: Beyond')]);
      expect(out, hasLength(1));
      expect(out.single.title, 'Frieren');
      expect(out.single.id, startsWith('hutatsu://open?'));
      expect(out.single.keywords, containsAll(['Fantasy', 'Frieren: Beyond']));
      expect(out.single.description, 'In your library');
    });

    test('adult flag, adult genre and compound genre never index', () {
      expect(build([item(isAdult: true)]), isEmpty);
      expect(build([item(genres: const ['Hentai'])]), isEmpty);
      expect(build([item(genres: const ['AdultAnimation'])]), isEmpty);
      expect(build([item(genres: const ['Fantasy', 'Erotica'])]), isEmpty);
      expect(build([item(genres: const ['Young Adult'])]), hasLength(1));
    });

    test('adult marker in title or alternative title vetoes', () {
      expect(build([item(title: 'Hentai Academy')]), isEmpty);
      expect(
        build([item(title: 'Clean Name', englishTitle: 'Erotic Tales')]),
        isEmpty,
      );
      // Innocent substring names survive (ronde 71 innocent list).
      expect(build([item(title: 'Sussex Stories')]), hasLength(1));
    });

    test('NSFW source or saved-from catalogue vetoes', () {
      const gate = SpotlightGate(
        supported: true,
        identityLoaded: true,
        nsfwSourceIds: {SourceId('nsfw-src')},
      );
      expect(build([item(sourceId: 'nsfw-src')], gate), isEmpty);
      expect(build([item(savedFrom: 'nsfw-src')], gate), isEmpty);
      expect(build([item()], gate), hasLength(1));
    });

    test('kids profile: proven-safe only, no genre data is unproven', () {
      const kids = SpotlightGate(
        supported: true,
        identityLoaded: true,
        isKids: true,
      );
      expect(build([item()], kids), hasLength(1));
      expect(build([item(genres: const [])], kids), isEmpty);
      expect(build([item(genres: const ['Ecchi'])], kids), isEmpty);
      expect(build([item(genres: const ['Ecchi'])]), hasLength(1));
      expect(build([item(isAdult: true)], kids), isEmpty);
    });

    test('incognito / unloaded identity / opt-out / unsupported empty', () {
      for (final gate in [
        const SpotlightGate(
          supported: true,
          identityLoaded: true,
          incognito: true,
        ),
        const SpotlightGate(supported: true),
        const SpotlightGate(
          supported: true,
          identityLoaded: true,
          optedIn: false,
        ),
        const SpotlightGate(identityLoaded: true),
      ]) {
        expect(build([item()], gate), isEmpty);
        expect(spotlightItemAllowed(item(), gate), isFalse);
      }
    });

    test('empty title/source/url never index', () {
      expect(build([item(title: '  ')]), isEmpty);
      expect(build([item(sourceId: '')]), isEmpty);
      expect(build([item(url: '')]), isEmpty);
    });

    test('deterministic order, dedupe, cap', () {
      final out = build([
        item(title: 'B', url: 'https://e/b', savedAtMs: 10),
        item(title: 'A', url: 'https://e/a', savedAtMs: 10),
        item(title: 'New', url: 'https://e/n', savedAtMs: 99),
        item(title: 'A', url: 'https://e/a', savedAtMs: 10),
      ]);
      expect(out.map((i) => i.title), ['New', 'A', 'B']);
      final many = [
        for (var i = 0; i < spotlightMaxItems + 50; i++)
          item(title: 'T$i', url: 'https://e/$i', savedAtMs: i),
      ];
      expect(build(many), hasLength(spotlightMaxItems));
    });

    test('deep link carries no cover and round-trips identity', () {
      final link = spotlightDeepLink(item(savedFrom: 'anilist'));
      final uri = Uri.parse(link);
      expect(uri.scheme, 'hutatsu');
      expect(uri.host, 'open');
      expect(uri.queryParameters['s'], 'src1');
      expect(uri.queryParameters['p'], 'anilist');
      expect(uri.queryParameters.containsKey('c'), isFalse);
    });
  });

  group('spotlight service', () {
    test('clear supersedes a stale rebuild send', () async {
      final sent = <int>[];
      var gate = openGate;
      final service = SpotlightIndexService(
        sender: (items) async => sent.add(items.length),
        gate: () => gate,
        library: () => [item()],
        description: () => 'd',
      );
      await service.clearAndRefresh();
      // clear (0) then rebuild (1), serialized in order.
      expect(sent, [0, 1]);
      gate = const SpotlightGate(
        supported: true,
        identityLoaded: true,
        incognito: true,
      );
      await service.clearNow();
      expect(sent, [0, 1, 0]);
    });

    test('unsupported platform never sends', () async {
      var calls = 0;
      final service = SpotlightIndexService(
        sender: (_) async => calls++,
        gate: () => const SpotlightGate(identityLoaded: true),
        library: () => [item()],
        description: () => 'd',
      );
      service.refresh();
      await service.clearAndRefresh();
      await service.clearNow();
      expect(calls, 0);
    });
  });

  group('app intent links', () {
    test('continue and search parse, query sanitized', () {
      expect(
        AppIntentLinks.parse(Uri.parse('hutatsu://continue')),
        isA<ContinueIntentLink>(),
      );
      final search = AppIntentLinks.parse(
        Uri.parse('hutatsu://search?q=%20Frieren%0A%20%20Beyond%20'),
      ) as SearchIntentLink;
      expect(search.query, 'Frieren Beyond');
      final bare = AppIntentLinks.parse(Uri.parse('hutatsu://search'))
          as SearchIntentLink;
      expect(bare.query, isNull);
    });

    test('forged links are refused', () {
      for (final raw in [
        'hutatsu-remote://continue',
        'hutatsu://open?s=x&u=y',
        'hutatsu://pair?code=1',
        'hutatsu://search/extra?q=x',
        'hutatsu://user@search?q=x',
        'https://search?q=x',
        'hutatsu://continue/evil',
      ]) {
        expect(AppIntentLinks.parse(Uri.parse(raw)), isNull, reason: raw);
      }
    });

    test('query length capped, control chars stripped', () {
      final long = 'a' * 300;
      expect(AppIntentLinks.sanitizeQuery(long), hasLength(100));
      expect(AppIntentLinks.sanitizeQuery('\x00\x1f'), isNull);
      expect(
        AppIntentLinks.searchUri('a b').toString(),
        'hutatsu://search?q=a+b',
      );
    });
  });

  group('native source gate', () {
    // The Swift side cannot compile on the Linux box, so pin the
    // safety-relevant shape in source: iOS 16 guard, both intents,
    // Spotlight domain, and the pending-link allowlist.
    final swift = File('apple/AppleCompanionServices.swift').readAsStringSync();
    final scene = File('ios/Runner/SceneDelegate.swift').readAsStringSync();

    test('app intents are iOS 16 guarded with both actions', () {
      expect(swift, contains('@available(iOS 16.0, *)'));
      expect(swift, contains('ContinueWatchingIntent'));
      expect(swift, contains('SearchTitlesIntent'));
      expect(swift, contains('AppShortcutsProvider'));
      expect(swift, contains('openAppWhenRun'));
    });

    test('spotlight bridge validates ids and clears by domain', () {
      expect(swift, contains('CSSearchableIndex'));
      expect(swift, contains('deleteSearchableItems'));
      expect(swift, contains('hutatsu.library'));
      expect(swift, contains('hutatsu://open?'));
    });

    test('spotlight tap is captured in the scene delegate', () {
      expect(scene, contains('CSSearchableItemActionType'));
      expect(scene, contains('hutatsu.pendingIntentURL'));
    });
  });
}
