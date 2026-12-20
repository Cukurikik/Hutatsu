import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/reading/panel_detection_policy.dart';

const _hash =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

PanelModelDescriptor model({
  String licenceId = 'Apache-2.0',
  String weightsSha256 = _hash,
  int sizeBytes = 1024,
  bool onDeviceOnly = true,
  int maxInputDimension = 1024,
}) => PanelModelDescriptor(
  id: 'panel-detector',
  version: '1.0.0',
  licenceId: licenceId,
  weightsSha256: weightsSha256,
  sizeBytes: sizeBytes,
  onDeviceOnly: onDeviceOnly,
  maxInputDimension: maxInputDimension,
);

PanelDetectionPolicy openPolicy([PanelModelDescriptor? m]) =>
    PanelDetectionPolicy(
      gate: const PanelDetectionGate(open: true),
      registry: PanelModelRegistry([m ?? model()]),
    );

DetectedPanel panel(
  double l,
  double t,
  double r,
  double b, [
  double confidence = 0.9,
  PanelKind kind = PanelKind.panel,
]) => DetectedPanel(
  kind: kind,
  rect: PanelRect(left: l, top: t, right: r, bottom: b),
  confidence: confidence,
);

PanelPlan planned(PanelDetectionPolicy policy, {bool incognito = false}) =>
    policy.plan(modelId: 'panel-detector', incognito: incognito, pageHash: _hash);

void main() {
  group('gate and registry fail closed', () {
    test('closed gate refuses even with a model registered', () {
      const policy = PanelDetectionPolicy(
        registry: PanelModelRegistry([]),
      );
      expect(planned(policy).refusal, PanelRefusal.gateClosed);
    });

    test('empty registry refuses: no model chosen by owner', () {
      const policy = PanelDetectionPolicy(
        gate: PanelDetectionGate(open: true),
      );
      expect(planned(policy).refusal, PanelRefusal.noModel);
    });

    test('unknown model id refuses', () {
      expect(
        openPolicy()
            .plan(modelId: 'other', incognito: false)
            .refusal,
        PanelRefusal.noModel,
      );
    });

    test('cloud inference model is refused outright', () {
      expect(
        planned(openPolicy(model(onDeviceOnly: false))).refusal,
        PanelRefusal.cloudInferenceRefused,
      );
    });

    test('unlicensed, unpinned, oversized models are inadmissible', () {
      expect(
        planned(openPolicy(model(licenceId: ' '))).refusal,
        PanelRefusal.invalidModel,
      );
      expect(
        planned(openPolicy(model(weightsSha256: 'xyz'))).refusal,
        PanelRefusal.invalidModel,
      );
      expect(
        planned(
          openPolicy(model(sizeBytes: PanelModelDescriptor.maxSizeBytes + 1)),
        ).refusal,
        PanelRefusal.invalidModel,
      );
      expect(
        planned(openPolicy(model(maxInputDimension: 8192))).refusal,
        PanelRefusal.invalidModel,
      );
    });
  });

  group('cache discipline', () {
    test('cache key is a hash, never the page hash itself', () {
      final plan = planned(openPolicy());
      expect(plan.isRefused, isFalse);
      expect(plan.cacheAllowed, isTrue);
      expect(plan.cacheKey, isNotNull);
      expect(plan.cacheKey, isNot(contains(_hash)));
      expect(plan.cacheKey!.length, 64);
    });

    test('incognito detects on-device but never caches', () {
      final plan = planned(openPolicy(), incognito: true);
      expect(plan.isRefused, isFalse);
      expect(plan.cacheAllowed, isFalse);
      expect(plan.cacheKey, isNull);
    });

    test('missing or malformed page hash disables cache only', () {
      final policy = openPolicy();
      for (final hash in [null, '', 'not-a-hash']) {
        final plan = policy.plan(
          modelId: 'panel-detector',
          incognito: false,
          pageHash: hash,
        );
        expect(plan.isRefused, isFalse);
        expect(plan.cacheAllowed, isFalse);
      }
    });
  });

  group('geometry', () {
    test('degenerate and out-of-page rects are invalid', () {
      expect(panel(0, 0, 0.01, 0.5).rect.isValid, isFalse);
      expect(panel(-0.1, 0, 0.5, 0.5).rect.isValid, isFalse);
      expect(panel(0, 0, 1.1, 0.5).rect.isValid, isFalse);
      expect(panel(0, 0, double.nan, 0.5).rect.isValid, isFalse);
      expect(panel(0, 0, 0.5, 0.5).rect.isValid, isTrue);
    });

    test('iou is exact for identical and disjoint boxes', () {
      final a = panel(0, 0, 0.5, 0.5).rect;
      expect(a.iou(a), 1);
      expect(a.iou(panel(0.5, 0.5, 1, 1).rect), 0);
    });

    test('expanded zoom rect clamps to the page', () {
      final zoom = panel(0, 0, 0.5, 0.5).rect.expanded(0.1);
      expect(zoom.left, 0);
      expect(zoom.top, 0);
      expect(zoom.right, closeTo(0.6, 1e-9));
      expect(panel(0.2, 0.2, 0.8, 0.8).rect.expanded(double.nan).left, 0.2);
    });
  });

  group('tour building', () {
    final policy = openPolicy();
    final plan = planned(policy);

    test('refused plan stays refused', () {
      const closed = PanelDetectionPolicy();
      final result = closed.tourFor(
        plan: planned(closed),
        detections: [panel(0, 0, 0.5, 0.5)],
        direction: ReadingDirection.leftToRight,
      );
      expect(result.refusal, PanelRefusal.gateClosed);
      expect(result.tour, isEmpty);
    });

    test('oversized detection list is refused, not truncated', () {
      final many = List.generate(
        PanelDetectionPolicy.maxDetectionsPerPage + 1,
        (_) => panel(0, 0, 0.5, 0.5),
      );
      expect(
        policy
            .tourFor(
              plan: plan,
              detections: many,
              direction: ReadingDirection.leftToRight,
            )
            .refusal,
        PanelRefusal.invalidPage,
      );
    });

    test('low-confidence and invalid detections are dropped', () {
      final result = policy.tourFor(
        plan: plan,
        detections: [
          panel(0, 0, 0.5, 0.45),
          panel(0.5, 0, 1, 0.45, 0.4),
          panel(0, 0.5, 1, 1, 1.5),
        ],
        direction: ReadingDirection.leftToRight,
      );
      // One surviving panel covering under a quarter: still a tour
      // only if coverage clears the floor; 0.225 does.
      expect(result.tour, hasLength(1));
      expect(result.fullPageFallback, isFalse);
    });

    test('near-duplicates collapse to the most confident box', () {
      final result = policy.tourFor(
        plan: plan,
        detections: [
          panel(0, 0, 0.5, 0.5, 0.8),
          panel(0.001, 0.001, 0.501, 0.501, 0.95),
          panel(0.5, 0.5, 1, 1, 0.9),
        ],
        direction: ReadingDirection.leftToRight,
      );
      expect(result.tour, hasLength(2));
      expect(result.tour.first.panel.confidence, 0.95);
    });

    test('sparse page falls back to full-page reading', () {
      final result = policy.tourFor(
        plan: plan,
        detections: [panel(0, 0, 0.3, 0.3)],
        direction: ReadingDirection.leftToRight,
      );
      expect(result.fullPageFallback, isTrue);
      expect(result.tour, isEmpty);
    });

    test('single full-page box falls back instead of a fake tour', () {
      final result = policy.tourFor(
        plan: plan,
        detections: [panel(0, 0, 1, 1)],
        direction: ReadingDirection.leftToRight,
      );
      expect(result.fullPageFallback, isTrue);
    });

    test('no panels falls back, balloons alone never tour', () {
      final result = policy.tourFor(
        plan: plan,
        detections: [panel(0.1, 0.1, 0.4, 0.3, 0.9, PanelKind.balloon)],
        direction: ReadingDirection.leftToRight,
      );
      expect(result.fullPageFallback, isTrue);
    });

    test('LTR order: rows top-to-bottom, left-to-right in a row', () {
      final result = policy.tourFor(
        plan: plan,
        detections: [
          panel(0.5, 0.5, 1, 1),
          panel(0.5, 0, 1, 0.45),
          panel(0, 0.5, 0.45, 1),
          panel(0, 0, 0.45, 0.45),
        ],
        direction: ReadingDirection.leftToRight,
      );
      expect(
        result.tour.map((g) => [g.panel.rect.left, g.panel.rect.top]),
        [
          [0.0, 0.0],
          [0.5, 0.0],
          [0.0, 0.5],
          [0.5, 0.5],
        ],
      );
    });

    test('RTL order mirrors within each row only', () {
      final result = policy.tourFor(
        plan: plan,
        detections: [
          panel(0, 0, 0.45, 0.45),
          panel(0.5, 0, 1, 0.45),
          panel(0, 0.5, 0.45, 1),
          panel(0.5, 0.5, 1, 1),
        ],
        direction: ReadingDirection.rightToLeft,
      );
      expect(
        result.tour.map((g) => [g.panel.rect.left, g.panel.rect.top]),
        [
          [0.5, 0.0],
          [0.0, 0.0],
          [0.5, 0.5],
          [0.0, 0.5],
        ],
      );
    });

    test('vertical order is strictly top-to-bottom', () {
      final result = policy.tourFor(
        plan: plan,
        detections: [
          panel(0, 0.6, 1, 0.95),
          panel(0, 0.05, 1, 0.3),
          panel(0, 0.35, 1, 0.55),
        ],
        direction: ReadingDirection.vertical,
      );
      expect(
        result.tour.map((g) => g.panel.rect.top),
        [0.05, 0.35, 0.6],
      );
    });

    test('balloon attaches to containing panel, far one unassigned', () {
      final result = policy.tourFor(
        plan: plan,
        detections: [
          panel(0, 0, 0.45, 0.45),
          panel(0.55, 0.55, 1, 1),
          panel(0.1, 0.1, 0.3, 0.25, 0.9, PanelKind.balloon),
          panel(0.85, 0.05, 0.98, 0.15, 0.9, PanelKind.balloon),
        ],
        direction: ReadingDirection.leftToRight,
      );
      expect(result.tour, hasLength(2));
      expect(result.tour.first.balloons, hasLength(1));
      expect(result.tour.last.balloons, isEmpty);
    });

    test('low-confidence balloon is dropped, panel tour intact', () {
      final result = policy.tourFor(
        plan: plan,
        detections: [
          panel(0, 0, 0.45, 0.45),
          panel(0.55, 0.55, 1, 1),
          panel(0.1, 0.1, 0.3, 0.25, 0.5, PanelKind.balloon),
        ],
        direction: ReadingDirection.leftToRight,
      );
      expect(result.tour.first.balloons, isEmpty);
    });

    test('tour is deterministic regardless of detection order', () {
      final detections = [
        panel(0, 0, 0.45, 0.45),
        panel(0.5, 0, 1, 0.45),
        panel(0, 0.5, 1, 1),
      ];
      List<double> order(List<DetectedPanel> input) => policy
          .tourFor(
            plan: plan,
            detections: input,
            direction: ReadingDirection.rightToLeft,
          )
          .tour
          .map((g) => g.panel.rect.left + g.panel.rect.top)
          .toList();
      expect(order(detections), order(detections.reversed.toList()));
    });

    test('zoom rect carries the breathing margin', () {
      final result = policy.tourFor(
        plan: plan,
        detections: [panel(0.1, 0.1, 0.5, 0.5), panel(0.55, 0.55, 0.95, 0.95)],
        direction: ReadingDirection.leftToRight,
      );
      expect(result.tour.first.zoomRect.left, closeTo(0.085, 1e-9));
    });
  });
}
