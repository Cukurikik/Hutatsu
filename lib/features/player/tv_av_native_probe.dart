// God-file ronde 4: anggota statis diekstrak jadi top-level di
// library terpisah, tanpa perubahan perilaku.
import 'dart:async';
import 'package:dio/dio.dart';
import 'package:hutatsu/core/network/network_client.dart';
import 'package:flutter/services.dart';
import '../../core/download/hls_downloader.dart';
import '../../core/di/injector.dart';
import '../../core/discord/discord_presence.dart';
import '../../core/discord/discord_rpc.dart';
import '../../core/metadata/episode_metadata_service.dart';
import '../../core/models/episode.dart';
import '../../core/models/episode_title.dart';
import '../../core/models/provider_info.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/filler_service.dart';
import '../../core/playback/source_selection.dart';
import '../../core/playback/tv_track_helpers.dart';
import '../../core/playback/watch_history.dart';
import '../../core/tv/tv_playback_failure.dart';
import '../../core/zmode/playback_resolver.dart';
import '../../core/zmode/source_matcher.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'tv_av_native_state.dart';
import 'tv_av_native_play.dart';

Future<VideoSource?> tvAvNativeResolveSource(
  Episode ep, {
  String? category,
}) async {
  final cat = category ?? tvAvNativeCategory;
  try {
    final sources = await resolve!(EpisodeUrl(tvEpisodeUrl(ep.url, cat)));
    final picked = pickDefault(
      sources,
      prefer: cat == 'dub' ? AudioKind.dub : AudioKind.sub,
    );
    if (picked == null && sources.isEmpty) {
      lastFailureState ??= const TvPlaybackLoadFailure(
        TvPlaybackLoadFailureKind.episodeNotAvailable,
      );
    }
    return picked;
  } on NoSourceMatch catch (e) {
    lastFailureState ??= classifyPlaybackError(
      e,
      mode: playbackContentMode(showUrl: tvAvNativeShowUrl),
    );
    rethrow;
  } on EpisodeNotAvailable catch (e) {
    lastFailureState ??= classifyPlaybackError(
      e,
      mode: playbackContentMode(showUrl: tvAvNativeShowUrl),
    );
    rethrow;
  } catch (_) {
    lastFailureState ??= TvPlaybackLoadFailure(
      TvPlaybackLoadFailureKind.generic,
      mode: playbackContentMode(showUrl: tvAvNativeShowUrl),
    );
    rethrow;
  }
}
Map<String, dynamic> tvAvNativeStreamPayload(VideoSource src, int positionMs) =>
    {...tvAvNativeSrcMap(src), 'positionMs': positionMs};
void tvAvNativeSaveProgress(
  int index,
  int posMs,
  int durMs, {
  bool completed = false,
}) {
  if (index < 0 || index >= tvAvNativeEpisodes.length || durMs <= 0 || posMs <= 0) {
    return;
  }
  final ep = tvAvNativeEpisodes[index];
  tvAvNativeResume?.save(
    tvAvNativeSourceId,
    tvAvNativeShowId,
    EpisodeId(ep.id),
    Duration(milliseconds: posMs),
    Duration(milliseconds: durMs),
  );
  sl<WatchHistory>().save(
    HistoryEntry(
      sourceId: tvAvNativeSourceId,
      showId: ShowId(tvAvNativeShowId),
      showTitle: tvAvNativeShowTitle,
      cover: tvAvNativeCover,
      coverHeaders: tvAvNativeCoverHeaders,
      showUrl: ShowUrl(tvAvNativeShowUrl ?? ''),
      category: tvAvNativeCategory,
      episodeId: EpisodeId(ep.id),
      episodeNumber: ep.number,
      episodeUrl: EpisodeUrl(ep.url),
      position: Duration(milliseconds: posMs),
      duration: Duration(milliseconds: durMs),
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      malId: tvAvNativeMalId,
    ),
    flush: true,
  );
  tracker?.maybeScrobble(
    index: index,
    episode: ep,
    positionMs: posMs,
    durationMs: durMs,
    force: completed,
  );
  ErrorReporting.debug('[TvAvNativePlayer] saved ep=${ep.id} pos=$posMs');
}
void tvAvNativeAnnounceWatching(
  Episode ep, {
  int positionMs = 0,
  int durationMs = 0,
  bool playing = true,
}) {
  if (tvAvNativeShowTitle.isEmpty || !sl.isRegistered<DiscordRpc>()) return;
  if (durationMs <= 0) return;
  unawaited(
    sl<DiscordRpc>().setWatching(
      title: tvAvNativeShowTitle,
      episodeLabel: discordEpisodeLabel(ep),
      posterUrl: tvAvNativeCover,
      position: Duration(milliseconds: positionMs),
      duration: Duration(milliseconds: durationMs),
      playing: playing,
    ),
  );
}
void tvAvNativeAnnounceBrowsing() {
  if (!sl.isRegistered<DiscordRpc>()) return;
  sl<DiscordRpc>().clear(delay: DiscordRpc.playerExitClearDelay);
}
String tvAvNativeTvAvNativeEpisodeLabel(Episode ep) => episodePresenceDetails(ep) ?? '';
List<bool> tvAvNativeTvAvNativeFillerFlags(List<Episode> episodes, Set<int> fillers) =>
    [for (final episode in episodes) isFillerEpisode(episode, fillers)];
Future<List<Episode>> tvAvNativeEnrichEpisodes(
  List<Episode> episodes, {
  MalId? malId,
  TmdbId? tmdbId,
  bool tmdbIsTv = false,
  bool anime = false,
}) async {
  if (!sl.isRegistered<EpisodeMetadataService>()) return episodes;
  try {
    return await sl<EpisodeMetadataService>()
        .enrich(
          episodes: episodes,
          type: anime ? ProviderType.anime : ProviderType.movie,
          malId: malId,
          tmdbId: tmdbId,
          tmdbIsTv: tmdbIsTv,
        )
        .timeout(metaWait);
  } catch (_) {
    return episodes;
  }
}
String? tvAvNativeMimeFor(VideoSource src) {
  final u = src.url.toLowerCase();
  if (src.container == SourceContainer.hls || u.contains('.m3u8')) {
    return 'application/x-mpegURL';
  }
  if (u.contains('.mpd')) return 'application/dash+xml';
  if (u.contains('.mp4')) return 'video/mp4';
  return null;
}
/// Media-timeline origin for HLS sideloaded VTT mapping.
/// Returns `{seconds, reason}` from fMP4 tfdt, MPEG-TS PTS, or EXT-X-START.
Future<Map<String, dynamic>> tvAvNativeProbeHlsEpoch(
  WebUrl url,
  Map<String, String> headers,
) async {
  ErrorReporting.debug('[hutatsu-sub-timing] HLS epoch probe GET $url');
  try {
    final textDio = NetworkClientProfile.cdnText.create(
      extraHeaders: headers,
    );
    var playlistUrl = url;
    var text = (await textDio.get<String>(playlistUrl)).data;
    if (text == null || text.trim().isEmpty) {
      return {'seconds': 0.0, 'reason': 'playlist fetch failed'};
    }
    if (hlsPlaylistIsMaster(text)) {
      final next = hlsFirstUriLine(text);
      if (next == null) {
        return {'seconds': 0.0, 'reason': 'no variant URI'};
      }
      playlistUrl = WebUrl(Uri.parse(playlistUrl).resolve(next).toString());
      ErrorReporting.debug('[hutatsu-sub-timing] HLS epoch variant $playlistUrl');
      text = (await textDio.get<String>(playlistUrl)).data;
      if (text == null || text.trim().isEmpty) {
        return {'seconds': 0.0, 'reason': 'variant fetch failed'};
      }
    }
    if (hlsPlaylistIsEncrypted(text)) {
      return {'seconds': 0.0, 'reason': 'encrypted segments'};
    }
    final startTag = hlsExtXStartOffset(text);
    final mapUri = hlsExtXMapUri(text);
    final segments = hlsMediaSegments(text, max: 4096);
    ErrorReporting.debug(
      '[hutatsu-sub-timing] HLS tags ${hlsPlaylistTagSummary(text)}',
    );
    if (segments.isEmpty) {
      return {'seconds': 0.0, 'reason': 'no segment URI'};
    }
    final discPad = hlsLeadingDiscontinuitySeconds(segments);
    final dateRange = hlsDateRangeDuration(text);
    final totalExtinf = segments.fold<double>(0, (a, s) => a + s.duration);
    final firstExtinf = segments
        .take(12)
        .map((s) => s.duration.toStringAsFixed(3))
        .join(',');
    final discIdx = [
      for (var i = 0; i < segments.length; i++)
        if (segments[i].discontinuity) i,
    ];
    ErrorReporting.debug(
      '[hutatsu-sub-timing] HLS media nSeg=${segments.length} '
      'sumEXTINF=${totalExtinf.toStringAsFixed(3)}s '
      'START=${startTag?.toStringAsFixed(3) ?? "-"} '
      'discPad=${discPad?.toStringAsFixed(3) ?? "-"} '
      'discAt=${discIdx.isEmpty ? "none" : discIdx.join(",")} '
      'dateRange=${dateRange?.toStringAsFixed(3) ?? "-"} '
      'firstEXTINF=[$firstExtinf]',
    );

    Future<Uint8List?> fetchPrefix(String u) async {
      try {
        final bytesDio = NetworkClientProfile.cdnBytes.create(
          extraHeaders: {'Range': 'bytes=0-1048575', ...headers},
        );
        final res = await bytesDio.get<List<int>>(u);
        final raw = res.data;
        if (raw == null || raw.isEmpty) return null;
        return Uint8List.fromList(raw);
      } on DioException catch (e) {
        ErrorReporting.debug(
          '[hutatsu-sub-timing] HLS epoch fetch ${e.response?.statusCode ?? e.type} $u',
        );
        return null;
      } catch (e) {
        ErrorReporting.debug('[hutatsu-sub-timing] HLS epoch fetch error $e');
        return null;
      }
    }

    bool looksLikeAdUrl(String u) {
      final lower = u.toLowerCase();
      return lower.contains('ad-site') ||
          lower.contains('ibyteimg.com') ||
          lower.contains('/ads/') ||
          lower.contains('advert') ||
          lower.contains('preroll');
    }

    Uint8List? initBytes;
    if (mapUri != null) {
      final initUrl = Uri.parse(playlistUrl).resolve(mapUri).toString();
      ErrorReporting.debug('[hutatsu-sub-timing] HLS epoch init $initUrl');
      initBytes = await fetchPrefix(initUrl);
    }

    final toFetch = <int>{};
    var elapsed = 0.0;
    for (var i = 0; i < segments.length; i++) {
      final abs = Uri.parse(playlistUrl).resolve(segments[i].uri).toString();
      if (looksLikeAdUrl(abs)) {
        elapsed += segments[i].duration;
        continue;
      }
      if (toFetch.isEmpty) toFetch.add(i); // first non-ad
      if (elapsed >= 11 && elapsed <= 20) toFetch.add(i);
      elapsed += segments[i].duration;
    }
    // Prefer a few early content segments even if the first is an ad.
    for (var i = 0; i < segments.length && toFetch.length < 4; i++) {
      final abs = Uri.parse(playlistUrl).resolve(segments[i].uri).toString();
      if (!looksLikeAdUrl(abs)) toFetch.add(i);
    }

    MpegTsInspect? firstInspect;
    double? ptsMinusPlaylist;
    double? firstEpoch;
    var probedFirstContent = false;
    for (final idx in toFetch.toList()..sort()) {
      final seg = segments[idx];
      final segUrl = Uri.parse(playlistUrl).resolve(seg.uri).toString();
      ErrorReporting.debug('[hutatsu-sub-timing] HLS epoch segment[$idx] $segUrl');
      final segBytes = await fetchPrefix(segUrl);
      if (segBytes == null || segBytes.isEmpty) continue;
      ErrorReporting.debug(
        '[hutatsu-sub-timing] HLS epoch magic[$idx] ${hlsSegmentMagic(segBytes)} '
        '(${segBytes.length}B)',
      );
      final media =
          hlsUnwrapSegment(segBytes) ??
          (initBytes != null ? hlsUnwrapSegment(initBytes) : null);
      if (media == null) continue;
      if (!identical(media, segBytes)) {
        ErrorReporting.debug(
          '[hutatsu-sub-timing] HLS epoch unwrapped[$idx] '
          '+${segBytes.length - media.length}B prefix → ${hlsSegmentMagic(media)}',
        );
      }
      final unwrappedInit = initBytes == null
          ? null
          : (hlsUnwrapSegment(initBytes) ?? initBytes);

      if (isoLooksLikeFmp4(media) ||
          (unwrappedInit != null && isoLooksLikeFmp4(unwrappedInit))) {
        final t = fmp4BaseMediaTimeSeconds(unwrappedInit ?? media, media);
        ErrorReporting.debug(
          '[hutatsu-sub-timing] HLS epoch fMP4[$idx] '
          'tfdt=${t?.toStringAsFixed(3) ?? "none"}s',
        );
        if (t != null && t >= 8 && t <= 30) {
          return {'seconds': t, 'reason': 'fMP4 tfdt'};
        }
      }

      final inspect = mpegTsInspect(media);
      ErrorReporting.debug(
        '[hutatsu-sub-timing] HLS epoch TS[$idx] ${inspect.summary}',
      );
      if (inspect.ptsSamples.isNotEmpty) {
        ErrorReporting.debug(
          '[hutatsu-sub-timing] HLS epoch PTS samples[$idx] '
          '${inspect.ptsSamples.map((t) => t.toStringAsFixed(3)).join(",")}',
        );
      }
      firstInspect ??= inspect;
      var playlistT = 0.0;
      for (var j = 0; j < idx; j++) {
        playlistT += segments[j].duration;
      }
      final origin = inspect.videoPts ?? inspect.audioPts;
      if (origin != null) {
        final delta = origin - playlistT;
        ErrorReporting.debug(
          '[hutatsu-sub-timing] HLS epoch pts-playlist[$idx] '
          'pts=${origin.toStringAsFixed(3)} playlist=${playlistT.toStringAsFixed(3)} '
          'delta=${delta.toStringAsFixed(3)}',
        );
        if (delta >= 8 && delta <= 30) {
          ptsMinusPlaylist ??= delta;
        }
      }
      if (!probedFirstContent) {
        probedFirstContent = true;
        final tsEpoch = inspect.epoch;
        ErrorReporting.debug(
          '[hutatsu-sub-timing] HLS epoch candidate[$idx] '
          '${tsEpoch == null ? "none (clocks ~0, not Apple padding)" : "${tsEpoch.toStringAsFixed(3)}s ${inspect.summary}"}',
        );
        firstEpoch = tsEpoch;
      }
    }

    if (firstEpoch != null) {
      return {
        'seconds': firstEpoch,
        'reason': 'MPEG-TS ${firstInspect?.summary}',
      };
    }

    if (ptsMinusPlaylist != null) {
      return {
        'seconds': ptsMinusPlaylist,
        'reason': 'PTS−playlist ${ptsMinusPlaylist.toStringAsFixed(3)}s',
      };
    }
    if (discPad != null) {
      return {'seconds': discPad, 'reason': 'EXT-X-DISCONTINUITY bumper'};
    }
    if (dateRange != null) {
      return {'seconds': dateRange, 'reason': 'EXT-X-DATERANGE'};
    }
    if (startTag != null && startTag.abs() >= 8 && startTag.abs() <= 30) {
      return {'seconds': startTag.abs(), 'reason': 'EXT-X-START'};
    }
    ErrorReporting.debug(
      '[hutatsu-sub-timing] HLS epoch none — media clock ~0, '
      'playlist ${totalExtinf.toStringAsFixed(3)}s, '
      '${firstInspect?.summary ?? "no TS"}',
    );
    return {
      'seconds': 0.0,
      'reason': 'TS ${firstInspect?.summary ?? "no inspect"}',
    };
  } catch (e) {
    final short = e is DioException
        ? 'HTTP ${e.response?.statusCode ?? e.type.name}'
        : '$e';
    ErrorReporting.debug('[hutatsu-sub-timing] HLS epoch probe failed: $short');
    return {'seconds': 0.0, 'reason': 'probe failed: $short'};
  }
}
/// When sidecar VTT lives under a different CDN encode folder than the
/// playing HLS, align EXTINF sequences to find *leading* content only.
/// Raw duration delta is usually extra credits at the tail — do not apply it.
Future<Map<String, dynamic>> tvAvNativeProbeVttEncodeSkew(
  MediaUrl streamUrl,
  SubtitleUrl subtitleUrl,
  double streamDuration,
  Map<String, String> headers,
) async {
  final videoId = hlsCdnEncodeId(WebUrl(streamUrl));
  final subId = hlsCdnEncodeId(WebUrl(subtitleUrl));
  ErrorReporting.debug(
    '[hutatsu-sub-timing] encode ids video=${videoId ?? "-"} '
    'sub=${subId ?? "-"} streamDur=${streamDuration.toStringAsFixed(3)}',
  );
  if (videoId == null || subId == null) {
    return {'seconds': 0.0, 'reason': 'no encode ids in URLs'};
  }
  if (videoId == subId) {
    ErrorReporting.debug('[hutatsu-sub-timing] encode ids match — same pack');
    return {'seconds': 0.0, 'reason': 'same encode'};
  }

  final textDio = NetworkClientProfile.cdnTextLenient.create(
    extraHeaders: headers,
  );

  Future<String?> getText(WebUrl url, String label) async {
    ErrorReporting.debug('[hutatsu-sub-timing] $label GET $url');
    try {
      final res = await textDio.get<String>(url);
      final code = res.statusCode ?? 0;
      final text = res.data;
      if (code >= 400 || text == null || text.trim().isEmpty) {
        ErrorReporting.debug('[hutatsu-sub-timing] $label HTTP $code $url');
        return null;
      }
      return text;
    } catch (e) {
      ErrorReporting.debug('[hutatsu-sub-timing] $label failed $url: $e');
      return null;
    }
  }

  Future<Map<String, String>> collectMedia(String seed, String label) async {
    final out = <String, String>{};

    Future<void> ingest(WebUrl url, String body) async {
      if (hlsPlaylistIsMaster(body)) {
        ErrorReporting.debug(
          '[hutatsu-sub-timing] $label master '
          '${hlsPlaylistPreview(body, maxLines: 16)}',
        );
        for (final v in hlsVariantUrisOrdered(body, MediaUrl(url))) {
          if (out.containsKey(v)) continue;
          final nested = await getText(WebUrl(v), '$label variant');
          if (nested == null || hlsPlaylistIsMaster(nested)) continue;
          out[v] = nested;
        }
        return;
      }
      out[url] = body;
    }

    final seedBody = await getText(WebUrl(seed), label);
    if (seedBody != null) await ingest(WebUrl(seed), seedBody);
    final master = seed.replaceFirst(RegExp(r'[^/]+$'), 'master.m3u8');
    if (master != seed) {
      final masterBody = await getText(WebUrl(master), '$label master');
      if (masterBody != null) await ingest(WebUrl(master), masterBody);
    }
    return out;
  }

  void logFingerprints(String label, Map<String, String> playlists) {
    if (playlists.isEmpty) {
      ErrorReporting.debug('[hutatsu-sub-timing] $label: none');
      return;
    }
    for (final e in playlists.entries) {
      final name = Uri.tryParse(e.key)?.pathSegments.last ?? e.key;
      final segs = hlsMediaSegments(e.value, max: 8192);
      ErrorReporting.debug(
        '[hutatsu-sub-timing] $label $name ${hlsExtinfFingerprint(segs)}',
      );
    }
  }

  final playingMaps = await collectMedia(streamUrl, 'playing playlist');
  logFingerprints('playing', playingMaps);
  if (playingMaps.isEmpty) {
    return {'seconds': 0.0, 'reason': 'playing playlist unreachable'};
  }

  final swapped = hlsCdnSwapEncode(WebUrl(streamUrl), EntityId(subId));
  final vttMaster = swapped?.replaceFirst(RegExp(r'[^/]+$'), 'master.m3u8');
  ErrorReporting.debug(
    '[hutatsu-sub-timing] VTT encode differs from video — probing '
    'sibling playlists (all renditions)',
  );
  final vttSeed = swapped ?? vttMaster;
  if (vttSeed == null) {
    return {'seconds': 0.0, 'reason': 'VTT-encode playlist unreachable'};
  }
  final vttMaps = await collectMedia(vttSeed, 'VTT-encode playlist');
  logFingerprints('VTT-encode', vttMaps);
  if (vttMaps.isEmpty) {
    return {'seconds': 0.0, 'reason': 'VTT-encode playlist unreachable'};
  }

  final hits = <String, double>{};
  for (final tvAvNativePlay in playingMaps.entries) {
    final playName = Uri.tryParse(tvAvNativePlay.key)?.pathSegments.last ?? tvAvNativePlay.key;
    final playDurs = [
      for (final s in hlsMediaSegments(tvAvNativePlay.value, max: 8192)) s.duration,
    ];
    final playDur = playDurs.fold<double>(0, (a, b) => a + b);
    for (final vtt in vttMaps.entries) {
      final vttName = Uri.tryParse(vtt.key)?.pathSegments.last ?? vtt.key;
      final vttDurs = [
        for (final s in hlsMediaSegments(vtt.value, max: 8192)) s.duration,
      ];
      final vttDur = vttDurs.fold<double>(0, (a, b) => a + b);
      final lead = hlsLeadingExtinfSkew(playDurs, vttDurs);
      final delta = playDur - vttDur;
      ErrorReporting.debug(
        '[hutatsu-sub-timing] EXTINF pair $playName vs $vttName '
        'skew=${lead == null ? "no-match" : "${lead.toStringAsFixed(3)}s"} '
        'durDelta=${delta.toStringAsFixed(3)}s',
      );
      if (lead != null) hits['$playName|$vttName'] = lead;
    }
  }

  final inRange = hits.entries
      .where((e) => e.value.abs() >= 8 && e.value.abs() <= 30)
      .toList();
  if (inRange.length == 1) {
    final lead = inRange.first.value;
    return {
      'seconds': lead,
      'reason':
          'EXTINF leading ${lead.toStringAsFixed(3)}s '
          'via ${inRange.first.key}',
    };
  }
  if (inRange.length > 1) {
    final values = inRange.map((e) => e.value).toList();
    final same = values.every((v) => (v - values.first).abs() < 0.2);
    if (same) {
      return {
        'seconds': values.first,
        'reason':
            'EXTINF leading ${values.first.toStringAsFixed(3)}s '
            '(${inRange.length} pairs)',
      };
    }
    ErrorReporting.debug(
      '[hutatsu-sub-timing] EXTINF leading ambiguous: '
      '${inRange.map((e) => "${e.key}=${e.value.toStringAsFixed(3)}").join("; ")}',
    );
  }

  final zero = hits.values.where((v) => v.abs() < 0.2).length;
  return {
    'seconds': 0.0,
    'reason': hits.isEmpty
        ? 'no EXTINF alignment across renditions'
        : zero > 0
        ? 'EXTINF aligned at start on $zero pair(s); '
              'duration gap is tail — not applied'
        : 'no 8–30s EXTINF leading skew',
  };
}
