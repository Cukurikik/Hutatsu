import 'dart:async';

import '../locator/service_locator.dart';
import '../models/media_item.dart';
import '../mode/content_mode.dart';
import '../models/provider_info.dart';
import 'global_messenger.dart';
import 'subscription_store.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Open the Detail screen for the show a new-episode/chapter alert points to.
/// [payload] is "sourceId|url" (split on the FIRST '|' — a url may contain one).
/// The full cover / headers / title come from the stored subscription so Detail
/// renders immediately; it then re-fetches by sourceId+url anyway.
Future<void> openShowFromNotification(String? payload) async {
  if (payload == null) return;
  final i = payload.indexOf('|');
  if (i < 0) return;
  final sourceId = payload.substring(0, i);
  final url = payload.substring(i + 1);
  if (sourceId.isEmpty || url.isEmpty) return;

  final sub = _lookupSubscription(sourceId, url);

  final nav = rootNavigatorKey.currentState;
  if (nav == null) return;
  await nav.pushDetail<void>(DetailRouteArgs(item: MediaItem(
        id: EntityId(url),
        title: sub?.title ?? '',
        url: WebUrl(url),
        // Was hardcoded to anime, which opened a subscribed manga as a video
        // show. The subscription knows what it is.
        type: switch (sub?.mode) {
          ContentMode.manga => ProviderType.manga,
          ContentMode.novel => ProviderType.novel,
          _ => ProviderType.anime,
        },
        sourceId: SourceId(sourceId),
        cover: sub?.cover,
        coverHeaders: sub?.coverHeaders,
      )));
}

/// The stored subscription for a tapped alert, best-effort:
/// the store read can throw before its Hive box is open or
/// on a corrupt row, and an unguarded throw escaped to the
/// live tap callback so Detail never opened at all. A
/// broken lookup degrades to the payload-only fallback
/// (empty title; Detail re-fetches by sourceId+url),
/// exactly like an unregistered store. A valid list is
/// matched exactly as before.
Subscription? _lookupSubscription(String sourceId, String url) {
  try {
    if (!sl.isRegistered<SubscriptionStore>()) return null;
    for (final s in sl<SubscriptionStore>().all()) {
      if (s.sourceId == sourceId && s.url == url) return s;
    }
  } catch (e) {
    ErrorReporting.info(
      'subscription lookup failed · $sourceId · $e',
      context: 'notify',
    );
  }
  return null;
}

/// Open the in-app destination a tapped push broadcast asked
/// for (Firebase F4). [route] has already passed the payload
/// allowlist in `push_service.dart` (`pushRouteAllowlist`):
/// exact names only, every one argument-free in the route
/// table. The switch is the second lock — a name outside it
/// opens nothing, and no payload value is ever passed as a
/// route argument or URL.
void openPushRoute(String route) {
  final nav = rootNavigatorKey.currentState;
  if (nav == null) return;
  switch (route) {
    case AppRoutes.search:
      unawaited(nav.pushSearch());
    case AppRoutes.settings:
      unawaited(nav.pushSettings());
    case AppRoutes.myList:
      unawaited(nav.pushMyList());
    case AppRoutes.history:
      unawaited(nav.pushHistory());
    case AppRoutes.subscriptions:
      unawaited(nav.pushSubscriptions());
    case AppRoutes.downloads:
      unawaited(nav.pushDownloads());
    case AppRoutes.schedule:
      unawaited(nav.pushSchedule());
    case AppRoutes.browseSources:
      unawaited(nav.pushBrowseSources());
    default:
      return;
  }
}
