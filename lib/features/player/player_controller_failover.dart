// God-file ronde 4: bagian dari PlayerCubit yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'dart:io';
import 'package:gal/gal.dart';
import 'package:media_kit/media_kit.dart' hide PlayerState;
import '../../core/di/injector.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/link_warmup.dart';
import '../../core/playback/audio_eq_preset.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/source_health_store.dart';
import '../../core/playback/filler_service.dart';
import '../../core/playback/skip_service.dart';
import '../../core/playback/source_selection.dart';
import '../../core/repository/source_repository.dart';
import '../../core/stremio/stremio_provider.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/zmode/playback_resolver.dart';
import '../../core/zmode/zmode_ids.dart';
import 'subtitle_style.dart' show libassOutline;
import 'playback_failover.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_controller.dart';
import 'player_ab_repeat.dart';
import 'player_audio_eq.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';

extension PlayerCubitFailover on PlayerCubit {
  /// [pcResolveSources], plus a note on whether this source could produce any
  /// playable link for this title.
  ///
  /// This is the ONLY signal that catches the common way a source rots: search
  /// and the episode list keep working — the site is up, the pages parse — but
  /// the embed host moved and nothing playable comes out. Health recorded from
  /// search alone calls such a source perfectly healthy forever.
  ///
  /// Advisory only. It feeds the health screen; it never affects search order,
  /// never skips a source, and never removes anything.
  Future<List<VideoSource>> resolveNoted(EpisodeUrl epUrl) async {
    final sw = Stopwatch()..start();
    try {
      final out =
          sourceId == stremioSourceId &&
              Platform.isAndroid &&
              sl.isRegistered<StremioProvider>()
          ? await sl<StremioProvider>().getVideoSources(
              epUrl,
              fast: true,
              allowTorrent: true,
            )
          : await pcResolveSources(epUrl);
      sw.stop();
      ErrorReporting.debug(
        '[player-timing] resolve ${sw.elapsedMilliseconds}ms (${out.length} links)',
      );
      notePlayback(ok: out.isNotEmpty);
      return out;
    } catch (_) {
      sw.stop();
      ErrorReporting.debug(
        '[player-timing] resolve FAILED after ${sw.elapsedMilliseconds}ms',
      );
      notePlayback(ok: false);
      rethrow;
    }
  }
  void notePlayback({required bool ok}) {
    final url = showUrl;
    // Z-Mode resolves across many sources behind one pseudo id, so an outcome
    // there says nothing about any particular source — attributing it would
    // convict whichever source happened to be asked last.
    if (url == null || url.isEmpty || ZmodeIds.isZ(WebUrl(url))) return;
    if (!sl.isRegistered<SourceHealthStore>()) return;
    // Keyed by TITLE: retrying one broken title must count once, not once per
    // attempt. Fire-and-forget — playback must never wait on bookkeeping.
    unawaited(
      sl<SourceHealthStore>()
          .recordPlayback(EntityId(sourceId), url, ok: ok)
          .catchError((_) {}),
    );
  }
  /// Headline plus the plain fact, on the second line the error view styles
  /// separately. The joke never replaces the information: a viewer has to be
  /// able to tell a dead host from no connection.
  String deadEndMessage() {
    final url = showUrl;
    final sources =
        url != null && ZmodeIds.isZ(WebUrl(url)) && sl.isRegistered<PlaybackResolver>()
        // The source playing now is not in the excluded set yet.
        ? sl<PlaybackResolver>().unplayableCount(
                EpisodeUrl(pcEpisodeUrl(currentEpisode)),
                category: pcActiveCategory,
              ) +
              1
        : 1;
    final links = tried.length;
    return 'Nothing left to cut.\n'
        '${sources == 1 ? "1 source" : "$sources sources"} answered, but '
        '${links == 1 ? "its link" : "all $links links"} failed to open. '
        'Tap Try again, or pick a different source.';
  }
  Future<bool> tryOtherEngine() async {
    final callback = onSourceFailure;
    final active = state.active;
    if (callback == null ||
        active == null ||
        active.isDrm ||
        activeTorrentId != null) {
      return false;
    }
    try {
      final generation = pcGen;
      final handled = await callback(
        active,
        pendingResume > lastPos ? pendingResume : lastPos,
      );
      if (handled && !isClosed && generation == pcGen) {
        // Stop retries while the host unmounts this session.
        pcGen++;
        startTimer?.cancel();
        neverStartedTimer?.cancel();
        await stopQuietly();
      }
      return handled;
    } catch (error) {
      ErrorReporting.debug('[player] alternate player unavailable: $error');
      return false;
    }
  }
  /// Recover a source that never started; ordinary buffering stays put.
  Future<void> failoverToNext() async {
    if (recovering) return;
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
    final dead = state.active;
    if (dead != null) tried.add(dead.url);
    final remaining = state.sources
        .where((s) => !tried.contains(s.url))
        .toList();
    final next = pickDefault(
      remaining,
      prefer: dead?.kind ?? AudioKind.sub,
      preferQuality: pcPreferredQuality(),
    );
    if (next != null) {
      pcToast('Switching server…');
      await open(next, seekTo: lastPos);
      applyDefaultQuality();
    } else {
      // Every mirror failed to start — the cached resolution is likely
      // dead/expired, so drop it so the user's "retry" re-scrapes fresh links
      // instead of replaying the same dead cache.
      sl<SourceRepository>().invalidateSources(
        EpisodeUrl(pcEpisodeUrl(currentEpisode)),
        sourceId: sourceId,
      );
      // A source whose every mirror stalls is as unplayable as one whose links
      // 404 — same fallthrough to the next source rather than ending here.
      if (!await tryNextSource()) {
        // Same reason as the dead end above: a stalled player left running
        // keeps retrying behind the message.
        await stopQuietly();
        emit(
          state.copyWith(
            error: () =>
                'Nothing left to cut.\n'
                'Every server stalled. Tap Try again, or pick a '
                'different source.',
          ),
        );
      }
    }
    recovering = false;
  }
  /// Re-seek shortly after open if the stream ignored Media.start (position is
  /// still near 0 instead of the resume target). Retries a couple of times to
  /// catch slow-loading sources.
  /// Heal a corrupted/unreachable resume mark: if a resume-open never produces
  /// real playback (position stuck near 0 well after open — e.g. the mark points
  /// past a stalling deep-seek), abandon the resume, restart from 0, and reset
  /// the bad mark so the title plays instead of freezing forever.
  Future<void> resumeWatchdog(int g) async {
    await Future.delayed(const Duration(seconds: 15));
    if (g != pcGen) return;
    final before = lastPos;
    final wasPlaying = pcPlaying;
    final pauseEpoch = resumePauseEpoch;
    await Future.delayed(const Duration(seconds: 4));
    if (g != pcGen) return;
    if (sourceId == stremioSourceId &&
        !shouldResetStremioResume(
          playingThroughout:
              wasPlaying && pcPlaying && pauseEpoch == resumePauseEpoch,
          position: lastPos,
          target: pendingResume,
        )) {
      return;
    }
    // Position hasn't advanced in 4s → playback is frozen (the resume seek
    // stalled on a deep / corrupted-mark target the host can't serve). Abandon
    // the resume, restart from 0, and reset the bad mark so the title plays.
    if ((lastPos - before).abs() < const Duration(milliseconds: 600)) {
      pendingResume = Duration.zero;
      await player.seek(Duration.zero);
      await resume.save(
        sourceId,
        ShowId(showKey),
        EpisodeId(currentEpisode.id),
        Duration.zero,
        lastDur,
      );
    }
  }
  Future<void> verifyResume(Duration target, int g) async {
    // A seek issued while the stream is still buffering at position 0 is
    // silently dropped, so a fixed 3-try window often expires before slow
    // sources (remote MP4s) start producing frames — and the user lands at 0.
    // Poll for up to ~12s and only seek ONCE the player is actually playing
    // (a real position or a known duration), retrying until it sticks.
    for (var attempt = 0; attempt < 20; attempt++) {
      await Future.delayed(const Duration(milliseconds: 750));
      if (g != pcGen) return; // a newer open superseded this
      final pos = player.state.position;
      if ((pos - target).abs() <= const Duration(seconds: 8)) return; // reached
      // Seeking needs a KNOWN duration: remote MP4s (file hosts) report
      // duration only after mpv reads the moov atom, and a seek issued before
      // then is clamped to 0 — the "always starts from 0" bug. Wait for it.
      final dur = player.state.duration;
      if (dur > Duration.zero && target < dur) await player.seek(target);
    }
  }
  Set<int> get pcFillerEps => fillerEpisodes.value;
  void ensureFiller() {
    final id = malId;
    if (id == null) return;
    FillerService.instance.fillerEpisodes(id).then((s) {
      if (!isClosed) fillerEpisodes.value = s;
    });
  }
  /// Whether the episode at [index] is filler, by its episode number.
  bool isFillerAt(int index) {
    if (index < 0 || index >= episodes.length) return false;
    return isFillerEpisode(episodes[index], pcFillerEps);
  }
  /// Advance to the next episode. When "Auto-skip filler" is on, jumps past
  /// consecutive filler episodes — but never strands the user (if everything
  /// left is filler, it just plays the next one). Same rule for autoplay and
  /// the Next button; pick an episode from the list to still watch filler.
  /// Whether there is a next episode worth offering.
  ///
  /// Not just "is there another entry": an episode the catalogue lists but no
  /// source has yet (an airing show's next one) is not something Next should
  /// point at. Every Next affordance in the player reads this, so the button,
  /// the outro pill, the Up-next card and autoplay all agree.
  bool get hasPlayableNext =>
      nextAutoplayIndex(
        currentIndex: state.currentIndex,
        episodes: episodes,
        fillerEps: pcFillerEps,
        autoSkipFiller: sl<PlaybackPrefs>().autoSkipFiller,
      ) !=
      null;
  Future<void> playNext({bool auto = false}) async {
    final target = nextAutoplayIndex(
      currentIndex: state.currentIndex,
      episodes: episodes,
      fillerEps: pcFillerEps,
      autoSkipFiller: sl<PlaybackPrefs>().autoSkipFiller,
    );
    if (target == null) return;
    // Auto binge keeps over-budget cooldowns (avoid re-paying a slow source).
    // A manual Next is the same intent as tapping an episode — try again.
    await openEpisode(target, resetSourceCooldowns: !auto);
  }
  Future<void> playPrevious() async {
    if (state.currentIndex > 0) {
      await openEpisode(state.currentIndex - 1);
    }
  }
  void prefetchNextNow() => prefetchNextForIdx = state.currentIndex;
  /// Optional early start: once the next episode's links are in, send a tiny
  /// request to the link Play will pick (same picker) so the server and DNS
  /// are warm when it opens. Plain sources only; Stremio and Z Mode keep their
  /// own path. Never changes what plays and never throws.
  Future<void> warmNextLink(WebUrl nextUrl) async {
    try {
      final sources = await sl<SourceRepository>().sources(
        EpisodeUrl(nextUrl),
        sourceId: sourceId,
        fast: true,
      );
      if (isClosed) return;
      final target = LinkWarmup.targetFor(
        pickDefault(
          sources,
          prefer: pcActiveCategory == 'dub' ? AudioKind.dub : AudioKind.sub,
          preferQuality: pcPreferredQuality(),
        ),
      );
      if (target == null) return;
      final ok = await LinkWarmup.warm(target.url, target.headers);
      ErrorReporting.debug('[next-episode] early start ${ok ? "ready" : "skipped"}');
    } catch (_) {
      // Best effort: the next episode opens exactly as it would without this.
    }
  }
  List<SkipInterval> get currentSkips => pcSkips;
  /// Auto-skip the opening / ending when the user has opted in. Called on every
  /// position tick, so it bails on the cheap checks first — the vast majority of
  /// playback has no skip data at all.
  ///
  /// Routed through [seekTo] rather than `player.seek` so it drops the resume
  /// floor, moves the glitch-guard baseline (otherwise the jump reads as a bad
  /// forward seek and progress never persists), and — in a watch party — the
  /// host's skip carries to the viewers instead of desyncing them.
  void maybeAutoSkip(Duration pos) {
    if (pcSkips.isEmpty || isRoomViewer) return;
    // A resume seek still in flight means the player is briefly reporting ~0,
    // which sits inside the opening. Skipping there would fire seekTo, drop the
    // resume floor, and strand the user at the end of the OP instead of where
    // they actually left off. Wait for the resume to land.
    if (pendingResume > Duration.zero) return;
    final prefs = sl<PlaybackPrefs>();
    final op = prefs.autoSkipOp;
    final ed = prefs.autoSkipEd;
    final recap = prefs.autoSkipRecap;
    if (!op && !ed && !recap) return;
    final iv = autoSkipAt(
      pcSkips,
      pos,
      op: op,
      ed: ed,
      recap: recap,
      fired: autoSkipped,
    );
    if (iv == null) return;
    autoSkipped.add(iv.start.inMilliseconds);
    seekTo(iv.end);
  }
  Future<void> fetchSkips(int index, Duration dur) async {
    pcSkips = const [];
    final ep = episodes[index];
    try {
      final prefs = sl<PlaybackPrefs>();
      if (!prefs.skipIntro &&
          !prefs.autoSkipOp &&
          !prefs.autoSkipEd &&
          !prefs.autoSkipRecap) {
        return;
      }
      final service = sl<SkipService>();
      final useIntroDb =
          scrobbleTitle == null &&
          malId == null &&
          (imdbId != null || tmdbId != null);
      final List<SkipInterval> skips;
      if (useIntroDb) {
        skips = await service.introDbTimes(
          imdbId: imdbId,
          tmdbId: tmdbId,
          isTv: tmdbIsTv,
          season: ep.season,
          episode: ep.number,
          duration: dur,
        );
      } else {
        final title = showTitle;
        final number = ep.number?.toInt();
        if (title == null || title.isEmpty || number == null) return;
        skips = await service.skipTimes(
          title: title,
          episode: number,
          duration: dur,
        );
      }
      if (!isClosed &&
          index == state.currentIndex &&
          index < episodes.length &&
          identical(episodes[index], ep)) {
        pcSkips = skips;
      }
    } catch (e) {
      ErrorReporting.warning('skip list refresh failed: $e', context: 'player');
    }
  }
  /// Record a sync tap at the current playback position. When both points are
  /// set, folds `voice − text` into [subtitleDelay] and returns that delta (ms);
  /// otherwise returns null (one point captured, waiting for the other).
  int? captureSubSync(bool voice) {
    final pos = player.state.position.inMilliseconds;
    if (voice) {
      subSyncVoiceMs = pos;
    } else {
      subSyncTextMs = pos;
    }
    if (subSyncVoiceMs != null && subSyncTextMs != null) {
      final delta = subSyncVoiceMs! - subSyncTextMs!;
      subSyncVoiceMs = null;
      subSyncTextMs = null;
      final ms = (subtitleDelay.inMilliseconds + delta).clamp(-30000, 30000);
      setSubtitleDelay(Duration(milliseconds: ms));
      return delta;
    }
    return null;
  }
  /// Discard a pending sync capture (Clear/cancel).
  void clearSubSync() {
    subSyncVoiceMs = null;
    subSyncTextMs = null;
  }
  /// Grab the current video frame and save it to the gallery. Returns true on
  /// success. NOTE: subtitles are a Flutter overlay, so they are NOT part of the
  /// captured frame — only the raw video.
  Future<bool> captureScreenshot() async {
    try {
      final bytes = await player.screenshot(format: 'image/png');
      if (bytes == null || bytes.isEmpty) {
        pcToast("Couldn't capture the frame");
        return false;
      }
      final name = 'Hutatsu_${DateTime.now().millisecondsSinceEpoch}';
      // Saving needs no runtime permission on Android 10+; on older Android /
      // iOS the first attempt throws accessDenied — request, then retry once.
      try {
        await Gal.putImageBytes(bytes, name: name);
      } on GalException {
        // Denied gallery access is a plain failure, not a retry
        // that throws again: tell the user and stop.
        if (!await Gal.requestAccess()) {
          pcToast('Screenshot failed');
          return false;
        }
        await Gal.putImageBytes(bytes, name: name);
      }
      pcToast('Saved to gallery');
      return true;
    } catch (_) {
      pcToast('Screenshot failed');
      return false;
    }
  }
  /// Read a single mpv property as a string, for the in-player info overlay.
  /// Read-only — never touches playback. Returns null when unavailable.
  Future<String?> mpvStat(String property) async {
    final p = player.platform;
    if (p is! NativePlayer) return null;
    try {
      final v = await p.getProperty(property);
      return v.isEmpty ? null : v;
    } catch (_) {
      return null;
    }
  }
  Future<void> setSubtitleDelay(Duration d) async {
    subtitleDelay = d;
    final p = player.platform;
    if (p is NativePlayer) {
      try {
        await p.setProperty('sub-delay', (d.inMilliseconds / 1000).toString());
      } catch (e) {
        ErrorReporting.warning('subtitle delay failed: $e', context: 'player');
      }
    }
  }
  Future<void> setAudioDelay(Duration d) async {
    audioDelay = d;
    final p = player.platform;
    if (p is NativePlayer) {
      try {
        await p.setProperty(
          'audio-delay',
          (d.inMilliseconds / 1000).toString(),
        );
      } catch (e) {
        ErrorReporting.warning('audio delay failed: $e', context: 'player');
      }
    }
  }
  /// Re-apply the current sync offsets (mpv resets them on a new file).
  Future<void> reapplySync() async {
    if (subtitleDelay != Duration.zero) await setSubtitleDelay(subtitleDelay);
    if (audioDelay != Duration.zero) await setAudioDelay(audioDelay);
  }
  /// Apply the saved subtitle styling (size / font / colour / background /
  /// position) via mpv. Called after each open and whenever the user changes a
  /// style preference.
  Future<void> applySubtitleStyle() async {
    final p = player.platform;
    if (p is! NativePlayer) return;
    final prefs = sl<PlaybackPrefs>();
    // Text colour: prefer the new hex pref (#RRGGBBAA → mpv #AARRGGBB), else
    // fall back to the legacy white/yellow token.
    final color =
        PlayerCubit.mpvColor(prefs.subtitleColorHex) ??
        (prefs.subtitleColor == 'yellow' ? '#FFFFFF00' : '#FFFFFFFF');
    // Box behind subtitles: prefer the new opacity slider (0–1 → alpha over
    // black), else the legacy on/off toggle. mpv colour is #AARRGGBB.
    final bgOpacity = prefs.subtitleBgOpacity;
    final back = bgOpacity > 0
        ? '#${PlayerCubit.alphaHex(bgOpacity)}000000'
        : (prefs.subtitleBackground ? '#A0000000' : '#00000000');
    // Each property is set independently so a single rejected value can't abort
    // the rest (the old single try/catch did).
    Future<void> set(String k, String v) async {
      try {
        await p.setProperty(k, v);
      } catch (e) {
        ErrorReporting.warning('mpv property failed: $e', context: 'player');
      }
    }

    // ASS/SSA subtitles carry their OWN embedded styling. With libass ON
    // (styled subtitles) keep it faithful — 'no' preserves signs/karaoke/
    // positions, which is the whole point; the style sheet then governs only
    // plain srt/vtt. With libass OFF this value is inert (a Flutter overlay
    // renders text), but 'force' stays the sensible default there.
    await set(
      'sub-ass-override',
      sl<PlaybackPrefs>().styledSubtitles ? 'no' : 'force',
    );
    await set('sub-scale', prefs.subtitleScale.toString());
    if (prefs.subtitleFont.isNotEmpty) {
      await set('sub-font', prefs.subtitleFont);
    }
    await set('sub-color', color);
    await set('sub-back-color', back);
    // Outline preset → libass. This used to be a hardcoded border size, so
    // every preset (glow, bold, drop shadow…) drew the same thin black edge
    // and only the Flutter overlay ever honoured the choice — the preview
    // promised a look libass never delivered.
    //
    // libass has no "glow": a glow IS a coloured border with the blur turned
    // up, which is what `sub-blur` does. The numbers mirror
    // [buildSubtitleShadows] so both renderers land in the same place.
    final o = libassOutline(
      prefs.subtitleOutlineType,
      prefs.subtitleOutlineWidth,
    );
    final outlineColor =
        PlayerCubit.mpvColor(prefs.subtitleOutlineColorHex) ?? '#FF000000';
    await set('sub-border-color', outlineColor);
    await set('sub-border-size', o.border.toStringAsFixed(1));
    await set('sub-blur', o.blur.toStringAsFixed(1));
    await set('sub-shadow-offset', o.shadow.toStringAsFixed(1));
    // Shadows follow the outline colour, so a drop shadow reads as the user's
    // choice rather than a second, always-black effect.
    await set('sub-shadow-color', outlineColor);
    await set('sub-pos', prefs.subtitlePosition.toString());
    // media_kit renders text subtitles via a Flutter overlay (not libass), so
    // the above mpv props are ignored in practice — the real styling is the
    // Video's SubtitleViewConfiguration. Bump so the player screen rebuilds it.
    subtitleStyleRev.value++;
  }
  /// Set the in-app volume (0–200%) via mpv's own 'volume' property — this is
  /// independent of the Android system volume — and persist it as the default.
  Future<void> setVolumeBoost(int percent) async {
    final v = percent.clamp(0, 200);
    await sl<PlaybackPrefs>().setVolumeBoost(v);
    // Real software gain via mpv's native volume property (0–200, softvol).
    final p = player.platform;
    if (p is NativePlayer) {
      try {
        await p.setProperty('volume', v.toString());
      } catch (e) {
        ErrorReporting.warning('volume failed: $e', context: 'player');
      }
    }
  }
  /// The mpv audio-filter chain from prefs. Volume boost is NOT here — it's the
  /// native `volume` property (see configureMpv). Only dynaudnorm lives in the
  /// af chain (opt-in normalization).
  String audioFilterChain() {
    final prefs = sl<PlaybackPrefs>();
    final preset = AudioEqPreset.parse(prefs.audioEqPreset);
    final customEq = eqEnabled && eqFilterChain(eqGains).isNotEmpty;
    final parts = <String>[
      if (prefs.audioNormalize || preset.forcesNormalize) 'dynaudnorm',
      if (customEq)
        eqFilterChain(eqGains)
      else if (preset.mpvFilter != null)
        preset.mpvFilter!,
    ];
    return parts.join(',');
  }

  /// Wave10 B12: cycle the named EQ preset, persist, apply live.
  Future<AudioEqPreset> cycleAudioEqPreset() async {
    final prefs = sl<PlaybackPrefs>();
    final current = AudioEqPreset.parse(prefs.audioEqPreset);
    final next =
        AudioEqPreset.values[(current.index + 1) % AudioEqPreset.values.length];
    if (eqPersistAllowed) await prefs.setAudioEqPreset(next.id);
    await applyAudioFilters();
    return next;
  }

  // ── Audio EQ (Player v2, phone) ──────────────────────────────────────────
  /// Effective EQ gains: session override wins over persisted prefs.
  List<double> get eqGains =>
      eqSessionGains ?? decodeEqGains(sl<PlaybackPrefs>().audioEqGains);
  bool get eqEnabled =>
      eqSessionEnabled ?? sl<PlaybackPrefs>().audioEqEnabled;

  /// Persisting EQ is refused in Kids/incognito sessions (fail-closed):
  /// the change still applies live for this session only.
  bool get eqPersistAllowed =>
      !IncognitoMode.on &&
      !(sl.isRegistered<ViewerProfileStore>() &&
          sl<ViewerProfileStore>().activeProfile.isKids);

  Future<void> _storeEq(List<double> gains, bool enabled) async {
    final clean = sanitiseEqGains(gains);
    if (eqPersistAllowed) {
      eqSessionGains = null;
      eqSessionEnabled = null;
      final prefs = sl<PlaybackPrefs>();
      await prefs.setAudioEqGains(encodeEqGains(clean));
      await prefs.setAudioEqEnabled(enabled);
    } else {
      eqSessionGains = clean;
      eqSessionEnabled = enabled;
    }
    await applyAudioFilters();
  }

  Future<void> setEqBand(int band, double gainDb) async {
    if (band < 0 || band >= kEqBandFrequencies.length) return;
    final gains = [...eqGains];
    gains[band] = sanitiseEqGain(gainDb);
    await _storeEq(gains, true);
  }

  Future<void> setEqPreset(String presetId) async {
    final preset = eqPresetById(presetId);
    if (preset == null) return;
    await _storeEq(preset.gains, presetId != 'flat');
  }

  Future<void> setEqEnabled(bool enabled) => _storeEq(eqGains, enabled);

  /// mpv said the equalizer filter is unavailable: drop EQ for this
  /// session and re-apply the plain chain so audio comes back. Persisted
  /// prefs are left alone (another device/build may support it), but this
  /// session never retries the filter.
  Future<void> disableEqAfterError() async {
    if (!eqEnabled) return;
    eqSessionGains = eqGains;
    eqSessionEnabled = false;
    await applyAudioFilters();
  }

  // ── A–B repeat (Player v2, phone) ────────────────────────────────────────
  /// One tap of the A–B control: off → set A → set B (active) → clear.
  /// Returns the new state so the UI can toast the right message. Room
  /// viewers cannot arm a loop (it would desync them from the host).
  AbRepeat cycleAbRepeat() {
    if (isRoomViewer) return abRepeat.value;
    final current = abRepeat.value.forEpisode(state.currentIndex);
    final next = switch (current.phase) {
      AbRepeatPhase.off =>
        current.setStart(lastPos, state.currentIndex, duration: lastDur),
      AbRepeatPhase.aSet =>
        current.setEnd(lastPos, state.currentIndex, duration: lastDur),
      AbRepeatPhase.active => AbRepeat.off,
    };
    abRepeat.value = next;
    return next;
  }

  void clearAbRepeat() => abRepeat.value = AbRepeat.off;

  /// Position-tick hook: seek back to A when B is reached. Called from the
  /// position listener next to auto-skip, so it fires with controls hidden.
  void maybeAbLoop(Duration position) {
    if (abRepeat.value.shouldDisarm(position, state.currentIndex)) {
      abRepeat.value = AbRepeat.off;
      return;
    }
    final target = abRepeat.value.loopTarget(
      position,
      state.currentIndex,
      playing: pcPlaying,
    );
    if (target == null || isRoomViewer) return;
    abRepeat.value = abRepeat.value.countedLoop();
    player.seek(target);
  }
  Future<void> applyAudioFilters() async {
    final p = player.platform;
    if (p is! NativePlayer) return;
    try {
      await p.setProperty('af', audioFilterChain());
    } catch (e) {
      ErrorReporting.warning('audio filters failed: $e', context: 'player');
    }
  }
  /// Toggle dynamic audio normalization (mpv 'dynaudnorm' filter) and persist.
  Future<void> toggleAudioNormalize() async {
    final prefs = sl<PlaybackPrefs>();
    await prefs.setAudioNormalize(!prefs.audioNormalize);
    await applyAudioFilters();
  }
}
