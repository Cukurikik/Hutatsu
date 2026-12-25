// Siklus162 durian: a digest alert collected in a sweep whose
// emit is suppressed by the identity gate (profile switch,
// incognito, unreadable emit policy) never reached the tray.
// When setCount also failed, the siklus161 unpersisted-alert
// memory still held, so the next sweep never re-collected it
// in-process and the episode was lost from the tray for good
// even though its count was never persisted. A suppressed
// emit must release that memory for exactly the collected
// count; a digest that actually showed, or a count that
// persisted, behaves exactly as before.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/notify/alert_digest.dart';
import 'package:hutatsu/core/notify/episode_alert_log.dart';
import 'package:hutatsu/core/notify/subscription_checker.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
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

DigestPolicy _policy(String profile, {bool incognito = false}) =>
    DigestPolicy(
      activeProfileId: ProfileId(profile),
      adultAllowed: true,
      incognito: incognito,
    );

void main() {
  late Directory dir;
  late _FlakyStore store;
  late _CountingLog log;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('subcheck162');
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

  // Policy answers in order: collect, emit, collect, emit...
  // The last answer repeats.
  SubscriptionChecker checkerWith(List<DigestPolicy Function()> answers) {
    var i = 0;
    final repo = _Router({'ani:one|https://one.test/1': 3});
    return SubscriptionChecker(repo, store, log)
      ..digestPolicy = () =>
          answers[i < answers.length ? i++ : answers.length - 1]();
  }

  test('profile switch at emit plus setCount throw re-collects',
      () async {
    final checker = checkerWith([
      () => _policy('p1'),
      () => _policy('p2'),
      () => _policy('p1'),
    ]);
    store.failures = 1;

    await checker.checkAll();
    expect(log.recorded, [3]);
    expect(countOf(), 1);

    // The digest never showed under p1, so the next p1 sweep
    // collects it again instead of treating it as alerted.
    await checker.checkAll();
    expect(log.recorded, [3, 3]);
    expect(countOf(), 3);
  });

  test('incognito at emit plus setCount throw re-collects', () async {
    final checker = checkerWith([
      () => _policy('p1'),
      () => _policy('p1', incognito: true),
      () => _policy('p1'),
    ]);
    store.failures = 1;

    await checker.checkAll();
    expect(log.recorded, [3]);
    expect(countOf(), 1);

    await checker.checkAll();
    expect(log.recorded, [3, 3]);
    expect(countOf(), 3);
  });

  test('unreadable emit policy plus setCount throw re-collects',
      () async {
    final checker = checkerWith([
      () => _policy('p1'),
      () => throw StateError('profile store not ready'),
      () => _policy('p1'),
    ]);
    store.failures = 1;

    await checker.checkAll();
    expect(log.recorded, [3]);
    expect(countOf(), 1);

    await checker.checkAll();
    expect(log.recorded, [3, 3]);
    expect(countOf(), 3);
  });

  test('a digest that showed does not re-collect on setCount throw',
      () async {
    final checker = checkerWith([() => _policy('p1')]);
    store.failures = 1;

    await checker.checkAll();
    expect(log.recorded, [3]);
    expect(countOf(), 1);

    await checker.checkAll();
    expect(log.recorded, [3]);
    expect(countOf(), 3);
  });

  test('suppressed emit with persisted count stays terminal', () async {
    final checker = checkerWith([
      () => _policy('p1'),
      () => _policy('p2'),
      () => _policy('p1'),
    ]);

    await checker.checkAll();
    expect(log.recorded, [3]);
    expect(countOf(), 3);

    await checker.checkAll();
    expect(log.recorded, [3]);
    expect(countOf(), 3);
  });
}
