import 'package:flutter/foundation.dart';

/// Closed vocabulary for the push funnel (BE7): how broadcast
/// push deliveries end up, counted without ever carrying the
/// payload. Every value that can reach Firebase Analytics is
/// one of these enum names (or yes/no) and nothing else: there
/// is deliberately no field for a title, body, message id,
/// route value, image URL, profile or token, so no call site
/// can leak one by passing the wrong string.
enum PushFunnelStage {
  /// Arrived while the app was in the foreground.
  foreground,

  /// The user tapped the system notification (including the
  /// tap-to-launch initial message).
  opened,

  /// Arrived while backgrounded/terminated. The background
  /// isolate cannot evaluate the identity gate, so it stores
  /// only a content-free receipt marker; the count is reported
  /// (bucketed) on the next gate-open sync, or silently
  /// discarded if the gate is definitively closed by then.
  background,
}

/// `recorded` means a validated message was handed to the
/// announcement recorder under a still-open gate; `invalid`
/// means a payload arrived under an open gate but failed the
/// allowlist validation (broken or hostile sender); `received`
/// is the background-marker count drained on gate open.
enum PushFunnelOutcome { recorded, invalid, received }

/// Background receipts are reported bucketed, never exact:
/// the exact count of broadcasts a device received while away
/// is more than the funnel needs.
enum PushFunnelCountBucket {
  one,
  few,
  many;

  static PushFunnelCountBucket fromCount(int count) =>
      count <= 1 ? one : (count <= 5 ? few : many);
}

@immutable
class PushFunnelEvent {
  const PushFunnelEvent({
    required this.stage,
    required this.outcome,
    this.hasRoute = false,
    this.hasImage = false,
    this.countBucket,
  });

  final PushFunnelStage stage;
  final PushFunnelOutcome outcome;

  /// Whether the validated payload carried an allowlisted
  /// route / a public-https image. Presence only; the route
  /// name and image URL themselves are never sent.
  final bool hasRoute;
  final bool hasImage;

  /// Set only for [PushFunnelStage.background] receipts.
  final PushFunnelCountBucket? countBucket;

  /// The one static Analytics event name for the whole funnel.
  static const String eventName = 'push_funnel';

  /// Closed-enum parameters only. Keys are static; values are
  /// enum names or yes/no from the sets above.
  Map<String, Object> get parameters => {
    'stage': stage.name,
    'outcome': outcome.name,
    'route_present': hasRoute ? 'yes' : 'no',
    'image_present': hasImage ? 'yes' : 'no',
    if (countBucket != null) 'count_bucket': countBucket!.name,
  };

  String get breadcrumb =>
      'push_funnel=${stage.name}:${outcome.name}'
      ':${hasRoute ? 'route' : 'noroute'}'
      ':${hasImage ? 'image' : 'noimage'}'
      '${countBucket == null ? '' : ':${countBucket!.name}'}';

  @override
  bool operator ==(Object other) =>
      other is PushFunnelEvent &&
      stage == other.stage &&
      outcome == other.outcome &&
      hasRoute == other.hasRoute &&
      hasImage == other.hasImage &&
      countBucket == other.countBucket;

  @override
  int get hashCode =>
      Object.hash(stage, outcome, hasRoute, hasImage, countBucket);
}
