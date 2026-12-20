import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/offline/offline_e2e.dart';

OfflineScope scope({
  String owner = 'owner-a',
  String profile = 'p1',
  bool incognito = false,
  bool known = true,
}) => OfflineScope(
  ownerKey: owner,
  profileId: profile,
  incognito: incognito,
  identityKnown: known,
);

OfflineAction action(String key) => OfflineAction(
  idempotencyKey: key,
  type: OfflineActionType.favorite,
  payload: const {'id': 'x'},
  enqueuedAt: DateTime(2026, 12, 19),
);

void main() {
  group('OfflineCatalogCache', () {
    test('katalog/cari/Detail tersimpan dan terbaca segar', () async {
      final cache = OfflineCatalogCache(InMemoryOfflineKvStore());
      final s = scope();
      expect(
        await cache.put(s, OfflineCacheKind.catalog, 'home:sub', '[1]'),
        isTrue,
      );
      expect(
        await cache.put(s, OfflineCacheKind.search, '  Naruto   Shippuden ',
            '[2]'),
        isTrue,
      );
      expect(
        await cache.put(s, OfflineCacheKind.detail, 'detail:42', '{"t":1}'),
        isTrue,
      );
      final hit = await cache.get(
        s,
        OfflineCacheKind.search,
        'naruto shippuden',
      );
      expect(hit?.entry.payload, '[2]');
      expect(hit?.isFresh, isTrue);
      expect(
        (await cache.get(s, OfflineCacheKind.detail, 'detail:42'))
            ?.entry
            .payload,
        '{"t":1}',
      );
    });

    test('scope profil/akun lain tidak bisa membaca cache', () async {
      final cache = OfflineCatalogCache(InMemoryOfflineKvStore());
      await cache.put(scope(), OfflineCacheKind.catalog, 'home', 'rahasia');
      expect(
        await cache.get(scope(profile: 'p2'), OfflineCacheKind.catalog,
            'home'),
        isNull,
      );
      expect(
        await cache.get(scope(owner: 'owner-b'), OfflineCacheKind.catalog,
            'home'),
        isNull,
      );
    });

    test('tanpa gate umur: payload apa pun tersimpan dan terbaca',
        () async {
      // Gate umur dihapus total (owner 20 Des 2026): scope tidak
      // lagi membawa status umur dan cache tidak menolak payload
      // berdasarkan label dewasa. Isolasi antar-profil tetap.
      final cache = OfflineCatalogCache(InMemoryOfflineKvStore());
      expect(
        await cache.put(scope(), OfflineCacheKind.catalog, 'home', 'dewasa'),
        isTrue,
      );
      expect(
        (await cache.get(scope(), OfflineCacheKind.catalog, 'home'))
            ?.entry
            .payload,
        'dewasa',
      );
      expect(
        await cache.get(scope(profile: 'p2'), OfflineCacheKind.catalog,
            'home'),
        isNull,
      );
    });

    test('identitas belum diketahui fail-closed baca+tulis', () async {
      final cache = OfflineCatalogCache(InMemoryOfflineKvStore());
      final unknown = scope(known: false);
      expect(
        await cache.put(unknown, OfflineCacheKind.catalog, 'home', 'x'),
        isFalse,
      );
      await cache.put(scope(), OfflineCacheKind.catalog, 'home', 'x');
      expect(
        await cache.get(unknown, OfflineCacheKind.catalog, 'home'),
        isNull,
      );
    });

    test('incognito sesi-saja: tidak ke store, hilang saat scope berubah',
        () async {
      final store = InMemoryOfflineKvStore();
      final cache = OfflineCatalogCache(store);
      final inc = scope(incognito: true);
      await cache.put(inc, OfflineCacheKind.search, 'q', 'sesi');
      expect(
        (await cache.get(inc, OfflineCacheKind.search, 'q'))?.entry.payload,
        'sesi',
      );
      expect(await store.readAll(inc.scopeKey), isEmpty);
      cache.onScopeChanged();
      expect(await cache.get(inc, OfflineCacheKind.search, 'q'), isNull);
      // Scope non-incognito tidak melihat sisa sesi.
      expect(
        await cache.get(scope(), OfflineCacheKind.search, 'q'),
        isNull,
      );
    });

    test('TTL eksklusif, basi dilayani, lewat maxStale miss+dibuang',
        () async {
      var now = DateTime(2026, 12, 19, 12);
      final cache = OfflineCatalogCache(
        InMemoryOfflineKvStore(),
        ttl: const Duration(hours: 1),
        maxStale: const Duration(days: 1),
        now: () => now,
      );
      final s = scope();
      await cache.put(s, OfflineCacheKind.catalog, 'home', 'v1');
      now = now.add(const Duration(hours: 1));
      var hit = await cache.get(s, OfflineCacheKind.catalog, 'home');
      expect(hit?.isFresh, isFalse);
      expect(hit?.entry.payload, 'v1');
      now = now.add(const Duration(days: 1));
      hit = await cache.get(s, OfflineCacheKind.catalog, 'home');
      expect(hit, isNull);
    });

    test('fetchedAt masa depan tidak pernah segar', () async {
      var now = DateTime(2026, 12, 19, 12);
      final cache = OfflineCatalogCache(
        InMemoryOfflineKvStore(),
        now: () => now,
      );
      final s = scope();
      await cache.put(s, OfflineCacheKind.catalog, 'home', 'v1');
      now = now.subtract(const Duration(hours: 2));
      final hit = await cache.get(s, OfflineCacheKind.catalog, 'home');
      expect(hit?.isFresh, isFalse);
    });

    test('payload raksasa ditolak; eviksi LRU per scope', () async {
      final cache = OfflineCatalogCache(
        InMemoryOfflineKvStore(),
        maxEntriesPerScope: 2,
        maxPayloadBytes: 8,
      );
      final s = scope();
      expect(
        await cache.put(s, OfflineCacheKind.catalog, 'big', '123456789'),
        isFalse,
      );
      await cache.put(s, OfflineCacheKind.catalog, 'a', '1');
      await cache.put(s, OfflineCacheKind.catalog, 'b', '2');
      await cache.put(s, OfflineCacheKind.catalog, 'c', '3');
      expect(await cache.get(s, OfflineCacheKind.catalog, 'a'), isNull);
      expect(await cache.get(s, OfflineCacheKind.catalog, 'c'), isNotNull);
    });

    test('readThrough: gagal jaringan melayani basi, tanpa cache melempar',
        () async {
      var now = DateTime(2026, 12, 19, 12);
      final cache = OfflineCatalogCache(
        InMemoryOfflineKvStore(),
        ttl: const Duration(minutes: 1),
        now: () => now,
      );
      final s = scope();
      final ok = await cache.readThrough(
        s,
        OfflineCacheKind.catalog,
        'home',
        () async => 'segar',
      );
      expect(ok.fromCache, isFalse);
      now = now.add(const Duration(hours: 2));
      final offline = await cache.readThrough(
        s,
        OfflineCacheKind.catalog,
        'home',
        () async => throw StateError('offline'),
      );
      expect(offline.payload, 'segar');
      expect(offline.fromCache, isTrue);
      expect(offline.isStale, isTrue);
      expect(
        () => cache.readThrough(
          s,
          OfflineCacheKind.search,
          'tidak-ada',
          () async => throw StateError('offline'),
        ),
        throwsStateError,
      );
    });

    test('purgeScope menghapus persisten scope itu saja', () async {
      final cache = OfflineCatalogCache(InMemoryOfflineKvStore());
      await cache.put(scope(), OfflineCacheKind.catalog, 'home', 'a');
      await cache.put(scope(profile: 'p2'), OfflineCacheKind.catalog,
          'home', 'b');
      await cache.purgeScope(scope());
      expect(
        await cache.get(scope(), OfflineCacheKind.catalog, 'home'),
        isNull,
      );
      expect(
        (await cache.get(scope(profile: 'p2'), OfflineCacheKind.catalog,
                'home'))
            ?.entry
            .payload,
        'b',
      );
    });
  });

  group('OfflineActionQueue', () {
    test('antre dedupe idempotensi dan flush FIFO saat online', () async {
      final queue = OfflineActionQueue();
      final s = scope();
      expect(queue.enqueue(s, action('a')), isTrue);
      expect(queue.enqueue(s, action('a')), isTrue);
      expect(queue.enqueue(s, action('b')), isTrue);
      expect(queue.pending.length, 2);
      final order = <String>[];
      final report = await queue.flush(
        s,
        online: true,
        execute: (a) async {
          order.add(a.idempotencyKey);
          return OfflineActionOutcome.done;
        },
      );
      expect(order, ['a', 'b']);
      expect(report.completed, 2);
      expect(report.remaining, 0);
    });

    test('offline/incognito/identitas tak diketahui/scope lain ditolak',
        () async {
      final queue = OfflineActionQueue();
      expect(queue.enqueue(scope(incognito: true), action('x')), isFalse);
      expect(queue.enqueue(scope(known: false), action('x')), isFalse);
      expect(queue.enqueue(scope(), action('  ')), isFalse);
      queue.enqueue(scope(), action('a'));
      expect(queue.enqueue(scope(profile: 'p2'), action('b')), isFalse);
      var report = await queue.flush(
        scope(),
        online: false,
        execute: (_) async => OfflineActionOutcome.done,
      );
      expect(report.blockedReason, 'offline');
      expect(report.remaining, 1);
      report = await queue.flush(
        scope(profile: 'p2'),
        online: true,
        execute: (_) async => OfflineActionOutcome.done,
      );
      expect(report.blockedReason, 'scope-changed');
      report = await queue.flush(
        scope(incognito: true),
        online: true,
        execute: (_) async => OfflineActionOutcome.done,
      );
      expect(report.blockedReason, 'incognito');
    });

    test('kegagalan sementara berhenti di kepala, backoff, lalu lanjut',
        () async {
      var now = DateTime(2026, 12, 19, 12);
      final queue = OfflineActionQueue(now: () => now);
      final s = scope();
      queue.enqueue(s, action('a'));
      queue.enqueue(s, action('b'));
      var calls = 0;
      var report = await queue.flush(
        s,
        online: true,
        execute: (_) async {
          calls++;
          return OfflineActionOutcome.transientFailure;
        },
      );
      expect(calls, 1);
      expect(report.remaining, 2);
      expect(queue.pending.first.attempts, 1);
      // Belum waktunya retry: flush tidak memanggil executor.
      report = await queue.flush(
        s,
        online: true,
        execute: (_) async {
          calls++;
          return OfflineActionOutcome.done;
        },
      );
      expect(calls, 1);
      now = now.add(const Duration(minutes: 1));
      report = await queue.flush(
        s,
        online: true,
        execute: (_) async => OfflineActionOutcome.done,
      );
      expect(report.completed, 2);
    });

    test('permanen dan attempts habis masuk dead-letter, antre lanjut',
        () async {
      final queue = OfflineActionQueue(maxAttempts: 1);
      final s = scope();
      queue.enqueue(s, action('a'));
      queue.enqueue(s, action('b'));
      queue.enqueue(s, action('c'));
      final outcomes = {
        'a': OfflineActionOutcome.permanentFailure,
        'b': OfflineActionOutcome.transientFailure,
        'c': OfflineActionOutcome.done,
      };
      final report = await queue.flush(
        s,
        online: true,
        execute: (a) async => outcomes[a.idempotencyKey]!,
      );
      expect(report.completed, 1);
      expect(report.deadLettered, 2);
      expect(queue.deadLetters.map((a) => a.idempotencyKey), ['a', 'b']);
    });

    test('antre penuh ditolak jujur; backoff ber-cap', () {
      final queue = OfflineActionQueue(maxActions: 1);
      queue.enqueue(scope(), action('a'));
      expect(queue.enqueue(scope(), action('b')), isFalse);
      expect(queue.backoffFor(1), const Duration(seconds: 30));
      expect(queue.backoffFor(100), const Duration(hours: 6));
    });

    test('onScopeChanged membuang antre aktif', () {
      final queue = OfflineActionQueue();
      queue.enqueue(scope(), action('a'));
      queue.onScopeChanged();
      expect(queue.pending, isEmpty);
      expect(queue.enqueue(scope(profile: 'p2'), action('b')), isTrue);
    });
  });

  group('DownloadResumePlanner', () {
    DownloadResumePlan plan({
      bool gate = true,
      DownloadPauseKind pause = DownloadPauseKind.none,
      int downloaded = 400,
      int? total = 1000,
      bool partial = true,
      bool validator = true,
      int attempts = 0,
    }) => DownloadResumePlanner.plan(
      gateOpen: gate,
      pauseKind: pause,
      downloadedBytes: downloaded,
      totalBytes: total,
      partialExists: partial,
      validatorMatches: validator,
      attempts: attempts,
    );

    test('resume range dari byte terakhir', () {
      final p = plan();
      expect(p.decision, DownloadResumeDecision.resumeRange);
      expect(p.rangeStart, 400);
    });

    test('gerbang tertutup dan pause pengguna tidak auto-resume', () {
      expect(plan(gate: false).decision, DownloadResumeDecision.waitGate);
      expect(
        plan(pause: DownloadPauseKind.user).decision,
        DownloadResumeDecision.waitUser,
      );
      expect(
        plan(pause: DownloadPauseKind.background).decision,
        DownloadResumeDecision.resumeRange,
      );
    });

    test('selesai persis, kelebihan byte mulai ulang', () {
      expect(
        plan(downloaded: 1000).decision,
        DownloadResumeDecision.alreadyComplete,
      );
      expect(
        plan(downloaded: 1001).decision,
        DownloadResumeDecision.restart,
      );
    });

    test('validator berubah / parsial hilang / nol byte mulai ulang', () {
      expect(plan(validator: false).decision, DownloadResumeDecision.restart);
      expect(plan(partial: false).decision, DownloadResumeDecision.restart);
      expect(plan(downloaded: 0).decision, DownloadResumeDecision.restart);
    });

    test('attempts habis menyerah; total tak diketahui tetap resume', () {
      expect(plan(attempts: 8).decision, DownloadResumeDecision.giveUp);
      expect(
        plan(total: null).decision,
        DownloadResumeDecision.resumeRange,
      );
    });
  });
}
