// Siklus165 durian: the digest dedupe key is profile +
// sanitized title + number + reading, with no subscription
// identity. Two different subscriptions (different source/url)
// that share a display title and reach the same count collapse
// into ONE digest line: the total undercounts and the second
// show is never named in the tray, even though its alert log
// row and count write are correct. A duplicate of the SAME
// subscription must still merge fail-closed exactly as before.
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

DigestPolicy _policy() => const DigestPolicy(
      activeProfileId: ProfileId('p1'),
      adultAllowed: true,
    );

void main() {
  group('siklus165 digest dedupe keeps subscription identity', () {
    late Directory dir;
    late SubscriptionStore store;
    late _CountingLog log;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('subcheck165');
      Hive.init(dir.path);
      await SubscriptionStore.init();
      store = SubscriptionStore();
      log = _CountingLog();
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    Future<void> addSub(String sourceId, String url) => store.add(
          Subscription(
            sourceId: SourceId(sourceId),
            url: WebUrl(url),
            title: 'Same Title',
            lastCount: 1,
            mode: ContentMode.anime,
          ),
        );

    test('same title different subscriptions both reach the digest',
        () async {
      await addSub('ani:one', 'https://one.test/1');
      await addSub('ani:two', 'https://two.test/1');
      final titles = <String>[];
      final bodies = <String>[];
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async {
          titles.add(t);
          bodies.add(body);
        },
      );
      final checker = SubscriptionChecker(
        _Router({
          'ani:one|https://one.test/1': 3,
          'ani:two|https://two.test/1': 3,
        }),
        store,
        log,
      );
      checker.digestPolicy = _policy;
      checker.notificationService = svc;

      await checker.checkAll();
      expect(log.recorded, [3, 3]);
      expect(titles, ['2 new releases']);
      expect(bodies.single.split('\n'), hasLength(2));
      expect(
        store.all().map((s) => s.lastCount),
        everyElement(3),
      );
    });

    test('planner merges only the same subscription identity', () {
      DigestAlert alert(String sourceKey, {bool redact = false}) =>
          DigestAlert(
            profileId: const ProfileId('p1'),
            title: 'Same Title',
            number: 3,
            atMs: 1000,
            sourceKey: sourceKey,
            redactTitle: redact,
          );
      final two = planAlertDigest(
        [alert('ani:one|https://one.test/1'), alert('ani:two|https://two.test/1')],
        _policy(),
      );
      expect(two.total, 2);
      expect(two.lines, hasLength(2));

      // The same subscription twice still merges fail-closed:
      // the stricter redacted verdict wins, one generic line.
      final merged = planAlertDigest(
        [
          alert('ani:one|https://one.test/1'),
          alert('ani:one|https://one.test/1', redact: true),
        ],
        _policy(),
      );
      expect(merged.total, 1);
      expect(merged.lines.single.title, 'New episode');

      // No identity supplied keeps the old title dedupe exactly.
      final legacy = planAlertDigest(
        [alert(''), alert('')],
        _policy(),
      );
      expect(legacy.total, 1);
    });
  });
}
