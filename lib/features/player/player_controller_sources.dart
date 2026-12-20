// God-file ronde 4: bagian dari PlayerCubit yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'package:flutter/services.dart' show PlatformException;
import 'package:media_kit/media_kit.dart' hide PlayerState;
import '../../core/di/injector.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/hls.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/torrent/torrent_prefs.dart';
import '../../core/torrent/torrent_service.dart';
import '../../core/torrent/torrent_privacy.dart';
import '../../core/playback/source_selection.dart';
import '../../core/ui/data_saver_prefs.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/zmode/playback_resolver.dart';
import '../watch_together/model/room_state.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_controller.dart';

extension PlayerCubitSources on PlayerCubit {
  /// Z-mode Play that paints the first hit instead of awaiting the sweep.
  ///
  /// The FIRST event opens playback through [openResolved], exactly as the
  /// one-shot resolve does; later events merge into the Sources sheet via
  /// [mergeArrivedStreams] without touching the playing stream. The
  /// pre-existing poll path still runs after open, untouched.
  Future<void> openProgressive(EpisodeUrl epUrl, int gen) async {
    await cancelProgressive();
    final it = StreamIterator(
      sl<PlaybackResolver>().resolveProgressive(
        epUrl,
        category: pcActiveCategory,
      ),
    );
    progressive = it;
    try {
      var first = true;
      while (await it.moveNext()) {
        if (gen != pcGen || isClosed) return;
        final event = it.current;
        if (episodes.isEmpty ||
            state.currentIndex >= episodes.length ||
            pcEpisodeUrl(currentEpisode) != epUrl) {
          return;
        }
        if (first) {
          first = false;
          if (!await openResolved(
            event.streams,
            gen,
            waitForQualityPreference: true,
          )) {
            return;
          }
          if (gen != pcGen || isClosed) return;
        } else {
          mergeArrivedStreams(epUrl, event.streams);
        }
        if (event.done) return;
      }
    } finally {
      if (identical(progressive, it)) progressive = null;
      await it.cancel();
    }
  }
  /// Opens playback on an already-resolved list — the tail of [openEpisode]
  /// shared by the one-shot resolve and the progressive first event, so both
  /// open identically. Returns false when nothing was pickable (error shown).
  Future<bool> openResolved(
    List<VideoSource> resolved,
    int gen, {
    bool waitForQualityPreference = false,
  }) async {
    final poll = pcPollSources;
    if (waitForQualityPreference && poll != null) {
      final preferredKind = availableCategories.length > 1
          ? (pcActiveCategory == 'dub' ? AudioKind.dub : AudioKind.sub)
          : AudioKind.unknown;
      resolved = await waitForPreferredQuality(
        initial: resolved,
        preferredQuality: pcPreferredQuality(),
        preferredKind: preferredKind,
        poll: () => poll(EpisodeUrl(pcEpisodeUrl(currentEpisode))),
        isStillCurrent: () => gen == pcGen && !isClosed,
      );
      if (gen != pcGen || isClosed) return false;
    }
    final blocked = engineFallback?.blockedUrls(
      EpisodeUrl(currentEpisode.url),
      pcActiveCategory,
    );
    if (blocked != null && blocked.isNotEmpty) {
      resolved = resolved
          .where((source) => !blocked.contains(source.url))
          .toList();
    }
    emit(state.copyWith(sources: resolved, loadingSources: false));
    buildQualityMenu(
      gen,
    ); // populate Auto/1080p/720p from the HLS master, if any
    // A mirror picked on the episode list wins outright, and is consumed
    // here so it only applies to the episode it was chosen for. Matched by
    // url against this resolve, falling back to the picked source itself
    // when the re-resolve hasn't produced it yet — the whole point is that
    // the two lists don't always agree.
    final chosen = initialSource;
    initialSource = null;
    final fromPick = chosen == null
        ? null
        : sourceId == stremioSourceId
        ? chosen
        : resolved.firstWhere((s) => s.url == chosen.url, orElse: () => chosen);
    // Otherwise the source remembered for this title (e.g. Hindi), else the
    // adaptive default.
    // Let the audio cut narrow the default ONLY when the title actually
    // offers a choice between cuts. Aniyomi labels each video's cut but
    // exposes no toggle — the counts that drive it are CloudStream-only — so
    // narrowing to "sub" here quietly hid every dub server behind a switch
    // that does not exist. AudioKind.unknown matches nothing in a labelled
    // list, so pickDefault falls through to the whole pool: the best stream
    // of every server, which is what a source with no cut choice always did.
    final narrowTo = availableCategories.length > 1
        ? (pcActiveCategory == 'dub' ? AudioKind.dub : AudioKind.sub)
        : AudioKind.unknown;
    final pick =
        fromPick ??
        preferredSource(resolved) ??
        pickDefault(
          resolved,
          prefer: narrowTo,
          preferQuality: pcPreferredQuality(),
        );
    if (pick == null) {
      emit(
        state.copyWith(error: () => 'No playable sources for this episode.'),
      );
      return false;
    }
    await open(pick, gen: gen);
    applyDefaultQuality();
    // Playback is running — collect the mirrors that resolved after the fast
    // return, so the Sources sheet ends up complete. Started here rather than
    // alongside the open above so it can't compete with the stream starting.
    if (!openedLocalFile) {
      unawaited(pollForMoreSources(EpisodeUrl(pcEpisodeUrl(currentEpisode))));
    }
    if (roomRole == RoomRole.host) {
      onLocalPlayback?.call('episode', Duration.zero);
    }
    return true;
  }
  /// Applies the user's [PlaybackPrefs.defaultQuality] over the adaptive default
  /// that [open] just started. Defensive: a no-op when nothing matches (never
  /// throws), so 'auto' or an unavailable target keeps the current default.
  ///
  /// 'highest' selects the top HLS variant if any exist, else the top per-source
  /// quality. '1080p'/'720p'/'480p' select the matching HLS variant or source
  /// quality by label, falling back to the current default when absent.
  void applyDefaultQuality() {
    // Per-title remembered quality wins over the global default.
    final pref = pcPreferredQuality();
    if (pref == 'auto') return;

    // HLS variants only. Those are renditions of the stream that's already
    // playing, so applying one keeps the same file, server and audio. A
    // provider that ships one stream per quality is handled where the source
    // is CHOSEN instead ([pickDefault]'s preferQuality) — swapping streams
    // mid-playback would land on a different file entirely.
    final variants = state.qualities; // already sorted high→low
    if (variants.isEmpty) return;

    if (pref == 'highest') {
      selectQuality(variants.first);
      return;
    }

    for (final v in variants) {
      if (v.quality == pref) {
        selectQuality(v);
        return;
      }
    }

    // The preferred resolution isn't offered → nearest available (e.g. 1080p
    // wanted but only 4K/720p → closest, higher on a tie).
    final wanted = resolutionPx(pref);
    if (wanted == null) return;
    final nearVar = PlayerCubit.nearestByRes(variants, (v) => v.quality, wanted);
    if (nearVar != null) selectQuality(nearVar);
  }
  /// The resolution preference for the current title: its remembered pick if it
  /// has one, else the global default.
  String pcPreferredQuality() {
    final url = showUrl;
    final saved = (url != null && url.isNotEmpty
            ? sl<TitlePrefsStore>().quality(sourceId, url)
            : null) ??
        sl<PlaybackPrefs>().defaultQuality;
    // T8 Data Saver caps the AUTOMATIC pick only; a quality chosen by
    // hand in the player (selectQuality) is never capped.
    return DataSaverPrefs.effectiveQuality(saved);
  }
  /// Switch to a specific source (sub/dub or quality change), preserving position.
  Future<void> switchSource(VideoSource s) => open(s, seekTo: lastPos);
  /// User explicitly picked a source from the Sources sheet — remember it for
  /// this title (by label) so the same one is preferred next time, then switch.
  Future<void> selectSource(VideoSource s) async {
    final url = showUrl;
    final label = s.label?.trim();
    if (url != null && url.isNotEmpty && label != null && label.isNotEmpty) {
      await sl<TitlePrefsStore>().setSourceLabel(sourceId, url, label);
    }
    await switchSource(s);
  }
  /// The resolved source matching the title's remembered pick: exact label
  /// first, else same language token. Null when nothing was remembered/matched.
  VideoSource? preferredSource(List<VideoSource> sources) {
    final url = showUrl;
    if (url == null) return null;
    if (sourceId == stremioSourceId) {
      return sl<TitlePrefsStore>().preferredStremioLink(
        EpisodeUrl(currentEpisode.url),
        sources,
        showUrl: url,
      );
    }
    final saved = sl<TitlePrefsStore>().sourceLabel(sourceId, url);
    if (saved == null) return null;
    for (final s in sources) {
      if ((s.label ?? '').trim() == saved) return s; // exact
    }
    final lang = PlayerCubit.langOf(saved);
    if (lang != null) {
      for (final s in sources) {
        if (PlayerCubit.langOf(s.label ?? '') == lang) return s; // same language
      }
    }
    return null;
  }
  /// Builds the quality menu from the first HLS master among `state.sources`
  /// (independent of which source plays by default). Fire-and-forget; the menu
  /// appears once the master is fetched + parsed. Resets prior quality state.
  void buildQualityMenu(int gen) {
    unawaited(probeQualityMenu(gen));
  }
  Future<void> buildQualityMenuForTest() => probeQualityMenu(pcGen);
  VideoSource? get hlsMasterForTest => hlsMaster;
  Future<void> probeQualityMenu(int gen) async {
    emit(state.copyWith(qualities: const [], activeQuality: () => null));
    hlsMaster = null;

    // `container` is only as good as the plugin that set it: MovieBox and
    // friends serve a real HLS master but never set the m3u8 flag, so trusting
    // the tag alone meant giving up before even looking and the Quality button
    // hid itself. CloudStream doesn't notice because ExoPlayer sniffs the
    // stream rather than reading the plugin's paperwork.
    //
    // So try three rungs, cheapest first, and stop at the first that yields a
    // ladder: the tag, then the url, then an actual look at the bytes.
    bool playable(VideoSource s) =>
        s.container != SourceContainer.torrent &&
        (s.drmKid == null || s.drmKid!.isEmpty);

    final active = state.active;
    final seenUrls = <String>{};
    final candidates = <({VideoSource source, bool sniff})>[];

    void addCandidate(VideoSource s, {required bool sniff}) {
      if (!playable(s)) return;
      if (seenUrls.add(s.url)) {
        candidates.add((source: s, sniff: sniff));
      }
    }

    // Prefer the actively playing HLS source first so the quality menu tracks
    // its ladder, then fall through remaining HLS mirrors if an earlier link
    // turns out to be a single-variant media playlist.
    if (active != null && active.container == SourceContainer.hls) {
      addCandidate(active, sniff: false);
    }
    for (final s in state.sources) {
      if (s.container == SourceContainer.hls) {
        addCandidate(s, sniff: false);
      }
    }
    if (active != null && looksLikeHlsUrl(active.url)) {
      addCandidate(active, sniff: false);
    }
    for (final s in state.sources) {
      if (looksLikeHlsUrl(s.url)) {
        addCandidate(s, sniff: false);
      }
    }
    // Last resort: whatever is actually playing. Sniffed, so a non-playlist
    // costs one ranged request and is dropped.
    if (candidates.isEmpty) {
      final guess = (active != null && playable(active))
          ? active
          : state.sources.where(playable).firstOrNull;
      if (guess != null) addCandidate(guess, sniff: true);
    }
    if (candidates.isEmpty) return;

    for (final entry in candidates) {
      if (gen != pcGen || isClosed) return;
      final candidate = entry.source;
      // Once per candidate. Kept because this line (plus the status below)
      // is what identified a DASH stream being fed to an HLS-only parser —
      // reading the code twice had produced two wrong answers.
      ErrorReporting.debug(
        '[quality] candidate=${candidate.label ?? candidate.url} '
        'container=${candidate.container.name} sniff=${entry.sniff}',
      );
      final vs = await fetchHlsVariants(
        MediaUrl(candidate.url),
        candidate.headers,
        pcDio,
        sniff: entry.sniff,
      );
      ErrorReporting.debug(
        '[quality] variants=${vs.length} '
        '${vs.map((v) => v.quality).join(",")}',
      );
      if (gen != pcGen || isClosed) return;
      if (vs.length > 1) {
        hlsMaster = candidate;
        emit(state.copyWith(qualities: vs));
        // Variants arrive async (after the initial open), so re-apply the
        // default-quality pref now that the HLS ladder is known.
        applyDefaultQuality();
        return;
      }
    }
    // No candidate exposed a multi-variant ladder — keep hlsMaster cleared so
    // selectQuality never reopens a single-variant media playlist.
    if (gen == pcGen && !isClosed) hlsMaster = null;
  }
  /// Switch the HLS resolution. [v] == null → Auto (highest); otherwise the
  /// chosen variant. Keeps the MASTER playlist open and pins the rung via mpv's
  /// `hls-bitrate` rather than opening the bare variant URL — some masters
  /// (e.g. AnimeSalt) carry audio in separate renditions, so a bare video
  /// variant would play silently. Resumes at the live position.
  Future<void> selectQuality(HlsVariant? v) async {
    final master = hlsMaster;
    if (master == null) return;
    // Target the variant by bitrate; 'max' for Auto (or when BANDWIDTH is
    // missing, since we can't pin precisely without it).
    final target = (v == null || v.bandwidth <= 0) ? 'max' : '${v.bandwidth}';
    final p = player.platform;
    if (p is NativePlayer) {
      try {
        await p.setProperty('hls-bitrate', target);
      } catch (e) {
        ErrorReporting.warning('hls bitrate failed: $e', context: 'player');
      }
    }
    await open(
      VideoSource(
        url: master.url, // always the master — preserves the audio renditions
        quality: v?.quality ?? 'auto',
        container: SourceContainer.hls,
        headers: master.headers,
        kind: master.kind,
        audioLang: master.audioLang,
        subtitles: master.subtitles,
      ),
      seekTo: lastPos,
    );
    emit(state.copyWith(activeQuality: () => v));
  }
  /// Persist a manual quality pick — per-title (this movie/series) AND globally
  /// (so new titles start at the same preference). Best-effort.
  void rememberQuality(String label) {
    final url = showUrl;
    if (url != null && url.isNotEmpty) {
      sl<TitlePrefsStore>().setQuality(sourceId, url, label);
    }
    sl<PlaybackPrefs>().setDefaultQuality(label);
  }
  /// User explicitly chose an HLS variant in the Quality sheet (null = Auto):
  /// remember it, then apply. (Programmatic [selectQuality] does NOT persist, so
  /// applying a 'highest'/fallback pick can't overwrite the user's stored label.)
  Future<void> chooseQuality(HlsVariant? v) async {
    rememberQuality(v?.quality ?? 'auto');
    await selectQuality(v);
  }
  /// Streams a torrent [s] into a local http url, driving [PlayerState.torrentPhase]
  /// as a buffering overlay. Returns a playable local-url source, or null if it
  /// couldn't (a clean error is emitted, no throw). Stops any previous torrent.
  Future<VideoSource?> resolveTorrent(VideoSource s, int g) async {
    await stopTorrent();
    if (g != pcGen || isClosed) return null;
    emit(
      state.copyWith(torrentPhase: () => 'Finding peers…', error: () => null),
    );
    final subscription = sl<TorrentService>().events().listen((p) {
      if (g != pcGen) return;
      final txt = switch (p.state) {
        TorrentState.finding => 'Finding peers…',
        TorrentState.buffering =>
          'Buffering ${(p.bufferPct * 100).clamp(0, 100).toStringAsFixed(0)}%'
              '${p.peers > 0 ? ' · ${p.peers} peers' : ''}',
        TorrentState.ready => 'Starting…',
        TorrentState.error => 'Finding peers…',
      };
      emit(state.copyWith(torrentPhase: () => txt));
    });
    torrentSub = subscription;
    try {
      final t = await sl<TorrentService>().startStream(
        ResourceUri(s.url),
        allowMobileData: DataSaverPrefs.effectiveAllowMobileData(
          sl<TorrentPrefs>().allowMobileData,
        ),
        fileIndex: s.torrentFileIndex,
        episode: s.torrentEpisode,
      );
      await subscription.cancel();
      if (identical(torrentSub, subscription)) torrentSub = null;
      if (g != pcGen || isClosed) {
        // Superseded while the torrent was opening: stop the
        // stream we just started so it cannot keep seeding
        // with nobody watching (ronde 58 lifecycle audit).
        await sl<TorrentService>().stop(t.id);
        return null;
      }
      activeTorrentId = TorrentId(t.id);
      emit(state.copyWith(torrentPhase: () => null));
      // A local progressive stream — treat as a plain file (mp4 tuning, no
      // headers); keep the original quality/label/subs.
      return VideoSource(
        url: t.localUrl,
        quality: s.quality,
        label: s.label,
        container: SourceContainer.mp4,
        kind: s.kind,
        audioLang: s.audioLang,
        subtitles: s.subtitles,
      );
    } catch (e) {
      await subscription.cancel();
      if (identical(torrentSub, subscription)) torrentSub = null;
      if (g != pcGen || isClosed) return null;
      final msg = e is TorrentPrivacyConsentRequired
          ? 'Peer-to-peer is off for this profile. Review the privacy '
                'warning in Settings › Torrents to allow torrent playback.'
          : (e is PlatformException && e.code == 'wifi_only')
          ? 'Torrents are set to Wi-Fi only. Turn on mobile data for torrents '
                'in Settings › Torrents.'
          : "Couldn't stream this torrent — no peers or it timed out. "
                'Try another source.';
      emit(
        state.copyWith(
          torrentPhase: () => null,
          loadingSources: false,
          error: () => msg,
        ),
      );
      return null;
    }
  }
  /// Stops the active torrent (if any) and cleans up its listener.
  Future<void> stopTorrent() async {
    final id = activeTorrentId;
    final subscription = torrentSub;
    activeTorrentId = null;
    torrentSub = null;
    final stopping = id != null || subscription != null
        ? sl<TorrentService>().stop(EntityId(id ?? ''))
        : Future<void>.value();
    try {
      await Future.wait<void>([
        stopping,
        if (subscription != null) subscription.cancel(),
      ]);
    } catch (e) {
      ErrorReporting.warning('stop/cancel wait failed: $e', context: 'player');
    }
  }
}
