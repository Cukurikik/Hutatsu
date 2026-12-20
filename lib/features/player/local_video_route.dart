import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/resume_store.dart';
import '../../core/share/local_video_link.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'player_screen.dart';

/// Player route for one local video file. Lives in features/player
/// (audit R19): core/share owns link matching only and must not
/// import the player screen; the composition root registers this
/// builder into [LocalVideoLink.routeBuilder] at boot.
/// The player, wired to play exactly this one file.
///
/// Shaped exactly like `launchDownloadedEpisode`: a ONE-ENTRY episode list
/// plus a `resolveSources` that ignores its argument and hands back the local
/// URL. The single episode is the part that matters — the player drives
/// playback from the episode list and calls `resolveSources` with an episode
/// url, so passing none left it with nothing to play and a white screen.
///
/// The existing player is otherwise reused untouched; it already plays
/// `content://`, which is how SAF downloads play today.
Route<void> localVideoRoute(Uri uri, {RouteSettings? settings}) {
  final raw = uri.toString();
  final ep = Episode(id: EntityId(raw), title: LocalVideoLink.titleFor(uri), url: WebUrl(raw));
  return MaterialPageRoute(
    settings: settings,
    builder: (_) => PlayerScreen(
      // Not a real source id. Prefixed so nothing mistakes it for one: the
      // repository is never asked to resolve against it.
      sourceId: SourceId('local:file'),
      episodes: [ep],
      startIndex: 0,
      resume: sl<ResumeStore>(),
      // The raw uri goes straight through: media_kit's Media.normalizeURI
      // already turns an Android content:// into an fd:// itself (see
      // AndroidContentUriProvider). Converting it here first only hid that
      // from it and handed libmpv a scheme it doesn't parse.
      resolveSources: (_) async => [
        VideoSource(
          url: WebUrl(raw),
          container: SourceContainer.mp4,
          quality: 'Local',
          label: LocalVideoLink.titleFor(uri),
        ),
      ],
      showTitle: LocalVideoLink.titleFor(uri),
    ),
  );
}
