// God-file ronde 4: bagian dari PlayerCubit yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:media_kit/media_kit.dart' hide PlayerState;
import 'package:path_provider/path_provider.dart';
import '../../core/di/injector.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/subtitle_language.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/playback/subtitle_download_service.dart';
import '../../core/playback/subtitle_translate_service.dart';
import '../../core/stremio/stremio_manager.dart';
import '../../core/stremio/stremio_subtitles.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/zmode/playback_resolver.dart';
import '../../core/zmode/source_matcher.dart';
import '../../core/zmode/zmode_ids.dart';
import 'playback_failover.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_controller.dart';
import 'player_ab_repeat.dart';

extension PlayerCubitSubtitles on PlayerCubit {
  /// Whether styled (libass) subtitle rendering is on — read fresh from prefs
  /// so the in-player Audio & subs toggle reflects the current value.
  bool get styledSubtitlesOn => sl<PlaybackPrefs>().styledSubtitles;
  /// Flip styled (libass) subtitles from the in-player sheet.
  ///
  /// The libass renderer itself is baked into the Player at
  /// construction, so a full renderer switch still needs a reopen.
  /// What CAN apply live does: [applySubtitleStyle] flips mpv's
  /// `sub-ass-override` immediately (a libass player drops to plain
  /// styling the moment styled is turned off, and back when turned
  /// on), and the Flutter overlay keys off [libassRenderingLive], so
  /// subtitles never double-render or vanish mid-episode. The toast
  /// stays honest about the reopen for the renderer switch itself.
  Future<void> toggleStyledSubtitles() async {
    final next = !sl<PlaybackPrefs>().styledSubtitles;
    await sl<PlaybackPrefs>().setStyledSubtitles(next);
    await applySubtitleStyle();
    pcToast(
      next
          ? 'Styled subtitles (libass): On — reopen this episode to apply'
          : 'Styled subtitles (libass): Off — reopen this episode to apply',
      duration: const Duration(seconds: 4),
    );
  }
  Future<void> loadAddonSubtitles({bool retry = false}) async {
    if (sourceId != stremioSourceId ||
        localOnly ||
        isClosed ||
        !sl.isRegistered<StremioManager>() ||
        state.loadingAddonSubtitles ||
        (state.addonSubtitlesChecked && !retry)) {
      return;
    }
    final active = state.active;
    final source = stremioSubtitleSource;
    if (active == null || source == null) return;
    final generation = pcGen;
    final episodeUrl = currentEpisode.url;
    if (!StremioRef.isRef(episodeUrl)) return;
    emit(state.copyWith(loadingAddonSubtitles: true));
    final enriched = await stremioSourceWithSubtitles(
      sl<StremioManager>(),
      StremioRef.parse(episodeUrl),
      source,
    );
    if (isClosed ||
        generation != pcGen ||
        currentEpisode.url != episodeUrl ||
        !identical(state.active, active)) {
      return;
    }
    final updated = active.withSubtitles(enriched.subtitles);
    emit(
      state.copyWith(
        active: () => updated,
        sources: [
          for (final item in state.sources)
            identical(item, active) ? updated : item,
        ],
        loadingAddonSubtitles: false,
        addonSubtitlesChecked: true,
      ),
    );
  }
  /// External "soft" subtitles advertised by the active source.
  List<Subtitle> get softSubs => state.active?.subtitles ?? const [];
  /// Load one of the source's soft-subs by URL.
  bool isSoftSubtitleSelected(Subtitle subtitle, EntityId selectedId) =>
      selectedId == EntityId(subtitle.url) || selectedId == localSubCache[subtitle.url];
  Future<void> setSoftSub(Subtitle s) => applyManualSubtitle(
    () => setRemoteSub(s.url, title: s.label ?? s.lang, language: s.lang),
    preference:
        (languageOfSource(s.lang) ?? languageOfSource(s.label ?? ''))?.iso1,
  );
  /// Load an external subtitle file from disk (picked via file_picker).
  Future<void> setSubtitleFromFile(String path) => applyManualSubtitle(
    () => player.setSubtitleTrack(SubtitleTrack.uri(path)),
    trackId: TrackId(path),
  );
  /// Load an EXTERNAL subtitle [url], fetching it ourselves rather than letting
  /// mpv do it.
  ///
  /// mpv's own fetch carries none of the source's headers — no Referer, no
  /// User-Agent, no clearance cookie — so a sub host that checks any of them
  /// answers 403/404 and the track never appears. That is the
  /// `Can not open external file` in the reports, and it is silent: playback
  /// carries on with no subtitles and nothing says why.
  ///
  /// So download it in Dart WITH [VideoSource.headers], write a temp file, and
  /// hand mpv the local path. This used to happen only when styled subtitles
  /// (libass) were on — but that setting is about RENDERING and is off by
  /// default, so the common case was the broken one. Fetching and styling are
  /// unrelated; the track is identical either way.
  ///
  /// Best-effort throughout: an empty body or any error falls back to the plain
  /// remote uri, which is exactly what it did before, and never throws.
  ///
  /// Owns `wantedSubId` (the LOCAL path when downloaded, else the url) so the
  /// sub-preference watcher matches the applied track's id and can't stomp it —
  /// the same pitfall the translate path handles.
  Future<void> setRemoteSub(
    WebUrl url, {
    String? title,
    String? language,
  }) async {
    final gen = pcGen;
    final revision = subtitleChoiceRevision;
    bool isCurrent() =>
        !isClosed && gen == pcGen && revision == subtitleChoiceRevision;

    Future<void> loadRemote() async {
      if (!isCurrent()) return;
      await player.setSubtitleTrack(
        SubtitleTrack.uri(url, title: title, language: language),
      );
      if (isCurrent()) wantedSubId = SubtitleTrackId(url);
    }

    try {
      var local = localSubCache[url];
      if (local == null || !File(local).existsSync()) {
        final resp = await pcDio.get<List<int>>(
          url,
          options: Options(
            responseType: ResponseType.bytes,
            headers: state.active?.headers,
            validateStatus: (_) => true,
          ),
        );
        if (!isCurrent()) return;
        final bytes = resp.data;
        if (bytes == null || bytes.isEmpty) {
          await loadRemote(); // fetch failed → best-effort remote
          return;
        }
        final dir = await getTemporaryDirectory();
        if (!isCurrent()) return;
        // Keep the real extension so mpv picks the matching subtitle reader.
        final out = File('${dir.path}/softsub_${url.hashCode}${subExt(url)}');
        await out.writeAsBytes(bytes, flush: true);
        if (!isCurrent()) return;
        local = out.path;
        localSubCache[url] = local;
      }
      if (!isCurrent()) return;
      await player.setSubtitleTrack(
        SubtitleTrack.uri(local, title: title, language: language),
      );
      if (isCurrent()) wantedSubId = SubtitleTrackId(local);
    } catch (_) {
      // A request can complete after close() disposed the native player. Do
      // not turn that cancellation into a second, late native call.
      if (!isCurrent()) return;
      // Don't stay "applied" on failure: leave the retry open so a later
      // tracks event or the drift poll can re-apply instead of going subless.
      subApplied = false;
      await loadRemote(); // best-effort remote fallback while still active
      if (isCurrent() && player.state.track.subtitle.id == url) {
        subApplied = true;
      }
    }
  }
  /// Subtitle file extension from a URL (default .srt), so the temp file keeps
  /// .ass/.vtt/.ssa and mpv selects the matching subtitle demuxer.
  String subExt(WebUrl url) {
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    for (final e in const ['.ass', '.ssa', '.vtt', '.srt', '.sub']) {
      if (path.endsWith(e)) return e;
    }
    return '.srt';
  }
  /// True when the active subtitle is an external one we can fetch + translate
  /// (a source soft-sub or a loaded file — not an embedded/off/translated track).
  bool get canTranslateSub {
    final id = wantedSubId;
    if (id == null || id == 'no') return false;
    if (id.contains('/translated_')) return false; // already a translation
    return softSubs.any((s) => s.url == WebUrl(id)) || File(id).existsSync();
  }
  /// Translate a subtitle to [targetIso] (ISO-639-1) and load the result as a
  /// new track. Uses the active external subtitle; if none is selected, falls
  /// back to the first source soft-sub (selecting it first). Best-effort; toasts
  /// progress + result, and never disturbs the original subtitle on failure.
  Future<void> translateCurrentSub(String targetIso) async {
    final id = wantedSubId;
    String content;
    try {
      if (id != null && File(id).existsSync()) {
        content = await File(id).readAsString();
      } else {
        // The active soft-sub, else the first available one.
        Subtitle? target;
        for (final s in softSubs) {
          if (s.url == WebUrl.fromNullable(id)) {
            target = s;
            break;
          }
        }
        target ??= softSubs.isNotEmpty ? softSubs.first : null;
        if (target == null) {
          pcToast('No external subtitle to translate');
          return;
        }
        if (target.url != WebUrl.fromNullable(id)) await setSoftSub(target); // select it first
        final resp = await pcDio.get<String>(
          target.url,
          options: Options(
            responseType: ResponseType.plain,
            headers: state.active?.headers,
            validateStatus: (_) => true,
          ),
        );
        content = resp.data ?? '';
      }
    } catch (_) {
      pcToast('Couldn\'t load the subtitle');
      return;
    }
    if (content.trim().isEmpty) {
      pcToast('Subtitle is empty');
      return;
    }
    pcToast('Translating subtitles…');
    try {
      var lastPct = -1;
      final srt = await SubtitleTranslateService.instance.translate(
        content,
        targetIso,
        onProgress: (p) {
          final pct = (p * 100).round();
          if (pct != lastPct) {
            lastPct = pct;
            pcToast('Translating subtitles… $pct%');
          }
        },
      );
      // Write to a real file and load by path: mpv reports a uri sub's id AS its
      // path, so `wantedSubId` matches it and the sub-preference watcher won't
      // stomp it back to the original (a data: sub's id never matched). File subs
      // also render more reliably on Android than in-memory data.
      final dir = await getTemporaryDirectory();
      final out = File(
        '${dir.path}/translated_${targetIso}_${state.currentIndex}.srt',
      );
      await out.writeAsString(srt, flush: true);
      await player.setSubtitleTrack(
        SubtitleTrack.uri(out.path, title: 'Translated', language: targetIso),
      );
      wantedSubId = SubtitleTrackId(out.path);
      subApplied = true;
      pcToast('Subtitles translated');
    } catch (_) {
      pcToast('Couldn\'t translate subtitles');
    }
  }
 // throttle for the position-poll drift check

  /// Re-arm the subtitle preference when mpv drifted off the wanted sub.
  /// The tracks stream is the fast path; the position poll below is the net
  /// for drifts that arrive with no tracks event (HLS blip mid-episode).
  void reapplyIfDrifted() {
    if (manualSubtitleSelection || wantedSubId == null || isClosed) return;
    if (player.state.track.subtitle.id != wantedSubId) {
      subApplied = false;
      tryApplySubPref();
    }
  }
  /// If auto-translate is on and a target language is set, translate the current
  /// subtitle to it once per episode — unless the source already has a sub in
  /// that language (then the normal preference picks it, no translation needed).
  void maybeAutoTranslate() {
    if (autoTranslateTried) return;
    final prefs = sl<PlaybackPrefs>();
    if (!prefs.autoTranslateSubtitles) return;
    final target = prefs.translateSubtitleTo;
    if (target.isEmpty) return;
    if (softSubs.isEmpty && !canTranslateSub) return;
    // Skip when the source already offers the target language.
    final targetLang = languageByPref(target);
    if (targetLang != null) {
      for (final s in softSubs) {
        if (matchesSourceLang(s.lang, targetLang) ||
            matchesSourceLang(s.label ?? '', targetLang)) {
          return;
        }
      }
    }
    autoTranslateTried = true;
    unawaited(translateCurrentSub(target));
  }
  /// Restore the title's remembered subtitle once per episode. 'off' turns subs
  /// off; otherwise match a soft-sub or embedded track by language/label.
  /// Embedded tracks load after open, so this is retried from the tracks stream
  /// until a match is found (or there's nothing to restore).
  void tryApplySubPref() {
    if (manualSubtitleSelection || subApplied) return;
    // The show's own pick beats the global preference. Falls back to global
    // when this show has no memory — global behaviour is unchanged there.
    final show = showUrl;
    final remembered = (show != null && show.isNotEmpty)
        ? sl<TitlePrefsStore>().subtitleChoice(sourceId, show)
        : null;
    final prefRaw = remembered ?? sl<PlaybackPrefs>().subtitlePreference;

    // 'off' → subtitles off on every video.
    if (prefRaw == 'off') {
      player.setSubtitleTrack(SubtitleTrack.no());
      wantedSubId = SubtitleTrackId('no');
      subApplied = true;
      return;
    }
    // '' (Auto) → don't force anything.
    if (prefRaw.isEmpty) {
      wantedSubId = null;
      subApplied = true;
      return;
    }
    // A language code → source subtitle first, then embedded, then download.
    final prefLang = languageByPref(prefRaw);
    if (prefLang == null) {
      subApplied = true;
      return;
    }
    final soft = pickPreferredSub(softSubs, prefLang);
    if (soft != null) {
      unawaited(
        setRemoteSub(
          soft.url,
          title: soft.label ?? soft.lang,
          language: soft.lang,
        ),
      );
      subApplied = true;
      return;
    }
    for (final t in mediaSubtitleTracks) {
      final tLang = t.language ?? '';
      final tTitle = t.title ?? '';
      if (matchesSourceLang(tLang, prefLang) ||
          matchesSourceLang(tTitle, prefLang)) {
        player.setSubtitleTrack(t);
        wantedSubId = SubtitleTrackId(t.id);
        subApplied = true;
        return;
      }
    }
    // No source/embedded match — embedded tracks may still be loading; leave
    // subApplied false so the tracks-stream retry re-checks. Fire the keyless
    // auto-download at most once per episode.
    final titleForSub = showTitle ?? scrobbleTitle;
    if (!autoSubDlTried &&
        sl<PlaybackPrefs>().autoDownloadSubtitles &&
        (imdbId?.isNotEmpty == true ||
            tmdbId != null ||
            (titleForSub?.isNotEmpty == true))) {
      autoSubDlTried = true;
      fetchAndApplySubtitle(prefLang, title: titleForSub);
    }
  }
  /// Re-run the global subtitle preference against the current video (used by
  /// the in-player / Settings picker so a change applies immediately).
  void reapplyPreferredSubtitle() {
    subApplied = false;
    autoSubDlTried = false;
    tryApplySubPref();
  }
  /// Keyless auto-download fallback. Calls [SubtitleDownloadService.find] with
  /// the title's imdb/tmdb id (or show title for id-less content) and the
  /// user's preferred language. On success, loads the first result directly
  /// from its remote URL via [SubtitleTrack.uri] — no temp-file step needed.
  /// Fully fire-and-forget: any error is silently swallowed so playback is
  /// never disrupted.
  void fetchAndApplySubtitle(Language lang, {String? title}) {
    final epNum = currentEpisode.number?.toInt();
    // Capture gen so stale completions after an episode change are discarded.
    final capturedGen = pcGen;
    unawaited(
      Future(() async {
        try {
          final subs = await SubtitleDownloadService().find(
            imdbId: imdbId,
            tmdbId: tmdbId,
            isTv: tmdbIsTv,
            // The Episode model carries no season, so assume season 1 for TV —
            // correct for single-season shows and season-relative episode lists;
            // a mismatch just yields no result (never a wrong-episode sub).
            season: tmdbIsTv ? 1 : null,
            episode: tmdbIsTv ? epNum : null,
            title: title,
            iso2: lang.iso2,
            iso1: lang.iso1,
          );
          // Discard if the user moved to a different episode or a track was
          // already matched by the time the response arrived.
          if (capturedGen != pcGen || subApplied || subs.isEmpty) return;
          await setRemoteSub(
            subs.first.url,
            title: lang.name,
            language: lang.iso2,
          );
          subApplied = true;
        } catch (_) {
          // Silently ignored — playback continues without subtitles.
        }
      }),
    );
  }
  /// Resolves sources for [index] and starts the best one.
  /// [fromRoom] bypasses the viewer lock so the room can move viewers to the
  /// host's episode; all other callers leave it false so viewer taps stay blocked.
  ///
  /// [resetSourceCooldowns] is true for episode taps / Retry (try every source
  /// again). Auto next-episode leaves it false so a source that just timed out
  /// is not paid for again mid-binge.
  Future<void> openEpisode(
    int index, {
    bool fromRoom = false,
    bool resetSourceCooldowns = true,
    VideoSource? sourceOverride,
  }) async {
    if (isRoomViewer && !fromRoom) return;
    simklOpening = true;
    simklPlayback?.stop();
    simklPlayback = null;
    final gen = ++pcGen;
    // A newer open supersedes any progressive Play still listening: drop its
    // late events at the source (the episode guard below is the backstop).
    await cancelProgressive();
    await persist(flush: true);
    // Only drop the pending resume when actually switching episodes — a
    // same-episode re-open (recovery/failover) must keep targeting it.
    if (index != state.currentIndex) pendingResume = Duration.zero;
    tried.clear();
    sourceHops = 0;
    recovering = false;
    pcSkips = const []; // clear previous episode's skip markers
    skipsForIndex = -1; // refetched when the new duration arrives
    autoSkipped.clear(); // new episode → its OP/ED may auto-skip again
    if (index != state.currentIndex) {
      abRepeat.value = AbRepeat.off; // A–B range dies with its episode
    }
    prefetchedNextForIndex = -1; // re-arm next-episode prefetch for the new ep
    subApplied = false; // restore the remembered subtitle for the new episode
    manualSubtitleSelection = false;
    autoSubDlTried = false; // re-arm keyless auto-download for the new episode
    wantedSubId = null; // clear the intended-sub tracking for the new episode
    localSubCache.clear(); // drop the previous episode's downloaded soft-subs
    subReadyReapplied = false; // re-arm the STATE_READY sub re-assert
    autoTranslateTried = false; // re-arm auto-translate for the new episode
    audioApplied = false; // restore the remembered audio track too
    emit(
      state.copyWith(
        currentIndex: index,
        error: () => null,
        loadingSources: true,
        sources: const [],
        active: () => null,
      ),
    );
    if (resetSourceCooldowns &&
        sl.isRegistered<PlaybackResolver>() &&
        (showUrl != null && ZmodeIds.isZ(WebUrl(showUrl!)))) {
      sl<PlaybackResolver>().invalidateWinner(EpisodeUrl(pcEpisodeUrl(currentEpisode)));
    }
    try {
      if (sourceOverride != null) {
        if (gen != pcGen || isClosed) return;
        initialSource = null;
        await openResolved([sourceOverride], gen);
        return;
      }
      final epUrl = pcEpisodeUrl(currentEpisode);
      final downloaded = await pcResolveDownloadedSources?.call(EpisodeUrl(epUrl));
      if (gen != pcGen || isClosed) return;
      final hasLocalSource = downloaded != null && downloaded.isNotEmpty;
      final useProgressive = shouldUseProgressivePlayback(
        progressiveAvailable: pcUseProgressive(EpisodeUrl(epUrl)),
        hasLocalSource: hasLocalSource,
      );
      if (hasLocalSource) {
        await openResolved(downloaded, gen);
      } else if (localOnly) {
        emit(
          state.copyWith(
            loadingSources: false,
            error: () => 'No playable sources for this episode.',
          ),
        );
      } else if (useProgressive) {
        await openProgressive(EpisodeUrl(epUrl), gen);
      } else {
        final resolved = await resolveNoted(EpisodeUrl(epUrl));
        if (gen != pcGen) return; // superseded by a newer open
        await openResolved(resolved, gen);
      }
    } on NoSourceMatch catch (e) {
      // No BuildContext down here to call context.l10n — this mirrors
      // AppLocalizationsEn.noSourceHasThisYet verbatim.
      if (gen != pcGen) return;
      emit(
        state.copyWith(
          loadingSources: false,
          error: () => e.selectedSourceName == null
              ? PlayerCubit.sweepError('No source has this yet', e.outcomes)
              : PlayerCubit.selectedSourceError(
                  e.selectedSourceName!,
                  '${e.selectedSourceName} did not match this title.',
                  e.outcomes,
                ),
        ),
      );
    } on EpisodeNotAvailable catch (e) {
      // Auto Resolve swept every installed source and none could serve this
      // episode. Worth saying which of the two it was: nothing has the show at
      // all, or something has it but not this episode — those send the viewer
      // somewhere different.
      if (gen != pcGen) return;
      emit(
        state.copyWith(
          loadingSources: false,
          error: () => e.selectedSourceName == null
              ? PlayerCubit.sweepError(
                  e.hadTitleMatch
                      ? "Episode ${e.episode} isn't available on any source yet"
                      : 'No source has this yet',
                  e.outcomes,
                )
              : PlayerCubit.selectedSourceError(
                  e.selectedSourceName!,
                  e.hadTitleMatch
                      ? "Episode ${e.episode} isn't available from "
                            '${e.selectedSourceName}.'
                      : '${e.selectedSourceName} did not match this title.',
                  e.outcomes,
                ),
        ),
      );
    } on EpisodeNotOnSource catch (e) {
      // The show matched fine — this one episode just isn't on that source.
      // Its own toString() carries the canonical (a raw storage key), so
      // build the message by hand instead of interpolating $e.
      if (gen != pcGen) return;
      emit(
        state.copyWith(
          loadingSources: false,
          error: () => "Episode ${e.episode} isn't on this source yet",
        ),
      );
    } catch (e) {
      if (gen != pcGen) return;
      emit(
        state.copyWith(
          loadingSources: false,
          error: () => 'Could not load sources: $e',
        ),
      );
    }
  }
  /// Progressive Play applies to metadata (`zm://`) episodes with a resolver
  /// behind them. Anything else (single-source sessions, tests without DI)
  /// keeps the one-shot [resolveNoted] path exactly as before —
  /// [PlaybackResolver.resolveProgressive] only answers metadata urls.
  bool pcUseProgressive(EpisodeUrl epUrl) =>
      sl.isRegistered<PlaybackResolver>() && ZmodeIds.isZ(WebUrl(epUrl));
  /// Drops the progressive subscription, if any. Late sweep events have no
  /// listener afterwards, so nothing can merge into a departed episode. (The
  /// sweep itself still ends via [PlaybackResolver.abortSweeps] from the
  /// player screen's dispose; unsubscribing is what disconnects THIS cubit.)
  Future<void> cancelProgressive() async {
    final it = progressive;
    progressive = null;
    if (it != null) await it.cancel();
  }
}
