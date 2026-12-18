import 'package:flutter/foundation.dart';

import '../models/provider_info.dart';

/// Closed vocabulary for the Detail funnel (Detail -> play / download /
/// favorite). Every value that can reach Firebase Analytics or a
/// Crashlytics breadcrumb is one of these enum names and nothing else:
/// there is deliberately no field for a title, title id, URL, search
/// query, profile name, account id or token, so no call site can leak
/// one by passing the wrong string.
enum DetailFunnelAction { view, play, download, favorite }

/// `started` is the viewer's intent (hero/episode tap, sheet opened);
/// `success` means Detail handed off (player/reader pushed, download
/// queued, list change applied) — not that playback or the download
/// itself finished. `cancelled` is the viewer backing out of a picker
/// or sheet; `failure` is a real error branch (load failed, nothing to
/// download, enqueue/sheet threw).
enum DetailFunnelOutcome { started, success, failure, cancelled }

enum DetailFunnelCategory { anime, film, manga, novel }

enum DetailFunnelSurface { phone, tv }

/// Where on Detail the action began: the hero quick actions, an
/// episode/chapter row, or the page itself (the view stage).
enum DetailFunnelOrigin { hero, episode, detail }

DetailFunnelCategory detailFunnelCategory(ProviderType type) => switch (type) {
  ProviderType.anime => DetailFunnelCategory.anime,
  ProviderType.movie => DetailFunnelCategory.film,
  ProviderType.manga => DetailFunnelCategory.manga,
  ProviderType.novel => DetailFunnelCategory.novel,
};

@immutable
class DetailFunnelEvent {
  const DetailFunnelEvent({
    required this.action,
    required this.outcome,
    required this.category,
    required this.surface,
    required this.origin,
  });

  final DetailFunnelAction action;
  final DetailFunnelOutcome outcome;
  final DetailFunnelCategory category;
  final DetailFunnelSurface surface;
  final DetailFunnelOrigin origin;

  /// The one static Analytics event name for the whole funnel.
  static const String eventName = 'detail_funnel';

  /// Closed-enum parameters only. Keys are static; values are enum
  /// names from the sets above.
  Map<String, Object> get parameters => {
    'action': action.name,
    'outcome': outcome.name,
    'content_category': category.name,
    'surface': surface.name,
    'origin': origin.name,
  };

  /// The Crashlytics breadcrumb form: the same closed enum names in a
  /// fixed shape, e.g. `detail_funnel=play:success:anime:phone:hero`.
  String get breadcrumb =>
      'detail_funnel=${action.name}:${outcome.name}:${category.name}'
      ':${surface.name}:${origin.name}';

  @override
  bool operator ==(Object other) =>
      other is DetailFunnelEvent &&
      action == other.action &&
      outcome == other.outcome &&
      category == other.category &&
      surface == other.surface &&
      origin == other.origin;

  @override
  int get hashCode => Object.hash(action, outcome, category, surface, origin);
}
