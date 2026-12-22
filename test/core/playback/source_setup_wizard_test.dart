import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/source_health_dashboard.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/playback/source_setup_wizard.dart';
import 'package:hutatsu/core/playback/source_transparency.dart'
    show SourceTransparencyBlock;
import 'package:hutatsu/core/types/id_url_types.dart';

/// UX24 wizard: step verdicts over the UX5 dashboard and the
/// sweep's own fallback order. Fixtures only — no probe, index,
/// manifest or extension is touched.
void main() {
  SourceHealthRecord rec({
    SourceHealth status = SourceHealth.ok,
    int? responseMs = 300,
  }) => SourceHealthRecord(
    status: status,
    reason: status.name,
    checkedAtMs: 100000,
    responseMs: responseMs,
    lastSuccessAtMs: status == SourceHealth.dead ? null : 90000,
  );

  SourceHealthDashboard dashboard({
    Map<String, SourceHealthRecord?> records = const {},
    Map<EntityId, SourceTrustLabel> trust = const {},
    SourceTransparencyBlock? block,
    List<({EntityId id, String name})> sources = const [
      (id: EntityId('a'), name: 'Alpha'),
      (id: EntityId('b'), name: 'Beta'),
      (id: EntityId('c'), name: 'Gamma'),
    ],
  }) => buildSourceHealthDashboard(
    sources: sources,
    recordOf: (id) => records[id],
    trustById: trust,
    activeId: null,
    block: block,
  );

  SourceSetupWizard wizard({
    SourceHealthDashboard? dash,
    List<({EntityId id, String name})> sweep = const [
      (id: EntityId('c'), name: 'Gamma'),
      (id: EntityId('a'), name: 'Alpha'),
      (id: EntityId('b'), name: 'Beta'),
    ],
    int cap = 10,
    Set<EntityId> hidden = const {},
  }) => buildSourceSetupWizard(
    dashboard: dash ?? dashboard(),
    sweepCandidates: sweep,
    cap: cap,
    hiddenIds: hidden,
  );

  group('steps', () {
    test('nothing installed: install to do, later steps waiting', () {
      final w = wizard(
        dash: dashboard(sources: const []),
        sweep: const [],
      );
      expect(w.installStep, SourceSetupStepStatus.todo);
      expect(w.healthStep, SourceSetupStepStatus.blocked);
      expect(w.fallbackStep, SourceSetupStepStatus.blocked);
      expect(w.isComplete, isFalse);
    });

    test('installed but never checked is not healthy or set up', () {
      final w = wizard();
      expect(w.installStep, SourceSetupStepStatus.done);
      expect(w.healthStep, SourceSetupStepStatus.todo);
      expect(w.fallbackStep, SourceSetupStepStatus.todo);
      expect(w.notCheckedCount, 3);
      expect(w.respondedCount, 0);
    });

    test('all failed stays to do, never done', () {
      final w = wizard(
        dash: dashboard(
          records: {
            'a': rec(status: SourceHealth.dead),
            'b': rec(status: SourceHealth.dead),
            'c': rec(status: SourceHealth.dead),
          },
        ),
      );
      expect(w.failedCount, 3);
      expect(w.healthStep, SourceSetupStepStatus.todo);
      expect(w.fallbackStep, SourceSetupStepStatus.todo);
    });

    test('a responded source in the fallback completes the wizard', () {
      final w = wizard(
        dash: dashboard(records: {'b': rec(responseMs: 9000)}),
      );
      expect(w.slowCount, 1);
      expect(w.healthStep, SourceSetupStepStatus.done);
      expect(w.fallbackStep, SourceSetupStepStatus.done);
      expect(w.isComplete, isTrue);
    });

    test(
      'responded outside the capped fallback does not complete step 3',
      () {
        // Beta responded but sits beyond the cap: the sweep
        // never reaches it, so the fallback is not set up.
        final w = wizard(
          dash: dashboard(records: {'b': rec()}),
          cap: 2,
        );
        expect(w.healthStep, SourceSetupStepStatus.done);
        expect(w.fallback.map((e) => e.id), ['c', 'a']);
        expect(w.fallbackStep, SourceSetupStepStatus.todo);
        expect(w.isComplete, isFalse);
      },
    );
  });

  group('fallback order is the sweep order', () {
    test('preserved exactly, never re-sorted by health', () {
      // Alpha is healthy, Gamma failed — the dashboard sorts
      // Alpha first, but the fallback must stay sweep order.
      final w = wizard(
        dash: dashboard(
          records: {
            'a': rec(responseMs: 100),
            'c': rec(status: SourceHealth.dead),
          },
        ),
      );
      expect(w.fallback.map((e) => e.id), ['c', 'a', 'b']);
      expect(w.fallback.map((e) => e.sweepPosition), [1, 2, 3]);
      expect(w.fallback.first.status, SourceDashboardStatus.failed);
    });

    test('cap truncates like the sweep, duplicates keep first', () {
      final w = wizard(
        sweep: const [
          (id: EntityId('a'), name: 'Alpha'),
          (id: EntityId('a'), name: 'Alpha again'),
          (id: EntityId('b'), name: 'Beta'),
          (id: EntityId('c'), name: 'Gamma'),
        ],
        cap: 3,
      );
      // Cap first (a, a, b), then display dedupe.
      expect(w.fallback.map((e) => e.id), ['a', 'b']);
      expect(w.fallback.first.name, 'Alpha');
    });

    test('hidden sources keep their position gap, never named', () {
      final w = wizard(hidden: {EntityId('a')});
      expect(w.fallback.map((e) => e.id), ['c', 'b']);
      expect(w.fallback.map((e) => e.sweepPosition), [1, 3]);
      expect(w.hiddenFallbackCount, 1);
    });

    test('trust labels carried; unknown stays unverified', () {
      final w = wizard(
        dash: dashboard(
          trust: {
            EntityId('c'): SourceTrustLabel.community,
            EntityId('a'): SourceTrustLabel.official,
          },
        ),
      );
      expect(w.fallback[0].trust, SourceTrustLabel.community);
      expect(w.fallback[1].trust, SourceTrustLabel.official);
      expect(w.fallback[2].trust, SourceTrustLabel.unverified);
    });

    test('sweep source without a dashboard row is not checked', () {
      final w = wizard(
        sweep: const [(id: EntityId('z'), name: 'Zeta')],
      );
      expect(w.fallback.single.status, SourceDashboardStatus.notChecked);
      expect(w.fallback.single.trust, SourceTrustLabel.unverified);
      expect(w.fallbackStep, SourceSetupStepStatus.todo);
    });
  });

  test('NSFW source is named in dashboard and wizard fallback '
      '(no age filter)', () {
    // Slice3 removed nsfwHiddenSourceIds from the dashboard/wizard
    // wiring; the builders take no age/toggle filter, so an NSFW
    // source that is loaded is named like any other. Only the
    // identity/guest/incognito privacy block hides sources.
    const sources = [
      (id: EntityId('a'), name: 'Alpha'),
      (id: EntityId('nsfw'), name: 'AdultApi'),
    ];
    final dash = dashboard(
      sources: sources,
      records: {'nsfw': rec()},
    );
    expect(dash.entries.map((e) => e.name), ['AdultApi', 'Alpha']);
    final w = wizard(dash: dash, sweep: sources);
    expect(w.fallback.map((e) => e.name), ['Alpha', 'AdultApi']);
    expect(w.installedCount, 2);
  });

  group('privacy gate', () {
    for (final block in SourceTransparencyBlock.values) {
      test('$block names no sources and blocks every step', () {
        final w = wizard(
          dash: dashboard(
            records: {'a': rec()},
            block: block,
          ),
        );
        expect(w.block, block);
        expect(w.installedCount, 0);
        expect(w.respondedCount, 0);
        expect(w.fallback, isEmpty);
        expect(w.hiddenFallbackCount, 0);
        expect(w.installStep, SourceSetupStepStatus.blocked);
        expect(w.healthStep, SourceSetupStepStatus.blocked);
        expect(w.fallbackStep, SourceSetupStepStatus.blocked);
        expect(w.isComplete, isFalse);
      });
    }
  });
}
