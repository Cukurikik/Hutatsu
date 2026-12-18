// God-file ronde 4: anggota statis diekstrak jadi top-level di
// library terpisah, tanpa perubahan perilaku.
import 'dart:async';
import 'package:flutter/services.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/resume_store.dart';
import '../../core/playback/subtitle_search_service.dart';
import '../../core/tv/tv_playback_failure.dart';
import '../../core/playback/tv_playback_tracker.dart';
import 'tv_progressive_sources.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'tv_native_play.dart';

const tvNativeCh = MethodChannel('zangetsu/tv_player');
bool handlerBound = false;
/// Set when [tvNativePlay] fails during source resolution — surfaced by
/// [launchTvPlayback] instead of a generic error dialog.
TvPlaybackLoadFailure? lastFailureState;
/// Populated when the native ExoPlayer reports a fatal playback error
/// (e.g. PARSING_CONTAINER_NOT_SUPPORTED) — the source resolved fine, but
/// the stream couldn't tvNativePlay. [launchTvPlayback] reads this after [tvNativePlay]
/// returns and offers Try Next Source / Select Source. Null when tvNativePlay
/// succeeded or the user simply backed out.
String? lastPlaybackErrorCodeState;
/// The episode the native player was on when it reported [lastPlaybackErrorCodeState].
/// The viewer may have moved past the start episode, so an automatic source
/// hop must replay THIS one, not the one the session opened on.
int? lastPlaybackErrorIndexState;
/// How long a fresh (non-fast) re-resolve may take after the native player
/// reports an expired link (HTTP 403). Same budget as the phone player.
Duration refreshTimeoutState = const Duration(seconds: 15);
/// How long the picker waits on the running resolve's snapshot.
const Duration pollSnapshotTimeout = Duration(seconds: 2);
// Current session context — set on [tvNativePlay], read by the native→Dart handlers.
// Only one native player is on screen at a time, so a plain static context is
// enough (a new tvNativePlay() overwrites it).
Future<List<VideoSource>> Function(EpisodeUrl episodeUrl)? resolve;
TvProgressiveSources? progressiveSources;
int tvNativeSession = 0;
List<Episode> tvNativeEpisodes = const [];
SourceId tvNativeSourceId = SourceId('');
ShowId tvNativeShowId = ShowId('');
ShowUrl? tvNativeShowUrl;
String tvNativeShowTitle = '';
ImageUrl? tvNativeCover;
Map<String, String>? tvNativeCoverHeaders;
MalId? tvNativeMalId;
String? skipTitle;
ImdbId? skipImdbId;
TmdbId? skipTmdbId;
bool skipIsTv = false;
TvPlaybackTracker? tracker;
List<SubtitleSearchResult> subResults =
    const [];
 // last online search
String tvNativeCategory = 'sub';
ResumeStore? tvNativeResume;
/// Fired once when the opening episode's source resolves and its
/// payload is handed to the native player — the launch handoff.
/// Set by [tvNativePlay], cleared after firing; a new session
/// (source hop) overwrites it.
void Function()? onLaunchedState;
TorrentId? torrentId;
/// How long playback will wait on episode-name metadata before giving up.
/// Warm cache returns instantly; this only bites on a cold, slow fetch.
const Duration metaWait = Duration(seconds: 2);
