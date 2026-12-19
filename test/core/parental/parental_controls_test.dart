import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/chapter_download_store.dart';
import 'package:hutatsu/core/download/chapter_downloader.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/parental/parental_controls.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _FakeRepo implements SourceRepository {
  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ParentalFacts facts({
  bool identityLoaded = true,
  bool isKids = true,
  bool incognito = false,
  DateTime? now,
  int used = 0,
  String? titleId,
  String? sourceId,
  ParentalAgeRating rating = ParentalAgeRating.all,
}) => ParentalFacts(
  identityLoaded: identityLoaded,
  isKids: isKids,
  incognito: incognito,
  now: now ?? DateTime(2026, 12, 19, 10),
  usedMinutesToday: used,
  titleId: titleId,
  sourceId: sourceId,
  contentAgeRating: rating,
);

void main() {
  group('opt-in default', () {
    test('disabled policy restricts nothing once identity loaded', () {
      for (final action in ParentalAction.values) {
        expect(
          parentalEvaluate(ParentalPolicy.disabled, facts(), action),
          isNull,
        );
      }
    });

    test('unloaded identity is strictest even when policy disabled', () {
      for (final action in ParentalAction.values) {
        expect(
          parentalEvaluate(
            ParentalPolicy.disabled,
            facts(identityLoaded: false),
            action,
          ),
          ParentalBlock.identityNotLoaded,
        );
      }
    });
  });

  group('fail-closed decode', () {
    test('malformed stored policies decode to strictest', () {
      final bad = <Object?>[
        null,
        'enabled',
        {'v': 1, 'enabled': 'yes'},
        {'v': 2, 'enabled': false},
        {
          'v': 1,
          'enabled': true,
          'dailyLimitMinutes': -5,
          'windowStartMinute': null,
          'windowEndMinute': null,
          'whitelistEnabled': false,
          'whitelistTitleIds': <String>[],
          'whitelistSourceIds': <String>[],
          'blockDownloads': false,
          'blockExtensions': false,
          'maxAgeYears': null,
          'reportEnabled': false,
        },
        {
          'v': 1,
          'enabled': true,
          'dailyLimitMinutes': null,
          'windowStartMinute': 600,
          'windowEndMinute': 600,
          'whitelistEnabled': false,
          'whitelistTitleIds': <String>[],
          'whitelistSourceIds': <String>[],
          'blockDownloads': false,
          'blockExtensions': false,
          'maxAgeYears': null,
          'reportEnabled': false,
        },
      ];
      for (final raw in bad) {
        final policy = ParentalPolicy.fromJson(raw);
        expect(policy.enabled, isTrue);
        expect(policy.dailyLimitMinutes, 0);
        expect(policy.blockDownloads, isTrue);
        expect(policy.blockExtensions, isTrue);
      }
    });

    test('round-trip preserves a parent-set policy', () {
      const policy = ParentalPolicy(
        enabled: true,
        dailyLimitMinutes: 60,
        windowStartMinute: 480,
        windowEndMinute: 1200,
        whitelistEnabled: true,
        whitelistTitleIds: {'title-a'},
        blockDownloads: true,
        maxAgeRating: ParentalAgeRating.seven,
        reportEnabled: true,
      );
      final decoded = ParentalPolicy.fromJson(policy.toJson());
      expect(decoded.dailyLimitMinutes, 60);
      expect(decoded.whitelistTitleIds, {'title-a'});
      expect(decoded.maxAgeRating, ParentalAgeRating.seven);
      expect(decoded.blockExtensions, isFalse);
    });
  });

  group('enforcement', () {
    const policy = ParentalPolicy(
      enabled: true,
      dailyLimitMinutes: 60,
      windowStartMinute: 480,
      windowEndMinute: 1200,
      blockDownloads: true,
      blockExtensions: true,
      maxAgeRating: ParentalAgeRating.seven,
    );

    test('incognito cannot bypass any block', () {
      expect(
        parentalEvaluate(
          policy,
          facts(incognito: true),
          ParentalAction.download,
        ),
        ParentalBlock.downloadsBlocked,
      );
      expect(
        parentalEvaluate(
          policy,
          facts(incognito: true),
          ParentalAction.extension,
        ),
        ParentalBlock.extensionsBlocked,
      );
      expect(
        parentalEvaluate(
          policy,
          facts(incognito: true, used: 60),
          ParentalAction.watch,
        ),
        ParentalBlock.dailyLimitReached,
      );
    });

    test('window and daily limit', () {
      expect(
        parentalEvaluate(
          policy,
          facts(now: DateTime(2026, 12, 19, 7, 59)),
          ParentalAction.watch,
        ),
        ParentalBlock.outsideAllowedWindow,
      );
      expect(
        parentalEvaluate(policy, facts(used: 59), ParentalAction.watch),
        isNull,
      );
      expect(
        parentalEvaluate(policy, facts(used: 60), ParentalAction.watch),
        ParentalBlock.dailyLimitReached,
      );
    });

    test('midnight-wrapping window', () {
      const night = ParentalPolicy(
        enabled: true,
        windowStartMinute: 1200,
        windowEndMinute: 420,
      );
      expect(
        parentalEvaluate(
          night,
          facts(now: DateTime(2026, 12, 19, 23)),
          ParentalAction.watch,
        ),
        isNull,
      );
      expect(
        parentalEvaluate(
          night,
          facts(now: DateTime(2026, 12, 19, 12)),
          ParentalAction.watch,
        ),
        ParentalBlock.outsideAllowedWindow,
      );
    });

    test('age gate blocks above-ceiling and unknown ratings', () {
      expect(
        parentalEvaluate(
          policy,
          facts(rating: ParentalAgeRating.thirteen),
          ParentalAction.watch,
        ),
        ParentalBlock.ageGate,
      );
      expect(
        parentalEvaluate(
          policy,
          facts(rating: ParentalAgeRating.unknown),
          ParentalAction.watch,
        ),
        ParentalBlock.ageGate,
      );
      expect(
        parentalEvaluate(
          policy,
          facts(rating: ParentalAgeRating.seven),
          ParentalAction.watch,
        ),
        isNull,
      );
    });

    test('whitelist is fail-closed including empty and missing ids', () {
      const empty = ParentalPolicy(enabled: true, whitelistEnabled: true);
      expect(
        parentalEvaluate(empty, facts(titleId: 'a'), ParentalAction.watch),
        ParentalBlock.notWhitelisted,
      );
      const listed = ParentalPolicy(
        enabled: true,
        whitelistEnabled: true,
        whitelistTitleIds: {'a'},
        whitelistSourceIds: {'src-1'},
      );
      expect(
        parentalEvaluate(
          listed,
          facts(titleId: 'a', sourceId: 'src-1'),
          ParentalAction.watch,
        ),
        isNull,
      );
      expect(
        parentalEvaluate(
          listed,
          facts(titleId: 'a', sourceId: 'src-2'),
          ParentalAction.watch,
        ),
        ParentalBlock.notWhitelisted,
      );
      expect(
        parentalEvaluate(listed, facts(), ParentalAction.download),
        ParentalBlock.notWhitelisted,
      );
    });
  });

  group('session', () {
    test('profile switch resets session; clock games do not refund', () {
      final session = ParentalSession();
      final morning = DateTime(2026, 12, 19, 10);
      session.start('kid-1', morning);
      session.tick(3600, morning);
      expect(session.usedMinutesToday, 60);
      // Clock moved backwards + negative elapsed: no refund.
      session.tick(-3600, DateTime(2026, 12, 18, 10));
      expect(session.usedMinutesToday, 60);
      // Next day rolls forward and resets.
      session.tick(60, DateTime(2026, 12, 20, 10));
      expect(session.usedMinutesToday, 1);
      // Profile switch: nothing carries over.
      session.start('kid-2', DateTime(2026, 12, 20, 11));
      expect(session.sessionSeconds, 0);
      expect(session.usedMinutesToday, 0);
      session.reset();
      expect(session.profileKey, isNull);
    });
  });

  group('parent PIN', () {
    test('hashed verifier: no plaintext anywhere, rate limited', () async {
      final verifier = await ParentalPinVerifier.create('1357');
      final json = jsonEncode(verifier.toJson());
      expect(json.contains('1357'), isFalse);
      expect(verifier.toString().contains('1357'), isFalse);
      expect(verifier.toString(), contains('redacted'));

      final ok = await verifier.verify('1357', 1000);
      expect(ok.ok, isTrue);

      var current = verifier;
      for (var i = 0; i < 5; i++) {
        final result = await current.verify('9999', 1000);
        expect(result.ok, isFalse);
        current = result.verifier;
      }
      // Locked out: even the correct PIN is refused.
      final locked = await current.verify('1357', 1000);
      expect(locked.ok, isFalse);
      // After lockout the correct PIN works again.
      final after = await current.verify('1357', 1000 + 300001);
      expect(after.ok, isTrue);
    });

    test('bad format and malformed verifier fail closed', () async {
      expect(ParentalPinVerifier.isValidPinFormat('123'), isFalse);
      expect(ParentalPinVerifier.isValidPinFormat('12a4'), isFalse);
      expect(
        () => ParentalPinVerifier.fromJson({'v': 1, 'salt': 'x'}),
        throwsFormatException,
      );
    });
  });

  group('local store + report', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('parental_test');
      Hive.init(dir.path);
      await ParentalControlsStore.init();
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('absent policy disabled, corrupt policy strictest', () async {
      final store = ParentalControlsStore();
      expect(store.policyFor('kid-1').enabled, isFalse);
      await Hive.box(ParentalControlsStore.boxName)
          .put('policy:kid-1', {'v': 1, 'enabled': 'maybe'});
      expect(store.policyFor('kid-1').dailyLimitMinutes, 0);
      expect(store.policyFor('bad:id').enabled, isTrue);
    });

    test('report is local counts only; incognito never records', () async {
      final store = ParentalControlsStore();
      await store.savePolicy(
        'kid-1',
        const ParentalPolicy(enabled: true, reportEnabled: true),
      );
      const report = ParentalDayReport(
        dayKey: '2026-12-19',
        minutesUsed: 42,
        sessions: 2,
      );
      await store.recordReport('kid-1', report, incognito: true);
      expect(store.reportsFor('kid-1'), isEmpty);
      await store.recordReport(
        'kid-1',
        report.recordBlock(ParentalBlock.dailyLimitReached),
        incognito: false,
      );
      final saved = store.reportsFor('kid-1').single;
      expect(saved.minutesUsed, 42);
      expect(saved.blocked[ParentalBlock.dailyLimitReached], 1);
      final json = jsonEncode(saved.toJson());
      expect(json.contains('title'), isFalse);
    });

    test('forgetProfile removes policy, pin and report', () async {
      final store = ParentalControlsStore();
      await store.savePolicy(
        'kid-1',
        const ParentalPolicy(enabled: true, reportEnabled: true),
      );
      await store.savePin('kid-1', await ParentalPinVerifier.create('2468'));
      await store.recordReport(
        'kid-1',
        const ParentalDayReport(dayKey: '2026-12-19'),
        incognito: false,
      );
      await store.forgetProfile('kid-1');
      expect(store.policyFor('kid-1').enabled, isFalse);
      expect(store.pinFor('kid-1'), isNull);
      expect(store.reportsFor('kid-1'), isEmpty);
    });
  });

  group('download seam', () {
    test('blocked or throwing parental gate queues nothing', () async {
      for (final gate in <bool Function()>[() => true, () => throw StateError('x')]) {
        final downloader = ChapterDownloader(
          _FakeRepo(),
          ChapterDownloadStore(),
          parentalDownloadBlocked: gate,
        );
        await downloader.enqueue(
          chapter: const Episode(id: EntityId('c1'), title: 'Bab 1', url: WebUrl('https://example.com/c1')),
          sourceId: const SourceId('src'),
          showId: const ShowId('show'),
          showTitle: 'Judul',
          mode: ContentMode.manga,
        );
        expect(downloader.inFlight, isEmpty);
      }
    });
  });
}
