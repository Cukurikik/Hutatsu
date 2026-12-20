// God-file ronde 4: bagian dari PlayerCubit yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'dart:io';
import 'package:media_kit/media_kit.dart' hide PlayerState;
import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/audio_track_kind.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/subtitle_language.dart';
import '../../core/playback/source_selection.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/repository/source_repository.dart';
import '../../core/stremio/stremio_provider.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/zmode/zmode_ids.dart';
import '../watch_together/model/room_state.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';
import 'player_controller.dart';

extension PlayerCubitPlayback on PlayerCubit {
  void init(int index) {
    // Start mpv tuning now; [open] awaits it before opening so the options
    // (HLS fake-extension relaxation, reconnect, …) are in effect for the file.
    unawaited(mpvConfigured);
    ensureFiller(); // background filler lookup for auto-skip (anime only)
    unawaited(enrichEpisodeTitles());
    emit(state.copyWith(tracks: player.state.tracks));
    pcSubs.add(
      player.stream.tracks.listen((t) {
        emit(state.copyWith(tracks: t));
        // Tracks just arrived — restore remembered audio/subtitle. When the
        // stream's track list loads AFTER we've applied an external soft sub,
        // mpv can drift off it (auto-select another track / none), silently
        // overriding the preferred language. If the currently-selected sub is
        // no longer the one we chose, re-arm so tryApplySubPref re-applies it.
        // Guarded on drift (not on every track change) so re-applying a URI sub
        // — which media_kit does via a fresh `sub-add` — can't loop.
        reapplyIfDrifted();
        tryApplyAudioPref();
        tryApplySubPref();
      }),
    );
    pcSubs.add(
      player.stream.playing.listen((v) {
        pcPlaying = v;
        if (sourceId == stremioSourceId && !v) resumePauseEpoch++;
        syncSimkl();
        if (v) {
          discordPaused = false;
          discordPauseTimer?.cancel();
          pushDiscordWatching();
          return;
        }
        // Seek/buffer briefly reports not-playing. Only freeze Discord after
        // a real pause holds.
        discordPauseTimer?.cancel();
        discordPauseTimer = Timer(const Duration(milliseconds: 600), () {
          if (!pcPlaying) {
            discordPaused = true;
            pushDiscordWatching();
          }
        });
      }),
    );
    pcSubs.add(
      player.stream.position.listen((p) {
        final jumped = (p - lastPos).abs() > const Duration(seconds: 3);
        lastPos = p;
        // Keep the resume target as a FLOOR for re-opens until we're safely past
        // it (NOT the instant it's touched — a re-open firing right then would
        // otherwise lose the floor and snap back to ~0). 15s past = stable.
        if (pendingResume > Duration.zero &&
            p > pendingResume + const Duration(seconds: 15)) {
          pendingResume = Duration.zero;
        }
        // Force the resume seek to actually STICK. Some remote MP4 hosts briefly
        // report the resume position (mpv's `start` property) then reset to 0
        // and play from the beginning — the seek-on-open silently failed, and a
        // one-shot re-seek can be fooled by that transient reading. So while a
        // resume is still pending and we're playing well short of it, re-issue
        // the seek, paced so each range request has time to land (never
        // thrashing). Cleared automatically once playback gets past the target.
        if (pendingResume > Duration.zero &&
            lastDur > Duration.zero &&
            pendingResume < lastDur &&
            p + const Duration(seconds: 15) < pendingResume) {
          final nowS = DateTime.now().millisecondsSinceEpoch;
          if (nowS - lastResumeSeekMs > 2500) {
            lastResumeSeekMs = nowS;
            player.seek(pendingResume);
          }
        }
        // Opt-in auto-skip of the opening / ending. Sits here (not in the player
        // UI) so it still fires with the controls hidden or the screen off.
        maybeAutoSkip(p);
        maybeAbLoop(p);

        // Slow safety net for mid-episode subtitle loss with no tracks event
        // (HLS blip): re-apply at most every 30s while position advances.
        final driftNowMs = DateTime.now().millisecondsSinceEpoch;
        if (driftNowMs - lastSubDriftCheckMs > 30000) {
          lastSubDriftCheckMs = driftNowMs;
          reapplyIfDrifted();
        }

        if (p > Duration.zero) {
          startedThisSource = true; // source is playing
          pcEverStarted = true; // ...and something has played at least once
          startTimer?.cancel();
          startTimer = null;
          neverStartedTimer?.cancel();
          neverStartedTimer = null;
          if (!markedWatching) {
            markedWatching = true;
            markWatching(); // "started watching" → CURRENT on AniList now
          }
        }

        syncSimkl();

        // Throttled progress capture so Continue Watching fills mid-episode
        // (without waiting for an episode switch / dispose). Cheap: at most one
        // write every ~5s. NOT gated on duration — downloaded HLS (concatenated
        // TS) often reports no duration, and we still want resume to work.
        final now = DateTime.now().millisecondsSinceEpoch;
        if (jumped) pushDiscordWatching();

        if (now - lastHistoryMs >= 5000) {
          lastHistoryMs = now;
          persist();
        }

        // Seamless binge: once we pass ~85% of the episode, resolve the NEXT
        // episode's stream in the background so advancing is instant. Fires at
        // most once per current episode (re-armed when the index changes).
        final idx = state.currentIndex;
        if (prefetchedNextForIndex != idx &&
            idx + 1 < episodes.length &&
            lastDur > Duration.zero &&
            (prefetchNextForIdx == idx || p >= lastDur * 0.85)) {
          prefetchedNextForIndex = idx;
          final nextUrl = pcEpisodeUrl(episodes[idx + 1]);
          if (sourceId == stremioSourceId &&
              Platform.isAndroid &&
              sl.isRegistered<StremioProvider>()) {
            unawaited(
              sl<StremioProvider>().prefetchVideoSources(
                WebUrl(nextUrl),
                allowTorrent: true,
              ),
            );
          } else if (sourceId == ZmodeIds.sourceId) {
            // Z Mode used to skip this entirely, because SourceRepository's
            // own prefetch throws for the zm pseudo source — so every episode
            // of a binge paid the full resolve again (7.3s median across 139
            // plays, 20s at p90). The catalogue resolves it the same way Play
            // will, and the winning source is already known here: we are
            // playing from it. Fire-and-forget; a failure just means the next
            // Play does the work itself, exactly as it did before.
            sl<CatalogueRepository>()
                .sources(EpisodeUrl(nextUrl), sourceId: sourceId, fast: true)
                .catchError((_) => <VideoSource>[]);
          } else {
            sl<SourceRepository>().prefetch(EpisodeUrl(nextUrl), sourceId: sourceId);
            if (sl<PlaybackPrefs>().cacheNextEpisodeEarly &&
                !sl<AppMode>().isTv) {
              unawaited(warmNextLink(WebUrl(nextUrl)));
            }
          }
        }
      }),
    );
    pcSubs.add(
      player.stream.duration.listen((d) {
        lastDur = d;
        if (d > Duration.zero) pushDiscordWatching();
        // The duration arriving is mpv's "ready" signal (its STATE_READY): only
        // now is the stream reliably seekable. A remote MP4 reports duration
        // only after its moov atom loads, and any seek issued before that is
        // clamped to 0 — the "always resumes from 0" bug. So apply the pending
        // resume HERE, the moment seeking is possible. (This is how CloudStream
        // does it — re-seek to the saved position on STATE_READY.)
        if (pendingResume > Duration.zero && d > Duration.zero) {
          if (pendingResume >= d) {
            // Mark is at/after the end (corrupted/too-large) — can't resume
            // there; drop it so playback + saving proceed normally.
            pendingResume = Duration.zero;
          } else if (lastPos < pendingResume) {
            player.seek(pendingResume);
          }
        }
        // Re-assert the subtitle preference ONCE at STATE_READY. A soft sub
        // applied during the racy open can end up SELECTED but not rendering
        // (mpv added it before the stream finished loading). Re-applying here —
        // the point where a manual pick reliably renders — forces a fresh
        // `sub-add` so the preferred language actually shows. The duplicate mpv
        // track this creates is hidden from the picker (see mediaSubtitleTracks).
        if (d > Duration.zero && !subReadyReapplied && wantedSubId != null) {
          subReadyReapplied = true;
          subApplied = false;
          tryApplySubPref();
        }
        // Auto-translate the subtitle once the episode is ready (opt-in).
        if (d > Duration.zero) maybeAutoTranslate();
        // Fetch accurate OP/ED skip times once the episode length is known.
        if (d > Duration.zero && skipsForIndex != state.currentIndex) {
          skipsForIndex = state.currentIndex;
          fetchSkips(state.currentIndex, d);
        }
      }),
    );
    // Completion is handled by the player screen (it shows the "Up next"
    // countdown card and then advances), so the controller doesn't auto-advance
    // here — avoids double-advancing. We DO use it to force an AniList scrobble
    // (covers HLS streams that report no duration, so the 92% check never fires).
    pcSubs.add(
      player.stream.completed.listen((done) {
        if (done) {
          syncSimkl(completed: true);
          maybeScrobble(force: true);
        }
      }),
    );
    pcSubs.add(player.stream.error.listen((e) => onPlaybackError(e)));
    pcSubs.add(
      player.stream.buffering.listen((buffering) {
        syncSimkl(buffering: buffering);
      }),
    );
    // A stream that never starts never buffers and may never emit an error
    // (a 403 HLS playlist mpv retries forever), so without a backstop the
    // screen would sit there indefinitely. A source that has produced no frame
    // within the window below is treated as dead and cycles to the next source.
    // (CloudStream has no auto-switch at all — error or stall, the user picks.
    // We keep only this open-time backstop so one dead link doesn't strand
    // playback; mid-playback stalls never switch sources anymore.)
    openEpisode(index);
  }
  // ── Public playback helpers (used by the Netflix-style overlay) ───────────

  /// The latest position seen from the mpv stream. Used by the cast handoff to
  /// start the Cast receiver at the exact position local playback left off.
  Duration get currentPosition => lastPos;
  /// Chromecast (and similar) progress while local mpv is paused. Updates
  /// resume / Continue Watching on the same path as the position stream.
  void syncExternalProgress(Duration position, Duration duration) {
    if (position <= Duration.zero) return;
    if (duration > Duration.zero) lastDur = duration;
    final jumped = (position - lastPos).abs() > const Duration(seconds: 3);
    if (jumped) markUserSeek(position);
    lastPos = position;
    if (position > Duration.zero) {
      startedThisSource = true;
      pcEverStarted = true;
      if (!markedWatching) {
        markedWatching = true;
        markWatching();
      }
    }
    if (jumped) pushDiscordWatching();
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - lastHistoryMs >= 5000) {
      lastHistoryMs = now;
      unawaited(persist());
    }
  }
  void setRate(double r) => player.setRate(r);
  /// Current video-decoder mode ('hw'|'hw+'|'sw'|'auto') — drives the in-player
  /// decoder button label.
  String get decoderMode => sl<PlaybackPrefs>().videoDecoder;
  /// Switch the video decoder AT RUNTIME: mpv re-initialises its decoder in
  /// place, so a stuttering / green / black stream can be fixed WITHOUT leaving
  /// the video. Also persisted as the new default for future opens.
  Future<void> setDecoder(String mode) async {
    await sl<PlaybackPrefs>().setVideoDecoder(mode);
    softwareDecoderFallbackActive = false;
    final p = player.platform;
    if (p is NativePlayer) {
      try {
        await p.setProperty('hwdec', sl<PlaybackPrefs>().hwdecValue);
      } catch (e) {
        ErrorReporting.warning('hwdec failed: $e', context: 'player');
      }
    }
  }
  /// Apply a USER-chosen playback speed and persist it — per-title (this
  /// movie/series) AND globally (so new titles start at the same preference).
  /// Best-effort; mirrors [rememberQuality].
  void setRateRemembered(double r) {
    player.setRate(r);
    final url = showUrl;
    if (url != null && url.isNotEmpty) {
      sl<TitlePrefsStore>().setSpeed(sourceId, url, r);
    }
    sl<PlaybackPrefs>().setDefaultSpeed(r);
  }
  /// True when the local user is a viewer in a Watch Together room (not the
  /// host). When this is the case, local transport actions are suppressed so
  /// the viewer cannot desync from the host's authoritative playback state.
  bool get isRoomViewer => roomRole == RoomRole.client;
  void togglePlay() {
    if (isRoomViewer) return;
    final willPlay = !player.state.playing;
    player.playOrPause();
    if (roomRole == RoomRole.host) {
      onLocalPlayback?.call(willPlay ? 'play' : 'pause', lastPos);
    }
  }
  /// Seek by [delta] (signed), clamped into 0..duration.
  void seekBy(Duration delta) {
    if (isRoomViewer) return;
    pendingResume = Duration.zero; // user took control → drop the resume floor
    final target = lastPos + delta;
    final dur = lastDur;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (dur > Duration.zero && target > dur ? dur : target);
    markUserSeek(clamped);
    player.seek(clamped);
    if (roomRole == RoomRole.host) onLocalPlayback?.call('seek', clamped);
  }
  /// Record a deliberate user seek to [target]. Besides flagging the jump as
  /// legitimate, it moves the glitch-guard baseline ([goodPos]) to the seek
  /// target — otherwise a large but valid seek (e.g. scrubbing 9 min ahead)
  /// looks like a garbage forward jump to [persist] and gets rejected, so the
  /// new position is never saved and resume snaps back to where you were before
  /// the seek.
  void markUserSeek(Duration target) {
    final now = DateTime.now().millisecondsSinceEpoch;
    userSeekMs = now;
    goodPos = target;
    goodPosMs = now;
    // P4: a seek while paused produces no playing position ticks, so
    // the 5s persist throttle never fires and a process death would
    // restore the pre-seek position. Persist once the seek settles;
    // a newer seek supersedes this one via userSeekMs.
    Future.delayed(const Duration(milliseconds: 700), () {
      if (isClosed || peek || userSeekMs != now) return;
      unawaited(persist().catchError((_) {}));
    });
  }
  List<AudioKind> get audioKinds => availableKinds(state.sources);
  AudioKind? get activeKind => state.active?.kind;
  // ── Scrub-preview source (Netflix-style thumbnails) ───────────────────────
  /// HTTP headers needed to fetch [previewUri] (auth/referer for some mirrors).
  Map<String, String>? get previewHeaders => state.active?.headers;
  /// Whether the active media is a local/offline file (vs. an http stream).
  /// Local previews are instant and free; online ones cost a little data.
  bool get isLocalMedia {
    final u = state.active?.url;
    return u != null && !u.startsWith('http');
  }
  /// Switch to the best source of the given audio [k] (Sub/Dub), preserving
  /// the live position.
  Future<void> switchAudio(AudioKind k) async {
    final s = pickDefault(
      state.sources,
      prefer: k,
      preferQuality: pcPreferredQuality(),
    );
    if (s != null) await switchSource(s);
  }
  // ── Embedded/soft track selection (CloudStream-style picker) ──────────────
  // Tracks populate after a media opens (driven by player.stream.tracks).

  /// Embedded audio tracks for the open media (excludes the synthetic
  /// auto/no entries media_kit always reports).
  List<AudioTrack> get mediaAudioTracks {
    final loaded = state.tracks.audio
        .where((t) => t.id != 'auto' && t.id != 'no')
        .toList();
    if (audioRenditions.isEmpty) return loaded;
    // The languages we kept OUT of the master aren't tracks until they're
    // picked, so list them as uri tracks. Choosing one attaches that single
    // stream (mpv `audio-add`) instead of reopening — the same load-on-demand
    // ExoPlayer does, which is why we can skip 17 of these at open time.
    final have = loaded.map((t) => t.id).toSet();
    return [
      ...loaded,
      for (final r in audioRenditions)
        if (r.uri != keptAudioUri && !have.contains(r.uri))
          AudioTrack.uri(r.uri, title: r.displayName, language: r.lang),
    ];
  }
  /// The second line under an audio track: how many channels, and the codec.
  ///
  /// Two sources for it, because of the trade this player makes. mpv fills
  /// [AudioTrack.channels] and [AudioTrack.codec] only for streams it has
  /// actually opened, and we deliberately hand it one rendition and attach the
  /// rest on demand — that is what took a start from 38s to 5s. So for a
  /// rendition nobody has picked yet, fall back to the CHANNELS attribute the
  /// master playlist already told us, which costs no fetch.
  ///
  /// Null when neither knows, so the row just shows its name.
  String? audioDetail(AudioTrack t) {
    final parts = <String>[
      ?PlayerCubit.channelLabel(
        t.channelscount ?? PlayerCubit.channelCount(t.channels) ?? renditionCount(EntityId(t.id)),
      ),
      ?t.codec?.toUpperCase(),
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }
  /// The channel count the master playlist declared for [id], for a rendition
  /// mpv has not opened and so knows nothing about.
  int? renditionCount(EntityId id) {
    for (final r in audioRenditions) {
      if (r.uri == ResourceUri(id)) return PlayerCubit.channelCount(r.channels);
    }
    return null;
  }
  /// The video renditions mpv found inside the open media, best first.
  ///
  /// This is the fallback for streams our own HLS-master parsing can't read —
  /// notably DASH (`.mpd`), which has no `#EXT-X-STREAM-INF` lines at all, so
  /// [state.qualities] comes back empty and the Quality button hides itself.
  /// mpv demuxes the manifest anyway and reports each rendition as a track, so
  /// asking the player what it found covers whatever it can play, not just the
  /// one format we taught ourselves to parse.
  ///
  /// Only consulted when the HLS list is empty — a stream that already yields
  /// variants keeps the existing path, including its `hls-bitrate` pinning.
  List<VideoTrack> get mediaVideoTracks {
    final seen = <int>{};
    final out = <VideoTrack>[];
    for (final t in state.tracks.video) {
      if (t.id == 'auto' || t.id == 'no') continue;
      final h = t.h ?? 0;
      if (h <= 0) continue; // no resolution to label it with
      if (!seen.add(h)) continue; // one entry per rung
      out.add(t);
    }
    return stableSorted(out, (a, b) => (b.h ?? 0).compareTo(a.h ?? 0));
  }
  /// Switch to one of [mediaVideoTracks]. Unlike [selectQuality] this doesn't
  /// reopen anything — mpv swaps the rendition in place.
  Future<void> selectVideoTrack(VideoTrack t) async {
    pcSelectedVideoTrack = t;
    try {
      await player.setVideoTrack(t);
    } catch (e) {
      ErrorReporting.debug('[quality] setVideoTrack failed: $e');
    }
  }
  /// The rendition currently on screen — what the Quality sheet should tick.
  ///
  /// Not just the user's last pick: before they've chosen anything mpv has
  /// already auto-selected a rung, and with nothing ticked the sheet looked
  /// like nothing was selected at all. Ask the player first, and fall back to
  /// the frame size it reports, since an auto-selected track comes back as the
  /// synthetic id 'auto' that matches nothing in the list.
  VideoTrack? get selectedVideoTrack {
    final tracks = mediaVideoTracks;
    if (tracks.isEmpty) return null;
    final current = player.state.track.video.id;
    for (final t in tracks) {
      if (t.id == current) return t;
    }
    final h = player.state.height;
    if (h != null && h > 0) {
      for (final t in tracks) {
        if (t.h == h) return t;
      }
    }
    return pcSelectedVideoTrack;
  }
  /// Embedded subtitle tracks for the open media (excludes auto/no). Also
  /// excludes externally `sub-add`ed tracks — a source soft-sub applied via
  /// SubtitleTrack.uri shows up in mpv's track list with its URL as the id,
  /// which would duplicate the entry already listed under source subtitles
  /// (and pile up on every re-apply). Those are surfaced via [softSubs] instead.
  List<SubtitleTrack> get mediaSubtitleTracks => state.tracks.subtitle
      .where(
        (t) =>
            t.id != 'auto' &&
            t.id != 'no' &&
            !t.id.startsWith('http') &&
            !t.id.startsWith('/'),
      )
      .toList();
  /// Currently-selected audio track (id == 'auto'/'no' for the synthetic ones).
  AudioTrack get activeAudioTrack => player.state.track.audio;
  /// Currently-selected subtitle track (id == 'no' when subs are off).
  SubtitleTrack get activeSubtitleTrack => player.state.track.subtitle;
  Future<void> setAudioTrack(AudioTrack t) async {
    final generation = pcGen;
    audioApplied = true;
    final url = showUrl;
    final pref = PlayerCubit.audioPrefKey(t.language, t.title, EntityId(t.id));
    if (url != null && url.isNotEmpty && pref.isNotEmpty) {
      try {
        await sl<TitlePrefsStore>().setAudioTrack(sourceId, url, pref);
      } catch (_) {
        ErrorReporting.debug('[player] Could not save audio preference');
      }
    }
    if (isClosed || generation != pcGen) return;
    await player.setAudioTrack(t);
  }
 // remembered audio track restored this episode

  /// Restore the title's remembered embedded audio track once per episode
  /// (multi-audio files). Retried from the tracks stream as tracks load.
  void tryApplyAudioPref() {
    if (audioApplied) return;
    final url = showUrl;
    if (url == null) return;
    final pref = sl<TitlePrefsStore>().audioTrack(sourceId, url);
    if (pref == null) {
      audioApplied = true;
      return;
    }
    final want = PlayerCubit.wantedAudio(pref);
    // The exact track first. Only if this release does not carry that title
    // does the language decide, which is all the old keys ever had.
    for (final byTitle in [true, false]) {
      for (final t in mediaAudioTracks) {
        final hit = byTitle
            ? want.title.isNotEmpty &&
                  (t.title ?? '').trim().toLowerCase() == want.title
            : want.lang.isNotEmpty &&
                  (t.language ?? '').trim().toLowerCase() == want.lang &&
                  // D4: same language is not the same track when one is
                  // audio description and the other is the main track.
                  isDescribedAudio(title: t.title) ==
                      isDescribedAudio(title: want.title);
        if (hit) {
          player.setAudioTrack(t);
          audioApplied = true;
          return;
        }
      }
    }
    // Not loaded yet — retry on the next tracks update.
  }
  Future<void> applyManualSubtitle(
    Future<void> Function() apply, {
    String? preference,
    TrackId? trackId,
  }) async {
    final generation = pcGen;
    final revision = ++subtitleChoiceRevision;
    bool current() =>
        !isClosed && generation == pcGen && revision == subtitleChoiceRevision;
    manualSubtitleSelection = true;
    subApplied = true;
    try {
      if (preference != null) {
        try {
          await sl<PlaybackPrefs>().setSubtitlePreference(preference);
          await rememberSubtitleChoice(preference);
        } catch (_) {
          ErrorReporting.debug('[player] Could not save subtitle preference');
        }
      }
      if (!current()) return;
      if (trackId != null) wantedSubId = SubtitleTrackId(trackId);
      await apply();
      if (current()) subApplied = true;
    } finally {
      if (current()) manualSubtitleSelection = false;
    }
  }
  Future<void> setSubtitle(SubtitleTrack t) => applyManualSubtitle(
    () => player.setSubtitleTrack(t),
    preference:
        (languageOfSource(t.language ?? '') ?? languageOfSource(t.title ?? ''))
            ?.iso1,
    trackId: TrackId(t.id),
  );
  Future<void> subtitlesOff() => applyManualSubtitle(
    () => player.setSubtitleTrack(SubtitleTrack.no()),
    preference: 'off',
    trackId: TrackId('no'),
  );
  /// Per-title subtitle memory. Peek/incognito never persist.
  Future<void> rememberSubtitleChoice(String choice) async {
    final url = showUrl;
    if (peek || IncognitoMode.on) return;
    if (url == null || url.isEmpty) return;
    if (!sl.isRegistered<TitlePrefsStore>()) return;
    await sl<TitlePrefsStore>().setSubtitleChoice(sourceId, url, choice);
  }
}
