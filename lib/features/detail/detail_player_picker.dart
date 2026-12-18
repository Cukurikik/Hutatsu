// Player/source picking for the detail screen.
// Extracted from detail_screen.dart (god-file split round 2); behaviour unchanged.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/ui/app_toast.dart';
import '../../core/zmode/playback_resolver.dart';
import 'stremio_episode_links_sheet.dart';
import '../../core/analytics/detail_funnel.dart';
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/models/media_detail.dart';
import '../../core/models/media_item.dart';
import '../../core/models/video_source.dart';
import '../../core/models/provider_info.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/ui/episode_player_sheet.dart';
import '../../core/tracker/tracker.dart';
import '../../core/tracker/tracker_hub.dart';
import '../../core/stremio/stremio_manager.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/resume_store.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/reading/read_store.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/repository/source_actions.dart' as source_actions;
import '../../core/repository/source_repository.dart';
import '../../core/zmode/source_matcher.dart';
import '../../core/ui/source_switcher.dart';
import '../../core/zmode/zmode_ids.dart';
import '../player/player_screen.dart';
import 'cubit/detail_cubit.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';



/// Push a manual watched/read mark out to whichever trackers are connected.
///
/// Only whole episode numbers: tracker progress is an integer, so a "12.5"
/// recap or special would either round into a real episode or be rejected.
/// Same fan-out the player uses when you finish an episode normally. A
/// standalone function (not just a picker method) because the TV detail
/// state and the bulk-mark flow need the same write without the picker.
Future<void> scrobbleManualMark({
  required MediaItem item,
  required Episode ep,
  required MediaDetail detail,
}) async {
  final n = ep.number;
  if (n == null || n <= 0 || n != n.truncateToDouble()) return;
  // A manga/novel mark must go out as manga (plus the novel flag), with
  // the title attached. Omitting either made manual manga marks resolve
  // as anime with no title fallback, so AniList missed and MangaBaka
  // refused while Simkl logged a false ok.
  final reading =
      detail.type == ProviderType.manga || detail.type == ProviderType.novel;
  await sl<TrackerHub>().scrobble(
    malId: detail.malId ?? item.malId,
    title: detail.title,
    tmdbId: item.tmdbId,
    tmdbIsTv: item.tmdbIsTv,
    imdbId: item.imdbId,
    episode: n.toInt(),
    season: ep.season,
    seasonEpisode: seasonEpisodeOf(detail.episodes, ep),
    kind: reading ? MediaKind.manga : MediaKind.anime,
    novel: detail.type == ProviderType.novel,
    // Asked for by hand, so it goes out even with auto-tracking off.
    auto: false,
  );
}

/// Player and mirror picking for the detail screen, extracted from its
/// state as its own class (god-file split round 2). Behaviour, text and
/// mounted checks are unchanged; everything the state owned arrives as a
/// field, getter/setter or callback.
class DetailPlayerPickerActions {
  const DetailPlayerPickerActions({
    required this.contextOf,
    required this.mountedOf,
    required this.setState,
    required this.itemOf,
    required this.snack,
    required this.stremioSheetOpen,
    required this.setStremioSheetOpen,
    required this.openPlayer,
    required this.sweepForEpisode,
  });

  final BuildContext Function() contextOf;
  final bool Function() mountedOf;

  /// The owning state's mounted flag, read live at each check.
  bool get mounted => mountedOf();
  final void Function(void Function()) setState;
  final MediaItem Function() itemOf;
  final void Function(String) snack;
  final bool Function() stremioSheetOpen;
  final void Function(bool) setStremioSheetOpen;
  final Future<void> Function(List<Episode>, int, MediaDetail, String, {PlayerChoice? playerOverride, VideoSource? initialSource, DetailFunnelOrigin origin, DetailFunnelAttempt? funnelAttempt}) openPlayer;
  final Future<bool> Function(Episode) sweepForEpisode;

  // ── Cross-source player launch — PRESERVED EXACTLY ────────────────────────

  /// Feeds late mirrors into an open Play-mirror sheet. CloudStream keeps
  /// resolving after the first link; everything else reports done at once, so
  /// this ends on the first poll for them. Capped so it can never spin.
  Future<void> pollMoreMirrors(
    Episode ep,
    ValueNotifier<List<VideoSource>> live,
    ValueNotifier<bool> loadingMore,
    bool Function() closed,
  ) async {
    final repo = sl<CatalogueRepository>();
    final deadline = DateTime.now().add(const Duration(seconds: 25));
    try {
      while (!closed() && DateTime.now().isBefore(deadline)) {
        final r = await repo.polledSources(
          EpisodeUrl(ep.url),
          sourceId: itemOf().sourceId,
        );
        if (closed()) return;
        final seen = {for (final s in live.value) s.url};
        final fresh = r.sources.where((s) => !seen.contains(s.url)).toList();
        if (fresh.isNotEmpty) live.value = [...live.value, ...fresh];
        if (r.done) return;
        await Future<void>.delayed(const Duration(milliseconds: 900));
      }
    } finally {
      if (!closed()) loadingMore.value = false;
    }
  }

  /// Push a manual watched mark out to whichever trackers are connected.
  /// See [scrobbleManualMark].
  Future<void> scrobbleUpTo(Episode ep, MediaDetail detail) =>
      scrobbleManualMark(item: itemOf(), ep: ep, detail: detail);

  /// Open the source picker for this title from the empty episode list.
  ///
  /// A source that has gone quiet leaves a catalogue title with no episodes
  /// and a dimmed Play, and the only way out was knowing that the source name
  /// above is tappable. Same picker, same effect — [SourceMatcher.chooseSource]
  /// is what the source row itself calls.
  Future<void> switchSource() async {
    final c = ZmodeIds.parseShow(itemOf().url);
    if (c == null || !sl.isRegistered<SourceMatcher>()) return;
    final matcher = sl<SourceMatcher>();
    final cubit = contextOf().read<DetailCubit>();
    SourceSwitcher(
      currentId: EntityId(matcher.sourceForTitle(c) ?? ''),
      onChanged: (_) {},
      onInstallSources: () => Navigator.of(contextOf()).pushHutatsuSources<void>(HutatsuSourcesRouteArgs(openToRepos: true)),
    ).showPicker(
      contextOf(),
      onPick: (id) async {
        await matcher.chooseSource(c, SourceId(id));
        // dropCache: false — the source just switched TO was never in it.
        cubit.refresh(dropCache: false);
      },
    );
  }

  /// Long-press an episode or chapter → the actions menu.
  ///
  /// Streaming gets the player rows too (choosing where it plays, this once —
  /// Settings keeps owning the standing default, so trying VLC on one episode
  /// doesn't quietly rewire every later tap). Reading gets only the marking
  /// rows, because a chapter resolves to the reader.
  ///
  /// Dismissing does nothing — a long-press that started playback on its own
  /// would be a trap.
  Future<void> pickPlayerFor(
    List<Episode> episodes,
    int index,
    MediaDetail detail,
    String category,
  ) async {
    if (index < 0 || index >= episodes.length) return;
    final ep = episodes[index];
    final label = ep.title.trim().isNotEmpty
        ? ep.title.trim()
        : contextOf().l10n.episodeLabel(ep.number?.toInt() ?? index + 1);
    final prefs = sl<PlaybackPrefs>();

    final resume = sl<ResumeStore>();
    final hub = sl<TrackerHub>();
    final isReading =
        detail.type == ProviderType.novel || detail.type == ProviderType.manga;
    final read = sl<ReadStore>();
    // Chapters keep their read state in ReadStore, episodes in ResumeStore —
    // and the two are keyed DIFFERENTLY. Reading keys by item.id (what the
    // chapter list and the reader both use), video by item.url. Writing a
    // chapter under the video key stored it somewhere nothing reads, so the
    // row never dimmed.
    final readShowId = itemOf().id;
    // Same pairing as the chapter list: the real source, not `zm`.
    final readSource = detail.sourceId.isNotEmpty
        ? detail.sourceId
        : itemOf().sourceId;
    bool markedDone(Episode e) => isReading
        ? read.finished(readSource, ShowId(readShowId), ChapterId(e.id))
        : (resume.get(itemOf().sourceId, ShowId(itemOf().url), EpisodeId(e.id))?.finished ??
              false);
    final action = await showEpisodeActionSheet(
      contextOf(),
      reading: isReading,
      canOpenInBrowser:
          isReading &&
          source_actions.canOpenInBrowser(itemOf().sourceId, ChapterUrl(ep.url)),
      episodeLabel: label,
      // Only meaningful for streaming, and the reading sheet has no row to
      // put it on — so don't go asking which external player is configured
      // for something that opens the reader.
      currentPlayerLabel: isReading
          ? ''
          : (prefs.externalPlayerPackage.isEmpty
                ? contextOf().l10n.builtIn
                : (prefs.externalPlayerLabel.isEmpty
                      ? contextOf().l10n.external
                      : prefs.externalPlayerLabel)),
      isWatched: markedDone(ep),
      chapterBookmarked: detail.type == ProviderType.manga
          ? read.isBookmarked(readSource, ShowId(readShowId), ChapterId(ep.id))
          : null,
      tracksToServices: hub.anyConnected,
      // Metadata titles only, and only when there is something to survey: a
      // source-backed title already IS one source, and a row that opens an
      // empty dialog is worse than no row.
      canSurveySources:
          ZmodeIds.isZ(ep.url) &&
          sl<PlaybackResolver>().candidatesForEpisode(EpisodeUrl(ep.url)).isNotEmpty,
    );
    if (action == null || !mounted) return;

    switch (action) {
      case EpisodeAction.toggleBookmark:
        await read.setBookmarked(
          readSource,
          ShowId(readShowId),
          ChapterId(ep.id),
          bookmarked: !read.isBookmarked(readSource, ShowId(readShowId), ChapterId(ep.id)),
        );
        if (mounted) setState(() {});
      case EpisodeAction.pickPlayer:
        // Choosing "pick a player" is play intent: started here, so
        // backing out of the sheet settles cancelled exactly like
        // the in-player mirror/Stremio sheets do.
        final attempt = DetailFunnelAttempt(
          action: DetailFunnelAction.play,
          type: detail.type,
          surface: DetailFunnelSurface.phone,
          origin: DetailFunnelOrigin.episode,
        );
        final PlayerChoice? choice;
        try {
          choice = await showEpisodePlayerSheet(
            contextOf(),
            episodeLabel: label,
            defaultPackage: prefs.externalPlayerPackage,
          );
        } catch (_) {
          attempt.settle(DetailFunnelOutcome.failure);
          rethrow;
        }
        if (choice == null || !mounted) {
          attempt.settle(DetailFunnelOutcome.cancelled);
          return;
        }
        await openPlayer(
          episodes,
          index,
          detail,
          category,
          playerOverride: choice,
          origin: DetailFunnelOrigin.episode,
          funnelAttempt: attempt,
        );
      case EpisodeAction.reloadLinks:
        // Drop the prefetch too, or the next fast resolve consumes it before
        // it ever looks at the resolved cache and hands back the same dead
        // links — the reload would look like it did nothing.
        sl<SourceRepository>().invalidateSources(
          EpisodeUrl(ep.url),
          sourceId: itemOf().sourceId,
          includePrefetch: true,
        );
        // Deliberately no playback: you reload because the links died, and the
        // next thing you usually want is a different mirror. Auto-playing
        // takes that choice away and tends to fail again on the same source.
        // Re-primes in the background so the play you do make is still quick.
        // (SourceRepository.prefetch has no metadata-catalogue equivalent and
        // throws for the zm pseudo source, so skip it there.)
        if (itemOf().sourceId != ZmodeIds.sourceId) {
          sl<SourceRepository>().prefetch(
            EpisodeUrl(ep.url),
            sourceId: itemOf().sourceId,
          );
        }
        if (!mounted) return;
        showAppToast(contextOf(), contextOf().l10n.linksReloaded);

      case EpisodeAction.playMirror:
        // Same pairing as pickPlayer above: started on intent,
        // cancelled on sheet back-out, one outcome via the attempt.
        final attempt = DetailFunnelAttempt(
          action: DetailFunnelAction.play,
          type: detail.type,
          surface: DetailFunnelSurface.phone,
          origin: DetailFunnelOrigin.episode,
        );
        if (usesStremioLinks(itemOf().sourceId)) {
          // Always the sheet here, even when a link is remembered: this is
          // how you choose again.
          final VideoSource? stremioPick;
          try {
            stremioPick = await pickStremioSource(episodes, index, detail);
          } catch (_) {
            attempt.settle(DetailFunnelOutcome.failure);
            rethrow;
          }
          if (!mounted || stremioPick == null) {
            attempt.settle(DetailFunnelOutcome.cancelled);
            return;
          }
          await openPlayer(
            episodes,
            index,
            detail,
            category,
            initialSource: stremioPick,
            origin: DetailFunnelOrigin.episode,
            funnelAttempt: attempt,
          );
          return;
        }
        final VideoSource? picked;
        try {
          picked = await pickMirror(ep, label);
        } catch (_) {
          attempt.settle(DetailFunnelOutcome.failure);
          rethrow;
        }
        if (picked == null || !mounted) {
          attempt.settle(DetailFunnelOutcome.cancelled);
          return;
        }
        try {
          rememberPick(picked);
        } catch (_) {
          // A throw here orphaned the attempt: no outcome ever
          // followed the started recorded above.
          attempt.settle(DetailFunnelOutcome.failure);
          rethrow;
        }
        // The pick applies to this episode and nothing else — no label saved.
        // Remembering it meant re-finding the mirror by label on the next
        // open, and when that list came back without it the language fallback
        // quietly started a different server: pick vidplay, get vidstream.
        // Choosing again per episode is the honest trade.
        await openPlayer(
          episodes,
          index,
          detail,
          category,
          initialSource: picked,
          origin: DetailFunnelOrigin.episode,
          funnelAttempt: attempt,
        );

      case EpisodeAction.whereToWatch:
        // Same sheet the "not on <source>" row opens, reachable for ANY
        // episode: knowing which of your sources carries an episode is useful
        // long before one of them comes up short.
        if (!await sweepForEpisode(ep)) return;
        if (!mounted) return;
        await openPlayer(
          episodes,
          index,
          detail,
          category,
          origin: DetailFunnelOrigin.episode,
        );

      case EpisodeAction.openInBrowser:
        // Ask the source where this chapter lives; falls back to the plain
        // join when it can't say (see resolveChapterWebUrl).
        await source_actions.openUrlInSourceWebView(
          WebUrl(await source_actions.resolveChapterWebUrl(
                itemOf().sourceId,
                ChapterUrl(ep.url),
              ) ??
              ''),
          title: detail.title,
        );

      case EpisodeAction.toggleWatched:
        final nowWatched = !markedDone(ep);
        if (isReading) {
          // readSource, not item.sourceId: for a metadata title item.sourceId
          // is the `zm` pseudo-source while the chapter list and reader key by
          // the real source — writing under `zm` stored the mark where nothing
          // reads, so the row never dimmed until tracker progress arrived.
          await read.setRead(readSource, ShowId(readShowId), ChapterId(ep.id), read: nowWatched);
        } else {
          await resume.setWatched(
            itemOf().sourceId,
            ShowId(itemOf().url),
            EpisodeId(ep.id),
            watched: nowWatched,
          );
        }
        // Only forward when marking. Trackers store a high-water mark, not a
        // set, so there's no "unwatch episode 12" to send — dropping progress
        // back would be a guess at what the user wanted their list to say.
        if (!mounted) return;
        // Repaint FIRST from the already-saved mark. The tracker fan-out below
        // can stall on retries/backoff, and awaiting it here is what left the
        // row un-dimmed until the next rebuild.
        setState(() {});
        // Fire-and-forget: scrobbleUpTo touches no context/setState, and
        // TrackerHub._fan already swallows per-tracker errors.
        if (nowWatched) unawaited(scrobbleUpTo(ep, detail));
        showAppToast(
          contextOf(),
          isReading
              ? (nowWatched
                    ? contextOf().l10n.markedAsRead
                    : contextOf().l10n.markedUnread)
              : (nowWatched
                    ? contextOf().l10n.markedAsWatched
                    : contextOf().l10n.markedUnwatched),
        );

      case EpisodeAction.markAboveWatched:
        // Everything up to and including the one held: you came back
        // mid-season and want the backlog cleared, and excluding the episode
        // you pressed would mean marking it separately every time.
        for (var i = 0; i <= index; i++) {
          if (isReading) {
            // Same key pairing as toggleWatched above: the real source.
            await read.setRead(
              readSource,
              ShowId(readShowId),
              ChapterId(episodes[i].id),
              read: true,
            );
          } else {
            await resume.setWatched(
              itemOf().sourceId,
              ShowId(itemOf().url),
              EpisodeId(episodes[i].id),
              watched: true,
            );
          }
        }
        // One tracker write for the highest episode, not one per episode —
        // progress is a high-water mark, so the rest are implied and firing
        // twelve updates would just rate-limit the account.
        if (!mounted) return;
        // Same repaint-first reasoning as toggleWatched above: the mark is
        // saved, so paint it now and let the tracker write finish behind.
        setState(() {});
        unawaited(scrobbleUpTo(ep, detail));
        showAppToast(
          contextOf(),
          isReading
              ? contextOf().l10n.markedChaptersAsRead(index + 1)
              : contextOf().l10n.markedEpisodesAsWatched(index + 1),
        );
    }
  }

  /// Pick a link, then check that the episode and addon are still valid.
  Future<VideoSource?> pickStremioSource(
    List<Episode> episodes,
    int index,
    MediaDetail detail,
  ) async {
    if (stremioSheetOpen() ||
        index < 0 ||
        index >= episodes.length ||
        !StremioRef.isRef(episodes[index].url)) {
      return null;
    }
    final ref = StremioRef.parse(episodes[index].url);
    final manager = sl<StremioManager>();
    final revision = manager.byId(EntityId(ref.installationId))?.revision;
    if (!manager.canOpen(ref)) {
      snack('This addon is no longer installed');
      return null;
    }
    setStremioSheetOpen(true);
    try {
      final title = episodes[index].title.isEmpty
          ? detail.title
          : '${detail.title} · ${episodes[index].title}';
      final picked = await showStremioEpisodeLinksSheet(
        contextOf(),
        manager: manager,
        ref: ref,
        title: title,
        bannerUrl: detail.banner ?? detail.cover,
        bannerHeaders: detail.coverHeaders,
      );
      if (!mounted || picked == null) return null;
      if (!manager.canOpen(ref, revision: revision)) {
        snack('Addon changed — pick the link again');
        return null;
      }
      if (index >= episodes.length ||
          StremioRef.parse(episodes[index].url) != ref) {
        snack('Episode changed — pick the link again');
        return null;
      }
      return picked;
    } catch (_) {
      if (mounted) snack('Could not open Stremio links');
      return null;
    } finally {
      setStremioSheetOpen(false);
    }
  }

  /// With "choose link before playing" on, a pick is also this title's
  /// remembered server, so the next play (and auto-next) re-picks it without
  /// asking. Same store the player's Sources sheet writes. Stremio does this
  /// itself in the player.
  void rememberPick(VideoSource picked) {
    final label = picked.label?.trim();
    if (!sl<PlaybackPrefs>().chooseLinkFirst ||
        label == null ||
        label.isEmpty ||
        IncognitoMode.on) {
      return;
    }
    unawaited(
      sl<TitlePrefsStore>()
          .setSourceLabel(itemOf().sourceId, ShowUrl(itemOf().url), label)
          .catchError((_) {}),
    );
  }

  /// Resolves [ep]'s links and lets the viewer pick one. Null when there are
  /// none, or the sheet was dismissed. Shared by Play mirror and the
  /// "choose link before playing" setting.
  Future<VideoSource?> pickMirror(Episode ep, String label) async {
    // The sheet opens at once and fills in: a fast resolve first (cached or
    // prefetched links are instant), then the rest as they land (see
    // pollMoreMirrors). Retry restarts the same load without closing it.
    final live = ValueNotifier<List<VideoSource>>(const []);
    final loadingMore = ValueNotifier<bool>(true);
    var closed = false;
    var run = 0;
    Future<void> load() async {
      final mine = ++run;
      bool stale() => closed || mine != run;
      live.value = const [];
      loadingMore.value = true;
      try {
        // Through the router, like every other playback path on this screen
        // (a zm:// url only resolves there).
        final first = await sl<CatalogueRepository>().sources(
          EpisodeUrl(ep.url),
          sourceId: itemOf().sourceId,
          fast: true,
        );
        if (stale()) return;
        live.value = first;
      } catch (_) {
        // A dead source just leaves the list empty; the sheet says so.
      }
      if (stale()) return;
      await pollMoreMirrors(ep, live, loadingMore, stale);
    }

    unawaited(load());
    final picked = await showMirrorSheet(
      contextOf(),
      episodeLabel: label,
      live: live,
      loadingMore: loadingMore,
      lastUsedLabel: sl<TitlePrefsStore>().sourceLabel(
        itemOf().sourceId,
        ShowUrl(itemOf().url),
      ),
      onRetry: () => unawaited(load()),
    );
    closed = true;
    live.dispose();
    loadingMore.dispose();
    return mounted ? picked : null;
  }

  /// Whether this play will be sent to the connected TV by [PlayerScreen]'s
  /// 'Play on TV' form, so the phone's link sheets (Stremio links, "choose
  /// link before playing", the external player's pick) must not open: the TV
  /// picks its own link. Evaluates [PlayerScreen.sendsToTv] with the same
  /// inputs the pushed [PlayerScreen] gets, so the two always agree (no TV
  /// connected, or a long-press player or mirror choice, keeps the phone);
  /// downloads return earlier. Otherwise the sheets behave exactly as before.
  bool sendsToTv({PlayerChoice? playerOverride, VideoSource? initialSource}) =>
      PlayerScreen.sendsToTv(
        sourceId: itemOf().sourceId,
        initialSource: initialSource,
        playerOverride: playerOverride?.package,
      );

}
