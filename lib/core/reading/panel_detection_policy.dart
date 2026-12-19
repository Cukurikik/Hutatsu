import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';

/// C9 — Panel-by-panel manga reading (panel / speech-balloon
/// detection): PURE policy foundation.
///
/// Nothing here runs a model, downloads weights, uploads a page, or
/// changes the reader. The model registry is EMPTY by default and
/// the gate is CLOSED: until the owner picks a detection model and
/// its licence (owner gate) and an activation round wires a real
/// on-device runner plus reader UI, every plan decision is a
/// refusal, so shipping this file changes no behaviour. The
/// existing reader surfaces are not duplicated or touched here.
///
/// Rules baked in:
/// * On-device only, by construction. A model descriptor that
///   allows cloud inference, or a plan that would send page pixels
///   anywhere, is refused at planning time. Incognito reading may
///   still detect on-device but may never cache results.
/// * A model is admissible only with a named licence, an exact
///   SHA-256 of its weights, and a bounded size. Unpinned or
///   unlicensed weights can never enter a plan.
/// * Geometry is normalised page space and fail-closed: non-finite,
///   out-of-page, degenerate, or oversized detections are dropped,
///   near-duplicates collapse to the most confident box, and a
///   page whose surviving panels cover too little (or one box
///   covering effectively everything) falls back to full-page
///   reading instead of a broken guided tour.
/// * Reading order is deterministic: panels cluster into rows by
///   vertical overlap, rows read top-to-bottom, and within a row
///   left-to-right or right-to-left per the book direction.
///   Vertical (webtoon) pages read strictly top-to-bottom.
/// * Balloons attach to the panel containing their centre, else
///   the nearest panel within a bounded distance, else they are
///   left unassigned rather than guessed into the tour.
/// * Cache keys are hashes of model identity plus page hash only:
///   never a title, URL, or source identifier.

/// Owner activation gate. Closed unless explicitly opened by an
/// activation round after the owner picks a model and licence.
class PanelDetectionGate {
  const PanelDetectionGate({this.open = false});

  final bool open;
}

enum PanelRefusal {
  gateClosed,
  noModel,
  invalidModel,
  cloudInferenceRefused,
  invalidPage,
}

enum PanelKind { panel, balloon }

enum ReadingDirection { leftToRight, rightToLeft, vertical }

/// A candidate detection model. Weights are referenced by hash
/// only; no download URL or credential can enter a descriptor.
class PanelModelDescriptor {
  const PanelModelDescriptor({
    required this.id,
    required this.version,
    required this.licenceId,
    required this.weightsSha256,
    required this.sizeBytes,
    required this.onDeviceOnly,
    required this.maxInputDimension,
  });

  final String id;
  final String version;

  /// SPDX-style licence identifier chosen by the owner, e.g.
  /// `Apache-2.0`. Empty means unlicensed and inadmissible.
  final String licenceId;
  final String weightsSha256;
  final int sizeBytes;
  final bool onDeviceOnly;

  /// Longest page edge, in pixels, the model accepts.
  final int maxInputDimension;

  static const int maxSizeBytes = 200 * 1024 * 1024;
  static const int minInputDimension = 320;
  static const int maxInputDimensionCap = 4096;

  static final RegExp _sha256 = RegExp(r'^[0-9a-f]{64}$');
  static final RegExp _id = RegExp(r'^[a-z0-9][a-z0-9._-]{1,63}$');

  bool get isAdmissible =>
      _id.hasMatch(id) &&
      version.trim().isNotEmpty &&
      licenceId.trim().isNotEmpty &&
      _sha256.hasMatch(weightsSha256) &&
      sizeBytes > 0 &&
      sizeBytes <= maxSizeBytes &&
      maxInputDimension >= minInputDimension &&
      maxInputDimension <= maxInputDimensionCap;
}

/// Registry of owner-approved models. Empty by default: with no
/// model chosen, detection is impossible rather than improvised.
class PanelModelRegistry {
  const PanelModelRegistry([this.models = const []]);

  final List<PanelModelDescriptor> models;

  PanelModelDescriptor? byId(String id) {
    for (final model in models) {
      if (model.id == id) return model;
    }
    return null;
  }
}

/// Normalised page-space rectangle, origin top-left, edges in
/// `[0, 1]`.
class PanelRect {
  const PanelRect({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final double left;
  final double top;
  final double right;
  final double bottom;

  double get width => right - left;
  double get height => bottom - top;
  double get area => width * height;
  double get centreX => (left + right) / 2;
  double get centreY => (top + bottom) / 2;

  static const double minEdge = 0.02;
  static const double minArea = 0.001;

  bool get isValid =>
      left.isFinite &&
      top.isFinite &&
      right.isFinite &&
      bottom.isFinite &&
      left >= 0 &&
      top >= 0 &&
      right <= 1 &&
      bottom <= 1 &&
      width >= minEdge &&
      height >= minEdge &&
      area >= minArea;

  bool containsPoint(double x, double y) =>
      x >= left && x <= right && y >= top && y <= bottom;

  /// Intersection-over-union with [other]; 0 when disjoint.
  double iou(PanelRect other) {
    final w = math.min(right, other.right) - math.max(left, other.left);
    final h = math.min(bottom, other.bottom) - math.max(top, other.top);
    if (w <= 0 || h <= 0) return 0;
    final intersection = w * h;
    final union = area + other.area - intersection;
    return union <= 0 ? 0 : intersection / union;
  }

  /// This rect grown by [margin] on every side, clamped to page.
  PanelRect expanded(double margin) {
    final m = margin.isFinite ? margin.clamp(0.0, 0.25) : 0.0;
    return PanelRect(
      left: math.max(0, left - m),
      top: math.max(0, top - m),
      right: math.min(1, right + m),
      bottom: math.min(1, bottom + m),
    );
  }
}

class DetectedPanel {
  const DetectedPanel({
    required this.kind,
    required this.rect,
    required this.confidence,
  });

  final PanelKind kind;
  final PanelRect rect;
  final double confidence;

  bool get isUsable =>
      rect.isValid &&
      confidence.isFinite &&
      confidence >= 0 &&
      confidence <= 1;
}

/// One stop on the guided tour: a panel plus its balloons.
class GuidedPanel {
  const GuidedPanel({required this.panel, required this.balloons});

  final DetectedPanel panel;
  final List<DetectedPanel> balloons;

  /// Zoom target: panel rect with a small breathing margin.
  PanelRect get zoomRect => panel.rect.expanded(0.015);
}

class PanelPlan {
  const PanelPlan._({
    this.refusal,
    this.model,
    this.tour = const [],
    this.fullPageFallback = false,
    this.cacheAllowed = false,
    this.cacheKey,
  });

  final PanelRefusal? refusal;
  final PanelModelDescriptor? model;
  final List<GuidedPanel> tour;

  /// True when detection ran but the page reads better whole.
  final bool fullPageFallback;

  /// False in incognito, and whenever no page hash is available.
  final bool cacheAllowed;
  final String? cacheKey;

  bool get isRefused => refusal != null;
}

class PanelDetectionPolicy {
  const PanelDetectionPolicy({
    this.gate = const PanelDetectionGate(),
    this.registry = const PanelModelRegistry(),
  });

  final PanelDetectionGate gate;
  final PanelModelRegistry registry;

  static const int maxDetectionsPerPage = 64;
  static const double minPanelConfidence = 0.55;
  static const double minBalloonConfidence = 0.65;
  static const double duplicateIou = 0.9;
  static const double minCoverage = 0.15;
  static const double fullPageCoverage = 0.98;
  static const double maxBalloonAttachDistance = 0.2;

  /// Decide whether detection may run for a page at all, before
  /// any model executes. [pageHash] is a content hash of the page
  /// image; it is the only page identity a plan may carry.
  PanelPlan plan({
    required String modelId,
    required bool incognito,
    String? pageHash,
  }) {
    if (!gate.open) {
      return const PanelPlan._(refusal: PanelRefusal.gateClosed);
    }
    final model = registry.byId(modelId);
    if (model == null) {
      return const PanelPlan._(refusal: PanelRefusal.noModel);
    }
    if (!model.onDeviceOnly) {
      return const PanelPlan._(
        refusal: PanelRefusal.cloudInferenceRefused,
      );
    }
    if (!model.isAdmissible) {
      return const PanelPlan._(refusal: PanelRefusal.invalidModel);
    }
    final hash = pageHash?.trim().toLowerCase();
    final cacheable =
        !incognito && hash != null && PanelModelDescriptor._sha256.hasMatch(hash);
    return PanelPlan._(
      model: model,
      cacheAllowed: cacheable,
      cacheKey: cacheable
          ? sha256
              .convert(utf8.encode('${model.id}@${model.version}:$hash'))
              .toString()
          : null,
    );
  }

  /// Turn raw detections for one page into a guided tour, or a
  /// full-page fallback. Pure and deterministic: same input, same
  /// tour, regardless of detection order.
  PanelPlan tourFor({
    required PanelPlan plan,
    required List<DetectedPanel> detections,
    required ReadingDirection direction,
  }) {
    if (plan.isRefused) return plan;
    if (detections.length > maxDetectionsPerPage) {
      return const PanelPlan._(refusal: PanelRefusal.invalidPage);
    }
    final panels = _dedupe(
      detections.where(
        (d) =>
            d.kind == PanelKind.panel &&
            d.isUsable &&
            d.confidence >= minPanelConfidence,
      ),
    );
    final balloons = _dedupe(
      detections.where(
        (d) =>
            d.kind == PanelKind.balloon &&
            d.isUsable &&
            d.confidence >= minBalloonConfidence,
      ),
    );
    final coverage = panels.fold<double>(0, (sum, p) => sum + p.rect.area);
    if (panels.isEmpty ||
        coverage < minCoverage ||
        (panels.length == 1 && coverage >= fullPageCoverage)) {
      return PanelPlan._(
        model: plan.model,
        fullPageFallback: true,
        cacheAllowed: plan.cacheAllowed,
        cacheKey: plan.cacheKey,
      );
    }
    final ordered = _readingOrder(panels, direction);
    final tour = [
      for (final panel in ordered)
        GuidedPanel(
          panel: panel,
          balloons: [
            for (final balloon in balloons)
              if (_ownerOf(balloon, ordered) == panel) balloon,
          ],
        ),
    ];
    return PanelPlan._(
      model: plan.model,
      tour: tour,
      cacheAllowed: plan.cacheAllowed,
      cacheKey: plan.cacheKey,
    );
  }

  /// Collapse near-duplicate boxes, keeping the most confident.
  List<DetectedPanel> _dedupe(Iterable<DetectedPanel> input) {
    final sorted = [...input]
      ..sort((a, b) => b.confidence.compareTo(a.confidence));
    final kept = <DetectedPanel>[];
    for (final candidate in sorted) {
      if (kept.every((k) => k.rect.iou(candidate.rect) < duplicateIou)) {
        kept.add(candidate);
      }
    }
    return kept;
  }

  List<DetectedPanel> _readingOrder(
    List<DetectedPanel> panels,
    ReadingDirection direction,
  ) {
    if (direction == ReadingDirection.vertical) {
      return [...panels]
        ..sort((a, b) {
          final byTop = a.rect.top.compareTo(b.rect.top);
          return byTop != 0
              ? byTop
              : a.rect.left.compareTo(b.rect.left);
        });
    }
    // Cluster into rows: a panel joins a row when it overlaps the
    // row band vertically by at least half its own height.
    final byTop = [...panels]
      ..sort((a, b) => a.rect.centreY.compareTo(b.rect.centreY));
    final rows = <List<DetectedPanel>>[];
    for (final panel in byTop) {
      var placed = false;
      for (final row in rows) {
        final bandTop = row.map((p) => p.rect.top).reduce(math.min);
        final bandBottom = row.map((p) => p.rect.bottom).reduce(math.max);
        final overlap =
            math.min(bandBottom, panel.rect.bottom) -
            math.max(bandTop, panel.rect.top);
        if (overlap >= panel.rect.height / 2) {
          row.add(panel);
          placed = true;
          break;
        }
      }
      if (!placed) rows.add([panel]);
    }
    rows.sort(
      (a, b) => a
          .map((p) => p.rect.top)
          .reduce(math.min)
          .compareTo(b.map((p) => p.rect.top).reduce(math.min)),
    );
    final rtl = direction == ReadingDirection.rightToLeft;
    return [
      for (final row in rows)
        ...(row
          ..sort(
            (a, b) => rtl
                ? b.rect.left.compareTo(a.rect.left)
                : a.rect.left.compareTo(b.rect.left),
          )),
    ];
  }

  /// Panel a balloon belongs to: containing panel first, else the
  /// nearest panel centre within [maxBalloonAttachDistance].
  DetectedPanel? _ownerOf(
    DetectedPanel balloon,
    List<DetectedPanel> panels,
  ) {
    for (final panel in panels) {
      if (panel.rect.containsPoint(balloon.rect.centreX, balloon.rect.centreY)) {
        return panel;
      }
    }
    DetectedPanel? nearest;
    var best = maxBalloonAttachDistance;
    for (final panel in panels) {
      final dx = panel.rect.centreX - balloon.rect.centreX;
      final dy = panel.rect.centreY - balloon.rect.centreY;
      final distance = math.sqrt(dx * dx + dy * dy);
      if (distance < best) {
        best = distance;
        nearest = panel;
      }
    }
    return nearest;
  }
}
