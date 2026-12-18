import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/share/continue_direct.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Integration tests for the ONE resolve behind both external
/// Continue surfaces (bare `hutatsu://continue` and the titled
/// Android-widget titled resume link): the titled
/// link used to bypass classification entirely and autoplay
/// from Home, so these pin the shared gate/classify/switch
/// behaviour the titled path now inherits.
ContinueGateSnapshot gate({
  bool identityLoaded = true,
  bool isKids = false,
  bool incognito = false,
  String identityKey = 'owner:adult',
  bool adultAllowed = false,
  bool sourceNsfw = false,
}) => ContinueGateSnapshot(
  identityLoaded: identityLoaded,
  isKids: isKids,
  incognito: incognito,
  identityKey: identityKey,
  adultAllowed: adultAllowed,
  sourceNsfw: sourceNsfw,
);

Episode ep(String id, double? number, {bool available = true}) => Episode(
  id: EntityId(id),
  title: 'Episode $number',
  number: number,
  url: WebUrl('https://example.invalid/$id'),
  unavailable: available ? null : 'gone',
);

MediaDetail detail({
  List<String> genres = const ['Action', 'Drama'],
  bool isAdult = false,
  ProviderType type = ProviderType.anime,
  List<Episode>? episodes,
  List<String> synonyms = const [],
  List<MediaTag> tags = const [],
}) => MediaDetail(
  id: const EntityId('show1'),
  title: 'A Show',
  url: const WebUrl('https://example.invalid/show1'),
  type: type,
  sourceId: const SourceId('some-source'),
  genres: genres,
  isAdult: isAdult,
  episodes: episodes ?? [ep('e1', 1), ep('e2', 2)],
  synonyms: synonyms,
  tags: tags,
);

Future<ContinueResolveOutcome> resolve({
  ContinueGateSnapshot Function()? gateFn,
  Future<MediaDetail> Function(bool Function() abandoned)? fetch,
  bool entryComplete = true,
  bool sourceInstalled = true,
  bool playerReady = true,
  EpisodeId episodeId = const EpisodeId('e2'),
  double? episodeNumber = 2,
  Duration timeout = const Duration(seconds: 10),
}) => resolveContinueTarget(
  gate: gateFn ?? gate,
  entryComplete: entryComplete,
  sourceInstalled: sourceInstalled,
  playerReady: () => playerReady,
  fetchDetail: fetch ?? (_) async => detail(),
  episodeId: episodeId,
  episodeNumber: episodeNumber,
  timeout: timeout,
);

void main() {
  group('resolveContinueTarget (shared bare + titled path)', () {
    test('clean detail plays at the saved episode', () async {
      final out = await resolve();
      expect(out.decision, ContinueDecision.play);
      expect(out.classification, ContinueClassification.knownSafe);
      expect(out.episodeIndex, 1);
    });

    test('HIGH-1: NSFW-flagged source with clean detail needs '
        'its switch', () async {
      final off = await resolve(gateFn: () => gate(sourceNsfw: true));
      expect(off.classification, ContinueClassification.adult);
      expect(off.decision, ContinueDecision.detail);
      final on = await resolve(
        gateFn: () => gate(sourceNsfw: true, adultAllowed: true),
      );
      expect(on.decision, ContinueDecision.play);
    });

    test('HIGH-2: adult/unknown titled target falls back to '
        'Detail with switch off, plays only with it on', () async {
      final adultOff = await resolve(
        fetch: (_) async => detail(genres: const ['Hentai']),
      );
      expect(adultOff.decision, ContinueDecision.detail);
      final adultOn = await resolve(
        gateFn: () => gate(adultAllowed: true),
        fetch: (_) async => detail(genres: const ['Hentai']),
      );
      expect(adultOn.decision, ContinueDecision.play);
      final unknown = await resolve(
        gateFn: () => gate(adultAllowed: true),
        fetch: (_) async => detail(genres: const ['Anime']),
      );
      expect(unknown.classification, ContinueClassification.unknown);
      expect(unknown.decision, ContinueDecision.detail);
    });

    test('LOW-1: adult synonym/tag in fresh detail gates play',
        () async {
      final syn = await resolve(
        fetch: (_) async => detail(synonyms: const ['Adult Alias']),
      );
      expect(syn.decision, ContinueDecision.detail);
      final tag = await resolve(
        fetch: (_) async =>
            detail(tags: const [MediaTag(name: 'Nudity')]),
      );
      expect(tag.decision, ContinueDecision.detail);
    });

    test('Kids/incognito/unloaded identity block without '
        'fetching', () async {
      for (final g in [
        gate(isKids: true),
        gate(incognito: true),
        gate(identityLoaded: false),
      ]) {
        var fetched = false;
        final out = await resolve(
          gateFn: () => g,
          fetch: (_) async {
            fetched = true;
            return detail();
          },
        );
        expect(out.decision, ContinueDecision.blocked);
        expect(fetched, isFalse);
      }
    });

    test('gate flip during fetch opens nothing', () async {
      for (final flip in [
        () => gate(isKids: true),
        () => gate(identityKey: 'owner:other'),
        () => gate(adultAllowed: true),
        () => gate(sourceNsfw: true),
      ]) {
        var current = gate();
        final out = await resolve(
          gateFn: () => current,
          fetch: (_) async {
            current = flip();
            return detail();
          },
        );
        expect(out.decision, ContinueDecision.blocked);
      }
    });

    test('fetch failure and timeout fall back to Detail',
        () async {
      final failed = await resolve(
        fetch: (_) async => throw StateError('boom'),
      );
      expect(failed.decision, ContinueDecision.detail);
      expect(failed.detail, isNull);
      final never = Completer<MediaDetail>();
      final timedOut = await resolve(
        fetch: (_) => never.future,
        timeout: const Duration(milliseconds: 50),
      );
      expect(timedOut.decision, ContinueDecision.detail);
      expect(timedOut.classification, ContinueClassification.unknown);
    });

    test('reading type, unavailable and unmatched episodes '
        'stay on Detail', () async {
      final manga = await resolve(
        fetch: (_) async => detail(type: ProviderType.manga),
      );
      expect(manga.decision, ContinueDecision.detail);
      final unavailable = await resolve(
        fetch: (_) async => detail(
          episodes: [ep('e1', 1), ep('e2', 2, available: false)],
        ),
      );
      expect(unavailable.decision, ContinueDecision.detail);
      final unmatched = await resolve(
        episodeId: const EpisodeId('gone'),
        episodeNumber: 99,
      );
      expect(unmatched.decision, ContinueDecision.detail);
    });

    test('LOW-2: duplicate episode ids narrow by saved number '
        'or fall back', () async {
      final narrowed = await resolve(
        fetch: (_) async =>
            detail(episodes: [ep('x', 1), ep('x', 2)]),
        episodeId: const EpisodeId('x'),
        episodeNumber: 2,
      );
      expect(narrowed.decision, ContinueDecision.play);
      expect(narrowed.episodeIndex, 1);
      final ambiguous = await resolve(
        fetch: (_) async =>
            detail(episodes: [ep('x', 1), ep('x', 2)]),
        episodeId: const EpisodeId('x'),
        episodeNumber: null,
      );
      expect(ambiguous.decision, ContinueDecision.detail);
    });

    test('incomplete entry / gone source / unready player '
        'fall back without guessing', () async {
      expect(
        (await resolve(entryComplete: false)).decision,
        ContinueDecision.detail,
      );
      expect(
        (await resolve(sourceInstalled: false)).decision,
        ContinueDecision.detail,
      );
      expect(
        (await resolve(playerReady: false)).decision,
        ContinueDecision.detail,
      );
    });
  });

  group('ContinueTapGuard (LOW-3)', () {
    test('second tap during resolve or open player is refused',
        () async {
      final guard = ContinueTapGuard();
      expect(guard.tryBeginResolve(), isTrue);
      expect(guard.tryBeginResolve(), isFalse);
      guard.endResolve();
      final route = Completer<void>();
      guard.trackPlayer(route.future);
      expect(guard.busy, isTrue);
      expect(guard.tryBeginResolve(), isFalse);
      route.complete();
      await Future<void>.delayed(Duration.zero);
      expect(guard.busy, isFalse);
      expect(guard.tryBeginResolve(), isTrue);
      guard.endResolve();
    });

    test('player route error frees the guard', () async {
      final guard = ContinueTapGuard();
      final route = Completer<void>();
      guard.trackPlayer(route.future);
      route.completeError(StateError('route gone'));
      await Future<void>.delayed(Duration.zero);
      expect(guard.busy, isFalse);
    });
  });
}
