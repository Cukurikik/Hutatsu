import 'package:flutter/material.dart';

import '../../../core/di/injector.dart';
import '../../../core/playback/resume_store.dart';
import '../../../core/playback/watch_history.dart';
import '../../../core/repository/source_repository.dart';
import '../../../core/theme/app_colors.dart';
import '../../player/player_screen.dart';
import '../model/room_state.dart';
import '../watch_room_service.dart';
import '../watch_together_controller.dart';
import '../../../l10n/l10n.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Future<void> showWatchTogetherSheet(
  BuildContext context, {
  required RoomState Function() buildInitialRoom,
  required WatchTogetherController controller,
}) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.surface,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.l10n.watchTogether,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.group_add),
              label: Text(context.l10n.createARoom),
              onPressed: () async {
                await controller.host(buildInitialRoom());
                if (ctx.mounted) Navigator.pop(ctx);
              },
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.login),
              label: Text(context.l10n.joinWithACode),
              onPressed: () async {
                final code = await _askCode(ctx);
                if (code == null || code.trim().isEmpty || !ctx.mounted) return;
                final rootContext = Navigator.of(ctx, rootNavigator: true).context;
                Navigator.pop(ctx); // close the sheet
                await joinWatchPartyByCode(rootContext, code);
              },
            ),
          ],
        ),
      ),
    ),
  );
}

/// Prompt for a room code and join it — used by the in-player sheet and the
/// dedicated "Join a watch party" entry (Settings).
Future<void> promptJoinWatchParty(BuildContext context) async {
  final code = await _askCode(context);
  if (code == null || code.trim().isEmpty || !context.mounted) return;
  await joinWatchPartyByCode(context, code);
}

/// Fetch the room for [code] and launch a player for its show, auto-joining.
/// Shows context.l10n.roomNotFound if it's missing/ended. The player handles a missing
/// local source with a clear message (see PlayerScreen).
Future<void> joinWatchPartyByCode(BuildContext context, String code) async {
  final upper = code.trim().toUpperCase();
  if (upper.isEmpty) return;
  final room = await sl<WatchRoomService>().getRoom(upper);
  if (!context.mounted) return;
  if (room == null || room.status == 'ended') {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.roomNotFound)),
    );
    return;
  }
  final repo = sl<SourceRepository>();
  Navigator.of(context, rootNavigator: true).pushPlayer<void>(PlayerRouteArgs(builder: (_) => PlayerScreen(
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
      joinRoomCode: upper,
    )));
}

Future<String?> _askCode(BuildContext context) async {
  final ctrl = TextEditingController();
  final code = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(context.l10n.enterRoomCode),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        textCapitalization: TextCapitalization.characters,
        decoration: InputDecoration(hintText: context.l10n.eGABC234),
              ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          child: Text(context.l10n.join),
        ),
      ],
    ),
  );
  ctrl.dispose();
  return code;
}
