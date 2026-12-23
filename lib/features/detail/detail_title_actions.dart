// Title actions for the detail screen: list/tracking/share/source/subscribe.
// Extracted from detail_screen.dart (god-file split round 2); behaviour unchanged.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'detail_metadata_provenance.dart';
import 'detail_share_sheet.dart';
import 'open_related.dart';
import '../../core/analytics/detail_funnel.dart';
import '../../core/models/episode.dart';
import '../../core/di/injector.dart';
import '../../core/notify/cs_notify.dart';
import '../../core/notify/notification_service.dart';
import '../../core/notify/subscription_store.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/mode/content_mode.dart';
import '../../core/models/media_detail.dart';
import '../../core/models/media_item.dart';
import '../../core/models/media_extras.dart';
import '../../core/models/provider_info.dart';
import '../../core/models/watch_status.dart';
import '../../core/playback/list_status_store.dart';
import '../../core/playback/my_list.dart';
import '../home/list_status_sheet.dart';
import '../../core/ui/tracker_list_sheet.dart';
import '../../core/tracker/tracker.dart';
import '../../core/tracker/tracker_binding_store.dart';
import '../../core/tracker/tracker_hub.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/repository/source_actions.dart' as source_actions;
import '../../core/repository/source_repository.dart';
import '../../core/zmode/match_store.dart';
import '../../core/zmode/zmode_ids.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';



/// The detail screen's title actions, extracted from its state as their own
/// class (god-file split round 2). Behaviour, text and mounted checks are
/// unchanged; everything the state owned arrives as a field, getter/setter
/// or callback, so reads and writes still hit the live state exactly where
/// the original code did.
class DetailTitleActions {
  const DetailTitleActions({
    required this.contextOf,
    required this.mountedOf,
    required this.setState,
    required this.itemOf,
    required this.myList,
    required this.listStatus,
    required this.status,
    required this.setStatus,
    required this.setInMyList,
    required this.trackerProgress,
    required this.setTrackerProgress,
    required this.setTracked,
    required this.setNextAiringEpisode,
    required this.setNextAiringAt,
    required this.trackerFetchStarted,
    required this.setTrackerFetchStarted,
    required this.subscribed,
    required this.snack,
  });

  final BuildContext Function() contextOf;
  final bool Function() mountedOf;

  /// The owning state's mounted flag, read live at each check.
  bool get mounted => mountedOf();
  final void Function(void Function()) setState;
  final MediaItem Function() itemOf;
  final MyListStore myList;
  final ListStatusStore listStatus;
  final WatchStatus? Function() status;
  final void Function(WatchStatus?) setStatus;
  final void Function(bool) setInMyList;
  final int? Function() trackerProgress;
  final void Function(int?) setTrackerProgress;
  final void Function(bool) setTracked;
  final void Function(int?) setNextAiringEpisode;
  final void Function(DateTime?) setNextAiringAt;
  final bool Function() trackerFetchStarted;
  final void Function(bool) setTrackerFetchStarted;
  final bool Function() subscribed;
  final void Function(String) snack;

  // ── The 5-icon action row wiring ──────────────────────────────────────────

  /// Open the "Add to List" status sheet (Plan / Watching / Completed / Paused
  /// / Dropped / Remove). Works locally for any title; for anime with a MAL id
  /// and AniList connected, the choice is also pushed to AniList.
  Future<void> openListSheet(MediaDetail detail) async {
    void funnel(DetailFunnelOutcome outcome) => DetailFunnel.recordDetail(
      action: DetailFunnelAction.favorite,
      outcome: outcome,
      type: detail.type,
      surface: DetailFunnelSurface.phone,
      origin: DetailFunnelOrigin.hero,
    );
    funnel(DetailFunnelOutcome.started);
    var changed = false;
    try {
      await showListStatusSheet(
        contextOf(),
        item: itemWithDetailYear(itemOf(), detail),
        malId: detail.malId ?? itemOf().malId,
        tmdbId: detail.tmdbId ?? itemOf().tmdbId,
        tmdbIsTv: detail.tmdbIsTv,
        imdbId: detail.imdbId ?? itemOf().imdbId,
        onChanged: () {
          changed = true;
          if (!mounted) return;
          setState(() {
            setStatus(listStatus.statusOf(itemOf()));
            setInMyList(status() != null || myList.contains(itemOf()));
          });
        },
      );
    } catch (_) {
      funnel(DetailFunnelOutcome.failure);
      rethrow;
    }
    funnel(
      changed ? DetailFunnelOutcome.success : DetailFunnelOutcome.cancelled,
    );
  }


  /// Fetch the connected tracker's episode progress once, so episodes already
  /// watched on AniList/MAL/Simkl grey out even if never played in-app.
  /// Best-effort and additive — a null result changes nothing on screen.
  void maybeFetchTrackerProgress(MediaDetail detail) {
    if (trackerFetchStarted()) return;
    setTrackerFetchStarted(true);
    // Detail refresh backfill: an entry saved before years were
    // recorded learns its year here, fill-if-unknown only. Runs
    // regardless of tracker connection; no-op when not saved.
    unawaited(() async {
      try {
        await myList.fillReleaseYearIfUnknown(
          itemOf(),
          detailReleaseYearFor(itemOf(), detail),
          automatic: true,
        );
      } catch (_) {
        // Best-effort backfill; the page never pays for it.
      }
    }());
    final hub = sl<TrackerHub>();
    if (!hub.anyConnected) return;
    final isAnime = detail.type == ProviderType.anime;
    final reading =
        detail.type == ProviderType.manga || detail.type == ProviderType.novel;
    final pins = sl<TrackerBindingStore>().get(
      TrackerBindingStore.keyOf(itemOf().sourceId, ShowUrl(itemOf().url)),
    );
    hub
        .fetchEntry(
          malId: detail.malId ?? itemOf().malId,
          title: (isAnime || reading) ? detail.title : null,
          tmdbId: detail.tmdbId ?? itemOf().tmdbId,
          tmdbIsTv: detail.tmdbIsTv,
          imdbId: detail.imdbId ?? itemOf().imdbId,
          pinnedIds: pins.isEmpty
              ? null
              : pins.map((k, v) => MapEntry(k, EntityId(v))),
          kind: reading ? MediaKind.manga : MediaKind.anime,
          novel: detail.type == ProviderType.novel,
        )
        .then((e) {
          if (!mounted) return;
          // Same response the progress comes from — the airing fields were already
          // being fetched and thrown away, so showing them costs no extra request.
          // Both null for a finished show, a movie, or a title we couldn't match.
          final ep = e?.nextAiringEpisode;
          final at = e?.nextAiringAt;
          final p = e?.progress;
          final onList = e?.onList ?? false;
          if (p == null || p <= 0) {
            setState(() {
              setTracked(onList);
              if (ep != null && at != null) {
                setNextAiringEpisode(ep);
                setNextAiringAt(at);
              }
            });
            return;
          }
          setState(() {
            setTracked(onList);
            setTrackerProgress(p);
            setNextAiringEpisode(ep);
            setNextAiringAt(at);
          });
        });
  }

  /// Whether the Tracking button should show for [detail]. Only when a tracker
  /// is connected AND it can actually track this title: anime/manga/novel →
  /// always (AniList/MAL resolve by malId or title regardless); movies &
  /// live-action TV → only Simkl, and only with a tmdb/imdb id to key on.
  /// Keeps the button out of the way for everyone else.
  bool trackingAvailable(MediaDetail detail) {
    final hub = sl<TrackerHub>();
    if (!hub.anyConnected) return false;
    if (detail.type == ProviderType.anime ||
        detail.type == ProviderType.manga ||
        detail.type == ProviderType.novel) {
      return true;
    }
    final simklOn = hub.connected.any((t) => t.displayName == 'Simkl');
    final hasId =
        (detail.tmdbId ?? itemOf().tmdbId) != null ||
        ((detail.imdbId ?? itemOf().imdbId)?.isNotEmpty ?? false);
    return simklOn && hasId;
  }

  /// Open the tracker list — one row per connected tracker, showing what each
  /// one matched, with "Sync all at once" for the original write-to-everything
  /// editor. Anime resolves by MAL id or title; movies/TV via Simkl's
  /// tmdb/imdb id; manga/novel by malId or title (AniList/MAL manga lists).
  /// Returns the applied progress so grey-out can update immediately.
  Future<void> openTrackingSheet(MediaDetail detail) async {
    final reading =
        detail.type == ProviderType.manga || detail.type == ProviderType.novel;
    final applied = await showTrackerListSheet(
      contextOf(),
      title: detail.title,
      isAnime: detail.type == ProviderType.anime,
      reading: reading,
      malId: detail.malId ?? itemOf().malId,
      tmdbId: detail.tmdbId ?? itemOf().tmdbId,
      tmdbIsTv: detail.tmdbIsTv,
      imdbId: detail.imdbId ?? itemOf().imdbId,
      bindingKey: TrackerBindingStore.keyOf(
        itemOf().sourceId,
        ShowUrl(itemOf().url),
      ),
    );
    if (applied != null && mounted && applied > (trackerProgress() ?? 0)) {
      setState(() => setTrackerProgress(applied));
    }
    // The sheet can add tracking or remove it, so the icon has to be re-read
    // rather than inferred from [applied] (a removal applies nothing).
    if (!mounted) return;
    setTrackerFetchStarted(false);
    maybeFetchTrackerProgress(detail);
  }

  /// Open a related title.
  ///
  /// Used to search the CURRENT source for it, always. That works for a
  /// sequel, and never for a manga's anime adaptation: the manga source it
  /// asked has no anime in it, so the tap answered "not on this source" for
  /// exactly the links people most want to follow. [openRelatedTitle] picks
  /// the source or the metadata page by what the relation actually is.
  Future<void> openRelation(MediaRelation r) => openRelatedTitle(
    contextOf(),
    title: r.title,
    romaji: r.romaji,
    cover: r.cover,
    isReading: r.isReading,
    malId: r.malId,
    anilistId: r.anilistId,
    tmdbId: r.tmdbId,
    tmdbIsTv: r.tmdbIsTv,
    sourceId: itemOf().sourceId,
    fromReadingPage:
        itemOf().type == ProviderType.manga ||
        itemOf().type == ProviderType.novel,
  );

  /// Share sheet with QR + link for this title, pinned to the
  /// continue episode when there is one (the viewer can turn
  /// the pin off in the sheet). The adult marker comes from
  /// the same evidence Detail renders, so a proven-adult
  /// title's link carries `ad=1` and gates on the recipient.
  /// [sourceName] is unused: the link carries the item.
  void share(
    MediaDetail detail,
    String sourceName, {
    int? season,
    Episode? episode,
  }) {
    final item = itemOf();
    showDetailShareSheet(
      contextOf(),
      item: item,
      adult: detailTitleAdult(item, detail),
      season: season,
      episode: episode,
      snack: snack,
    );
  }

  /// Globe — open the source's web page in the system browser. Falls back to
  /// a snackbar when no usable URL can be derived.
  Future<void> openSourceSite() async {
    final url = sourceWebUrl();
    if (url == null) {
      snack(contextOf().l10n.noWebPageForThisSource);
      return;
    }
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) snack(contextOf().l10n.couldNotOpenSourceSite);
  }

  /// Best-effort web URL for the title. Absolute item URLs (CloudStream/JS)
  /// pass through; Aniyomi items store a relative path, so join it onto the
  /// source's base site (mirroring the native `baseUrl + anime.url`).
  SourceWebUrl? sourceWebUrl() {
    final u = itemOf().url.trim();
    if (u.isEmpty) return null;
    if (u.startsWith('http://') || u.startsWith('https://')) return SourceWebUrl(u);
    // Z Mode: the item is a metadata title (`zm://anime/mal:123`) and its
    // sourceId is the pseudo id `zm`, so the join below found no base URL and
    // the globe only ever said "no web page for this source". The title does
    // live on a real source — the one Auto Resolve matched — so open that.
    final c = ZmodeIds.parseShow(WebUrl(u));
    if (c != null) return matchedSourceWebUrl(c);
    final base = sl<SourceRepository>().baseUrlFor(itemOf().sourceId).trim();
    if (base.isEmpty) return null;
    if (base.endsWith('/') && u.startsWith('/')) return SourceWebUrl(base + u.substring(1));
    return SourceWebUrl(base + u);
  }

  /// The matched source's own page for a Z Mode title, or null when nothing
  /// has matched it yet — in which case the existing snackbar is the honest
  /// answer, because there genuinely is no page to open.
  ///
  /// The join is [source_actions.joinChapterUrl] rather than a second copy of
  /// the one above: it is already tested, and it refuses a `showUrl` carrying
  /// javascript:/file:/intent:, which matters because that value comes from a
  /// third-party extension.
  SourceWebUrl? matchedSourceWebUrl(ZCanonical c) {
    if (!sl.isRegistered<MatchStore>()) return null;
    final m = sl<MatchStore>().bestFor(c);
    if (m == null) return null;
    return SourceWebUrl.fromNullable(source_actions.joinChapterUrl(
      sl<SourceRepository>().baseUrlFor(m.sourceId),
      ChapterUrl(m.showUrl),
    ));
  }



  /// Toggle new-episode (or new-chapter) alerts for this show. On subscribe we
  /// seed the baseline to the current count so only FUTURE ones alert.
  /// The source's real name, or null when all we have is its id.
  String? knownSourceName(SourceId sourceId) {
    final name = sl<CatalogueRepository>().displayName(sourceId);
    return name.isEmpty || name == sourceId ? null : name;
  }

  /// Owner/profile/incognito a subscribe belongs to (siklus43,
  /// review41 needle #2). SubscriptionStore rows are not
  /// identity-keyed, so contains alone cannot tell our row
  /// from a new account's re-subscribe of the same source|url
  /// during the prompt, nor see an incognito flip with no wipe.
  String _identityContext() {
    final incognito = IncognitoMode.on;
    if (!sl.isRegistered<ViewerProfileStore>()) {
      return 'unloaded/incognito=$incognito';
    }
    final profiles = sl<ViewerProfileStore>();
    // Registered is not loaded (siklus44, jarum review43):
    // before the load lands ownerKey falls back to the
    // current owner while activeId is still the previous
    // context's profile, so that key can equal a later
    // loaded one. Fail closed until loaded for this user.
    if (!profiles.isLoadedForCurrentUser) {
      return 'unloaded/incognito=$incognito';
    }
    return '${profiles.ownerKey}/${profiles.activeId}'
        '/incognito=$incognito';
  }

  Future<void> toggleSubscribe(MediaDetail detail) async {
    final store = sl<SubscriptionStore>();
    final item = itemOf();
    final reading =
        detail.type == ProviderType.manga || detail.type == ProviderType.novel;
    // Read before the first await: nothing below needs a fresh BuildContext,
    // and grabbing it up front avoids holding context across the async gaps.
    // Re-read after awaits below: the locale may have changed meanwhile.
    var l10n = contextOf().l10n;
    if (subscribed()) {
      await store.remove(item.sourceId, item.url);
      // Re-read after the await: the locale may have changed meanwhile.
      if (mounted) {
        l10n = contextOf().l10n;
      }
      // A re-subscribe during the await (new account, same
      // source|url) leaves the row present and the toggle
      // subscribed; claiming off then would contradict the
      // visible state (siklus44, jarum review43).
      if (!store.contains(item.sourceId, item.url)) {
        snack(l10n.notificationsOffFor(item.title));
      }
    } else {
      final identityKey = _identityContext();
      // Unloaded==unloaded must not pass (siklus45, jarum
      // review44): the unloaded key is identical at capture
      // and recheck, so a subscribe started before the
      // identity loaded would claim for an unknown context.
      // Reject the action itself -- no row, no JIT prompt
      // for a subscription that cannot be attributed. The
      // identity always lands (guest 'local' included), so
      // the user simply taps again once loaded.
      if (identityKey.startsWith('unloaded/')) {
        // Never silent (siklus46, jarum review45 #1): a tap
        // that does nothing looks broken. Say the profile is
        // still loading; the user taps again once it lands.
        snack(l10n.backupProfileStillLoading);
        return;
      }
      await store.add(
        Subscription(
          sourceId: item.sourceId,
          url: item.url,
          title: item.title.isNotEmpty ? item.title : detail.title,
          cover: item.cover,
          coverHeaders: item.coverHeaders,
          lastCount: detail.episodes.length,
          // Kept so a restored show can name the source it needs.
          sourceName: knownSourceName(item.sourceId),
          mode: detail.type == ProviderType.novel
              ? ContentMode.novel
              : detail.type == ProviderType.manga
              ? ContentMode.manga
              : ContentMode.anime,
        ),
      );
      await NotificationService.instance.init();
      // Just-in-time: subscribing is the moment alerts need
      // the OS permission, so ask now (init/boot never do).
      // Denied still subscribes; the snack below says so.
      final alertsAllowed =
          await NotificationService.instance.requestAlertPermission();
      // The prompt is a long await. SubscriptionStore is not
      // identity-keyed (key source|url, device box), unlike the
      // owner+profile release store: an account flip during the
      // prompt wipes the row (adoptUser/forgetUser), so recheck
      // it still exists before claiming a subscription.
      // Identity recheck beside the row recheck: if the
      // context flipped under the prompt, do not claim the
      // subscription for the new context. The row is NOT
      // rolled back here (unlike the identity-keyed release
      // store): it may be the new account's own re-subscribe,
      // and deleting it would undo their explicit action.
      final rowExists = store.contains(item.sourceId, item.url);
      final contextSame = _identityContext() == identityKey;
      // Re-read after the await: the locale may have changed meanwhile.
      if (mounted) {
        l10n = contextOf().l10n;
      }
      // Off only when the row is really gone (wipe during
      // the prompt). Flip + row still present (siklus44,
      // jarum review43): the toggle shows subscribed, so an
      // off snack would contradict it, and claiming the
      // subscription for the new context is exactly what
      // the identity recheck forbids -- claim neither; the
      // toggle state the user sees is the honest signal.
      if (!rowExists) {
        snack(l10n.notificationsOffFor(item.title));
      } else if (contextSame) {
        snack(
          alertsAllowed
              ? reading
                    ? l10n.youllBeNotifiedOfNewChaptersFor(item.title)
                    : l10n.youllBeNotifiedOfNewEpisodesFor(item.title)
              : l10n.allowNotificationsForAlerts,
        );
      }
    }
    // Mirror CS subs to native so the background worker picks up the change.
    await CsNotify.sync(store.all());
    if (mounted) setState(() {});
  }
}
