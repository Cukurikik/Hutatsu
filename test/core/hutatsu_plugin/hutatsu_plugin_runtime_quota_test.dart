import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

const okContext = HutatsuRuntimeQuotaContext(
  identityLoaded: true,
  enabledForProfile: true,
);

HutatsuRuntimeQuotaResult acquire(
  HutatsuRuntimeQuotaGuard guard, {
  String id = 'contoh.ekstensi',
  int nowMs = 1000,
  HutatsuExtensionProvenance provenance =
      HutatsuExtensionProvenance.official,
  HutatsuRuntimeQuotaContext context = okContext,
  HutatsuRuntimeQuotaPolicy policy = const HutatsuRuntimeQuotaPolicy(),
  HutatsuRuntimeQuotaRequest request =
      const HutatsuRuntimeQuotaRequest(),
}) {
  return guard.acquire(
    extensionId: id,
    hook: HutatsuPluginCapability.searchProvide,
    provenance: provenance,
    context: context,
    nowMs: nowMs,
    policy: policy,
    request: request,
  );
}

void main() {
  group('gate profil fail-closed paling dulu', () {
    test('identitas belum termuat ditolak', () {
      final g = HutatsuRuntimeQuotaGuard();
      final r = acquire(
        g,
        context: const HutatsuRuntimeQuotaContext(
          enabledForProfile: true,
        ),
      );
      expect(r.decision,
          HutatsuRuntimeQuotaDecision.identityNotLoaded);
      expect(g.trackedExtensions, 0);
    });

    test('Kids ditolak walau toggle dewasa menyala', () {
      final g = HutatsuRuntimeQuotaGuard();
      final r = acquire(
        g,
        context: const HutatsuRuntimeQuotaContext(
          identityLoaded: true,
          isKidsProfile: true,
          adultToggleEnabled: true,
          enabledForProfile: true,
        ),
      );
      expect(r.decision, HutatsuRuntimeQuotaDecision.kidsProfile);
      expect(g.trackedExtensions, 0);
    });

    test('incognito ditolak', () {
      final g = HutatsuRuntimeQuotaGuard();
      final r = acquire(
        g,
        context: const HutatsuRuntimeQuotaContext(
          identityLoaded: true,
          isIncognito: true,
          enabledForProfile: true,
        ),
      );
      expect(r.decision, HutatsuRuntimeQuotaDecision.incognito);
    });

    test('NSFW manifest tanpa toggle 18+ ditolak', () {
      final g = HutatsuRuntimeQuotaGuard();
      final r = acquire(
        g,
        context: const HutatsuRuntimeQuotaContext(
          identityLoaded: true,
          manifestNsfw: true,
          enabledForProfile: true,
        ),
      );
      expect(r.decision,
          HutatsuRuntimeQuotaDecision.nsfwNeedsAdultToggle);
    });

    test('konten dewasa per panggilan tanpa toggle ditolak', () {
      final g = HutatsuRuntimeQuotaGuard();
      final r = acquire(
        g,
        context: const HutatsuRuntimeQuotaContext(
          identityLoaded: true,
          adultContent: true,
          enabledForProfile: true,
        ),
      );
      expect(r.decision,
          HutatsuRuntimeQuotaDecision.nsfwNeedsAdultToggle);
    });

    test('NSFW dengan toggle dewasa lolos', () {
      final g = HutatsuRuntimeQuotaGuard();
      final r = acquire(
        g,
        context: const HutatsuRuntimeQuotaContext(
          identityLoaded: true,
          manifestNsfw: true,
          adultToggleEnabled: true,
          enabledForProfile: true,
        ),
      );
      expect(r.allowed, isTrue);
    });

    test('belum aktif per profil ditolak', () {
      final g = HutatsuRuntimeQuotaGuard();
      final r = acquire(
        g,
        context: const HutatsuRuntimeQuotaContext(
          identityLoaded: true,
        ),
      );
      expect(r.decision,
          HutatsuRuntimeQuotaDecision.notEnabledForProfile);
    });

    test('profil terlarang tidak mengonsumsi kuota', () {
      final g = HutatsuRuntimeQuotaGuard();
      acquire(
        g,
        context: const HutatsuRuntimeQuotaContext(
          identityLoaded: true,
          isKidsProfile: true,
          enabledForProfile: true,
        ),
      );
      final r = acquire(g, nowMs: 1000);
      expect(r.allowed, isTrue);
      expect(g.status('contoh.ekstensi', 1000).callsInWindow, 1);
    });
  });

  group('policy dan provenance', () {
    test('id tidak sah ditolak', () {
      final g = HutatsuRuntimeQuotaGuard();
      for (final id in ['AB', 'a..b', '-abc', 'a b c', '']) {
        expect(
          acquire(g, id: id).decision,
          HutatsuRuntimeQuotaDecision.invalidExtensionId,
          reason: id,
        );
      }
    });

    test('policy host di luar rentang keras ditolak', () {
      final g = HutatsuRuntimeQuotaGuard();
      expect(
        acquire(
          g,
          policy: const HutatsuRuntimeQuotaPolicy(timeoutMs: 999999),
        ).decision,
        HutatsuRuntimeQuotaDecision.invalidPolicy,
      );
      expect(
        acquire(
          g,
          policy: const HutatsuRuntimeQuotaPolicy(maxConcurrent: 0),
        ).decision,
        HutatsuRuntimeQuotaDecision.invalidPolicy,
      );
    });

    test('permintaan ekstensi tidak sah ditolak', () {
      final g = HutatsuRuntimeQuotaGuard();
      expect(
        acquire(
          g,
          request: const HutatsuRuntimeQuotaRequest(timeoutMs: 0),
        ).decision,
        HutatsuRuntimeQuotaDecision.invalidPolicy,
      );
    });

    test('permintaan rakus dipotong ke plafon host', () {
      final g = HutatsuRuntimeQuotaGuard();
      final r = acquire(
        g,
        request: const HutatsuRuntimeQuotaRequest(
          timeoutMs: 999999,
          maxResponseBytes: 999999999,
          maxCallsPerWindow: 9999,
          maxConcurrent: 99,
        ),
      );
      expect(r.allowed, isTrue);
      expect(r.effectivePolicy!.timeoutMs, 30000);
      expect(r.effectivePolicy!.maxResponseBytes, 8 * 1024 * 1024);
      expect(r.effectivePolicy!.maxCallsPerWindow, 60);
      expect(r.effectivePolicy!.maxConcurrent, 4);
    });

    test('permintaan memperketat dihormati', () {
      final g = HutatsuRuntimeQuotaGuard();
      final r = acquire(
        g,
        request: const HutatsuRuntimeQuotaRequest(
          timeoutMs: 5000,
          maxResponseBytes: 4096,
        ),
      );
      expect(r.effectivePolicy!.timeoutMs, 5000);
      expect(r.lease!.deadlineMs, 6000);
      expect(r.lease!.maxResponseBytes, 4096);
    });

    test('komunitas belum terverifikasi lebih ketat', () {
      final g = HutatsuRuntimeQuotaGuard();
      final r = acquire(
        g,
        provenance:
            HutatsuExtensionProvenance.communityUnverified,
      );
      expect(r.effectivePolicy!.timeoutMs, 15000);
      expect(r.effectivePolicy!.maxResponseBytes, 2 * 1024 * 1024);
      expect(r.effectivePolicy!.maxCallsPerWindow, 20);
      expect(r.effectivePolicy!.maxConcurrent, 2);
    });

    test('jam mundur ditolak fail-closed', () {
      final g = HutatsuRuntimeQuotaGuard();
      expect(acquire(g, nowMs: 5000).allowed, isTrue);
      expect(
        acquire(g, nowMs: 4999).decision,
        HutatsuRuntimeQuotaDecision.clockRegression,
      );
    });
  });

  group('rate-limit dan konkurensi', () {
    test('rate-limit per ekstensi dengan retryAfter', () {
      final g = HutatsuRuntimeQuotaGuard();
      const policy = HutatsuRuntimeQuotaPolicy(
        maxCallsPerWindow: 2,
        windowMs: 60000,
      );
      acquire(g, nowMs: 1000, policy: policy)
          .lease!
          .complete(HutatsuRuntimeQuotaOutcome.success, 1000);
      acquire(g, nowMs: 2000, policy: policy)
          .lease!
          .complete(HutatsuRuntimeQuotaOutcome.success, 2000);
      final r = acquire(g, nowMs: 3000, policy: policy);
      expect(r.decision, HutatsuRuntimeQuotaDecision.rateLimited);
      expect(r.retryAfterMs, 58000);
      // Ekstensi lain tidak ikut terbatas.
      expect(
        acquire(g, id: 'lain.ekstensi', nowMs: 3000, policy: policy)
            .allowed,
        isTrue,
      );
    });

    test('jendela geser membuka lagi sesudah lewat', () {
      final g = HutatsuRuntimeQuotaGuard();
      const policy = HutatsuRuntimeQuotaPolicy(
        maxCallsPerWindow: 1,
        windowMs: 10000,
      );
      acquire(g, nowMs: 1000, policy: policy)
          .lease!
          .complete(HutatsuRuntimeQuotaOutcome.success, 1000);
      expect(
        acquire(g, nowMs: 10999, policy: policy).decision,
        HutatsuRuntimeQuotaDecision.rateLimited,
      );
      expect(acquire(g, nowMs: 11000, policy: policy).allowed,
          isTrue);
    });

    test('konkurensi per ekstensi dibatasi', () {
      final g = HutatsuRuntimeQuotaGuard();
      const policy = HutatsuRuntimeQuotaPolicy(maxConcurrent: 2);
      expect(acquire(g, nowMs: 1000, policy: policy).allowed,
          isTrue);
      expect(acquire(g, nowMs: 1000, policy: policy).allowed,
          isTrue);
      expect(
        acquire(g, nowMs: 1000, policy: policy).decision,
        HutatsuRuntimeQuotaDecision.concurrencyLimit,
      );
    });

    test('konkurensi global dibatasi', () {
      final g = HutatsuRuntimeQuotaGuard(maxGlobalConcurrent: 2);
      expect(acquire(g, id: 'satu.ekstensi').allowed, isTrue);
      expect(acquire(g, id: 'dua.ekstensi').allowed, isTrue);
      expect(
        acquire(g, id: 'tiga.ekstensi').decision,
        HutatsuRuntimeQuotaDecision.globalConcurrencyLimit,
      );
    });

    test('slot bebas sesudah complete tepat sekali', () {
      final g = HutatsuRuntimeQuotaGuard(maxGlobalConcurrent: 1);
      final lease = acquire(g).lease!;
      expect(
        lease.complete(HutatsuRuntimeQuotaOutcome.success, 1500),
        isTrue,
      );
      expect(
        lease.complete(HutatsuRuntimeQuotaOutcome.failure, 1600),
        isFalse,
      );
      expect(g.globalInFlight, 0);
      expect(acquire(g, nowMs: 1700).allowed, isTrue);
      expect(
        g.status('contoh.ekstensi', 1700).consecutiveFailures,
        0,
      );
    });
  });

  group('timeout dan cap respons', () {
    test('chunk kumulatif melebihi cap menyelesaikan lease', () {
      final g = HutatsuRuntimeQuotaGuard();
      final lease = acquire(
        g,
        request:
            const HutatsuRuntimeQuotaRequest(maxResponseBytes: 1024),
      ).lease!;
      expect(lease.addChunk(1000, 1100),
          HutatsuRuntimeQuotaChunk.ok);
      expect(lease.addChunk(24, 1200), HutatsuRuntimeQuotaChunk.ok);
      expect(lease.bytesSeen, 1024);
      expect(lease.addChunk(1, 1300),
          HutatsuRuntimeQuotaChunk.responseTooLarge);
      expect(lease.isFinished, isTrue);
      expect(g.globalInFlight, 0);
      expect(
        g.status('contoh.ekstensi', 1300).consecutiveFailures,
        1,
      );
    });

    test('chunk raksasa tidak overflow', () {
      final g = HutatsuRuntimeQuotaGuard();
      final lease = acquire(g).lease!;
      expect(
        lease.addChunk(9223372036854775807, 1100),
        HutatsuRuntimeQuotaChunk.responseTooLarge,
      );
    });

    test('chunk negatif dan sesudah selesai ditolak', () {
      final g = HutatsuRuntimeQuotaGuard();
      final lease = acquire(g).lease!;
      expect(lease.addChunk(-1, 1100),
          HutatsuRuntimeQuotaChunk.invalidChunk);
      lease.complete(HutatsuRuntimeQuotaOutcome.success, 1200);
      expect(lease.addChunk(1, 1300),
          HutatsuRuntimeQuotaChunk.alreadyFinished);
    });

    test('panjang terdeklarasi di atas cap ditolak', () {
      final g = HutatsuRuntimeQuotaGuard();
      final lease = acquire(
        g,
        request:
            const HutatsuRuntimeQuotaRequest(maxResponseBytes: 2048),
      ).lease!;
      expect(lease.acceptsDeclaredLength(2048), isTrue);
      expect(lease.acceptsDeclaredLength(2049), isFalse);
      expect(lease.acceptsDeclaredLength(null), isTrue);
      expect(lease.acceptsDeclaredLength(-1), isTrue);
    });

    test('chunk sesudah deadline jadi timeout', () {
      final g = HutatsuRuntimeQuotaGuard();
      final lease = acquire(
        g,
        request: const HutatsuRuntimeQuotaRequest(timeoutMs: 5000),
      ).lease!;
      expect(lease.remainingMs(3000), 3000);
      expect(lease.addChunk(10, 6001),
          HutatsuRuntimeQuotaChunk.timedOut);
      expect(
        g.status('contoh.ekstensi', 6001).consecutiveFailures,
        1,
      );
    });

    test('sukses sesudah deadline dihitung timeout', () {
      final g = HutatsuRuntimeQuotaGuard();
      final lease = acquire(
        g,
        request: const HutatsuRuntimeQuotaRequest(timeoutMs: 5000),
      ).lease!;
      expect(
        lease.complete(HutatsuRuntimeQuotaOutcome.success, 7000),
        isTrue,
      );
      expect(
        g.status('contoh.ekstensi', 7000).consecutiveFailures,
        1,
      );
    });
  });

  group('circuit breaker', () {
    const policy = HutatsuRuntimeQuotaPolicy(
      breakerFailureThreshold: 3,
      breakerOpenMs: 30000,
      maxCallsPerWindow: 60,
    );

    void fail(HutatsuRuntimeQuotaGuard g, int nowMs) {
      acquire(g, nowMs: nowMs, policy: policy)
          .lease!
          .complete(HutatsuRuntimeQuotaOutcome.failure, nowMs);
    }

    test('terbuka sesudah ambang kegagalan beruntun', () {
      final g = HutatsuRuntimeQuotaGuard();
      fail(g, 1000);
      fail(g, 2000);
      expect(g.status('contoh.ekstensi', 2000).circuit,
          HutatsuCircuitState.closed);
      fail(g, 3000);
      final r = acquire(g, nowMs: 4000, policy: policy);
      expect(r.decision, HutatsuRuntimeQuotaDecision.circuitOpen);
      expect(r.retryAfterMs, 29000);
      expect(g.status('contoh.ekstensi', 4000).circuit,
          HutatsuCircuitState.open);
    });

    test('sukses mereset hitungan kegagalan', () {
      final g = HutatsuRuntimeQuotaGuard();
      fail(g, 1000);
      fail(g, 2000);
      acquire(g, nowMs: 3000, policy: policy)
          .lease!
          .complete(HutatsuRuntimeQuotaOutcome.success, 3000);
      fail(g, 4000);
      fail(g, 5000);
      expect(g.status('contoh.ekstensi', 5000).circuit,
          HutatsuCircuitState.closed);
    });

    test('batal tidak dihitung kegagalan', () {
      final g = HutatsuRuntimeQuotaGuard();
      for (var i = 0; i < 5; i++) {
        acquire(g, nowMs: 1000 + i, policy: policy)
            .lease!
            .complete(HutatsuRuntimeQuotaOutcome.cancelled, 1000 + i);
      }
      expect(g.status('contoh.ekstensi', 2000).circuit,
          HutatsuCircuitState.closed);
    });

    test('half-open hanya satu probe, sukses menutup', () {
      final g = HutatsuRuntimeQuotaGuard();
      fail(g, 1000);
      fail(g, 2000);
      fail(g, 3000);
      final probe = acquire(g, nowMs: 33000, policy: policy);
      expect(probe.allowed, isTrue);
      expect(probe.lease!.isProbe, isTrue);
      expect(
        acquire(g, nowMs: 33000, policy: policy).decision,
        HutatsuRuntimeQuotaDecision.circuitOpen,
      );
      probe.lease!
          .complete(HutatsuRuntimeQuotaOutcome.success, 34000);
      expect(g.status('contoh.ekstensi', 34000).circuit,
          HutatsuCircuitState.closed);
      expect(acquire(g, nowMs: 35000, policy: policy).allowed,
          isTrue);
    });

    test('probe gagal membuka ulang dengan backoff', () {
      final g = HutatsuRuntimeQuotaGuard();
      fail(g, 1000);
      fail(g, 2000);
      fail(g, 3000);
      final probe = acquire(g, nowMs: 33000, policy: policy);
      probe.lease!
          .complete(HutatsuRuntimeQuotaOutcome.failure, 34000);
      final r = acquire(g, nowMs: 35000, policy: policy);
      expect(r.decision, HutatsuRuntimeQuotaDecision.circuitOpen);
      // Backoff ganda: buka 30 dtk lalu 60 dtk.
      expect(r.retryAfterMs, 59000);
    });

    test('penolakan kuota bukan kegagalan breaker', () {
      final g = HutatsuRuntimeQuotaGuard();
      const tight = HutatsuRuntimeQuotaPolicy(
        maxCallsPerWindow: 1,
        breakerFailureThreshold: 2,
      );
      acquire(g, nowMs: 1000, policy: tight)
          .lease!
          .complete(HutatsuRuntimeQuotaOutcome.success, 1000);
      for (var i = 0; i < 5; i++) {
        expect(
          acquire(g, nowMs: 2000 + i, policy: tight).decision,
          HutatsuRuntimeQuotaDecision.rateLimited,
        );
      }
      expect(
        g.status('contoh.ekstensi', 3000).consecutiveFailures,
        0,
      );
    });
  });

  group('tabel keadaan dan reset', () {
    test('tabel penuh menolak id baru fail-closed', () {
      final g = HutatsuRuntimeQuotaGuard(maxTrackedExtensions: 2);
      acquire(g, id: 'satu.ekstensi');
      acquire(g, id: 'dua.ekstensi');
      expect(
        acquire(g, id: 'tiga.ekstensi').decision,
        HutatsuRuntimeQuotaDecision.tableFull,
      );
    });

    test('reset ditolak selagi panggilan berjalan', () {
      final g = HutatsuRuntimeQuotaGuard();
      final lease = acquire(g).lease!;
      expect(g.reset('contoh.ekstensi'), isFalse);
      lease.complete(HutatsuRuntimeQuotaOutcome.failure, 1500);
      expect(g.reset('contoh.ekstensi'), isTrue);
      expect(g.status('contoh.ekstensi', 1600).circuit,
          HutatsuCircuitState.unknown);
    });

    test('sukses basi tidak menutup breaker terbuka', () {
      final g = HutatsuRuntimeQuotaGuard();
      const policy = HutatsuRuntimeQuotaPolicy(
        breakerFailureThreshold: 2,
        breakerOpenMs: 30000,
      );
      final stale = acquire(g, nowMs: 1000, policy: policy).lease!;
      for (final t in [2000, 3000]) {
        acquire(g, nowMs: t, policy: policy)
            .lease!
            .complete(HutatsuRuntimeQuotaOutcome.failure, t);
      }
      expect(g.status('contoh.ekstensi', 3000).circuit,
          HutatsuCircuitState.open);
      stale.complete(HutatsuRuntimeQuotaOutcome.success, 4000);
      expect(g.status('contoh.ekstensi', 4000).circuit,
          HutatsuCircuitState.open);
    });

    test('complete jam mundur tetap membebaskan slot', () {
      final g = HutatsuRuntimeQuotaGuard(maxGlobalConcurrent: 1);
      final lease = acquire(g, nowMs: 5000).lease!;
      expect(
        lease.complete(HutatsuRuntimeQuotaOutcome.cancelled, 4000),
        isTrue,
      );
      expect(g.globalInFlight, 0);
    });

    test('status ekstensi tak dikenal jujur unknown', () {
      final g = HutatsuRuntimeQuotaGuard();
      final s = g.status('tidak.ada', 1000);
      expect(s.circuit, HutatsuCircuitState.unknown);
      expect(s.inFlight, 0);
    });
  });
}
