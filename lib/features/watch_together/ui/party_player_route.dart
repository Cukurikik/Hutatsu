// lib/features/watch_together/ui/party_player_route.dart
import 'package:flutter/material.dart';

import '../../../core/di/injector.dart';
import '../../../core/playback/resume_store.dart';
import '../../../core/playback/watch_history.dart';
import '../../../core/repository/source_repository.dart';
import '../../player/player_screen.dart';
import '../model/room_state.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Returns a [MaterialPageRoute] that opens [PlayerScreen] configured for a
/// Watch Party room.  Used both by [routeAfterJoin] (lobby screen) and by the
/// viewer follow-driver in [WatchTogetherController] so both code paths build
/// an identical player without a lobby↔controller import cycle.
///
/// `joinRoomCode` is intentionally omitted — the viewer has already joined via
/// [WatchTogetherController.join] before this route is pushed.
MaterialPageRoute<dynamic> buildPartyPlayerRoute(
  RoomState room, {
  RouteSettings? settings,
}) {
  final repo = sl<SourceRepository>();
  return MaterialPageRoute(
    settings: settings,
    builder: (_) => PopScope(
      // Viewer can't Back out of the synced player; they leave via
      // the party bar's Leave. No onPopInvokedWithResult: canPop
      // false alone blocks the pop (R30).
      canPop: false,
      child: PlayerScreen(
        sourceId: SourceId(room.sourceId),
        episodesResolver: () => repo.episodes(
          WebUrl(room.showUrl),
          category: room.category,
          sourceId: SourceId(room.sourceId),
        ),
        resumeEpisodeId: EpisodeId(room.episodeId),
        resumeEpisodeNumber: room.episodeNumber,
        resumePosition: Duration(milliseconds: room.positionMs),
        resume: sl<ResumeStore>(),
        resolveSources: (u) =>
            repo.sources(u, sourceId: SourceId(room.sourceId), fast: true),
        history: sl<WatchHistory>(),
        showTitle: room.showTitle,
        cover: ImageUrl(room.cover),
        showUrl: room.showUrl,
        category: room.category,
        malId: room.malId,
        // joinRoomCode intentionally omitted — join already happened.
      ),
    ),
  );
}
