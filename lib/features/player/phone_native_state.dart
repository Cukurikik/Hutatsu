// God-file ronde 4: anggota statis diekstrak jadi top-level di
// library terpisah, tanpa perubahan perilaku.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/resume_store.dart';
import '../../core/playback/watch_history.dart';
import '../../core/tracker/simkl_playback_session.dart';
import 'player_engine_fallback.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'phone_playback_launch.dart';
import 'phone_playback_args.dart';

const phoneNativeCh = MethodChannel('zangetsu/phone_player');
({Widget content, VoidCallback restore})? Function()? phoneNativeOnDocked;
/// The player started (true) or gave up (false) shrinking into the mini
/// player, so the page behind it can be shown during the move.
void Function(bool reveal)? phoneNativeOnMinimizing;
VoidCallback? restoreDockRoute;
int? dockedSession;
Completer<void>? dockFrame;
final dockPlaying = StreamController<bool>.broadcast();
bool handlerBound = false;
/// Completes when the Activity reports it closed, carrying the final
/// position, duration and episode index.
Completer<Map<String, dynamic>?>? phoneNativeClosed;
Future<List<VideoSource>> Function(EpisodeUrl episodeUrl)? resolve;
Future<List<VideoSource>?> Function(EpisodeUrl episodeUrl)?
phoneNativeResolveDownloaded;
PhoneSourcesPoll? phoneNativePollSources;
List<Episode> phoneNativeEpisodes = const [];
SourceId phoneNativeSourceId = SourceId('');
ShowId phoneNativeShowId = ShowId('');
ShowId? phoneNativeDownloadShowId;
bool phoneNativeAllowDownloads = true;
int downloadToken = 0;
({
  int token,
  int index,
  String category,
  Episode episode,
  List<VideoSource> sources,
})?
downloadChoice;
ShowUrl? phoneNativeShowUrl;
String phoneNativeShowTitle = '';
/// Live Activity proven-safe verdict for this session, from the
/// genre/adult evidence the caller actually had (ronde 72).
bool phoneNativeProvenSafeTitle = false;
ImageUrl? phoneNativeCover;
Map<String, String>? phoneNativeCoverHeaders;
MalId? phoneNativeMalId;
String? phoneNativeScrobbleTitle;
TmdbId? phoneNativeTmdbId;
bool phoneNativeTmdbIsTv = false;
ImdbId? phoneNativeImdbId;
String phoneNativeCategory = 'sub';
List<String> phoneNativeAvailableCategories = const [];
SessionId phoneNativeSessionId = SessionId(0);
String? phoneNativeShowDescription;
ResumeStore? phoneNativeResume;
WatchHistory? phoneNativeHistory;
bool phoneNativeAutoResume = true;
bool phoneNativePeek = false;
VideoSource? seedSource;
int phoneNativeStartIndex = 0;
int resumeOverride = 0;
bool seedUsed = false;
final Set<int> scrobbledEpisodes = {};
bool markedWatching = false;
SimklPlaybackSession? simklPlayback;
int simklIndex = -1;
bool phoneNativeIsMovie = false;
PlayerEngineFallback? phoneNativeEngineFallback;
void Function(PhonePlaybackFailure)? phoneNativeOnEngineFallback;
PhonePlaybackFailure? pendingEngineFailure;
bool phoneNativeForceInitialResume = false;
final engineSources = <int, List<VideoSource>>{};
(int, int, String, Episode)? mirrorPollScope;
final stremioSources = <int, List<VideoSource>>{};
ModalRoute<dynamic>? subtitleStyleRoute;
bool subtitleStyleOpen = false;
final prefetchedEpisodes = <(int, String)>{};
