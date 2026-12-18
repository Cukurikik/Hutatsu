// God-file ronde 4: bagian dari PlayerCubit yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'package:media_kit/media_kit.dart' hide PlayerState;
import '../../core/di/injector.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/torrent/torrent_util.dart';
import '../../core/playback/source_selection.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/zmode/playback_resolver.dart';
import '../../core/zmode/source_matcher.dart';
import '../../core/zmode/zmode_ids.dart';
import '../watch_together/model/room_state.dart';
import 'playback_failover.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_controller.dart';

extension PlayerCubitOpen on PlayerCubit {
  Future<void> open(
    VideoSource s, {
    Duration? seekTo,
    int? gen,
    // When set, mpv plays this URL instead of [s.url] while [s] stays the active
    // source (so the picker highlight is unchanged). Used to transparently swap
    // a Cloudflare-blocked Aniyomi stream onto its hidden proxy fallback.
    String? playUrlOverride,
    bool softwareDecodeRetry = false,
  }) async {
    final g = gen ?? ++pcGen;
    if (!isTorrentUrl(s.url) &&
        (activeTorrentId != null ||
            torrentSub != null ||
            state.torrentPhase != null)) {
      emit(state.copyWith(torrentPhase: () => null));
      unawaited(stopTorrent().catchError((_) {}));
    }
    if (sourceId == stremioSourceId) {
      stremioSubtitleSource = s;
      if (!peek && !IncognitoMode.on && sl.isRegistered<TitlePrefsStore>()) {
        final store = sl<TitlePrefsStore>();
        final episodeUrl = currentEpisode.url;
        final show = showUrl;
        unawaited(store.rememberStremioLink(EpisodeUrl(episodeUrl), s).catchError((_) {}));
        if (show != null && show.isNotEmpty) {
          unawaited(
            store
                .rememberStremioBingeGroup(show, s.bingeGroup)
                .catchError((_) {}),
          );
        }
      }
    }
    simklPlayback?.update(
      positionMs: lastPos.inMilliseconds,
      durationMs: lastDur.inMilliseconds,
      playing: false,
    );
    simklOpening = true;
    final invalidatesSoftwareRetry = shouldInvalidateSoftwareDecoderRetry(
      retryInProgress: softwareDecodeRetryInProgress,
      openingRetry: softwareDecodeRetry,
    );
    final openToken = lifecycle.beginOpen();
    if (openToken < 0) return;
    // DRM (clearkey CENC/DASH) can't play in mpv — hand off to the native
    // ExoPlayer player, which does clearkey natively. The handoff launches that
    // player + closes this screen; if no handoff is wired, fall through (it'll
    // just fail to start, exactly as before this feature).
    if (s.isDrm && onDrmSource != null) {
      onDrmSource!(s);
      return;
    }
    // Torrent sources stream through the native engine into a local http url,
    // which then opens exactly like any progressive file. This branch is the
    // ONLY torrent-specific code in the open path; direct urls skip it entirely.
    if (isTorrentUrl(s.url)) {
      final resolved = await resolveTorrent(s, g);
      if (g != pcGen || resolved == null) {
        return; // superseded or failed (error emitted)
      }
      s = resolved;
    }
    startTimer?.cancel();
    startedThisSource = false; // reset; set true once this source plays
    // Every (re)open is a new file to mpv, which forgets the subtitle
    // selection. Re-arm the preference + the STATE_READY re-assert so a
    // same-episode reopen (failover, quality switch, retry) re-applies the
    // wanted sub instead of playing on muted. ponytail: two flags, no logic.
    subApplied = false;
    subReadyReapplied = false;
    // Remember local-file playback for [tryNextSource]: only plain paths and
    // file/content URIs count — http(s), including torrent-resolved local
    // servers, keeps today's failover behaviour.
    final scheme = Uri.tryParse(s.url)?.scheme.toLowerCase() ?? '';
    openedLocalFile =
        scheme.isEmpty || scheme == 'file' || scheme == 'content';
    // A source that never produces a frame and emits no error (a 403 HLS
    // playlist mpv retries forever) used to spin forever: the error listener
    // needs an error event, so it never fires. Arm the failover for the
    // never-started case — a first frame within the window cancels it.
    // Torrents excluded (pieces take a while).
    neverStartedTimer?.cancel();
    final openGen = g;
    neverStartedTimer = Timer(const Duration(seconds: 30), () {
      if (openGen != pcGen ||
          startedThisSource ||
          recovering ||
          activeTorrentId != null) {
        return;
      }
      failoverToNext();
    });
    emit(
      state.copyWith(
        active: () => s,
        error: () => null,
        loadingAddonSubtitles: false,
        addonSubtitlesChecked: false,
      ),
    );
    // When auto-resume is off, ignore the saved resume mark and start from the
    // explicit seek (a mid-session source/quality switch) or the very start.
    // In a Watch Together room the room position is authoritative, not the
    // user's personal mark.
    final autoResume =
        sl<PlaybackPrefs>().autoResume && roomRole == RoomRole.none;
    final mark = autoResume
        ? resume.get(sourceId, ShowId(showKey), EpisodeId(currentEpisode.id))
        : null;
    var resumeAt = (mark != null && !mark.finished)
        ? mark.position
        : Duration.zero;
    // Fallback when the per-episode ResumeStore key didn't match (the provider
    // regenerated the episode's opaque data id between sessions): resume from
    // the position the Continue Watching entry itself recorded. First open only
    // — consume it so a later source/quality switch keeps the live position.
    if (autoResume &&
        resumeAt <= Duration.zero &&
        initialResume > Duration.zero) {
      resumeAt = initialResume;
    }
    if (forceInitialResume && initialResume > Duration.zero) {
      resumeAt = initialResume;
    }
    forceInitialResume = false;
    initialResume = Duration.zero;
    // A fresh resume-open (no explicit seekTo) arms the pending-resume target so
    // a re-open that fires before we've reached it can't pull us back.
    if ((seekTo == null || seekTo <= Duration.zero) &&
        resumeAt > Duration.zero) {
      pendingResume = resumeAt;
    }
    // A source/quality switch passes seekTo: lastPos to keep the position. But
    // right after a resume-open lastPos is still ~0, so an early default-quality
    // switch would re-open near 0 and wipe the resume. Keep targeting the pending
    // resume until we've actually reached it; otherwise honor seekTo / the mark.
    final base = (seekTo != null && seekTo > Duration.zero) ? seekTo : resumeAt;
    final start = pendingResume > base ? pendingResume : base;
    // Ensure mpv tuning (incl. the HLS fake-extension relaxation) is applied
    // before opening — otherwise the first file opens without it (black screen
    // on AnimeSalt/AnimixStream-style streams).
    await mpvConfigured;
    if (g != pcGen || isClosed || !lifecycle.canContinue(openToken)) return;
    // HLS needs the fake-extension relaxation + per-segment reconnect
    // (http_persistent=0) for anti-leech CDNs. But forcing http_persistent=0 on
    // a progressive MP4 makes file-hosts throttle/drop it mid-stream (a fresh
    // TCP per read) — the "movie freezes in the middle" report. So apply that
    // string only to HLS; let MP4 use persistent connections (mpv's default).
    var playUrl = playUrlOverride ?? s.url;
    // Netflix-style masters name ~18 alternate audio tracks. FFmpeg opens all
    // of them and pulls segments from each before it will show a frame (~31s
    // measured on CNC). Hand mpv one audio track and attach the rest on demand,
    // which is what ExoPlayer does natively. Any failure keeps the original url.
    audioRenditions = const [];
    keptAudioUri = null;
    var trimmedLocal = false;
    if (playUrlOverride == null && s.container == SourceContainer.hls) {
      final trimmed = await trimMasterAudio(s);
      if (g != pcGen || isClosed || !lifecycle.canContinue(openToken)) return;
      if (trimmed != null) {
        playUrl = trimmed;
        trimmedLocal = true;
      }
    }
    final plat = player.platform;
    final setupSteps = <Future<void> Function()>[];
    if (plat is NativePlayer) {
      final hwdecOverride = softwareDecoderOverride(
        retryWithSoftware: softwareDecodeRetry,
        fallbackActive: softwareDecoderFallbackActive,
        preferredHwdec: sl<PlaybackPrefs>().hwdecValue,
      );
      if (hwdecOverride != null) {
        setupSteps.add(() async {
          await plat.setProperty('hwdec', hwdecOverride);
          softwareDecoderFallbackActive = softwareDecodeRetry;
        });
      }
      final isHls = s.container == SourceContainer.hls;
      // Opening a LOCAL playlist makes FFmpeg clamp nested protocols to
      // 'file,crypto,data', so the https renditions inside it are refused
      // ("Protocol 'https' not on whitelist"). Re-allow them for that case only.
      // mpv splits this option on commas, so a value that CONTAINS commas has
      // to use its %n% length escape or the whole string is rejected (-4).
      const protos = 'file,crypto,data,http,https,tcp,tls';
      final whitelist = ',protocol_whitelist=%${protos.length}%$protos';
      setupSteps.add(
        () => plat.setProperty(
          'demuxer-lavf-o',
          (isHls
                  ? 'extension_picky=0,allowed_extensions=ALL,http_persistent=0,'
                        'analyzeduration=2000000'
                  : 'extension_picky=0,allowed_extensions=ALL,'
                        'analyzeduration=2000000') +
              (trimmedLocal ? whitelist : ''),
        ),
      );
      // Progressive MP4 file hosts often drop the connection right after a
      // range-request seek (resume / scrub), which stalls playback at the seek
      // point. Let libavformat reconnect and continue — what ExoPlayer (and so
      // CloudStream) does natively. HLS reconnects per-segment already.
      if (!isHls) {
        setupSteps.add(
          () => plat.setProperty(
            'stream-lavf-o',
            'reconnect=1,reconnect_streamed=1,reconnect_on_network_error=1,'
                'reconnect_delay_max=30',
          ),
        );
      }
      // Set mpv's `start` BEFORE loadfile so it opens AT the resume position (a
      // range request to that offset), the way CloudStream sets the start
      // position at prepare time. media_kit's own Media.start is applied late —
      // in its playlist-pos callback, AFTER the file already began decoding at
      // 0 — so slow remote MP4s (file hosts) ignore it and land back at 0. We
      // set it ourselves before open, and to '0' otherwise (the property is
      // sticky across files, so it must be reset every open).
      setupSteps.add(
        () => plat.setProperty(
          'start',
          start > Duration.zero
              ? (start.inMilliseconds / 1000).toStringAsFixed(3)
              : '0',
        ),
      );
    }
    isProxiedStream = playUrl.startsWith('http://127.0.0.1');
    // A direct Aniyomi stream can hang on Cloudflare without a clean mpv error —
    // arm a start watchdog to swap to its hidden proxy fallback if it never
    // starts. Aniyomi-only + direct-only, so other sources are untouched.
    startTimer?.cancel();
    if (playUrlOverride == null &&
        sourceId.startsWith('ani:') &&
        !isProxiedStream &&
        s.proxyUrl != null) {
      startTimer = Timer(const Duration(seconds: 10), () {
        if (g == pcGen &&
            !isClosed &&
            lifecycle.canContinue(openToken) &&
            !startedThisSource) {
          open(s, seekTo: lastPos, gen: g, playUrlOverride: s.proxyUrl);
        }
      });
    }
    setupSteps.add(() async {
      if (!softwareDecodeRetry) {
        softwareDecodeRetried = false;
        softwareDecodeRetryInProgress = false;
        softwareDecodeRetryGeneration = null;
        softwareDecodeRetryError = null;
        if (invalidatesSoftwareRetry) recovering = false;
      }
      await player.open(Media(playUrl, httpHeaders: s.headers));
      if (g == pcGen && !isClosed) {
        simklOpening = false;
        syncSimkl();
      }
    });
    if (g != pcGen || isClosed || !lifecycle.canContinue(openToken)) return;
    final didOpen = await lifecycle.runPlayerOpenSteps(openToken, setupSteps);
    if (!didOpen || g != pcGen || isClosed) return;
    // Discord Rich Presence: announce the episode now playing.
    pushDiscordWatching();
    // Some streams ignore Media.start (the seek-on-open doesn't take), so the
    // user lands back at 0. Verify a moment later and re-seek if needed.
    if (start > Duration.zero) {
      // Fire-and-forget like the poll loops, and guarded like them: the
      // generation check passes, then close() can still land mid-seek and
      // the seek throws — without a catch that escapes as an unhandled
      // async error. Playback is already running, so there is nothing to
      // surface; the seek simply does not happen.
      unawaited(verifyResume(start, g).catchError((_) {}));
      unawaited(resumeWatchdog(g).catchError((_) {}));
    }
    // Styled subtitles (libass) can silently fail to render on some sources (a
    // missing font glyph, an unfetchable sub) — tell the user how to recover,
    // once per player session, only when the mode is actually on.
    if (!libassNoticeShown && sl<PlaybackPrefs>().styledSubtitles) {
      libassNoticeShown = true;
      pcToast(
        "If subtitles don't show, turn off Styled subtitles (libass) in "
        'Settings and reopen.',
        duration: const Duration(seconds: 4),
      );
    }
    // Apply the preferred speed ONCE, now that a media is actually loaded
    // (setting it before any open doesn't stick). Mid-session overlay changes
    // are never clobbered afterwards.
    if (!defaultRateApplied) {
      defaultRateApplied = true;
      final url = showUrl;
      final perTitle = (url != null && url.isNotEmpty)
          ? sl<TitlePrefsStore>().speed(sourceId, url)
          : null;
      player.setRate(perTitle ?? sl<PlaybackPrefs>().defaultSpeed);
    }
    // Seed the source's default subtitle ONLY in Auto mode. With a specific
    // language / Off preference, tryApplySubPref is the sole authority —
    // seeding a default here would race and CLOBBER the preferred pick (proven:
    // the seed's setSubtitleTrack lands after the preferred one and mpv shows
    // the seed). For Auto, the seed gives the user the source's default sub.
    if (s.subtitles.isNotEmpty &&
        sl<PlaybackPrefs>().subtitlePreference.isEmpty) {
      final sub = s.subtitles.firstWhere(
        (x) => x.isDefault,
        orElse: () => s.subtitles.first,
      );
      await setRemoteSub(
        sub.url,
        title: sub.label ?? sub.lang,
        language: sub.lang,
      );
    }
    reapplySync(); // restore sub/audio delay (mpv clears it on a new file)
    applySubtitleStyle(); // restore subtitle size/colour/background
    tryApplySubPref(); // apply the global subtitle preference (off / lang / auto)
  }
  /// Stop playback, swallowing anything the platform throws.
  ///
  /// Only called on the paths that have already given up, where a failure to
  /// stop must not replace the error the user is about to read.
  Future<void> stopQuietly() async {
    try {
      await player.stop();
    } catch (_) {
      /* already gone */
    }
  }
  /// Try the next source after the current one fails (dead/DRM/unsupported),
  /// preserving the live position and the audio kind.
  Future<void> onPlaybackError(String e) async {
    ErrorReporting.debug('[player] error: $e');
    if (e.toLowerCase().contains('equalizer')) {
      // The bundled ffmpeg lacks the equalizer filter: drop EQ for this
      // session and restore the plain audio chain instead of losing audio.
      // Checked first — video may already be playing (startedThisSource)
      // while audio is dead, which the early returns below would miss.
      unawaited(disableEqAfterError());
      return;
    }
    if (softwareDecodeRetryInProgress) {
      if (isCurrentSoftwareDecoderRetry(
        retryGeneration: softwareDecodeRetryGeneration ?? -1,
        currentGeneration: pcGen,
      )) {
        softwareDecodeRetryError ??= e;
      }
      return;
    }
    // A torrent local stream buffers/blips while pieces download — that's normal,
    // not a dead source. Never fail over: it would restart the torrent from
    // scratch (re-fetch metadata, wipe the cache) and churn native SessionManagers
    // until the app force-closes. mpv recovers on its own once the pieces land.
    if (activeTorrentId != null) return;
    // If THIS source is already playing (position advanced), the error is a
    // transient/secondary one (HLS segment blip, failed sub track) — ignore it.
    // Only a source that NEVER started is worth cycling away from.
    if (startedThisSource) return;
    if (recovering) return;
    // Anything else is fatal unless it is on the list below.
    //
    // This used to be the other way round: fail over only on four hardcoded
    // English phrases from libmpv, ignore everything else. Any wording those
    // four did not cover — a new mpv message, a codec complaint, an http error
    // phrased differently — was read as harmless, so a source that had never
    // played a single frame was never cycled away from and the screen simply
    // sat there. An unknown error on a stream that never started is not a
    // reason to do nothing; it is the definition of one worth leaving.
    //
    // The list is the genuinely harmless ones, and they are all about the
    // things AROUND the video rather than the video: an output device that
    // isn't there (the iOS Simulator has none), a subtitle track that failed
    // on its own, libass not finding a font. None of those mean the stream is
    // unplayable, and cycling sources would not fix any of them.
    if (PlayerCubit.isHarmlessPlaybackError(e)) return;
    final active = state.active;
    if (active != null &&
        player.platform is NativePlayer &&
        shouldRetryWithSoftwareDecoder(
          isLocalFile: openedLocalFile,
          alreadyRetried: softwareDecodeRetried,
          softwareDecoderSelected: sl<PlaybackPrefs>().videoDecoder == 'sw',
          error: e,
        )) {
      softwareDecodeRetried = true;
      final retryGen = ++pcGen;
      softwareDecodeRetryGeneration = retryGen;
      softwareDecodeRetryInProgress = true;
      softwareDecodeRetryError = null;
      recovering = true;
      neverStartedTimer?.cancel();
      pcToast('Hardware decoding failed. Retrying in software.');
      try {
        await open(
          active,
          seekTo: lastPos,
          gen: retryGen,
          softwareDecodeRetry: true,
        );
      } catch (error) {
        softwareDecodeRetryError = 'Software decoder retry failed: $error';
      } finally {
        if (softwareDecodeRetryGeneration == retryGen &&
            isCurrentSoftwareDecoderRetry(
              retryGeneration: retryGen,
              currentGeneration: pcGen,
            )) {
          softwareDecodeRetryInProgress = false;
          softwareDecodeRetryGeneration = null;
          recovering = false;
        }
      }
      if (!isCurrentSoftwareDecoderRetry(
            retryGeneration: retryGen,
            currentGeneration: pcGen,
          ) ||
          isClosed) {
        return;
      }
      final retryError = softwareDecodeRetryError;
      softwareDecodeRetryError = null;
      if (retryError != null && !isClosed) {
        await onPlaybackError(retryError);
      }
      return;
    }
    // A direct Aniyomi stream that failed on Cloudflare → swap to its hidden
    // proxy fallback (same quality) rather than cycling through other qualities.
    final act = state.active;
    if (sourceId.startsWith('ani:') &&
        !isProxiedStream &&
        act?.proxyUrl != null) {
      await open(act!, seekTo: lastPos, playUrlOverride: act.proxyUrl);
      return;
    }
    recovering = true;
    final engineGen = pcGen;
    if (onSourceFailure != null && await tryOtherEngine()) {
      return;
    }
    if (isClosed || engineGen != pcGen) {
      recovering = false;
      return;
    }
    tried.addAll(
      engineFallback?.blockedUrls(EpisodeUrl(currentEpisode.url), pcActiveCategory) ?? {},
    );
    // close() bumps pcGen precisely so continuations like this one bail instead
    // of firing into a disposed player. This was the one that never checked:
    // tryNextSource awaits a whole re-resolve (seconds, in the logs), which is
    // plenty of time to back out, and the emit below then threw "Cannot emit
    // new states after calling close" — straight into Crashlytics.
    final gen = pcGen;
    final failed = state.active;
    if (failed != null) tried.add(failed.url);
    // Never re-try a source we've already attempted this episode (prevents the
    // A→B→A thrash cascade).
    var availableSources = state.sources;
    var next = failed == null
        ? null
        : pickPlaybackFallback(
            failed: failed,
            sources: availableSources,
            triedUrls: (tried).map(WebUrl.new).toSet(),
            preferredQuality: pcPreferredQuality(),
          );
    // Providers may emit their first playable URL before sibling mirrors have
    // finished resolving. Give that SAME provider session a short bounded
    // window to publish another URL before escalating to another source.
    final poll = pcPollSources;
    if (next == null && failed != null && poll != null) {
      final episodeUrl = pcEpisodeUrl(currentEpisode);
      availableSources = await collectLatePlaybackMirrors(
        initial: availableSources,
        poll: () => poll(EpisodeUrl(episodeUrl)),
        isStillCurrent: () => gen == pcGen && !isClosed,
      );
      if (gen != pcGen || isClosed) {
        recovering = false;
        return;
      }
      if (!sameUrlOrder(availableSources, state.sources)) {
        emit(state.copyWith(sources: availableSources));
      }
      next = pickPlaybackFallback(
        failed: failed,
        sources: availableSources,
        triedUrls: (tried).map(WebUrl.new).toSet(),
        preferredQuality: pcPreferredQuality(),
      );
    }
    if (next != null) {
      // Say so, the same way a stall failover already does. Silence here
      // looked identical to a frozen screen at the exact moment the player
      // was working hardest.
      pcToast("That one didn't cut. Trying another source.");
      await open(next, seekTo: lastPos);
      applyDefaultQuality(); // honor the quality pref on the fallback source too
    } else if (!await tryNextSource()) {
      // Guarded, not returned: recovering still has to drop, or a player that
      // outlives this (a newer open on the same cubit) can never recover again.
      if (gen == pcGen) {
        // Stop the player before saying so.
        //
        // Left running, it fetches the NEXT piece of the stream that just
        // failed, fails on that too, and re-enters this whole path — about
        // once a second, for as long as the screen is open. A device log of
        // this shows 31 identical errors in 44 seconds behind a message that
        // had already given up. From the outside that is a frozen app: the
        // dialog is right there, and underneath the player is still grinding.
        //
        // Safe by construction: everything above has already established that
        // this source never produced a frame, that there is nothing left to
        // fail over to, and the user is about to be told so. "Try again"
        // re-opens the episode from scratch, which works on a stopped player.
        await stopQuietly();
        emit(state.copyWith(error: () => deadEndMessage()));
      }
    }
    recovering = false;
  }
  /// Every mirror this SOURCE offered is dead. Ask the next source.
  ///
  /// `state.sources` only ever holds one source's links, so running out of
  /// them used to end playback outright — "every source failed (tried 1)" with
  /// twenty more sources sitting untouched, which is exactly what a dead CDN
  /// link looks like from here. The source resolved fine; its links just don't
  /// open.
  ///
  /// Only for Z Mode urls, where a resolver owns the source choice. A session
  /// launched against one specific source has no next source to go to.
  ///
  /// Returns true when something new is playing.
  Future<bool> tryNextSource() async {
    // Local-file playback never sweeps the network: a download that won't
    // open is reported as-is instead of hunting online mirrors for a file
    // the viewer asked to play offline.
    if (openedLocalFile) {
      ErrorReporting.debug(
        '[player] source failover · local file failed — not substituting '
        'a network source',
      );
      return false;
    }
    final url = showUrl;
    if (url == null ||
        !ZmodeIds.isZ(WebUrl(url)) ||
        !sl.isRegistered<PlaybackResolver>()) {
      return false;
    }
    // A source the viewer pinned to this title by hand is a choice, not a
    // candidate. Hopping off it meant pinning AniKoto, watching its one link
    // fail, and having Netflix start instead with nothing said — the pin
    // looked ignored. The resolver already refuses to substitute for a pin
    // during its sweep; this is the same rule for the dead-link path, which
    // is where it actually bit.
    final canonical = ZmodeIds.parseShow(WebUrl(url));
    if (canonical != null && sl.isRegistered<SourceMatcher>()) {
      final pinned = sl<SourceMatcher>().pinnedSource(canonical);
      if (pinned != null) {
        ErrorReporting.debug(
          '[player] source failover · $pinned is pinned by hand — not '
          'substituting another source',
        );
        return false;
      }
    }
    // Bounded. Each hop is a real scrape, and a library where nothing plays
    // should say so rather than walk thirty sources one dead link at a time.
    if (sourceHops >= PlayerCubit.maxSourceHops) {
      ErrorReporting.debug('[player] source failover · stopping after $sourceHops hops');
      return false;
    }
    final epUrl = pcEpisodeUrl(currentEpisode);
    final gen = pcGen;
    final resolver = sl<PlaybackResolver>();
    // The RESOLVED source, not [sourceId] — a Z Mode session's own id is
    // 'zm', and excluding that matches no candidate at all, so the next sweep
    // cheerfully returns the same dead source. Read before marking: marking
    // drops the winner this reads.
    final winner = resolver.resolvedSourceId(EpisodeUrl(epUrl), category: pcActiveCategory);
    if (winner == null) return false;
    // Failover re-resolves and emits a fresh list: a progressive subscription
    // still feeding the old sweep would merge its dead links straight back.
    await cancelProgressive();
    sourceHops++;
    resolver.markSourceUnplayable(EpisodeUrl(epUrl), SourceId(winner), category: pcActiveCategory);
    pcToast('That one didn\'t cut. Trying another source.');
    try {
      final resolved = await resolveNoted(EpisodeUrl(epUrl));
      if (gen != pcGen) return true; // superseded; leaving is not a dead end
      final fresh = resolved.where((s) => !tried.contains(s.url)).toList();
      if (fresh.isEmpty) return false;
      emit(state.copyWith(sources: resolved, error: () => null));
      final pick =
          preferredSource(fresh) ??
          pickDefault(fresh, preferQuality: pcPreferredQuality());
      if (pick == null) return false;
      await open(pick, seekTo: lastPos);
      if (gen != pcGen) return true;
      buildQualityMenu(gen);
      applyDefaultQuality();
      return true;
    } catch (e) {
      // A sweep that finds nothing throws (EpisodeNotAvailable / NoSourceMatch)
      // — that is a dead end, not a crash.
      ErrorReporting.debug('[player] source failover · no next source: $e');
      return false;
    }
  }
}
