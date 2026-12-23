import 'dart:async';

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
  WatchTogetherController? controller,
  Duration actionTimeout = const Duration(seconds: 30),
  @visibleForTesting Future<void> Function(RoomState initial)? hostOverride,
  @visibleForTesting Future<RoomState?> Function(String code)? roomFetcher,
}) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.surface,
    builder: (ctx) => _WatchTogetherSheet(
      buildInitialRoom: buildInitialRoom,
      controller: controller,
      actionTimeout: actionTimeout,
      hostOverride: hostOverride,
      roomFetcher: roomFetcher,
    ),
  );
}

class _WatchTogetherSheet extends StatefulWidget {
  const _WatchTogetherSheet({
    required this.buildInitialRoom,
    required this.controller,
    required this.actionTimeout,
    this.hostOverride,
    this.roomFetcher,
  });

  final RoomState Function() buildInitialRoom;
  final WatchTogetherController? controller;

  /// Deadline for the create round-trip: a hung room service must not
  /// leave the sheet tappable-but-dead (or double-create on re-tap).
  final Duration actionTimeout;
  final Future<void> Function(RoomState initial)? hostOverride;
  final Future<RoomState?> Function(String code)? roomFetcher;

  @override
  State<_WatchTogetherSheet> createState() => _WatchTogetherSheetState();
}

class _WatchTogetherSheetState extends State<_WatchTogetherSheet> {
  bool _busy = false;

  Future<void> _create() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      await (widget.hostOverride ?? widget.controller!.host)(
        widget.buildInitialRoom(),
      ).timeout(widget.actionTimeout);
    } catch (_) {
      if (mounted) setState(() => _busy = false);
      messenger.showSnackBar(SnackBar(content: Text(l10n.somethingWentWrong)));
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _join() async {
    if (_busy) return;
    final rootContext = Navigator.of(context, rootNavigator: true).context;
    final nav = Navigator.of(context);
    final code = await _askCode(context);
    if (code == null || code.trim().isEmpty || !mounted) return;
    nav.pop(); // close the sheet
    if (!rootContext.mounted) return;
    await joinWatchPartyByCode(
      rootContext,
      code,
      actionTimeout: widget.actionTimeout,
      roomFetcher: widget.roomFetcher,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.l10n.watchTogether,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.group_add),
              label: Text(context.l10n.createARoom),
              onPressed: _busy ? null : _create,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.login),
              label: Text(context.l10n.joinWithACode),
              onPressed: _busy ? null : _join,
            ),
          ],
        ),
      ),
    );
  }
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
Future<void> joinWatchPartyByCode(
  BuildContext context,
  String code, {
  Duration actionTimeout = const Duration(seconds: 30),
  @visibleForTesting Future<RoomState?> Function(String code)? roomFetcher,
}) async {
  final upper = code.trim().toUpperCase();
  if (upper.isEmpty) return;
  final RoomState? fetched;
  try {
    // A hang/throw here used to be silent forever (the sheet is
    // already closed): deadline + honest feedback instead.
    fetched = await (roomFetcher ?? sl<WatchRoomService>().getRoom)(
      upper,
    ).timeout(actionTimeout);
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.somethingWentWrong)));
    return;
  }
  if (!context.mounted) return;
  if (fetched == null || fetched.status == 'ended') {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.roomNotFound)));
    return;
  }
  final room = fetched;
  final repo = sl<SourceRepository>();
  Navigator.of(context, rootNavigator: true).pushPlayer<void>(
    PlayerRouteArgs(
      builder: (_) => PlayerScreen(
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
      ),
    ),
  );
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
  // The dialog exit animation still builds the TextField after the
  // route future completes; disposing now throws "used after disposed".
  Future<void>.delayed(const Duration(milliseconds: 350), () => ctrl.dispose());
  return code;
}
