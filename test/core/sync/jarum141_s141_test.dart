// jarum141: PersonalAnnotationStore atas box
// personal_annotation_sync_v1 yang terbuka tipe asing tidak
// boleh throw HiveError mentah. Doc isOptedIn: every doubt
// answers false; originId tertutup unopened; operasi async
// yang tak tersimpan harus SyncException, box asing utuh.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/sync/personal_annotation_sync.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

void main() {
  late Directory dir;

  PersonalAnnotationStore store() => PersonalAnnotationStore(
        gate: () => const SyncGateState(
          userId: 'user-1',
          hasAccessToken: true,
          identityLoaded: true,
          incognito: false,
          isGuest: false,
        ),
        currentProfileId: () => 'profile-1',
        now: () => DateTime.fromMillisecondsSinceEpoch(1766000000000),
      );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum141');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Matcher syncUnavailable() => throwsA(
        isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable'),
      );

  group('jarum141 personal_annotation_sync_v1 tipe asing fail-closed', () {
    test(
        'Box<String> asing: baca sinkron fail-closed, async '
        'SyncException, box utuh', () async {
      final foreign =
          await Hive.openBox<String>(PersonalAnnotationStore.boxName);
      await foreign.put('foreign', 'keep');
      final s = store();

      expect(s.isOptedIn('mylist'), isFalse);
      expect(s.originId, 'unopened');
      await expectLater(s.setOptIn('mylist', true), syncUnavailable());
      await expectLater(s.annotation('mylist', 'item-1'), syncUnavailable());
      await expectLater(
        s.setRating('mylist', 'item-1', 4.5),
        syncUnavailable(),
      );
      await expectLater(s.exportWire('mylist', 'item-1'), syncUnavailable());
      await expectLater(s.purgeAccount('user-1'), syncUnavailable());
      await expectLater(
        s.purgeProfile('user-1', 'profile-1'),
        syncUnavailable(),
      );
      expect(foreign.get('foreign'), 'keep');
      expect(foreign.length, 1);
    });

    test('dynamic sah: opt-in + rating + annotation + origin utuh',
        () async {
      final s = store();
      await s.setOptIn('mylist', true);
      expect(s.isOptedIn('mylist'), isTrue);
      expect(s.isOptedIn('history'), isFalse);
      final written = await s.setRating('mylist', 'item-1', 4.5);
      expect(written.visibleRating, 4.5);
      final read = await s.annotation('mylist', 'item-1');
      expect(read?.visibleRating, 4.5);
      final origin = s.originId;
      expect(origin, isNot('unopened'));
      expect(s.originId, origin);
      expect(await s.exportWire('mylist', 'item-1'), isNotNull);
    });

    test('Box<Object?> dan Box<Object> terbaca-tertulis', () async {
      final s = store();
      await Hive.openBox<Object?>(PersonalAnnotationStore.boxName);
      await s.setOptIn('mylist', true);
      expect(s.isOptedIn('mylist'), isTrue);
      await s.setRating('mylist', 'item-1', 3.5);
      expect((await s.annotation('mylist', 'item-1'))?.visibleRating, 3.5);
      await Hive.close();
      Hive.init(dir.path);

      await Hive.openBox<Object>(PersonalAnnotationStore.boxName);
      await s.setOptIn('mylist', true);
      expect(s.isOptedIn('mylist'), isTrue);
      await s.setRating('mylist', 'item-1', 5);
      expect((await s.annotation('mylist', 'item-1'))?.visibleRating, 5);
    });
  });
}
