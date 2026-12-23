// God-file ronde 4: bagian dari PlayerCubit yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:media_kit/media_kit.dart' hide PlayerState;
import '../../core/platform/app_paths.dart';
import 'package:path_provider/path_provider.dart';
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/hls.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/mpv_quality_preset.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/playback/source_selection.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/zmode/playback_resolver.dart';
import 'color_profiles.dart';
import 'shader_presets.dart';
import '../../core/theme/subtitle_font_service.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_controller.dart';

extension PlayerCubitSetup on PlayerCubit {
  /// Completes after this cubit's native player has been disposed.
  Future<void> get nativeTeardown => pcNativeTeardown ?? Future<void>.value();
  void pcToast(String msg, {Duration duration = const Duration(seconds: 2)}) {
    toast.value = msg;
    toastTimer?.cancel();
    toastTimer = Timer(duration, () => toast.value = null);
  }
  bool get everStarted => pcEverStarted;
  /// Fetches [s]'s master playlist and, when it names 3+ alternate audio
  /// tracks, writes a copy carrying just the wanted one. Returns the local
  /// path, or null to open [s] exactly as before (fewer tracks, fetch failed,
  /// not a master — every path that isn't a clear win).
  Future<String?> trimMasterAudio(VideoSource s) async {
    try {
      final resp = await pcDio.getUri<String>(
        Uri.parse(s.url),
        options: Options(
          responseType: ResponseType.plain,
          headers: s.headers,
          receiveTimeout: const Duration(seconds: 8),
          validateStatus: (c) => c != null && c < 500,
        ),
      );
      final body = resp.data ?? '';
      if (!body.trimLeft().startsWith('#EXTM3U')) return null;
      final auds = parseHlsAudioRenditions(body, MediaUrl(s.url));
      if (auds.length < 3) return null;
      audioRenditions = auds;
      // Keep the language this title was last watched in, so the common case
      // needs no second fetch. Otherwise the playlist's own DEFAULT, which is
      // what every other player starts on.
      final url = showUrl;
      final want = (url != null && url.isNotEmpty)
          ? sl<TitlePrefsStore>().audioTrack(sourceId, url)?.toLowerCase()
          : null;
      // Kind-aware (D4): the language fallback must not hand a main-track
      // viewer the audio-description rendition of the same language, and
      // the default open is never AD while a main track exists.
      final w = (want != null && want.isNotEmpty)
          ? PlayerCubit.wantedAudio(want)
          : (lang: '', title: '');
      final pick = pickHlsAudioRendition(
        auds,
        wantLang: w.lang,
        wantTitle: w.title,
      );
      final text = buildTrimmedMaster(body, MediaUrl(s.url), pick.uri);
      if (text == null) return null;
      keptAudioUri = pick.uri;
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/zg_master_${s.url.hashCode}.m3u8');
      await f.writeAsString(text);
      ErrorReporting.debug(
        '[audio] ${auds.length} tracks in master, opening with '
        '${pick.lang.isEmpty ? pick.name : pick.lang} only',
      );
      return f.path;
    } catch (e) {
      ErrorReporting.debug('[audio] master trim skipped, opening as-is: $e');
      return null;
    }
  }
  Episode get currentEpisode => episodes[state.currentIndex];

  /// Current episode URL rewritten to the live Sub/Dub category.
  EpisodeUrl get currentEpisodeUrl => pcEpisodeUrl(currentEpisode);
  /// The provider actually playing, not the session id: a Z Mode session's
  /// own id is just 'zm', so read the resolver's winner for the current
  /// episode and fall back to [sourceId] when nothing resolved yet.
  SourceId get playingSourceId {
    try {
      if (sl.isRegistered<PlaybackResolver>()) {
        final winner = sl<PlaybackResolver>().resolvedSourceId(
          EpisodeUrl(pcEpisodeUrl(currentEpisode)),
          category: pcActiveCategory,
        );
        if (winner != null && winner.isNotEmpty) return SourceId(winner);
      }
    } catch (e) {
      ErrorReporting.warning('source winner lookup failed: $e', context: 'player');
    }
    return sourceId;
  }
  /// Stable per-show key for resume (the show URL, falling back to sourceId) so
  /// episodes with the same id across different shows don't collide.
  String get showKey => showUrl ?? sourceId;
  /// The episode URL to resolve sources from, rewritten to the active
  /// category. Sub/Dub are separate AllAnime streams encoded in the URL
  /// (`allanime://<id>/sub/<n>` vs `.../dub/<n>`), so switching language means
  /// resolving the OTHER category's URL. Only rewrites when the title offers
  /// more than one category AND the URL carries a `/sub/` or `/dub/` segment
  /// (NetMirror etc. have no such segment → unchanged).
  EpisodeUrl pcEpisodeUrl(Episode ep) {
    if (availableCategories.length > 1 &&
        RegExp(r'/(sub|dub)/').hasMatch(ep.url)) {
      return EpisodeUrl(ep.url.replaceFirst(RegExp(r'/(sub|dub)/'), '/$pcActiveCategory/'));
    }
    return EpisodeUrl(ep.url);
  }
  // ── Sub/Dub (category) switching — the player owns this now (not Detail) ──

  /// Categories this title offers (drives the player's "Version" section).
  List<String> get categories => availableCategories;
  /// The currently-active category ('sub'/'dub').
  String get activeCategory => pcActiveCategory;
  /// Switch the whole session to [cat] (sub ↔ dub). No-op when unchanged or
  /// not offered. Re-resolves the CURRENT episode in the new language while
  /// preserving the live position and current index, persists the per-title
  /// choice, and keeps the rest of the session (incl. playNext) + history in
  /// [cat].
  Future<void> switchCategory(String cat) async {
    if (cat == pcActiveCategory || !availableCategories.contains(cat)) return;
    pcActiveCategory = cat;
    await sl<TitlePrefsStore>().setCategory(sourceId, ShowUrl(showUrl ?? ''), cat);

    // Re-resolve the current episode in the new language — like openEpisode but
    // keeping currentIndex and the live position.
    final gen = ++pcGen;
    // A different cut is a different resolve: late events from the old one
    // must not merge into the new list.
    await cancelProgressive();
    final keepPos = lastPos;
    tried.clear();
    sourceHops = 0; // a different cut is a fresh set of sources
    recovering = false;
    emit(
      state.copyWith(
        error: () => null,
        loadingSources: true,
        sources: const [],
        active: () => null,
      ),
    );
    try {
      // Resolve the episode URL for the new language. For providers that encode
      // sub/dub in the URL (e.g. AllAnime `.../sub/1`) the rewrite below is
      // enough. Providers that keep SEPARATE episode lists per language (e.g.
      // CloudStream AniKoto — different opaque `data` per episode) leave the URL
      // unchanged; for those, re-fetch the other category's episode list and use
      // the matching episode's data, otherwise dub would just replay the sub.
      var epUrl = pcEpisodeUrl(currentEpisode);
      if (epUrl == EpisodeUrl(currentEpisode.url) && (showUrl?.isNotEmpty ?? false)) {
        final catEps = await sl<CatalogueRepository>().episodes(
          WebUrl(showUrl!),
          sourceId: sourceId,
          category: cat,
        );
        if (gen != pcGen) return;
        if (state.currentIndex < catEps.length) {
          episodes = catEps;
          epUrl = EpisodeUrl(catEps[state.currentIndex].url);
        }
      }
      final resolved = await resolveNoted(EpisodeUrl(epUrl));
      if (gen != pcGen) return;
      emit(state.copyWith(sources: resolved, loadingSources: false));
      buildQualityMenu(gen);
      // prefer: the cut we just switched TO. Without it this takes the
      // default (sub), so asking for dub on a source that returns BOTH cuts in
      // one list hands back a sub stream. Harmless where a list carries one
      // cut — that kind simply has no matches and the whole pool is used, as
      // before — but the Aniyomi path now produces exactly such mixed lists.
      final pick = pickDefault(
        resolved,
        prefer: cat == 'dub' ? AudioKind.dub : AudioKind.sub,
        preferQuality: pcPreferredQuality(),
      );
      if (pick == null) {
        emit(
          state.copyWith(error: () => 'No playable sources for this episode.'),
        );
        return;
      }
      await open(pick, seekTo: keepPos, gen: gen);
      applyDefaultQuality();
      // Same collection after a Sub/Dub switch — it resolves a different
      // episode URL, so its sheet would otherwise be short of servers too.
      unawaited(pollForMoreSources(EpisodeUrl(epUrl)));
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
  /// Picks up the mirrors that finished resolving after playback started, and
  /// adds them to the Sources list.
  ///
  /// Strictly additive and side-effect free: it never touches [state.active],
  /// never re-picks a default and never reopens anything, so it cannot disturb
  /// what is playing. Existing entries are kept as the SAME objects — the sheet
  /// marks the playing row by value equality against `state.active`, and
  /// rebuilding those could drop the tick off it.
  ///
  /// Staleness is judged by EPISODE rather than a generation counter: this runs
  /// for seconds while `pcGen` legitimately advances for unrelated reasons (a
  /// re-open, a quality switch), and keying on that threw away good results.
  /// An episode or Sub/Dub switch changes the URL, which does stop it.
  Future<void> pollForMoreSources(EpisodeUrl epUrl) async {
    final poll = pcPollSources;
    if (poll == null) return;
    // Back off quickly for the usual case, then keep checking CloudStream's
    // bounded 60-second background link session for slow mirrors. These are
    // reads of the existing session, not new source searches. Other providers
    // report done on the first poll and stop here.
    const delays = [
      Duration(milliseconds: 900),
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 3),
      Duration(seconds: 5),
      Duration(seconds: 8),
      Duration(seconds: 10),
      Duration(seconds: 10),
      Duration(seconds: 10),
      Duration(seconds: 10),
    ];
    for (final d in delays) {
      await Future<void>.delayed(d);
      if (isClosed) return;
      // Still the same episode on screen?
      if (pcEpisodeUrl(currentEpisode) != epUrl) return;
      final existing = state.sources;
      if (existing.isEmpty) return; // reset mid-flight; nothing to add to
      // The poll reads live resolver state and can throw (a Z-mode sweep
      // that finds no source, a network error) — this loop runs unawaited,
      // so a throw here escapes as an unhandled async error and kills
      // late-mirror collection. The sibling loops (_pollLateMirrors,
      // collectLatePlaybackMirrors) swallow poll failures the same way:
      // the first batch stays available.
      late final ({List<VideoSource> sources, bool done}) result;
      try {
        result = await poll(epUrl);
      } catch (_) {
        return;
      }
      if (isClosed || pcEpisodeUrl(currentEpisode) != epUrl) return;
      final seen = existing.map((s) => s.url).toSet();
      final extra = result.sources.where((s) => seen.add(s.url)).toList();
      if (extra.isNotEmpty) {
        emit(state.copyWith(sources: [...state.sources, ...extra]));
      }
      if (result.done) return; // nothing more is coming
    }
  }
  /// Merges late-arriving streams for the CURRENT episode into the quality
  /// list, by position, deduplicated by URL. Never touches the playing
  /// stream. No-op when the arrivals belong to a departed episode (generation
  /// guard, same `pcGen` as the close path).
  ///
  /// Strictly additive like [pollForMoreSources]: [state.active] is never
  /// re-picked or reopened, so playback is uninterrupted; the emit only
  /// rebuilds the Sources/quality picker. Staleness is judged by EPISODE
  /// (not `pcGen`, which legitimately advances mid-poll on re-opens — same
  /// reason [pollForMoreSources] keys on the URL), compared via
  /// [pcEpisodeUrl] so a Sub/Dub rewrite still matches the open episode.
  void mergeArrivedStreams(EpisodeUrl episodeUrl, List<VideoSource> streams) {
    if (isClosed || episodes.isEmpty) return;
    if (state.currentIndex >= episodes.length) return;
    if (pcEpisodeUrl(currentEpisode) != episodeUrl) return;
    final merged = mergeArrivedSourceLists(state.sources, streams);
    if (sameUrlOrder(merged, state.sources)) return;
    emit(state.copyWith(sources: merged));
  }
  /// mpv HTTP tuning so remote MP4s (e.g. 4khdhub file hosts) seek/resume
  /// reliably: force-seekable treats them as seekable even when the host omits
  /// Accept-Ranges, and the reconnect options recover the connection that many
  /// hosts drop on a seek (which otherwise restarts playback at 0). HLS already
  /// seeks fine; this is what lets the MP4 mirrors behave like they do in
  /// ExoPlayer-based apps.
  Future<void> configureMpv() async {
    final p = player.platform;
    if (p is NativePlayer) {
      try {
        await p.setProperty('force-seekable', 'yes');
        await p.setProperty(
          'stream-lavf-o',
          'reconnect=1,reconnect_streamed=1,'
              'reconnect_on_network_error=1,reconnect_delay_max=5',
        );
        // HLS workarounds for anti-leech CDNs (AnimeSalt/AnimixStream, …):
        //  • extension_picky=0 + allowed_extensions=ALL — segments are disguised
        //    with non-media extensions (.js/.css/.woff); FFmpeg 7 otherwise
        //    rejects them by URL extension (segment bytes are still validated).
        //  • http_persistent=0 — these CDNs break FFmpeg's HLS keepalive
        //    ("keepalive request failed … Invalid argument"), which corrupts the
        //    sub-playlist/segment fetches ("parse_playlist error Invalid data").
        //    Forcing a fresh connection per request fixes playback.
        //  • analyzeduration=2000000 (2s) — cap FFmpeg's pre-play stream probe
        //    so the first frame appears sooner. 2s is ample to detect audio+
        //    video on normal streams; raise it if a source ever loses a track.
        await p.setProperty(
          'demuxer-lavf-o',
          'extension_picky=0,allowed_extensions=ALL,http_persistent=0,'
              'analyzeduration=2000000',
        );
        // ── Anti-buffering: prefetch a LARGE read-ahead. ──────────────────
        // mpv's default read-ahead is ~1s, so any CDN/network dip — made worse
        // by http_persistent=0's per-segment reconnects — stalls playback
        // instantly. Buffering ~30–60s ahead absorbs those dips. Playback still
        // starts as soon as there's enough to begin, then keeps filling ahead,
        // so this doesn't slow startup; ~128 MiB forward buffer is fine on phones.
        // Buffer size + length come from the user's preset (Settings → Cache);
        // the 'default' preset returns exactly these numbers (60s / 128MiB /
        // 48MiB), so untouched installs are unchanged. 'low' shrinks them for
        // low-RAM/TV, 'high' enlarges them.
        final bufPrefs = sl<PlaybackPrefs>();
        await p.setProperty('cache', 'yes');
        await p.setProperty('cache-secs', '${bufPrefs.bufferSecs}');
        await p.setProperty('demuxer-readahead-secs', '${bufPrefs.bufferSecs}');
        await p.setProperty('demuxer-max-bytes', bufPrefs.bufferMaxBytes);
        await p.setProperty(
          'demuxer-max-back-bytes',
          bufPrefs.bufferMaxBackBytes,
        );
        // ── A/V stays in sync after a mid-stream stall. ───────────────────────
        // Symptom this fixes: a movie/episode freezes mid-playback (host throttle
        // or a brief dip — not a visible "buffering"), and on recovery the audio
        // runs AHEAD of the picture. Cause: Android's DIRECT mediacodec decoder
        // freezes its last frame on the output surface during the hiccup while
        // the audio track keeps draining, so audio ends up seconds ahead and
        // mpv's default A/V sync (~0.1s/frame) can't claw it back. COPY mode
        // routes frames through mpv's own pipeline, timed against the audio
        // clock, so it drops/resyncs cleanly after a stall — the robustness
        // ExoPlayer/CloudStream get from decoder fallback + shared-clock
        // renderers. Still hardware-decoded; mpv falls back to software per-codec
        // if a device can't hw-decode it.
        // Decoder is user-selectable (Settings → Playback → Video decoder).
        // Default 'hw' → 'mediacodec-copy' (unchanged); 'sw' → software decode
        // for streams the hardware decoder chokes on.
        await p.setProperty('hwdec', sl<PlaybackPrefs>().hwdecValue);
        // Lighten the SOFTWARE (libavcodec) decode path so streams that fall
        // back to CPU — odd scraped codecs, malformed HLS, or the 'Software'
        // decoder setting — stutter less. Inert while hardware-decoding (the
        // usual case), so it only helps the streams that actually struggle:
        // multithread across cores, skip the loop filter on non-key frames
        // (big CPU saving, near-invisible), and allow fast decode shortcuts.
        await p.setProperty('vd-lavc-threads', '4');
        await p.setProperty('vd-lavc-skiploopfilter', 'nonkey');
        await p.setProperty('vd-lavc-fast', 'yes');
        // On a cache underrun, pause audio+video together and wait until a little
        // is rebuffered before resuming, so they restart in lock-step instead of
        // audio-ahead (mirrors ExoPlayer's buffer-for-playback-after-rebuffer).
        await p.setProperty('cache-pause', 'yes');
        await p.setProperty('cache-pause-wait', '2');
        // ── In-app volume + boost. The gain uses mpv's NATIVE `volume` property
        // (softvol) with volume-max raised to 200 — a real up-to-2× software
        // gain, exactly like Aniyomi. NOT an af filter: media_kit's Android
        // ffmpeg build lacks the `volume` libavfilter, so `af=lavfi=[volume=…]`
        // fails to init and KILLS all audio (the "no sound" bug). ────────────
        await p.setProperty('volume-max', '200');
        await p.setProperty(
          'volume',
          sl<PlaybackPrefs>().volumeBoost.toString(),
        );
        await p.setProperty('af', audioFilterChain());
        // Keep voices natural (not chipmunk) when playing above 1× speed.
        await p.setProperty('audio-pitch-correction', 'yes');
        // Real-time GLSL upscaling (Video enhancement). 'off' → clears shaders.
        await applyShader(p);
        // Named colour profile (brightness/contrast/…). 'natural' → neutral.
        await applyColorProfile(p);
        // Per-profile mpv quality preset (Hemat/Anime/Maks), if one is
        // stored for this profile. No preset = legacy, untouched above.
        await applyStoredMpvQualityPreset(p);
      } catch (e) {
        ErrorReporting.warning('player setup properties failed: $e', context: 'player');
      }
      // Make the bundled subtitle fonts available to mpv/libass (which can't
      // read Flutter's asset bundle). Fire-and-forget so it never delays the
      // first open; the font picker just works once it's done.
      unawaited(setupSubtitleFonts(p));
    }
  }
  /// Apply the saved Anime4K enhancement (upscaling shaders + render tuning) to
  /// mpv (best-effort). Off resets everything to mpv defaults.
  Future<void> applyShader(NativePlayer p) async {
    try {
      final prefs = sl<PlaybackPrefs>();
      final style = prefs.videoShaderStyle;
      final tier = prefs.videoShaderTier;
      await p.setProperty(
        'glsl-shaders',
        await ShaderPresets.mpvValue(tier, style),
      );
      await applyRenderQuality(p, on: style != 'off', high: tier == 'high');
    } catch (e) {
      ErrorReporting.warning('shader failed: $e', context: 'player');
    }
  }
  /// Render-quality mpv tuning that rides on the Anime4K tier. Enabling deband
  /// smooths colour banding in gradients; the High tier also uses spline36/
  /// mitchell scaling. Off restores mpv's default scaler choices.
  Future<void> applyRenderQuality(
    NativePlayer p, {
    required bool on,
    required bool high,
  }) async {
    await p.setProperty('deband', on ? 'yes' : 'no');
    if (on) {
      await p.setProperty('deband-iterations', '2');
      await p.setProperty('deband-threshold', '48');
    }
    for (final entry in mpvScalerOptions(
      enhancementEnabled: on,
      highQuality: high,
    ).entries) {
      await p.setProperty(entry.key, entry.value);
    }
  }
  /// Change the Anime4K style (off/a/b/c) live and persist it. Note: the
  /// gpu-next renderer is set at player creation, so enabling from 'off'
  /// mid-playback runs the shader on the current renderer until the next open —
  /// the shader itself applies immediately either way.
  Future<void> setShaderStyle(String style) async {
    await sl<PlaybackPrefs>().setVideoShaderStyle(style);
    final p = player.platform;
    if (p is NativePlayer) await applyShader(p);
    pcToast('Anime4K Enhancement: ${ShaderPresets.styleById(EntityId(style)).label}');
  }
  /// Change the Anime4K GPU tier (mid/high) live and re-apply the current style.
  Future<void> setShaderTier(String tier) async {
    await sl<PlaybackPrefs>().setVideoShaderTier(tier);
    final p = player.platform;
    if (p is NativePlayer) await applyShader(p);
  }
  /// Apply the saved colour-adjustment values to mpv's equalizer (best-effort).
  Future<void> applyColorProfile(NativePlayer p) async {
    try {
      final prefs = sl<PlaybackPrefs>();
      await p.setProperty('brightness', '${prefs.colorBrightness}');
      await p.setProperty('contrast', '${prefs.colorContrast}');
      await p.setProperty('saturation', '${prefs.colorSaturation}');
      await p.setProperty('gamma', '${prefs.colorGamma}');
      await p.setProperty('hue', '${prefs.colorHue}');
    } catch (e) {
      ErrorReporting.warning('colour profile failed: $e', context: 'player');
    }
  }
  /// Live preview of one colour value while a slider is dragged — sets the mpv
  /// property WITHOUT persisting (fast, no Hive write per frame).
  Future<void> previewColor(String mpvProp, int value) async {
    final p = player.platform;
    if (p is NativePlayer) {
      try {
        await p.setProperty(mpvProp, '$value');
      } catch (e) {
        ErrorReporting.warning('colour preview failed: $e', context: 'player');
      }
    }
  }
  /// Commit one colour value: persist the pref + apply it.
  Future<void> setColor(String mpvProp, int value) async {
    final prefs = sl<PlaybackPrefs>();
    switch (mpvProp) {
      case 'brightness':
        await prefs.setColorBrightness(value);
      case 'contrast':
        await prefs.setColorContrast(value);
      case 'saturation':
        await prefs.setColorSaturation(value);
      case 'gamma':
        await prefs.setColorGamma(value);
      case 'hue':
        await prefs.setColorHue(value);
    }
    await previewColor(mpvProp, value);
  }
  /// Apply a quick preset — sets all five values at once.
  Future<void> applyColorPreset(ColorProfile c) async {
    final prefs = sl<PlaybackPrefs>();
    await prefs.setColorBrightness(c.brightness);
    await prefs.setColorContrast(c.contrast);
    await prefs.setColorSaturation(c.saturation);
    await prefs.setColorGamma(c.gamma);
    await prefs.setColorHue(c.hue);
    final p = player.platform;
    if (p is NativePlayer) await applyColorProfile(p);
  }
  /// Reset all colour values to neutral (0).
  Future<void> resetColor() => applyColorPreset(ColorProfiles.byId(EntityId('natural')));
  // ── mpv quality preset (Hemat / Anime / Maks, per profile) ──────────────
  /// Owner+profile identity the preset is stored under, or null when the
  /// viewer identity is not loaded for the current account (fail-closed:
  /// no preset is read or written under a guessed identity).
  String? get mpvPresetIdentity {
    if (!sl.isRegistered<ViewerProfileStore>()) return null;
    final store = sl<ViewerProfileStore>();
    if (!store.isLoadedForCurrentUser) return null;
    return '${store.ownerKey}:${store.dataProfileId}';
  }

  bool get _mpvPresetIsKids =>
      sl.isRegistered<ViewerProfileStore>() &&
      sl<ViewerProfileStore>().activeProfile.isKids;

  /// The preset stored for the current profile, downgraded fail-closed
  /// (Kids never runs Anime/Maks; unknown identity is legacy).
  MpvQualityPreset? get currentMpvQualityPreset {
    final identity = mpvPresetIdentity;
    if (identity == null) return null;
    return effectiveMpvPreset(
      stored: mpvQualityPresetFromId(
        sl<PlaybackPrefs>().mpvQualityPresetIdFor(identity),
      ),
      identityLoaded: true,
      isKids: _mpvPresetIsKids,
    );
  }

  MpvQualityBundle _legacyBundle(PlaybackPrefs prefs) =>
      legacyMpvQualityBundle(
        shaderStyle: prefs.videoShaderStyle,
        shaderTier: prefs.videoShaderTier,
        bufferSize: prefs.videoBufferSize,
        bufferLength: prefs.videoBufferLength,
      );

  /// Applies the stored preset bundle over the legacy configure above:
  /// shader chain, render properties and buffer sizes for this profile
  /// only. The app-wide shader/buffer prefs are never rewritten, so other
  /// profiles keep their own behaviour. Best-effort like the rest of
  /// [configureMpv]; a failure leaves the legacy values already set.
  Future<void> applyStoredMpvQualityPreset(NativePlayer p) async {
    final preset = currentMpvQualityPreset;
    if (preset == null) return;
    final bundle = mpvQualityBundleFor(preset);
    await p.setProperty(
      'glsl-shaders',
      await ShaderPresets.mpvValue(bundle.shaderTier, bundle.shaderStyle),
    );
    for (final entry in bundle.renderProperties.entries) {
      await p.setProperty(entry.key, entry.value);
    }
    final secs = PlaybackPrefs.bufferSecsFor(bundle.bufferLength);
    await p.setProperty('cache-secs', '$secs');
    await p.setProperty('demuxer-readahead-secs', '$secs');
    await p.setProperty(
      'demuxer-max-bytes',
      PlaybackPrefs.bufferMaxBytesFor(bundle.bufferSize),
    );
    await p.setProperty(
      'demuxer-max-back-bytes',
      PlaybackPrefs.bufferMaxBackBytesFor(bundle.bufferSize),
    );
  }

  /// Live-apply [preset] (null clears back to legacy) as a transaction:
  /// gate (identity/incognito/Kids, fail-closed) → render properties →
  /// persist per profile → shader chain. Any failure rolls back to the
  /// exact previous snapshot. Returns the result for UI feedback.
  Future<MpvPresetApplyResult> setMpvQualityPreset(
    MpvQualityPreset? preset,
  ) async {
    final prefs = sl<PlaybackPrefs>();
    final identity = mpvPresetIdentity;
    final gate = evaluateMpvPresetGate(
      preset: preset,
      identityLoaded: identity != null,
      isKids: _mpvPresetIsKids,
      incognito: IncognitoMode.on,
    );
    final previousPreset = identity == null
        ? null
        : mpvQualityPresetFromId(prefs.mpvQualityPresetIdFor(identity));
    final previous = previousPreset == null
        ? _legacyBundle(prefs)
        : mpvQualityBundleFor(previousPreset);
    final target = preset == null
        ? _legacyBundle(prefs)
        : mpvQualityBundleFor(preset);
    final platform = player.platform;
    final result = await applyMpvQualityPreset(
      preset: preset,
      target: target,
      previousPreset: previousPreset,
      previous: previous,
      gate: gate,
      setProperty: (key, value) async {
        if (platform is NativePlayer) await platform.setProperty(key, value);
      },
      persist: ({required preset, required previous, required previousPreset}) =>
          prefs.storeMpvQualityPreset(
            identity: identity ?? '',
            presetId: preset?.id,
            previousSnapshot: {
              ...previous.toMap(),
              'presetId': previousPreset?.id ?? '',
            },
          ),
      refreshShaderChain: (bundle) async {
        if (platform is! NativePlayer) return;
        await platform.setProperty(
          'glsl-shaders',
          await ShaderPresets.mpvValue(bundle.shaderTier, bundle.shaderStyle),
        );
        final secs = PlaybackPrefs.bufferSecsFor(bundle.bufferLength);
        await platform.setProperty('cache-secs', '$secs');
        await platform.setProperty('demuxer-readahead-secs', '$secs');
        await platform.setProperty(
          'demuxer-max-bytes',
          PlaybackPrefs.bufferMaxBytesFor(bundle.bufferSize),
        );
        await platform.setProperty(
          'demuxer-max-back-bytes',
          PlaybackPrefs.bufferMaxBackBytesFor(bundle.bufferSize),
        );
      },
    );
    if (result.applied) {
      pcToast(
        preset == null
            ? 'mpv quality: default'
            : 'mpv quality: ${preset.id}',
      );
    } else if (result.rolledBack) {
      pcToast('Preset failed, rolled back');
    }
    return result;
  }

  /// Roll back to the snapshot stored before the last preset change.
  /// The snapshot carries its preset id explicitly; a legacy snapshot
  /// clears the preset. Rolling back swaps current/previous, so a second
  /// rollback returns to where you were.
  Future<MpvPresetApplyResult> rollbackMpvQualityPreset() async {
    final prefs = sl<PlaybackPrefs>();
    final identity = mpvPresetIdentity;
    final snapshot = identity == null
        ? null
        : MpvQualityBundle.fromMap(
            prefs.mpvQualityPresetPreviousFor(identity),
          );
    if (snapshot == null) {
      // Nothing stored to roll back to: clearing to legacy is the honest
      // fallback, still through the same gate + transaction.
      return setMpvQualityPreset(null);
    }
    final storedPrevious = prefs.mpvQualityPresetPreviousFor(identity!);
    final match = mpvQualityPresetFromId(storedPrevious?['presetId']);
    return setMpvQualityPreset(match);
  }

  /// Copy the app's bundled .ttf subtitle fonts to a real on-disk folder and
  /// point mpv/libass at it via `sub-fonts-dir`, so `sub-font` (the Subtitle
  /// style picker) can actually resolve them. Best-effort, never throws.
  Future<void> setupSubtitleFonts(NativePlayer p) async {
    try {
      final dir = await writableAppSubdir('sub_fonts');
      if (!PlayerCubit.subFontsExtracted) {
        // Only Inter (UI) + Noto Sans (libass fallback) ship in the APK; the
        // other subtitle fonts are download-on-demand (SubtitleFontService).
        const fontAssets = <String>[
          'assets/fonts/Inter.ttf',
          'assets/fonts/NotoSans-Regular.ttf',
        ];
        for (final a in fontAssets) {
          final out = File('${dir.path}/${a.split('/').last}');
          if (!out.existsSync()) {
            try {
              final data = await rootBundle.load(a);
              await out.writeAsBytes(data.buffer.asUint8List(), flush: true);
            } catch (e) {
              ErrorReporting.warning('subtitle font extract failed: $e', context: 'player');
            }
          }
        }
        // Register any already-downloaded fonts so the Flutter overlay can use
        // them right away, and pull the selected one if it isn't cached yet.
        unawaited(SubtitleFontService.instance.registerCached());
        final sel = sl<PlaybackPrefs>().subtitleFont;
        if (sel.isNotEmpty) unawaited(SubtitleFontService.instance.ensure(sel));
        PlayerCubit.subFontsExtracted = true;
      }
      // 'auto' → on Android (no fontconfig) libass uses the embedded provider,
      // which scans sub-fonts-dir; the family name in sub-font then matches.
      await p.setProperty('sub-fonts-dir', dir.path);
      await p.setProperty('sub-font-provider', 'auto');
    } catch (e) {
      ErrorReporting.warning('subtitle font dir failed: $e', context: 'player');
    }
  }
}
