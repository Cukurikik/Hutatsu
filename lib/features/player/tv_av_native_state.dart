// God-file ronde 4: anggota statis diekstrak jadi top-level di
// library terpisah, tanpa perubahan perilaku.
import 'dart:async';
import 'package:flutter/services.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/resume_store.dart';
import '../../core/playback/subtitle_search_service.dart';
import '../../core/playback/tv_playback_tracker.dart';
import '../../core/tv/tv_playback_failure.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const tvAvNativeCh = MethodChannel('zangetsu/tv_player');
bool handlerBound = false;
TvPlaybackLoadFailure? lastFailureState;
Future<List<VideoSource>> Function(EpisodeUrl episodeUrl)? resolve;
List<Episode> tvAvNativeEpisodes = const [];
SourceId tvAvNativeSourceId = SourceId('');
ShowId tvAvNativeShowId = ShowId('');
ShowUrl? tvAvNativeShowUrl;
String tvAvNativeShowTitle = '';
ImageUrl? tvAvNativeCover;
Map<String, String>? tvAvNativeCoverHeaders;
MalId? tvAvNativeMalId;
String? skipTitle;
ImdbId? skipImdbId;
TmdbId? skipTmdbId;
bool skipIsTv = false;
TvPlaybackTracker? tracker;
List<SubtitleSearchResult> subResults = const [];
String tvAvNativeCategory = 'sub';
ResumeStore? tvAvNativeResume;
double subtitleSkewSeconds = 0;
double subtitleSkewAfterSeconds = 0;
const Duration metaWait = Duration(seconds: 2);
