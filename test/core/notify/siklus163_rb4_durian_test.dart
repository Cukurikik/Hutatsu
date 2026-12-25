// Siklus163 durian: showAlertDigest best-effort (siklus145)
// swallows an internal init/plugin throw and returns void, and
// the checker set digestShown before the await, so a digest
// that never reached the tray counted as shown. When setCount
// also failed, the siklus161 unpersisted-alert memory held and
// the next sweep never re-collected it in-process: the episode
// was lost from the tray for good even though it never showed
// and its count was never persisted. The emit result must be
// honest: shown, an empty plan and a platform with no tray
// surface stay terminal exactly as before, an internal failure
// releases the memory for exactly the collected count so the
// next sweep re-collects.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/notify/alert_digest.dart';
import 'package:hutatsu/core/notify/episode_alert_log.dart';
import 'package:hutatsu/core/notify/notification_service.dart';
import 'package:hutatsu/core/notify/subscription_checker.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Router implements CatalogueRepository {
  _Router(this.counts);
  final Map<String, int> counts;

  @override
  Future<List<Episode>> episodes(
    WebUrl url, {
    String category = 'sub',
    SourceId? sourceId,
  }) async {
    final n = counts['$sourceId|$url'] ?? 0;
    return [
      for (var i = 0; i < n; i++)
        Episode(
          id: EntityId('$i'),
          number: i + 1,
          title: 'Ep $i',
          url: WebUrl('$url/ep/$i'),
        ),
    ];
  }

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FlakyStore extends SubscriptionStore {
  int failures = 0;

  @override
  Future<void> setCount(SourceId sourceId, WebUrl url, int count) async {
    if (failures > 0) {
      failures--;
      throw StateError('box broken');
    }
    return super.setCount(sourceId, url, count);
  }
}

class _CountingLog extends EpisodeAlertLog {
  _CountingLog() : super(AnnouncementStore());
  final recorded = <int>[];

  @override
  Future<void> record({
    required SourceId sourceId,
    required WebUrl url,
    required String title,
    required int number,
    required ContentMode mode,
    ImageUrl? cover,
    Map<String, String>? coverHeaders,
    DateTime? at,
  }) async {
    recorded.add(number);
  }
}

DigestPolicy _policy(String profile) => DigestPolicy(
      activeProfileId: ProfileId(profile),
      adultAllowed: true,
      incognito: false,
    );

DigestPlan _plan() => const DigestPlan(
      lines: [DigestLine(title: 'My Show', number: 3, reading: false)],
      overflow: 0,
      suppressedOtherProfile: 0,
      suppressedAdult: 0,
      suppressedIncognito: 0,
    );

void main() {
  group('siklus163 showAlertDigest honest result', () {
    test('initializer throw but plugin shows reports shown', () async {
      // init() is best-effort on its own (siklus150): when the
      // plugin show still lands, the digest did reach the tray.
      var calls = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async => throw StateError('channel dead'),
        pluginShow: (id, t, body, details, payload) async => calls++,
      );
      expect(await svc.showAlertDigest(_plan()), isTrue);
      expect(calls, 1);
    });

    test('plugin show throw reports not shown', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async =>
            throw StateError('channel dead'),
      );
      expect(await svc.showAlertDigest(_plan()), isFalse);
    });

    test('shown, empty plan and no-surface platform stay terminal',
        () async {
      final shownSvc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async {},
      );
      expect(await shownSvc.showAlertDigest(_plan()), isTrue);
      expect(
        await shownSvc.showAlertDigest(
          const DigestPlan(
            lines: [],
            overflow: 0,
            suppressedOtherProfile: 0,
            suppressedAdult: 0,
            suppressedIncognito: 0,
          ),
        ),
        isTrue,
      );
      final linuxSvc = NotificationService.withPlatform(
        const PlatformInfo.linux(),
        initializer: () async => throw StateError('must not run'),
        pluginShow: (id, t, body, details, payload) async {},
      );
      expect(await linuxSvc.showAlertDigest(_plan()), isTrue);
    });
  });

  group('siklus163 checker re-collects a failed digest emit', () {
    late Directory dir;
    late _FlakyStore store;
    late _CountingLog log;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('subcheck163');
      Hive.init(dir.path);
      await SubscriptionStore.init();
      store = _FlakyStore();
      log = _CountingLog();
      await store.add(
        Subscription(
          sourceId: SourceId('ani:one'),
          url: WebUrl('https://one.test/1'),
          title: 'A Show',
          lastCount: 1,
          mode: ContentMode.anime,
        ),
      );
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    int countOf() => store.all().single.lastCount;

    SubscriptionChecker checkerWith(NotificationService svc) {
      final repo = _Router({'ani:one|https://one.test/1': 3});
      final checker = SubscriptionChecker(repo, store, log);
      checker.digestPolicy = () => _policy('p1');
      checker.notificationService = svc;
      return checker;
    }

    test('digest plugin failure plus setCount throw re-collects',
        () async {
      var pluginCalls = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async {
          pluginCalls++;
          if (pluginCalls == 1) throw StateError('channel dead');
        },
      );
      final checker = checkerWith(svc);
      store.failures = 1;

      await checker.checkAll();
      expect(log.recorded, [3]);
      expect(countOf(), 1);
      expect(pluginCalls, 1);

      // The digest never showed, so the next sweep collects it
      // again instead of treating it as alerted.
      await checker.checkAll();
      expect(log.recorded, [3, 3]);
      expect(countOf(), 3);
      expect(pluginCalls, 2);
    });

    test('digest shown does not re-collect on setCount throw', () async {
      var pluginCalls = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async => pluginCalls++,
      );
      final checker = checkerWith(svc);
      store.failures = 1;

      await checker.checkAll();
      expect(log.recorded, [3]);
      expect(countOf(), 1);

      await checker.checkAll();
      expect(log.recorded, [3]);
      expect(countOf(), 3);
      expect(pluginCalls, 1);
    });

    test('digest failure with persisted count stays terminal', () async {
      var pluginCalls = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async {
          pluginCalls++;
          throw StateError('channel dead');
        },
      );
      final checker = checkerWith(svc);

      await checker.checkAll();
      expect(log.recorded, [3]);
      expect(countOf(), 3);

      await checker.checkAll();
      expect(log.recorded, [3]);
      expect(countOf(), 3);
      expect(pluginCalls, 1);
    });
  });
}
