import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_index_fetch.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_index_retry.dart';

class _FakeTimer {
  _FakeTimer(this.delay, this.fire);
  final Duration delay;
  final void Function() fire;
  bool cancelled = false;
}

class _Harness {
  _Harness({int maxRetries = hutatsuPluginIndexRetryMaxRetries}) {
    scheduler = HutatsuPluginIndexRetryScheduler(
        retry: (attempt) => retryHandler(attempt),
        now: () => now,
        timerFactory: (delay, fire) {
          final timer = _FakeTimer(delay, fire);
          timers.add(timer);
          return HutatsuPluginIndexRetryTimer(
            () => timer.cancelled = true,
          );
        },
        maxRetries: maxRetries,
      );
  }

  static DateTime now = DateTime.utc(2026, 12, 19, 8);
  static Future<HutatsuPluginIndexFetchResult> Function(int)
  retryHandler = (attempt) async =>
      const HutatsuPluginIndexFetchResult(
        status: HutatsuPluginIndexFetchStatus.ok,
        source: HutatsuPluginIndexSource.primary,
      );

  final List<_FakeTimer> timers = [];
  late final HutatsuPluginIndexRetryScheduler scheduler;

  _FakeTimer get lastTimer => timers.last;

  Future<void> fireLast() async {
    lastTimer.fire();
    // _fire async: beri microtask selesai.
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
  }
}

HutatsuPluginIndexFetchResult _failed(
  HutatsuPluginIndexFetchStatus status,
  DateTime retryAt,
) {
  return HutatsuPluginIndexFetchResult(
    status: status,
    retryAt: retryAt,
  );
}

void main() {
  setUp(() {
    _Harness.now = DateTime.utc(2026, 12, 19, 8);
    _Harness.retryHandler = (attempt) async =>
        const HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.ok,
          source: HutatsuPluginIndexSource.primary,
        );
  });

  test(
    '429 retryAt dihormati persis, cooldown memblokir muat '
    'manual, retry sukses mereset attempt',
    () async {
      final h = _Harness();
      addTearDown(h.scheduler.dispose);
      final retryAt = _Harness.now.add(
        const Duration(minutes: 30),
      );
      h.scheduler.observe(
        _failed(
          HutatsuPluginIndexFetchStatus.rateLimited,
          retryAt,
        ),
        attempt: 0,
      );
      expect(
        h.scheduler.state.phase,
        HutatsuPluginIndexRetryPhase.scheduled,
      );
      expect(h.scheduler.state.nextAttempt, 1);
      expect(h.scheduler.state.nextRetryAt, retryAt);
      expect(h.lastTimer.delay, const Duration(minutes: 30));
      expect(h.scheduler.cooldownResult()?.status,
          HutatsuPluginIndexFetchStatus.rateLimited);
      expect(h.scheduler.attemptForManualLoad(), isNull);

      final attempts = <int>[];
      _Harness.retryHandler = (attempt) async {
        attempts.add(attempt);
        return const HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.ok,
          source: HutatsuPluginIndexSource.primary,
        );
      };
      final results = <HutatsuPluginIndexFetchResult>[];
      final sub = h.scheduler.results.listen(results.add);
      addTearDown(sub.cancel);
      _Harness.now = retryAt;
      await h.fireLast();
      expect(attempts, [1]);
      expect(
        results.single.source,
        HutatsuPluginIndexSource.primary,
      );
      expect(
        results.single.status,
        HutatsuPluginIndexFetchStatus.ok,
      );
      expect(
        h.scheduler.state.phase,
        HutatsuPluginIndexRetryPhase.idle,
      );
      expect(h.scheduler.state.nextAttempt, 0);
      expect(h.scheduler.state.nextRetryAt, isNull);
      expect(h.scheduler.attemptForManualLoad(), 0);
    },
  );

  test(
    'backoff berlanjut antar retry dan retryAt raksasa '
    'dijepit cap 7 hari, masa lalu minimum 1 menit',
    () async {
      final h = _Harness();
      addTearDown(h.scheduler.dispose);
      h.scheduler.observe(
        _failed(
          HutatsuPluginIndexFetchStatus.networkFailed,
          _Harness.now.add(const Duration(minutes: 1)),
        ),
        attempt: 0,
      );
      expect(h.lastTimer.delay, const Duration(minutes: 1));
      _Harness.retryHandler = (attempt) async => _failed(
        HutatsuPluginIndexFetchStatus.networkFailed,
        _Harness.now.add(
          hutatsuPluginIndexFetchBackoff(attempt),
        ),
      );
      _Harness.now = _Harness.now.add(
        const Duration(minutes: 1),
      );
      await h.fireLast();
      expect(h.scheduler.state.nextAttempt, 2);
      expect(h.lastTimer.delay, const Duration(minutes: 2));

      h.scheduler.observe(
        _failed(
          HutatsuPluginIndexFetchStatus.rateLimited,
          _Harness.now.add(const Duration(days: 30)),
        ),
        attempt: 2,
      );
      expect(h.lastTimer.delay, const Duration(days: 7));
      expect(
        h.scheduler.state.nextRetryAt,
        _Harness.now.add(const Duration(days: 7)),
      );

      h.scheduler.observe(
        _failed(
          HutatsuPluginIndexFetchStatus.rateLimited,
          _Harness.now.subtract(const Duration(hours: 2)),
        ),
        attempt: 3,
      );
      expect(h.lastTimer.delay, const Duration(minutes: 1));
    },
  );

  test(
    'gateBlocked mempertahankan cooldown, armIfNeeded '
    'menjadwal ulang, fire saat gate tertutup tidak '
    'menyiarkan hasil dan attempt dipertahankan',
    () async {
      final h = _Harness();
      addTearDown(h.scheduler.dispose);
      final retryAt = _Harness.now.add(
        const Duration(minutes: 30),
      );
      h.scheduler.observe(
        _failed(
          HutatsuPluginIndexFetchStatus.rateLimited,
          retryAt,
        ),
        attempt: 0,
      );
      h.scheduler.observe(
        const HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.gateBlocked,
        ),
        attempt: 0,
      );
      expect(
        h.scheduler.state.phase,
        HutatsuPluginIndexRetryPhase.gateBlocked,
      );
      expect(h.timers.single.cancelled, isTrue);
      // Cooldown 429 tidak hilang karena flip gate.
      expect(h.scheduler.cooldownResult(), isNotNull);
      expect(h.scheduler.attemptForManualLoad(), isNull);

      _Harness.now = _Harness.now.add(
        const Duration(minutes: 10),
      );
      h.scheduler.armIfNeeded();
      expect(
        h.scheduler.state.phase,
        HutatsuPluginIndexRetryPhase.scheduled,
      );
      expect(h.lastTimer.delay, const Duration(minutes: 20));

      final results = <HutatsuPluginIndexFetchResult>[];
      final sub = h.scheduler.results.listen(results.add);
      addTearDown(sub.cancel);
      _Harness.retryHandler = (attempt) async =>
          const HutatsuPluginIndexFetchResult(
            status: HutatsuPluginIndexFetchStatus.gateBlocked,
          );
      _Harness.now = retryAt;
      await h.fireLast();
      expect(results, isEmpty);
      expect(
        h.scheduler.state.phase,
        HutatsuPluginIndexRetryPhase.gateBlocked,
      );
      expect(h.scheduler.state.nextAttempt, 1);
      // Cooldown lewat: muat manual melanjutkan attempt 1.
      expect(h.scheduler.attemptForManualLoad(), 1);
    },
  );

  test(
    'batas retry habis berstatus exhausted jujur, muat '
    'manual sesudah cooldown mulai attempt 0',
    () async {
      final h = _Harness(maxRetries: 2);
      addTearDown(h.scheduler.dispose);
      final retryAt = _Harness.now.add(
        const Duration(hours: 6),
      );
      h.scheduler.observe(
        _failed(
          HutatsuPluginIndexFetchStatus.networkFailed,
          retryAt,
        ),
        attempt: 2,
      );
      expect(
        h.scheduler.state.phase,
        HutatsuPluginIndexRetryPhase.exhausted,
      );
      expect(h.timers, isEmpty);
      expect(
        h.scheduler.state.lastStatus,
        HutatsuPluginIndexFetchStatus.networkFailed,
      );
      expect(h.scheduler.attemptForManualLoad(), isNull);
      _Harness.now = retryAt;
      expect(h.scheduler.attemptForManualLoad(), 0);
    },
  );

  test(
    'purge membatalkan timer dan membuang index profil '
    'lama tetapi mengingat cooldown',
    () async {
      final h = _Harness();
      addTearDown(h.scheduler.dispose);
      final retryAt = _Harness.now.add(
        const Duration(minutes: 5),
      );
      h.scheduler.observe(
        HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.ok,
          source: HutatsuPluginIndexSource.cache,
          retryAt: retryAt,
        ),
        attempt: 0,
      );
      h.scheduler.purge();
      expect(h.timers.single.cancelled, isTrue);
      final cooldown = h.scheduler.cooldownResult();
      expect(cooldown, isNotNull);
      expect(cooldown!.index, isNull);
      expect(
        cooldown.status,
        HutatsuPluginIndexFetchStatus.networkFailed,
      );
      expect(cooldown.retryAt, retryAt);
      // Profil baru yang boleh fetch mempersenjatai ulang.
      h.scheduler.armIfNeeded();
      expect(
        h.scheduler.state.phase,
        HutatsuPluginIndexRetryPhase.scheduled,
      );
      expect(h.lastTimer.delay, const Duration(minutes: 5));
    },
  );

  test(
    'cancel dan generasi basi tidak menjalankan retry; '
    'retry yang melempar berlanjut backoff jujur',
    () async {
      final h = _Harness();
      addTearDown(h.scheduler.dispose);
      var calls = 0;
      _Harness.retryHandler = (attempt) async {
        calls++;
        throw StateError('seam rusak');
      };
      final generation = h.scheduler.beginFetch();
      h.scheduler.observe(
        _failed(
          HutatsuPluginIndexFetchStatus.networkFailed,
          _Harness.now.add(const Duration(minutes: 1)),
        ),
        attempt: 0,
        generation: generation,
      );
      _Harness.now = _Harness.now.add(
        const Duration(minutes: 1),
      );
      await h.fireLast();
      expect(calls, 1);
      expect(
        h.scheduler.state.phase,
        HutatsuPluginIndexRetryPhase.scheduled,
      );
      expect(h.scheduler.state.nextAttempt, 2);
      expect(
        h.scheduler.state.lastStatus,
        HutatsuPluginIndexFetchStatus.networkFailed,
      );

      final staleTimer = h.lastTimer;
      h.scheduler.cancel();
      expect(staleTimer.cancelled, isTrue);
      staleTimer.fire();
      await Future<void>.delayed(Duration.zero);
      expect(calls, 1);

      // Observe dari fetch yang menyeberangi cancel
      // (generasi basi) tidak menjadwalkan apa pun.
      final timersBefore = h.timers.length;
      h.scheduler.observe(
        _failed(
          HutatsuPluginIndexFetchStatus.networkFailed,
          _Harness.now.add(const Duration(minutes: 1)),
        ),
        attempt: 0,
        generation: generation,
      );
      expect(h.timers.length, timersBefore);
    },
  );

  test(
    'sukses segar tanpa retryAt membatalkan timer '
    'menunggu',
    () async {
      final h = _Harness();
      addTearDown(h.scheduler.dispose);
      h.scheduler.observe(
        _failed(
          HutatsuPluginIndexFetchStatus.networkFailed,
          _Harness.now.add(const Duration(minutes: 1)),
        ),
        attempt: 0,
      );
      h.scheduler.observe(
        const HutatsuPluginIndexFetchResult(
          status: HutatsuPluginIndexFetchStatus.ok,
          source: HutatsuPluginIndexSource.primary,
        ),
        attempt: 0,
      );
      expect(h.timers.single.cancelled, isTrue);
      expect(
        h.scheduler.state.phase,
        HutatsuPluginIndexRetryPhase.idle,
      );
      expect(h.scheduler.cooldownResult(), isNull);
    },
  );
}
