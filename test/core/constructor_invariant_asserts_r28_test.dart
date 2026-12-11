import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_repo.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_source_info.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_update.dart';
import 'package:hutatsu/core/discord/discord_presence.dart';
import 'package:hutatsu/core/error/failure.dart';
import 'package:hutatsu/core/mihon/mihon_source_info.dart';
import 'package:hutatsu/core/mihon/mihon_update.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/update/update_service.dart';
import 'package:hutatsu/core/zmode/metadata_filters.dart';

// Round 28: constructor invariant asserts on selected core value classes.
// Asserts are debug/test only (stripped in release), so each invariant is
// proven both ways here: a violating construction throws AssertionError,
// and the boundary values existing callers actually produce construct fine
// (including the sentinels: 0 = unknown episode/versionCode/apkSize, null =
// no rank/score). Bad values go through variables so the const constructors
// are invoked at runtime, where the assert can fire.

AniyomiRepoEntry _entry() => AniyomiRepoEntry(
      name: 'Src',
      pkg: 'p.src',
      apk: 'src.apk',
      lang: 'en',
      version: '1.0',
      code: 2,
      nsfw: false,
      sources: const [],
      repoBaseUrl: const RepoUrl('https://example.invalid'),
    );

void main() {
  group('RateLimitedFailure.seconds is the clamped 1..3600 wait', () {
    test('outside the clamp throws', () {
      final zero = 0;
      final over = 3601;
      expect(
        () => RateLimitedFailure(seconds: zero, cause: StateError('x')),
        throwsAssertionError,
      );
      expect(
        () => RateLimitedFailure(seconds: over, cause: StateError('x')),
        throwsAssertionError,
      );
    });

    test('clamp boundaries construct', () {
      expect(RateLimitedFailure(seconds: 1, cause: StateError('x')).seconds, 1);
      expect(
        RateLimitedFailure(seconds: 3600, cause: StateError('x')).seconds,
        3600,
      );
    });
  });

  group('extension updates only exist when available > installed', () {
    test('MihonUpdate equal or negative codes throw', () {
      final equal = 20;
      final negative = -1;
      expect(
        () => MihonUpdate(
          pkg: 'p',
          name: 'P',
          installedCode: equal,
          availableCode: equal,
          availableVersion: '1.0',
          entry: _entry(),
        ),
        throwsAssertionError,
      );
      expect(
        () => MihonUpdate(
          pkg: 'p',
          name: 'P',
          installedCode: negative,
          availableCode: 1,
          availableVersion: '1.0',
          entry: _entry(),
        ),
        throwsAssertionError,
      );
    });

    test('AniyomiUpdate downgrade throws, upgrade constructs', () {
      final from = 21;
      final to = 20;
      expect(
        () => AniyomiUpdate(
          pkg: 'p',
          name: 'P',
          installedCode: from,
          availableCode: to,
          availableVersion: '1.0',
          entry: _entry(),
        ),
        throwsAssertionError,
      );
      final ok = AniyomiUpdate(
        pkg: 'p',
        name: 'P',
        installedCode: 0,
        availableCode: 1,
        availableVersion: '1.0',
        entry: _entry(),
      );
      expect(ok.availableCode, greaterThan(ok.installedCode));
    });
  });

  group('source versionCode is 0 when unknown, never negative', () {
    test('negative throws for both bridges', () {
      final bad = -1;
      expect(
        () => MihonSourceInfo(
          id: const EntityNumericId(1),
          name: 'S',
          lang: 'en',
          baseUrl: const BaseUrl(''),
          pkg: 'p',
          nsfw: false,
          versionCode: bad,
        ),
        throwsAssertionError,
      );
      expect(
        () => AniyomiSourceInfo(
          id: const EntityNumericId(1),
          name: 'S',
          lang: 'en',
          baseUrl: const BaseUrl(''),
          pkg: 'p',
          nsfw: false,
          versionCode: bad,
        ),
        throwsAssertionError,
      );
    });

    test('default 0 constructs', () {
      const m = MihonSourceInfo(
        id: EntityNumericId(1),
        name: 'S',
        lang: 'en',
        baseUrl: BaseUrl(''),
        pkg: 'p',
        nsfw: false,
      );
      expect(m.versionCode, 0);
    });
  });

  group('schedule entries', () {
    test('AiringEntry negative episode throws, 0 sentinel constructs', () {
      final bad = -1;
      AiringEntry build(int episode) => AiringEntry(
            malId: null,
            title: 'T',
            coverUrl: null,
            episode: episode,
            airsAtLocal: DateTime(2026),
            format: 'TV',
          );
      expect(() => build(bad), throwsAssertionError);
      expect(build(0).episode, 0);
      expect(build(1).episode, 1);
    });

    test('ComingSoonEntry rank 0 or negative throws, null/positive fine', () {
      final zero = 0;
      final negative = -3;
      ComingSoonEntry build(int? rank) => ComingSoonEntry(
            tmdbId: const TmdbId(1),
            isTv: false,
            title: 'T',
            posterUrl: null,
            releaseDate: null,
            rank: rank,
          );
      expect(() => build(zero), throwsAssertionError);
      expect(() => build(negative), throwsAssertionError);
      expect(build(null).rank, isNull);
      expect(build(14).rank, 14);
    });
  });

  group('0..100 scales', () {
    test('MetaFilters.minScore outside throws, boundaries fine', () {
      final over = 101;
      final under = -1;
      expect(() => MetaFilters(minScore: over), throwsAssertionError);
      expect(() => MetaFilters(minScore: under), throwsAssertionError);
      expect(const MetaFilters(minScore: 0).minScore, 0);
      expect(const MetaFilters(minScore: 100).minScore, 100);
      expect(const MetaFilters().minScore, isNull);
    });

    test('MediaTag.rank outside throws, boundaries fine', () {
      final over = 101;
      expect(() => MediaTag(name: 't', rank: over), throwsAssertionError);
      expect(const MediaTag(name: 't', rank: 0).rank, 0);
      expect(const MediaTag(name: 't', rank: 100).rank, 100);
      expect(const MediaTag(name: 't').rank, isNull);
    });
  });

  group('counts and epoch ms are never negative', () {
    test('Subscription lastCount/updatedAt', () {
      final bad = -1;
      Subscription build({int lastCount = 0, int? updatedAt}) => Subscription(
            sourceId: const SourceId('s'),
            url: const WebUrl('https://example.invalid'),
            title: 'T',
            lastCount: lastCount,
            updatedAt: updatedAt,
          );
      expect(() => build(lastCount: bad), throwsAssertionError);
      expect(() => build(updatedAt: bad), throwsAssertionError);
      expect(build().lastCount, 0);
      expect(build(lastCount: 12, updatedAt: 0).updatedAt, 0);
    });

    test('UpdateInfo.apkSize', () {
      final bad = -1;
      UpdateInfo build(int apkSize) => UpdateInfo(
            version: '1.0',
            notes: '',
            apkUrl: const DownloadUrl('https://example.invalid/app.apk'),
            assetName: 'app.apk',
            apkSize: apkSize,
          );
      expect(() => build(bad), throwsAssertionError);
      expect(build(0).apkSize, 0);
    });
  });

  group('DiscordActivity', () {
    test('unknown type throws, documented types construct', () {
      final bad = 1;
      expect(
        () => DiscordActivity(name: 'Hutatsu', type: bad),
        throwsAssertionError,
      );
      for (final type in [0, 2, 3]) {
        expect(DiscordActivity(name: 'Hutatsu', type: type).type, type);
      }
    });

    test('end before start throws, equal and open-ended construct', () {
      final start = 2000;
      final end = 1000;
      expect(
        () => DiscordActivity(name: 'Hutatsu', startMs: start, endMs: end),
        throwsAssertionError,
      );
      expect(
        const DiscordActivity(name: 'Hutatsu', startMs: 1000, endMs: 1000)
            .endMs,
        1000,
      );
      expect(const DiscordActivity(name: 'Hutatsu', startMs: 1000).endMs,
          isNull);
    });
  });

  group('CloudStream plugin versions are never negative', () {
    test('CsPluginMeta.version', () {
      final bad = -1;
      expect(
        () => CsPluginMeta(
          internalName: 'P',
          name: 'P',
          url: const WebUrl('https://example.invalid/p.cs3'),
          version: bad,
        ),
        throwsAssertionError,
      );
      const ok = CsPluginMeta(
        internalName: 'P',
        name: 'P',
        url: WebUrl('https://example.invalid/p.cs3'),
        version: 1,
      );
      expect(ok.version, 1);
    });

    test('CsUpdate versions (0/0 missing-field fallback still constructs)',
        () {
      final bad = -1;
      expect(
        () => CsUpdate(
          internalName: 'P',
          name: 'P',
          url: const WebUrl('https://example.invalid/p.cs3'),
          installedVersion: bad,
          onlineVersion: 1,
        ),
        throwsAssertionError,
      );
      const fallback = CsUpdate(
        internalName: 'P',
        name: 'P',
        url: WebUrl('https://example.invalid/p.cs3'),
        installedVersion: 0,
        onlineVersion: 0,
      );
      expect(fallback.onlineVersion, 0);
    });
  });

  group('MediaItem / MediaDetail numeric fields', () {
    MediaItem item({int? score, int? subCount, int? dubCount, int? saved}) =>
        MediaItem(
          id: const EntityId('1'),
          title: 'T',
          url: const WebUrl('https://example.invalid'),
          type: ProviderType.anime,
          sourceId: const SourceId('s'),
          score: score,
          subCount: subCount,
          dubCount: dubCount,
          savedAtMs: saved,
        );

    test('MediaItem score range and counts', () {
      final over = 101;
      final bad = -1;
      expect(() => item(score: over), throwsAssertionError);
      expect(() => item(subCount: bad), throwsAssertionError);
      expect(() => item(dubCount: bad), throwsAssertionError);
      expect(() => item(saved: bad), throwsAssertionError);
      expect(item(score: 0).score, 0);
      expect(item(score: 100, subCount: 0, dubCount: 0, saved: 0).score, 100);
      expect(item().score, isNull);
    });

    test('MediaDetail score range and counts', () {
      final over = 101;
      final bad = -1;
      MediaDetail detail({
        int? score,
        int? durationMins,
        int? nextEpisode,
        int? popularity,
        int? favourites,
      }) =>
          MediaDetail(
            id: const EntityId('1'),
            title: 'T',
            url: const WebUrl('https://example.invalid'),
            type: ProviderType.anime,
            sourceId: const SourceId('s'),
            score: score,
            durationMins: durationMins,
            nextEpisode: nextEpisode,
            popularity: popularity,
            favourites: favourites,
          );
      expect(() => detail(score: over), throwsAssertionError);
      expect(() => detail(durationMins: bad), throwsAssertionError);
      expect(() => detail(nextEpisode: bad), throwsAssertionError);
      expect(() => detail(popularity: bad), throwsAssertionError);
      expect(() => detail(favourites: bad), throwsAssertionError);
      final ok = detail(
        score: 100,
        durationMins: 24,
        nextEpisode: 1,
        popularity: 0,
        favourites: 0,
      );
      expect(ok.score, 100);
      expect(detail().score, isNull);
    });
  });
}
