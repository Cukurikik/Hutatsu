import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/state/session_snapshot.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/l10n/l10n.dart';

import '../player/player_screen.dart';
import '../reader/manga_reader_screen.dart';

/// P4: once per launch, after the shell is up (profile gate passed),
/// offer to reopen the exact player/reader session a process death
/// interrupted. Declining clears the snapshot; accepting clears it too
/// and reopens the saved queue at the saved index/position/page —
/// position/page themselves still come from ResumeStore/ReadStore.
bool _offeredThisLaunch = false;

Future<void> maybeOfferSessionRestore(BuildContext context) async {
  if (_offeredThisLaunch) return;
  _offeredThisLaunch = true;
  if (!sl.isRegistered<SessionSnapshotStore>()) return;
  final store = sl<SessionSnapshotStore>();
  final snapshot = store.read();
  if (snapshot == null || !context.mounted) return;
  final l10n = context.l10n;
  final resume = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(
        snapshot.kind == SessionKind.player
            ? l10n.continueWatching
            : l10n.continueReading,
      ),
      content: Text('${snapshot.showTitle}\n${snapshot.current.title}'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(l10n.resume),
        ),
      ],
    ),
  );
  await store.clear();
  if (resume != true || !context.mounted) return;
  if (snapshot.kind == SessionKind.player) {
    final repo = sl<SourceRepository>();
    await Navigator.of(context).pushPlayer<void>(
      PlayerRouteArgs(
        builder: (_) => PlayerScreen(
          sourceId: snapshot.sourceId,
          episodes: snapshot.queue,
          startIndex: snapshot.index,
          resumeEpisodeId: EpisodeId(snapshot.current.id),
          resumeEpisodeNumber: snapshot.current.number,
          resumePosition: Duration(milliseconds: snapshot.positionMs),
          resume: sl<ResumeStore>(),
          resolveSources: (u) =>
              repo.sources(u, sourceId: snapshot.sourceId, fast: true),
          history: sl<WatchHistory>(),
          showTitle: snapshot.showTitle,
          cover: ImageUrl.fromNullable(snapshot.cover),
          showUrl: ShowUrl.fromNullable(snapshot.showUrl),
          category: snapshot.category,
          malId: MalId.fromNullable(snapshot.malId),
          scrobbleTitle: snapshot.malId != null ? snapshot.showTitle : null,
        ),
        nativeHandoff:
            PlatformInfo.system().isAndroid &&
            sl<PlaybackPrefs>().externalPlayerPackage ==
                PlaybackPrefs.androidPlayerId,
      ),
    );
  } else {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MangaReaderScreen(
          sourceId: snapshot.sourceId,
          showId: ShowId(snapshot.showId),
          showUrl: ShowUrl.fromNullable(snapshot.showUrl),
          showTitle: snapshot.showTitle,
          cover: ImageUrl.fromNullable(snapshot.cover),
          chapters: snapshot.queue,
          startIndex: snapshot.index,
          malId: MalId.fromNullable(snapshot.malId),
        ),
      ),
    );
  }
}
