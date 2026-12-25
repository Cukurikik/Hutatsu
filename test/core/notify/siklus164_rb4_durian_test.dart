// Siklus164 durian: jalur per-show non-digest adalah cermin
// residual163. showNewEpisode best-effort (siklus148)
// menelan throw init/plugin dan kembali void, dan checker
// menyetel alerted=true sesudahnya, lalu menulis log dan
// mempersist count: alert yang tidak pernah sampai tray
// dianggap tampil dan episode hilang selamanya (bila
// setCount ikut gagal, ingatan siklus161 menahan alert
// ulang). Hasil tampil harus jujur: sukses dan platform
// tanpa permukaan tetap terminal persis seperti sebelumnya,
// kegagalan internal tidak menulis log, tidak mempersist
// count, dan sweep berikut alert ulang.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/episode.dart';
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

void main() {
  group('siklus164 showNewEpisode honest result', () {
    test('initializer throw but plugin shows reports shown', () async {
      var calls = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async => throw StateError('channel dead'),
        pluginShow: (id, t, body, details, payload) async => calls++,
      );
      expect(
        await svc.showNewEpisode(
          id: const EntityNumericId(7),
          title: 'Halo',
          episode: 3,
        ),
        isTrue,
      );
      expect(calls, 1);
    });

    test('plugin show throw reports not shown', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async =>
            throw StateError('channel dead'),
      );
      expect(
        await svc.showNewEpisode(
          id: const EntityNumericId(7),
          title: 'Halo',
          episode: 3,
        ),
        isFalse,
      );
    });

    test('shown and no-surface platform stay terminal', () async {
      final shownSvc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async {},
      );
      expect(
        await shownSvc.showNewEpisode(
          id: const EntityNumericId(7),
          title: 'Halo',
          episode: 3,
        ),
        isTrue,
      );
      final linuxSvc = NotificationService.withPlatform(
        const PlatformInfo.linux(),
        initializer: () async => throw StateError('must not run'),
        pluginShow: (id, t, body, details, payload) async {},
      );
      expect(
        await linuxSvc.showNewEpisode(
          id: const EntityNumericId(7),
          title: 'Halo',
          episode: 3,
        ),
        isTrue,
      );
    });
  });

  group('siklus164 checker per-show failed alert retries', () {
    late Directory dir;
    late SubscriptionStore store;
    late _CountingLog log;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('subcheck164');
      Hive.init(dir.path);
      await SubscriptionStore.init();
      store = SubscriptionStore();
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
      checker.notificationService = svc;
      return checker;
    }

    test('plugin failure keeps count stale and re-alerts', () async {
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

      await checker.checkAll();
      expect(pluginCalls, 1);
      expect(log.recorded, isEmpty);
      expect(countOf(), 1);

      await checker.checkAll();
      expect(pluginCalls, 2);
      expect(log.recorded, [3]);
      expect(countOf(), 3);
    });

    test('shown alert persists count exactly once', () async {
      var pluginCalls = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async => pluginCalls++,
      );
      final checker = checkerWith(svc);

      await checker.checkAll();
      expect(pluginCalls, 1);
      expect(log.recorded, [3]);
      expect(countOf(), 3);

      await checker.checkAll();
      expect(pluginCalls, 1);
      expect(log.recorded, [3]);
      expect(countOf(), 3);
    });
  });
}
