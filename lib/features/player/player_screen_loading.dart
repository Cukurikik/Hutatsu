// God-file ronde 4: bagian dari PlayerScreenState yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../core/ui/copy_playback_link.dart';
import '../../core/di/injector.dart';
import '../../core/metadata/title_logo_service.dart';
import '../../core/playback/tv_playback_helpers.dart' show mediaItemForPlayback;
import '../../core/theme/theme_controller.dart';
import '../../core/models/video_source.dart';
import '../../core/stremio/stremio_manager.dart';
import '../../core/stremio/stremio_ref.dart';
import '../detail/stremio_episode_links_sheet.dart';
import '../../core/playback/source_selection.dart';
import 'playback_loading_title.dart';
import 'player_controller.dart';
import 'player_watch_page.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_screen.dart';
import 'player_screen_remote.dart';
import 'player_sheets_color.dart';

extension PlayerScreenStateLoading on PlayerScreenState {
  void openQualitySheet() {
    // Prefer adaptive HLS-master variants when present (Auto + variants);
    // otherwise fall back to the distinct per-source qualities (e.g. AllAnime
    // mp4/clock sources that each carry a resolution but no HLS master).
    final List<Widget> rows;
    if (psC.state.qualities.isNotEmpty) {
      rows = [
        SheetRow(
          label: context.l10n.auto,
          active: psC.state.activeQuality == null,
          onTap: () {
            Navigator.pop(context);
            psC.chooseQuality(null);
            bumpControls();
          },
        ),
        for (final v in psC.state.qualities)
          SheetRow(
            label: v.quality,
            active: psC.state.activeQuality?.url == v.url,
            onTap: () {
              Navigator.pop(context);
              psC.chooseQuality(v);
              bumpControls();
            },
          ),
      ];
    } else if (psC.mediaVideoTracks.length > 1) {
      // No HLS ladder, but mpv found renditions inside the stream itself —
      // this is how a DASH (.mpd) source gets a quality list, since it has no
      // #EXT-X-STREAM-INF lines for us to parse.
      rows = [
        for (final t in psC.mediaVideoTracks)
          SheetRow(
            label: '${t.h}p',
            active: psC.selectedVideoTrack?.id == t.id,
            onTap: () {
              Navigator.pop(context);
              psC.selectVideoTrack(t);
              bumpControls();
            },
          ),
      ];
    } else {
      // Neither an HLS ladder nor renditions inside the stream: this file has
      // exactly one video track, so there is no quality to switch. The other
      // resolved sources are separate files on separate servers — they belong
      // in the Sources sheet, not here.
      return;
    }
    if (rows.isEmpty) return;
    sheet<void>(SheetColumn(header: context.l10n.quality, children: rows));
  }
  Future<void> openStremioSourceSheet() async {
    final index = psC.state.currentIndex;
    final episode = psC.currentEpisode;
    final picked = await showStremioEpisodeLinksSheet(
      context,
      manager: sl<StremioManager>(),
      ref: StremioRef.parse(episode.url),
      title: episode.title,
    );
    if (picked == null ||
        !mounted ||
        psC.isClosed ||
        psC.state.currentIndex != index) {
      return;
    }
    await psC.selectSource(picked);
    await maybeRecast();
    bumpControls();
  }
  void openSourceSheet() {
    if (widget.sourceId == stremioSourceId && !widget.localOnly) {
      unawaited(openStremioSourceSheet());
      return;
    }
    final kinds = availableKinds(psC.state.sources);
    sheet<void>(
      SheetColumn(
        header: context.l10n.sources,
        children: [
          for (final k in kinds)
            for (final s in sortByQuality(sourcesForKind(psC.state.sources, k)))
              SheetRow(
                // Prefer the provider's own per-mirror name (e.g. a HubCloud
                // server) AND append its resolution (e.g. "… · 1080p"), matching
                // how CloudStream shows it; fall back to kind + quality/container
                // when the source has no name of its own.
                label: s.label?.isNotEmpty == true
                    ? sourceLabelWithQuality(s.label!, s.quality)
                    // Only prefix the audio kind when it's a real sub/dub — an
                    // `unknown` kind (e.g. Aniyomi sources) would otherwise read
                    // as a stray "UNKNOWN •".
                    : '${k != AudioKind.unknown ? '${k.name.toUpperCase()} • ' : ''}'
                          '${s.quality?.isNotEmpty == true ? s.quality : s.container.name}',
                active: s == psC.state.active,
                onLongPress: () => copyPlaybackLink(context, s.url),
                onTap: () async {
                  Navigator.pop(context);
                  await psC.selectSource(
                    s,
                  ); // remembers this source for the title
                  await maybeRecast();
                  bumpControls();
                },
              ),
        ],
      ),
    );
  }
  // ── Build ───────────────────────────────────────────────────────────────

  ImageUrl? get psLoadingLogo {
    if (!ThemeController.titleLogo) return null;
    final supplied = widget.loadingLogo;
    if (supplied != null && supplied.trim().isNotEmpty) return supplied;
    if (!sl.isRegistered<TitleLogoService>()) return null;
    final item = mediaItemForPlayback(
      sourceId: widget.sourceId,
      showTitle: widget.showTitle,
      showUrl: widget.showUrl,
      tmdbId: widget.tmdbId,
      tmdbIsTv: widget.tmdbIsTv,
    );
    return ImageUrl.fromNullable(item == null ? null : sl<TitleLogoService>().cachedLogoFor(item));
  }
  /// Bytes/s for the startup loader. `cache-speed` is 0 for HLS (ffmpeg does
  /// the fetching, not mpv's stream layer), so fall back to how fast the
  /// demuxer cache is growing between two polls.
  Future<String?> loadingSpeed() async {
    final direct = double.tryParse(await psC.mpvStat('cache-speed') ?? '') ?? 0;
    if (direct > 0) return '$direct';
    final fw = double.tryParse(
      await psC.mpvStat('demuxer-cache-state/fw-bytes') ?? '',
    );
    final now = DateTime.now();
    final prev = lastCacheBytes;
    final at = lastCacheAt;
    lastCacheBytes = fw;
    lastCacheAt = now;
    if (fw == null || prev == null || at == null || fw < prev) return null;
    final secs = now.difference(at).inMilliseconds / 1000;
    return secs <= 0 ? null : '${(fw - prev) / secs}';
  }
  Widget loadingBackdropBody(String label, {ImageUrl? thumb}) {
    final backdrop = (widget.loadingBackdrop ?? '').trim();
    final cover = (widget.cover ?? '').trim();
    final thumbnail = (thumb ?? '').trim();

    Widget artwork(WebUrl url, {required Widget fallback}) {
      if (url.isEmpty) return fallback;
      return CachedNetworkImage(
        imageUrl: url,
        httpHeaders: playbackArtworkHeaders(ImageUrl(url), ImageUrl(cover), widget.coverHeaders),
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        memCacheWidth: 1080,
        errorWidget: (_, _, _) => fallback,
      );
    }

    const background = ColoredBox(color: Colors.black);
    // Show backdrop first, then the episode frame, then the cover.
    final art = artwork(
      WebUrl(backdrop),
      fallback: artwork(
        WebUrl(thumbnail == backdrop ? '' : thumbnail),
        fallback: artwork(
          WebUrl(cover == backdrop || cover == thumbnail ? '' : cover),
          fallback: background,
        ),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        background,
        art,
        // Light at the top, heavy at the bottom, so the logo and status stay
        // legible while the artwork still reads.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, 0.35, 0.7, 1],
              colors: [
                Color(0x4D000000),
                Color(0x99000000),
                Color(0xCC000000),
                Color(0xE6000000),
              ],
            ),
          ),
        ),
        PlaybackLoadingTitle(
          title: widget.showTitle ?? '',
          logo: psLoadingLogo,
          status: label,
          speed: ready ? loadingSpeed : null,
        ),
      ],
    );
  }
  Widget watchPageLoadingShell() {
    final episodes = widget.episodes;
    final initialThumb = episodes.isEmpty
        ? null
        : episodes[widget.startIndex.clamp(0, episodes.length - 1)].thumbnail;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: SizedBox(
                  height: ((MediaQuery.sizeOf(context).width - 24) * 9 / 16)
                      .clamp(0.0, MediaQuery.sizeOf(context).height * 0.38),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      loadingBackdropBody(
                        'Finding streams…',
                        thumb: initialThumb,
                      ),
                      Positioned(
                        top: 6,
                        left: 6,
                        child: WatchPlayerButton(
                          icon: Icons.arrow_back_ios_new_rounded,
                          label: context.l10n.back,
                          size: 32,
                          iconSize: 18,
                          onTap: () => Navigator.of(context).maybePop(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              // Placeholder bar, never the title: the loader above carries the
              // logo / show name, and a second copy here was the stray title.
              child: const ShellBar(width: 220, height: 18),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: ShellBar(width: 140, height: 12),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: ShellBar(width: 110, height: 16),
            ),
            Expanded(
              child: ListView.builder(
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                itemCount: 5,
                itemBuilder: (_, _) => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      ShellBar(width: 116, height: 65, radius: 10),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ShellBar(width: double.infinity, height: 14),
                            SizedBox(height: 6),
                            ShellBar(width: 120, height: 12),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
