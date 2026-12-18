import 'dart:async';

import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/sync/detail_handoff.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/models/media_item.dart';
import 'detail_restoration.dart';

/// Gate snapshot read fresh from the profile store, identical
/// in shape and rule to the handoff gate. Returns null when
/// profiles are not registered (tests, early boot): no gate,
/// no save, no restore — fail-closed.
DetailHandoffGate? detailRestorationGate() {
  if (!sl.isRegistered<ViewerProfileStore>()) return null;
  final profiles = sl<ViewerProfileStore>();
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
}

/// Resolves the entry position for [item]: explicit caller
/// intent wins, otherwise the stored snapshot for the active
/// profile is restored when the gate allows it.
DetailInitialPosition detailInitialPositionFor({
  required MediaItem item,
  required int explicitTab,
  required int explicitSeason,
  required String? explicitCategory,
  required String? explicitEpisodeId,
  required double explicitScrollFraction,
}) {
  final gate = detailRestorationGate();
  final snapshot = gate == null || gate.closed
      ? null
      : DetailRestorationStore().read(gate.profileId, item.sourceId, item.url);
  return resolveDetailInitialPosition(
    explicitTab: explicitTab,
    explicitSeason: explicitSeason,
    explicitCategory: explicitCategory,
    explicitEpisodeId: explicitEpisodeId,
    explicitScrollFraction: explicitScrollFraction,
    snapshot: snapshot,
    gate:
        gate ??
        const DetailHandoffGate(
          profileId: null,
          identityLoaded: false,
          isKids: true,
          incognito: true,
          isGuest: true,
        ),
    nowMs: DateTime.now().millisecondsSinceEpoch,
  );
}

/// Fire-and-forget save of the current Detail position. Never
/// throws into browsing; a closed gate saves nothing. An
/// adult title additionally requires the same non-Kids loaded
/// identity the handoff publish requires.
void saveDetailRestoration({
  required MediaItem item,
  required bool detailIsAdult,
  required int tab,
  required int season,
  required String category,
  required double scrollFraction,
  Episode? episode,

  /// Restored episode identity to keep when no episode has
  /// been opened this session yet, so the save-on-open does
  /// not wipe the very position it just restored.
  String? fallbackEpisodeId,

  /// Profile active when the page opened. If the viewer
  /// switched profiles with this page still open, the
  /// position belongs to the old profile and must not be
  /// written under the new one.
  required String? expectedProfileId,
}) {
  final gate = detailRestorationGate();
  if (gate == null || gate.closed) return;
  if (gate.profileId != expectedProfileId) return;
  final isAdult = item.isAdult || detailIsAdult;
  if (isAdult && (gate.isKids || !gate.identityLoaded)) return;
  unawaited(
    DetailRestorationStore().write(
      gate.profileId,
      item.sourceId,
      item.url,
      DetailRestorationSnapshot(
        tab: tab.clamp(0, 2),
        season: season < 1 ? 1 : season,
        category: category == 'dub' ? 'dub' : 'sub',
        episodeId: episode?.id.value ?? fallbackEpisodeId,
        scrollFraction: scrollFraction.clamp(0.0, 1.0),
        isAdult: isAdult,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    ),
  );
}
