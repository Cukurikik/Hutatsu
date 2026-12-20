import 'dart:async';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/models/media_item.dart';
import '../../core/models/provider_info.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/profile_scope.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/app_intents/handoff_activity.dart';
import '../../core/sync/detail_handoff.dart';
import '../../core/sync/sync_engine.dart';
import '../../core/sync/sync_lease.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Production wiring for the cross-device Detail handoff. Returns
/// null when sync or profiles are not registered (tests, early
/// boot): no service, no offer, no publish — fail-closed.
DetailHandoffService? detailHandoffService() {
  if (!sl.isRegistered<SyncEngine>() ||
      !sl.isRegistered<ViewerProfileStore>()) {
    return null;
  }
  final profiles = sl<ViewerProfileStore>();
  return DetailHandoffService(
    engine: sl<SyncEngine>(),
    gate: () {
      final activeId = profiles.activeId;
      return DetailHandoffGate(
        profileId: activeId == EntityId(kDefaultProfileId)
            ? null
            : activeId.value,
        identityLoaded: profiles.isLoadedForCurrentUser,
        isKids: profiles.activeProfile.isKids,
        incognito: IncognitoMode.on,
        isGuest: profiles.dataProfileId == kGuestProfileId,
      );
    },
    deviceId: ProfileSyncLeaseGate.persistedDeviceId,
  );
}

/// Fire-and-forget publish of the current Detail position. Never
/// throws into browsing; a closed gate publishes nothing.
void publishDetailHandoff({
  required MediaItem item,
  required bool detailIsAdult,
  required int tab,
  required int season,
  required String category,
  required double scrollFraction,
  Episode? episode,
}) {
  // UX22: Apple Handoff mirrors the same Detail position to the
  // viewer's other Apple device (iOS only, Spotlight privacy
  // gate inside the service; refused titles clear instead).
  if (sl.isRegistered<HandoffActivityService>()) {
    sl<HandoffActivityService>().publish(
      item,
      detailIsAdult: detailIsAdult,
    );
  }
  final service = detailHandoffService();
  if (service == null) return;
  unawaited(() async {
    final deviceId = await ProfileSyncLeaseGate.persistedDeviceId();
    final gateProfile = sl<ViewerProfileStore>().activeId;
    await service.publish(
      DetailHandoff(
        profileId: gateProfile == EntityId(kDefaultProfileId)
            ? null
            : gateProfile.value,
        sourceId: item.sourceId.value,
        itemId: item.id.value,
        itemUrl: item.url.value,
        title: item.title,
        type: item.type.name,
        isAdult: item.isAdult || detailIsAdult,
        episodeId: episode?.id.value,
        episodeNumber: episode?.number,
        season: season,
        category: category,
        tab: tab,
        scrollFraction: scrollFraction,
        originDeviceId: deviceId,
        origin: sl.isRegistered<AppMode>() && sl<AppMode>().isTv
            ? DetailHandoffOrigin.tv
            : DetailHandoffOrigin.phone,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }());
}

/// Rebuilds the Detail entry from a handoff. Identity only: no
/// cover, headers or saved state ride the handoff, so the page
/// loads fresh from its source exactly like a search result.
MediaItem mediaItemFromHandoff(DetailHandoff handoff) => MediaItem(
  id: EntityId(handoff.itemId),
  title: handoff.title,
  url: WebUrl(handoff.itemUrl),
  type: ProviderType.values.firstWhere(
    (t) => t.name == handoff.type,
    orElse: () => ProviderType.anime,
  ),
  sourceId: SourceId(handoff.sourceId),
  isAdult: handoff.isAdult,
);
