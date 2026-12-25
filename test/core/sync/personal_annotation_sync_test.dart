import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/sync/personal_annotation_sync.dart';
import 'package:hutatsu/core/sync/sync_engine.dart';
import 'package:hutatsu/core/sync/sync_store.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

import 'fake_sync_server.dart';

StampedPersonalValue<T> stamp<T>(
  T? value,
  int at, {
  String origin = 'dev-a',
  bool deleted = false,
}) => StampedPersonalValue<T>(
  value: value,
  updatedAtMs: at,
  originId: origin,
  deleted: deleted,
);

Map<String, dynamic> payloadWith(
  PersonalAnnotation annotation, {
  String title = 'A',
}) => {'title': title, kPersonalFieldsKey: annotation.toWire()};

SyncGateState gate({
  String? userId = 'user-1',
  bool incognito = false,
  bool guest = false,
  bool identity = true,
  bool token = true,
}) => SyncGateState(
  userId: userId,
  hasAccessToken: token,
  identityLoaded: identity,
  incognito: incognito,
  isGuest: guest,
);

void main() {
  group('normalisation caps', () {
    test('rating half-steps in range only, never clamped', () {
      expect(normalizePersonalRating(8.5), 8.5);
      expect(normalizePersonalRating(10), 10);
      expect(normalizePersonalRating(0), isNull);
      expect(normalizePersonalRating(8.3), isNull);
      expect(normalizePersonalRating(11), isNull);
      expect(normalizePersonalRating(double.nan), isNull);
      expect(normalizePersonalRating('9'), isNull);
    });

    test('note caps and unsafe characters reject explicitly', () {
      expect(normalizePersonalNote('  halo\n dunia '), 'halo\n dunia');
      expect(normalizePersonalNote('   '), isNull);
      expect(
        normalizePersonalNote('x' * (PersonalFieldLimits.maxNoteRunes + 1)),
        isNull,
      );
      expect(normalizePersonalNote('spoof\u202eflip'), isNull);
    });

    test('tags dedupe case-insensitively and cap count/length', () {
      expect(normalizePersonalTags([' Gym ', 'gym', 'Persona']), [
        'Gym',
        'Persona',
      ]);
      expect(
        normalizePersonalTags(
          List.generate(PersonalFieldLimits.maxTags + 1, (i) => 't$i'),
        ),
        isNull,
      );
      expect(
        normalizePersonalTags(['x' * (PersonalFieldLimits.maxTagRunes + 1)]),
        isNull,
      );
      expect(normalizePersonalTags(['ok', 3]), isNull);
    });
  });

  group('field-level LWW merge', () {
    test('different fields merge, same field takes the newer stamp', () {
      final local = PersonalAnnotation(
        rating: stamp<double>(9, 2000),
        note: stamp<String>('lama', 1000),
      );
      final remote = PersonalAnnotation(
        rating: stamp<double>(7, 1000, origin: 'dev-b'),
        note: stamp<String>('baru', 3000, origin: 'dev-b'),
        tags: stamp<List<String>>(['gym'], 1000, origin: 'dev-b'),
      );
      final merged = mergePersonalAnnotations(local, remote);
      expect(merged.visibleRating, 9);
      expect(merged.visibleNote, 'baru');
      expect(merged.visibleTags, ['gym']);
      // Order-independent convergence.
      expect(mergePersonalAnnotations(remote, local), merged);
    });

    test('tombstone beats older value; newer value re-adds deliberately', () {
      final deleted = PersonalAnnotation(
        note: stamp<String>(null, 2000, deleted: true),
      );
      final older = PersonalAnnotation(note: stamp<String>('lama', 1000));
      expect(mergePersonalAnnotations(deleted, older).visibleNote, isNull);
      expect(mergePersonalAnnotations(older, deleted).visibleNote, isNull);
      final readded = PersonalAnnotation(
        note: stamp<String>('lagi', 3000, origin: 'dev-b'),
      );
      expect(mergePersonalAnnotations(deleted, readded).visibleNote, 'lagi');
    });

    test('ties are deterministic: tombstone, then origin, both orders', () {
      final value = PersonalAnnotation(
        rating: stamp<double>(8, 1000, origin: 'dev-z'),
      );
      final tombstone = PersonalAnnotation(
        rating: stamp<double>(null, 1000, origin: 'dev-a', deleted: true),
      );
      expect(mergePersonalAnnotations(value, tombstone).visibleRating, isNull);
      expect(mergePersonalAnnotations(tombstone, value).visibleRating, isNull);

      final a = PersonalAnnotation(note: stamp<String>('a', 1000));
      final b = PersonalAnnotation(
        note: stamp<String>('b', 1000, origin: 'dev-b'),
      );
      expect(mergePersonalAnnotations(a, b).visibleNote, 'b');
      expect(mergePersonalAnnotations(b, a).visibleNote, 'b');
    });

    test('payload merge only when non-personal parts are identical', () {
      final local = payloadWith(
        PersonalAnnotation(rating: stamp<double>(9, 2000)),
      );
      final server = payloadWith(
        PersonalAnnotation(note: stamp<String>('srv', 2000, origin: 'dev-b')),
      );
      final merged = mergePersonalPayloads(local, server, nowMs: 100000);
      expect(merged, isNotNull);
      final annotation = personalAnnotationOf(merged, nowMs: 100000);
      expect(annotation?.visibleRating, 9);
      expect(annotation?.visibleNote, 'srv');

      final diverged = payloadWith(
        PersonalAnnotation(note: stamp<String>('srv', 2000, origin: 'dev-b')),
        title: 'B',
      );
      expect(mergePersonalPayloads(local, diverged, nowMs: 100000), isNull);
      expect(mergePersonalPayloads(local, null, nowMs: 100000), isNull);
    });

    test('remote parse drops invalid fields, keeps valid siblings', () {
      final parsed = personalAnnotationFromWire({
        'v': 1,
        'rating': {'value': 99, 'at': 1000, 'origin': 'dev-a'},
        'note': {'value': 'ok', 'at': 1000, 'origin': 'dev-a'},
        'future_field': {'value': 'x', 'at': 1000, 'origin': 'dev-a'},
      }, nowMs: 100000);
      expect(parsed?.visibleRating, isNull);
      expect(parsed?.visibleNote, 'ok');

      // A far-future stamp is poison and must not win LWW forever.
      final skewed = personalAnnotationFromWire({
        'v': 1,
        'note': {
          'value': 'masa depan',
          'at': 100000 + PersonalFieldLimits.maxFutureSkewMs + 1,
          'origin': 'dev-a',
        },
      }, nowMs: 100000);
      expect(skewed, isNull);
    });

    test('strict local validation rejects malformed personal fields', () {
      expect(
        () => validatePersonalFieldsInPayload({
          kPersonalFieldsKey: {
            'v': 1,
            'note': {
              'value': 'x',
              'deleted': true,
              'at': 1000,
              'origin': 'dev-a',
            },
          },
        }),
        throwsA(isA<SyncException>()),
      );
      expect(
        () => validatePersonalFieldsInPayload({
          kPersonalFieldsKey: {'v': 2},
        }),
        throwsA(isA<SyncException>()),
      );
    });
  });

  group('store opt-in, gate, scoping, purge', () {
    late Directory dir;
    late SyncGateState currentGate;
    late String profile;
    late int nowMs;
    late List<String?> identityCalls;
    late PersonalAnnotationStore store;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('personal_sync');
      Hive.init(dir.path);
      currentGate = gate();
      profile = 'default';
      nowMs = 100000;
      identityCalls = [];
      store = PersonalAnnotationStore(
        gate: () => currentGate,
        currentProfileId: () => profile,
        originId: 'dev-a',
        now: () => DateTime.fromMillisecondsSinceEpoch(nowMs),
        onIdentityChanged: (collection) async => identityCalls.add(collection),
        maxAnnotationsPerCollection: 2,
      );
      await PersonalAnnotationStore.init();
    });

    tearDown(() async {
      await Hive.deleteFromDisk();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    test('opt-in defaults OFF: no export, no remote import', () async {
      await store.setRating('mylist', 'item-1', 8);
      expect(store.isOptedIn('mylist'), isFalse);
      expect(await store.exportWire('mylist', 'item-1'), isNull);
      expect(
        await store.mergeRemote(
          'mylist',
          'item-1',
          PersonalAnnotation(note: stamp<String>('srv', 2000)),
        ),
        isNull,
      );
      expect((await store.annotation('mylist', 'item-1'))?.visibleNote, isNull);
    });

    test('opt-in per collection only, export carries tombstones', () async {
      await store.setOptIn('mylist', true);
      expect(store.isOptedIn('mylist'), isTrue);
      expect(store.isOptedIn('history'), isFalse);
      await store.setNote('mylist', 'item-1', 'catatan');
      nowMs += 1000;
      await store.clearField('mylist', 'item-1', PersonalField.note);
      final wire = await store.exportWire('mylist', 'item-1');
      expect(wire, isNotNull);
      final parsed = personalAnnotationFromWire(wire, nowMs: nowMs);
      expect(parsed?.note?.deleted, isTrue);
      expect(parsed?.visibleNote, isNull);
    });

    test('enabling and writing fail closed under incognito/guest/'
        'identity/signed-out; disabling never gated', () async {
      for (final blocked in [
        gate(incognito: true),
        gate(guest: true),
        gate(identity: false),
        gate(userId: null),
        gate(token: false),
      ]) {
        currentGate = blocked;
        await expectLater(
          store.setOptIn('mylist', true),
          throwsA(isA<SyncException>()),
        );
        await expectLater(
          store.setRating('mylist', 'item-1', 8),
          throwsA(isA<SyncException>()),
        );
        expect(store.isOptedIn('mylist'), isFalse);
      }
      // Withdrawing consent works even while blocked.
      await store.setOptIn('mylist', false);
      expect(identityCalls, contains('mylist'));
    });

    test('annotation cap rejects new items, updates still work', () async {
      await store.setRating('mylist', 'a', 8);
      await store.setRating('mylist', 'b', 8);
      await expectLater(
        store.setRating('mylist', 'c', 8),
        throwsA(isA<SyncException>()),
      );
      await store.setRating('mylist', 'a', 9);
      expect((await store.annotation('mylist', 'a'))?.visibleRating, 9);
      // Cap is per collection.
      await store.setRating('history', 'c', 8);
    });

    test('profile switch seals the other bucket; account switch purges',
        () async {
      await store.setOptIn('mylist', true);
      await store.setNote('mylist', 'item-1', 'rahasia profil A');

      profile = 'profile-b';
      expect(store.isOptedIn('mylist'), isFalse);
      expect(await store.annotation('mylist', 'item-1'), isNull);
      expect(identityCalls, contains(null));

      profile = 'default';
      expect(
        (await store.annotation('mylist', 'item-1'))?.visibleNote,
        'rahasia profil A',
      );

      currentGate = gate(userId: 'user-2');
      expect(await store.annotation('mylist', 'item-1'), isNull);
      // Previous account bucket was purged, not merely hidden.
      currentGate = gate();
      expect(await store.annotation('mylist', 'item-1'), isNull);
      expect(store.isOptedIn('mylist'), isFalse);
    });

    test('purgeProfile and purgeAccount are exact', () async {
      await store.setNote('mylist', 'item-1', 'A');
      profile = 'profile-b';
      await store.setNote('mylist', 'item-1', 'B');
      await store.purgeProfile('user-1', 'default');
      expect((await store.annotation('mylist', 'item-1'))?.visibleNote, 'B');
      await store.purgeAccount('user-1');
      expect(await store.annotation('mylist', 'item-1'), isNull);
    });

    test('local stamp stays monotonic when the clock moves backwards',
        () async {
      await store.setRating('mylist', 'item-1', 8);
      nowMs -= 60000;
      final next = await store.setRating('mylist', 'item-1', 9);
      expect(next.rating?.updatedAtMs, 100001);
    });

    test('remote merge respects LWW against local stamps', () async {
      await store.setOptIn('mylist', true);
      await store.setRating('mylist', 'item-1', 9);
      final merged = await store.mergeRemote(
        'mylist',
        'item-1',
        PersonalAnnotation(
          rating: stamp<double>(5, nowMs - 5000, origin: 'dev-b'),
          note: stamp<String>('dari perangkat lain', nowMs, origin: 'dev-b'),
        ),
      );
      expect(merged?.visibleRating, 9);
      expect(merged?.visibleNote, 'dari perangkat lain');
    });
  });

  group('engine integration', () {
    late FakeSyncServer server;
    late MemorySyncStateStore stateStore;
    late bool optedIn;
    var idCounter = 0;
    final baseMs = DateTime.now().millisecondsSinceEpoch;

    SyncEngine engine() => SyncEngine(
      transport: server,
      store: stateStore,
      gate: () => gate(),
      personalSyncOptIn: (_) => optedIn,
      mutationIdGenerator: () => 'mut-${++idCounter}',
      sleeper: (_) async {},
      random: Random(7),
      maxAttempts: 1,
    );

    setUp(() {
      server = FakeSyncServer();
      stateStore = MemorySyncStateStore();
      optedIn = false;
      idCounter = 0;
    });

    test('not opted in: personal fields stripped before the wire', () async {
      final e = engine();
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: payloadWith(
          PersonalAnnotation(note: stamp<String>('jangan kirim', baseMs)),
        ),
        kickFlush: false,
      );
      final result = await e.syncNow();
      expect(result.clean, isTrue);
      expect(server.items['mylist/a']?.payload, {'title': 'A'});
      final effective = await e.effectiveItems('mylist');
      expect(effective.single.payload, {'title': 'A'});
    });

    test('opted in: personal fields sync; malformed rejected', () async {
      optedIn = true;
      final e = engine();
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: payloadWith(
          PersonalAnnotation(rating: stamp<double>(8.5, baseMs)),
        ),
        kickFlush: false,
      );
      await e.syncNow();
      expect(
        personalAnnotationOf(server.items['mylist/a']?.payload)?.visibleRating,
        8.5,
      );
      await expectLater(
        e.enqueueUpsert(
          collection: 'mylist',
          itemId: 'b',
          payload: {
            'title': 'B',
            kPersonalFieldsKey: {'v': 9},
          },
          kickFlush: false,
        ),
        throwsA(isA<SyncException>()),
      );
    });

    test('conflict auto-merges field-level when opted in', () async {
      optedIn = true;
      final e = engine();
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: payloadWith(
          PersonalAnnotation(
            rating: stamp<double>(7, baseMs),
            note: stamp<String>('awal', baseMs),
          ),
        ),
        kickFlush: false,
      );
      await e.syncNow();
      // Other device: newer note, older rating.
      server.otherDeviceUpsert(
        'mylist',
        'a',
        payloadWith(
          PersonalAnnotation(
            rating: stamp<double>(6, baseMs + 1000, origin: 'dev-b'),
            note: stamp<String>('baru', baseMs + 9000, origin: 'dev-b'),
          ),
        ),
      );
      // This device, based on the old version: newer rating.
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: payloadWith(
          PersonalAnnotation(
            rating: stamp<double>(9.5, baseMs + 5000),
            note: stamp<String>('awal', baseMs),
          ),
        ),
        kickFlush: false,
      );
      final result = await e.syncNow();
      expect(result.conflicts, 0);
      expect(result.pending, 0);
      final merged = personalAnnotationOf(server.items['mylist/a']?.payload);
      expect(merged?.visibleRating, 9.5);
      expect(merged?.visibleNote, 'baru');
    });

    test('non-personal divergence stays an explicit conflict', () async {
      optedIn = true;
      final e = engine();
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: payloadWith(
          PersonalAnnotation(rating: stamp<double>(7, baseMs)),
        ),
        kickFlush: false,
      );
      await e.syncNow();
      server.otherDeviceUpsert(
        'mylist',
        'a',
        payloadWith(
          PersonalAnnotation(rating: stamp<double>(6, baseMs, origin: 'dev-b')),
          title: 'Judul lain',
        ),
      );
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: payloadWith(
          PersonalAnnotation(rating: stamp<double>(9, baseMs + 1000)),
        ),
        kickFlush: false,
      );
      final result = await e.syncNow();
      expect(result.conflicts, 1);
    });

    test('item tombstone vs local edit stays conflict (anti-resurrect)',
        () async {
      optedIn = true;
      final e = engine();
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: payloadWith(
          PersonalAnnotation(rating: stamp<double>(7, baseMs)),
        ),
        kickFlush: false,
      );
      await e.syncNow();
      server.otherDeviceDelete('mylist', 'a');
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: payloadWith(
          PersonalAnnotation(rating: stamp<double>(9, baseMs + 1000)),
        ),
        kickFlush: false,
      );
      final result = await e.syncNow();
      expect(result.conflicts, 1);
      expect(server.items['mylist/a']?.deleted, isTrue);
    });

    test('opt-out strips queued fields; attempted carrier is dropped',
        () async {
      optedIn = true;
      final e = engine();
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: payloadWith(
          PersonalAnnotation(note: stamp<String>('queued', baseMs)),
        ),
        kickFlush: false,
      );
      optedIn = false;
      expect(await e.stripQueuedPersonalFields(collection: 'mylist'), 1);
      await e.syncNow();
      expect(server.items['mylist/a']?.payload, {'title': 'A'});

      // Attempted mutation cannot be rewritten; opt-out drops it
      // rather than resending personal fields.
      optedIn = true;
      server.failNextPushes = 1;
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'b',
        payload: payloadWith(
          PersonalAnnotation(note: stamp<String>('attempted', baseMs)),
        ),
        kickFlush: false,
      );
      await e.syncNow();
      expect(e.status.value.pending, 1);
      optedIn = false;
      await e.stripQueuedPersonalFields(collection: 'mylist');
      expect(e.status.value.pending, 0);
      await e.syncNow();
      expect(server.items.containsKey('mylist/b'), isFalse);
    });

    test('pre-push enforcement covers opt-out while app was closed',
        () async {
      optedIn = true;
      final e = engine();
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: payloadWith(
          PersonalAnnotation(note: stamp<String>('queued', baseMs)),
        ),
        kickFlush: false,
      );
      optedIn = false;
      // No explicit strip call: syncNow itself must not send it.
      await e.syncNow();
      expect(server.items['mylist/a']?.payload, {'title': 'A'});
    });
  });

  group('MyListRemote wiring', () {
    late Directory dir;
    late FakeSyncServer server;
    late PersonalAnnotationStore store;
    late SyncEngine engine;
    late MyListRemote remote;
    var idCounter = 0;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('personal_mylist');
      Hive.init(dir.path);
      await PersonalAnnotationStore.init();
      server = FakeSyncServer();
      store = PersonalAnnotationStore(
        gate: () => gate(),
        currentProfileId: () => 'default',
        originId: 'dev-a',
      );
      engine = SyncEngine(
        transport: server,
        store: MemorySyncStateStore(),
        gate: () => gate(),
        personalSyncOptIn: store.isOptedIn,
        mutationIdGenerator: () => 'mut-${++idCounter}',
        sleeper: (_) async {},
        random: Random(7),
        maxAttempts: 1,
      );
      store.onIdentityChanged = (collection) =>
          engine.stripQueuedPersonalFields(collection: collection);
      remote = MyListRemote(engine: engine, annotations: store);
    });

    tearDown(() async {
      await Hive.deleteFromDisk();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    test('rating rides the mylist payload only after opt-in; pulled '
        'notes merge into the store and never into rows', () async {
      final key = MyListRemote.personalItemKey(null, 'src', 'item-1');
      await store.setRating('mylist', key, 9);
      final row = {'source_id': 'src', 'item_id': 'item-1', 'title': 'A'};

      await remote.upsert(row);
      await engine.syncNow();
      final firstPayload = server.items.values.single.payload;
      expect(payloadHasPersonalFields(firstPayload), isFalse);

      await store.setOptIn('mylist', true);
      await remote.upsert(row);
      await engine.syncNow();
      final secondPayload = server.items.values.single.payload;
      expect(personalAnnotationOf(secondPayload)?.visibleRating, 9);

      // Another device adds a note on the same row.
      final itemId = server.items.keys.single.substring('mylist/'.length);
      server.otherDeviceUpsert('mylist', itemId, {
        ...row,
        kPersonalFieldsKey: PersonalAnnotation(
          rating: stamp<double>(9, DateTime.now().millisecondsSinceEpoch),
          note: stamp<String>(
            'dari perangkat lain',
            DateTime.now().millisecondsSinceEpoch,
            origin: 'dev-b',
          ),
        ).toWire(),
      });
      final rows = await remote.listFor('user-1');
      expect(rows.single.containsKey(kPersonalFieldsKey), isFalse);
      expect(
        (await store.annotation('mylist', key))?.visibleNote,
        'dari perangkat lain',
      );
    });
  });

  group('pin216 box tipe asing fail-closed', () {
    late Directory dir;
    late SyncGateState currentGate;
    late PersonalAnnotationStore store;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('pin216plum');
      Hive.init(dir.path);
      currentGate = gate();
      store = PersonalAnnotationStore(
        gate: () => currentGate,
        currentProfileId: () => 'default',
        now: () => DateTime.fromMillisecondsSinceEpoch(100000),
      );
    });

    tearDown(() async {
      await Hive.close();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    test('pin216 box Object? sah terbaca-tertulis persisten', () async {
      await Hive.openBox<Object?>(PersonalAnnotationStore.boxName);
      await store.setOptIn('mylist', true);
      expect(store.isOptedIn('mylist'), isTrue);
      await store.setNote('mylist', 'item-1', 'halo');
      expect((await store.annotation('mylist', 'item-1'))?.visibleNote,
          'halo');
      final origin = store.originId;
      expect(origin, isNot('unopened'));
      expect(store.originId, origin);
    });

    test('pin216 box Object sah terbaca-tertulis', () async {
      await Hive.openBox<Object>(PersonalAnnotationStore.boxName);
      await store.setOptIn('mylist', true);
      expect(store.isOptedIn('mylist'), isTrue);
    });

    test('pin216 box asing int default zero-write utuh', () async {
      final box =
          await Hive.openBox<int>(PersonalAnnotationStore.boxName);
      await box.put('sentinel', 7);
      expect(store.isOptedIn('mylist'), isFalse);
      expect(store.originId, 'unopened');
      await expectLater(store.setOptIn('mylist', true), throwsA(isA<SyncException>()));
      expect(store.isOptedIn('mylist'), isFalse);
      await expectLater(store.setNote('mylist', 'item-1', 'halo'), throwsA(isA<SyncException>()));
      await expectLater(store.annotation('mylist', 'item-1'), throwsA(isA<SyncException>()));
      await expectLater(store.exportWire('mylist', 'item-1'), throwsA(isA<SyncException>()));
      await expectLater(store.purgeProfile('user-1', 'default'), throwsA(isA<SyncException>()));
      expect(box.get('sentinel'), 7);
      expect(box.length, 1);
    });

    test('pin216 mistyped default lalu tertimpa', () async {
      final box = await Hive.openBox(PersonalAnnotationStore.boxName);
      await box.put('pa1:last_identity', 'user-1|default');
      await box.put('pa1:opt:6:user-1:7:default:6:mylist', 'yes');
      expect(store.isOptedIn('mylist'), isFalse);
      await store.setOptIn('mylist', true);
      expect(store.isOptedIn('mylist'), isTrue);
    });

    test('pin216 gate incognito utuh di box Object?', () async {
      await Hive.openBox<Object?>(PersonalAnnotationStore.boxName);
      currentGate = gate(incognito: true);
      expect(store.isOptedIn('mylist'), isFalse);
      await expectLater(
        store.setOptIn('mylist', true),
        throwsA(isA<SyncException>()),
      );
    });
  });
}
