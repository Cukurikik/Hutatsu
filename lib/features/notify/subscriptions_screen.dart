import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../core/ui/app_dialog.dart';
import '../../core/ui/settings_widgets.dart';

import '../../core/announce/announcement.dart';
import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/models/media_item.dart';
import '../../core/models/provider_info.dart';
import '../../core/network/public_https_url.dart';
import '../../core/notify/cs_notify.dart';
import '../../core/notify/inbox_context.dart';
import '../../core/notify/inbox_gate.dart';
import '../../core/notify/inbox_log.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/notify/notification_router.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/notify/subscription_checker.dart';
import '../../core/notify/subscription_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/states.dart';
import '../announce/announcement_sheet.dart';
import 'subscriptions_screen_tv.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// The notification inbox (UX4): episode alerts, download
/// outcomes, extension updates and developer announcements in one
/// list, then the "new episode" subscriptions. Opening it does
/// NOT clear the badge — rows are marked read per item or all at
/// once, and only rows the live gate (Kids / incognito / profile /
/// identity) lets this viewer see are shown, counted or touched.
class SubscriptionsScreen extends StatefulWidget {
  const SubscriptionsScreen({
    super.key,
    this.checkOverride,
    this.checkTimeout = const Duration(seconds: 60),
    this.actionTimeout = const Duration(seconds: 30),
    this.writeOverride,
    this.openShowOverride,
    this.checkJsOverride,
    this.checkCsOverride,
  });

  /// Test seam for the check-now sweep.
  final Future<void> Function()? checkOverride;

  /// Deadline for one manual check-now sweep: many subscriptions
  /// times the per-subscription cap must not leave the user staring
  /// at "Checking..." with no end and no result.
  final Duration checkTimeout;

  /// Deadline for inbox writes (mark read, unsubscribe, delete/undo,
  /// clear all). A hung store/native sync must not hide rows forever,
  /// swallow the tap action, or claim a delete that never landed
  /// (RB4 isi ulang 28). Seam so tests prove the timeout path.
  final Duration actionTimeout;

  /// Test seam: replaces each guarded write so hang/throw paths are
  /// provable. Null runs the real write. Production passes none.
  final Future<void> Function(Future<void> Function() write)? writeOverride;

  /// Test seam: replaces the episode-alert show open so the
  /// busy-across-open guard is provable. Null runs the real open.
  /// Production passes none (RB4 siklus 33, jarum review32 #2).
  final Future<void> Function(String payload)? openShowOverride;

  /// Test seams: replace each check-now sweep (JS sources, then
  /// CS native worker) so the busy guard, honest-error path and
  /// second-sweep-after-first-throws are provable. Null runs the
  /// real sweep. Production passes none (RB4 siklus 35/36).
  final Future<void> Function()? checkJsOverride;
  final Future<void> Function()? checkCsOverride;

  @override
  State<SubscriptionsScreen> createState() => _SubscriptionsScreenState();
}

class _SubscriptionsScreenState extends State<SubscriptionsScreen> {
  SubscriptionStore get _store => sl<SubscriptionStore>();
  AnnouncementStore get _announcements => sl<AnnouncementStore>();

  /// Ids hidden from the list right now. A swiped Dismissible has to leave the
  /// tree on the very next frame, but the store write below is async, so the row
  /// is hidden here first.
  final Set<String> _hidden = {};

  /// True while a guarded inbox write is in flight: repeat taps on
  /// mark-all/clear/delete/unsubscribe are ignored instead of racing
  /// the same store write twice.
  bool _writeBusy = false;

  /// Completed by [_releaseWriteBusy] to wake a queued Undo
  /// (RB4 siklus 38, jarum review37): the wait used to poll
  /// every 50 ms with no upper bound, so a long detail-route
  /// hold kept a timer firing for as long as the user stayed
  /// there. One signal per busy period bounds the wakeups to
  /// one; the wait itself stays unbounded on purpose —
  /// dropping the undo after a deadline would revive the
  /// silent-loss bug, and proceeding while busy would race
  /// the holder's store write.
  Completer<void>? _writeBusyReleased;

  /// Token of the current busy claim (siklus45, jarum
  /// review44): a finally releases only its OWN claim, so a
  /// stale release can never free another holder's busy.
  /// Tokens are monotonic (++counter; 0 is never issued and
  /// int64 wrap is unreachable in a screen lifetime), and
  /// the ACTIVE claim is nullable, cleared on release
  /// (siklus46, jarum review45): a double release by the
  /// same holder before the next claim no longer matches
  /// anything, so it cannot complete a fresh waiter signal
  /// early or free a later holder.
  int _writeBusyClaim = 0;
  int? _activeWriteBusyClaim;

  /// Claims the busy flag and returns this holder's token.
  /// Callers claim synchronously right after their busy
  /// check (no await between check and claim), so two
  /// holders can never both pass; a setup throw before the
  /// claim touches nothing.
  int _claimWriteBusy() {
    // Never overwrite another holder's active claim
    // (siklus47, jarum review46 #3): every caller
    // busy-checks synchronously today, but overwriting
    // would make the first holder's release a no-op and
    // could wedge busy -- a queued Undo asleep -- forever.
    // A claim while active is a programming error; throw
    // and touch nothing instead of corrupting the holder.
    if (_activeWriteBusyClaim != null) {
      throw StateError('write-busy already claimed');
    }
    _writeBusy = true;
    return _activeWriteBusyClaim = ++_writeBusyClaim;
  }

  /// The ONLY way [_writeBusy] goes false, so a queued Undo
  /// can never sleep through a release. Every holder
  /// releases in a finally (siklus44, jarum review38):
  /// _guardedWrite never throws, but the refresh/setState/
  /// messenger work between claim and release can, and one
  /// throw there wedged busy forever. The signal is nulled
  /// before it completes, so no waiter can await a stale
  /// completed signal; the next waiter creates a fresh one.
  /// A token that is not the active claim is a no-op
  /// (siklus45): it must not free the current holder.
  void _releaseWriteBusy(int claim) {
    if (claim != _activeWriteBusyClaim) return;
    _activeWriteBusyClaim = null;
    _writeBusy = false;
    final released = _writeBusyReleased;
    _writeBusyReleased = null;
    released?.complete();
  }

  /// True while a subscription detail (or sources) route is open:
  /// repeat taps are ignored instead of pushing it twice.
  bool _detailBusy = false;

  /// True while a check-now sweep is in flight: repeat taps are
  /// ignored instead of running the JS + native sweeps twice
  /// concurrently (RB4 siklus 35).

  void _showWriteError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(context.l10n.somethingWentWrong)),
      );
  }

  /// Runs [write] under the deadline; false + honest snackbar on
  /// hang/throw, never an unhandled error or a false success claim.
  ///
  /// Deadline boundary (RB4 siklus 34, jarum review33 #4 pattern):
  /// Future.timeout does NOT cancel the store write underneath, so
  /// a write that lands after the deadline still changes the store
  /// after the UI already said "failed" and restored the row. On
  /// timeout, reconcile when the stale write finally settles:
  /// refresh so the list matches the store instead of showing a
  /// ghost row. A late error is swallowed — the honest error was
  /// already shown at the deadline; a second one would double it.
  Future<bool> _guardedWrite(Future<void> Function() write) async {
    final Future<void> raw;
    try {
      raw = widget.writeOverride?.call(write) ?? write();
    } catch (_) {
      // A synchronous throw is still just a failed write.
      _showWriteError();
      return false;
    }
    try {
      await raw.timeout(widget.actionTimeout);
      return true;
    } on TimeoutException {
      unawaited(raw.then((_) => _refresh(), onError: (_) {}));
      _showWriteError();
      return false;
    } catch (_) {
      _showWriteError();
      return false;
    }
  }

  InboxContext get _ctx => inboxContextOf(
    sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null,
  );

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    // A profile switch, identity landing or incognito flip while
    // the inbox is open must re-gate the list immediately.
    IncognitoMode.notifier.addListener(_refresh);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().contextRevision.addListener(_refresh);
      sl<ViewerProfileStore>().identityRevision.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    IncognitoMode.notifier.removeListener(_refresh);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().contextRevision.removeListener(_refresh);
      sl<ViewerProfileStore>().identityRevision.removeListener(_refresh);
    }
    super.dispose();
  }

  /// Marks one visible row read, then runs its action.
  Future<void> _markRead(Announcement a) async {
    if (!inboxVisible(a, _ctx)) return;
    // A hung/throwing mark-seen must not swallow the tap action that
    // follows: deadline + honest snackbar, then the caller proceeds.
    await _guardedWrite(() => _announcements.markSeen(a.id, profileId: _ctx.profileId));
    _refresh();
  }

  Future<void> _markAllRead(List<Announcement> visible) async {
    final ids = [
      for (final a in visible)
        if (!a.seenFor(_ctx.profileId)) a.id,
    ];
    if (ids.isEmpty || _writeBusy) return;
    final claim = _claimWriteBusy();
    try {
      _refresh();
      await _guardedWrite(() => _announcements.markSeenIds(ids, profileId: _ctx.profileId));
    } finally {
      _releaseWriteBusy(claim);
    }
    _refresh();
  }

  /// Opens one announcement's destination, mirroring the TV twin
  /// (RB4 siklus 33, jarum review32 #2): busy is held across the
  /// open so a double tap cannot mark-read + push twice, and a
  /// throw from the open surfaces honestly. No deadline on the
  /// open itself: openShowFromNotification fetches nothing, its
  /// future completes when the detail route is popped, so timing
  /// it out would report a false error mid-viewing.
  Future<void> _openAnnouncement(Announcement a) async {
    if (!inboxVisible(a, _ctx) || _writeBusy) return;
    final claim = _claimWriteBusy();
    try {
      await _markRead(a);
      if (!mounted) return;
      if (a.isEpisodeAlert) {
        await (widget.openShowOverride?.call('${a.sourceId}|${a.showUrl}') ??
            openShowFromNotification('${a.sourceId}|${a.showUrl}'));
      } else if (a.type == 'download') {
        await Navigator.of(context).pushDownloads<void>();
      } else if (a.type == 'extension') {
        await Navigator.of(context).pushProvidersHub<void>();
      } else {
        await showAnnouncementSheet(context, a);
      }
    } catch (_) {
      _showWriteError();
    } finally {
      _releaseWriteBusy(claim);
      _refresh();
    }
  }

  Future<void> _openDetail(Subscription s) async {
    if (_detailBusy) return;
    _detailBusy = true;
    try {
      await Navigator.of(context).pushDetail<void>(DetailRouteArgs(item: MediaItem(
            id: EntityId(s.url),
            title: s.title,
            url: s.url,
            type: ProviderType.anime,
            sourceId: s.sourceId,
            cover: s.cover,
            coverHeaders: s.coverHeaders,
          )));
    } catch (_) {
      _showWriteError();
    } finally {
      _detailBusy = false;
      // Reflect an unsubscribe done from the detail.
      if (mounted) setState(() {});
    }
  }

  Future<void> _remove(Subscription s) async {
    if (_writeBusy) return;
    final claim = _claimWriteBusy();
    try {
      _refresh();
      await _guardedWrite(() async {
        await _store.remove(s.sourceId, s.url);
        await CsNotify.sync(_store.all()); // drop it from the native worker too
      });
    } finally {
      _releaseWriteBusy(claim);
    }
    _refresh();
  }

  /// Deletes one notification for good, with Undo. It stays deleted: the feed
  /// and push code ask the store before adding anything back.
  Future<void> _deleteAnnouncement(Announcement a) async {
    if (_writeBusy) return;
    final messenger = ScaffoldMessenger.of(context);
    // Re-read after awaits below: the locale may have changed meanwhile.
    var l10n = context.l10n;
    // Claim after the synchronous setup: no await between
    // the busy check and the claim, so nothing slips in,
    // and a throw in setup cannot wedge busy (siklus44)
    // or release another holder's claim (siklus45).
    final claim = _claimWriteBusy();
    Map? removed;
    final bool ok;
    try {
      setState(() => _hidden.add(a.id));
      ok = await _guardedWrite(() async {
        removed = await _announcements.remove(a.id);
      });
    } finally {
      _releaseWriteBusy(claim);
    }
    if (!ok) {
      // Not deleted: the row comes back instead of vanishing on a
      // false claim, and no Undo is offered for a write that failed.
      if (mounted) setState(() => _hidden.remove(a.id));
      return;
    }
    // Re-read after the await: the locale may have changed meanwhile.
    if (mounted) {
      l10n = context.l10n;
    }
    if (mounted) setState(() => _hidden.remove(a.id));
    // Popped while the delete was in flight (siklus 37, jarum
    // review36): the captured messenger may have no descendant
    // Scaffold left, and showSnackBar then asserts instead of
    // offering Undo. The delete already landed; skip the offer
    // rather than crash on a dead route.
    if (!mounted) return;
    var undoStarted = false;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.notificationDeleted),
          action: removed == null
              ? null
              : SnackBarAction(
                  label: l10n.undo,
                  onPressed: () {
                    // A double tap on Undo must not put the row
                    // back twice (RB4 siklus 35); a tap while
                    // another write is busy queues instead of
                    // vanishing with the SnackBar (siklus 36).
                    if (undoStarted) return;
                    undoStarted = true;
                    unawaited(_undoRemoved([removed!]));
                  },
                ),
        ),
      );
  }

  Future<void> _clearAnnouncements() async {
    final ok = await AppDialog.confirm(
      context,
      title: context.l10n.clearAllNotificationsQuestion,
      message: context.l10n.clearAllNotificationsMessage,
      confirmLabel: context.l10n.clearAll,
      destructive: true,
    );
    if (ok != true || !mounted || _writeBusy) return;
    final messenger = ScaffoldMessenger.of(context);
    // Re-read after awaits below: the locale may have changed meanwhile.
    var l10n = context.l10n;
    // Only rows this viewer may see are cleared: another
    // profile's inbox is not this viewer's to delete.
    final visible = inboxVisibleItems(_announcements.all(), _ctx);
    // Claim after synchronous setup, as in
    // _deleteAnnouncement (siklus44).
    final claim = _claimWriteBusy();
    final removed = <Map>[];
    var failures = 0;
    try {
      setState(() => _hidden.addAll(visible.map((a) => a.id)));
      for (final a in visible) {
        Map? raw;
        final done = await _guardedWrite(() async {
          raw = await _announcements.remove(a.id);
        });
        if (!done) {
          failures++;
        } else if (raw != null) {
          removed.add(raw!);
        }
      }
    } finally {
      _releaseWriteBusy(claim);
    }
    // Re-read after the await: the locale may have changed meanwhile.
    if (mounted) {
      l10n = context.l10n;
    }
    if (mounted) setState(_hidden.clear);
    // Same pop-during-write guard as _deleteAnnouncement
    // (siklus 37): no descendant Scaffold, no showSnackBar.
    if (!mounted) return;
    var undoStarted = false;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            failures > 0 ? l10n.somethingWentWrong : l10n.notificationsCleared,
          ),
          action: removed.isEmpty
              ? null
              : SnackBarAction(
                  label: l10n.undo,
                  onPressed: () {
                    if (undoStarted) return;
                    undoStarted = true;
                    unawaited(_undoRemoved(removed));
                  },
                ),
        ),
      );
  }

  /// Puts [removed] rows back (Undo). If another inbox write is
  /// in flight, wait for it instead of dropping the tap: the
  /// SnackBar closes on tap, so returning silently lost the
  /// undo with no signal (RB4 siklus 36, jarum review35 #2).
  /// Holders of the busy flag (audit siklus 38): guarded
  /// writes, which release at the action deadline even if the
  /// raw write runs on, and the announcement-open hold, which
  /// releases in its finally when the detail route pops. The
  /// wait is a Completer signal, not the old unbounded 50 ms
  /// poll (jarum review37): exactly one wakeup per busy
  /// period, however long the hold. The claim after the wait
  /// is synchronous, so no other write can slip between the
  /// check and setting busy; a second queued Undo re-checks
  /// and waits for the next signal. Popping the route while
  /// queued does not drop the undo (siklus 37, jarum
  /// review36): putBack writes the store, not this state, and
  /// _refresh/_showWriteError are mounted-guarded, so the
  /// restore still lands after the screen is gone instead of
  /// vanishing silently a second way.
  Future<void> _undoRemoved(List<Map> removed) async {
    while (_writeBusy) {
      await (_writeBusyReleased ??= Completer<void>()).future;
    }
    final claim = _claimWriteBusy();
    try {
      for (final raw in removed) {
        await _guardedWrite(() => _announcements.putBack(raw));
      }
    } finally {
      _releaseWriteBusy(claim);
      _refresh();
    }
  }

  bool _checking = false;

  Future<void> _checkNow() async {
    if (_checking) return;
    setState(() => _checking = true);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.checkingForNewEpisodes)),
    );
    var failed = false;
    try {
      final override = widget.checkOverride;
      if (override != null) {
        await override().timeout(widget.checkTimeout);
      } else {
        // Each sweep gets its own try (siklus 36): a JS sweep throw
        // must not skip the CS native sweep. Both stay under the
        // deadline the UI promises.
        try {
          await (widget.checkJsOverride?.call() ??
                  sl<SubscriptionChecker>().checkAll(
                    deadline: DateTime.now().add(widget.checkTimeout),
                  ))
              .timeout(widget.checkTimeout);
        } catch (_) {
          failed = true;
        }
        try {
          await (widget.checkCsOverride?.call() ?? CsNotify.checkNow())
              .timeout(widget.checkTimeout);
        } catch (_) {
          failed = true;
        }
      }
    } catch (_) {
      failed = true;
    }
    messenger.hideCurrentSnackBar();
    if (failed) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.failedToLoad)),
      );
    }
    if (mounted) setState(() => _checking = false);
  }

  /// What to call the source of [s]: its saved name, else something readable.
  String _sourceLabel(Subscription s) =>
      s.sourceName ??
      (s.sourceId.startsWith('cs:') ? s.sourceId.substring(3) : s.sourceId);

  /// True when the source this show belongs to isn't installed on this phone
  /// (a show restored from the account onto a fresh install, say). Its alerts
  /// can't run until the source is added.
  bool _sourceMissing(Subscription s) =>
      sl.isRegistered<CatalogueRepository>() &&
      !sl<CatalogueRepository>().hasSource(s.sourceId);

  String _installHint(Subscription s) => s.sourceName != null
      ? context.l10n.installSourceForAlerts(s.sourceName!)
      : context.l10n.installShowSourceForAlerts;

  /// Without its source the show can't be opened, so a tap goes to where
  /// sources are added; coming back re-checks.
  Future<void> _openSources() async {
    if (_detailBusy) return;
    _detailBusy = true;
    try {
      await Navigator.of(
        context,
      ).pushProvidersHub<void>();
    } catch (_) {
      _showWriteError();
    } finally {
      _detailBusy = false;
      if (mounted) setState(() {}); // coming back re-checks the source
    }
  }

  @override
  Widget build(BuildContext context) {
    if (sl<AppMode>().isTv) return const SubscriptionsScreenTv();
    final ctx = _ctx;
    final personalVisible =
        ctx.identityLoaded && !ctx.isKids && !ctx.incognito;
    final subs = personalVisible ? _store.all() : const <Subscription>[];
    final announcements = [
      for (final a in inboxVisibleItems(_announcements.all(), ctx))
        if (!_hidden.contains(a.id)) a,
    ];
    final unread = announcements.where((a) => !a.seenFor(_ctx.profileId)).length;
    final empty = subs.isEmpty && announcements.isEmpty;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar(
        context.l10n.notifications,
        actions: [
          if (unread > 0)
            IconButton(
              icon: const Icon(Icons.done_all_rounded),
              tooltip: context.l10n.markAllRead,
              onPressed: _writeBusy ? null : () => _markAllRead(announcements),
            ),
          if (announcements.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              tooltip: context.l10n.clearAll,
              onPressed: _writeBusy ? null : _clearAnnouncements,
            ),
          if (subs.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: context.l10n.checkNow,
              onPressed: _checking ? null : _checkNow,
            ),
        ],
      ),
      body: empty
          ? EmptyState(
              icon: Icons.notifications_none_rounded,
              message: personalVisible
                  ? context.l10n.noNotificationsYet
                  : context.l10n.inboxPrivateHidden,
              actionLabel: context.l10n.findSomething,
              onAction: () =>
                  Navigator.of(context).pushSearch<void>(SearchRouteArgs()),
            )
          : ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                if (announcements.isNotEmpty) ...[
                  _header(context.l10n.notifications),
                  for (final a in announcements) _announcementTile(a),
                ],
                if (subs.isNotEmpty) ...[
                  if (announcements.isNotEmpty) const SizedBox(height: 8),
                  _header(context.l10n.subscribedShows),
                  for (final s in subs) _subscriptionTile(s),
                ],
              ],
            ),
    );
  }

  Widget _header(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
    child: Text(
      label.toUpperCase(),
      style: AppText.caption.copyWith(
        color: AppColors.textSecondary,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
      ),
    ),
  );

  Widget _announcementTile(Announcement a) {
    final l10n = context.l10n;
    final download = a.type == 'download'
        ? parseDownloadBody(a.body)
        : null;
    final extension = a.type == 'extension'
        ? parseExtensionBody(a.body)
        : null;
    final (icon, tint) = switch (a.type) {
      'warning' => (Icons.warning_amber_rounded, AppColors.warning),
      'update' => (Icons.system_update_rounded, AppColors.accent),
      'episode' => (Icons.play_circle_outline_rounded, AppColors.accent),
      'download' => (
        download?.done == false
            ? Icons.error_outline_rounded
            : Icons.download_done_rounded,
        download?.done == false ? AppColors.warning : AppColors.accent,
      ),
      'extension' => (Icons.extension_rounded, AppColors.accent),
      _ => (Icons.campaign_rounded, AppColors.accent),
    };
    final title = extension != null ? l10n.extensionsUpdated : a.title;
    final body = download != null
        ? '${download.done ? l10n.inboxDownloadDone : l10n.inboxDownloadFailed}'
              '${download.itemTitle.isEmpty ? '' : ' · ${download.itemTitle}'}'
        : extension != null
        ? l10n.inboxExtensionsUpdatedBody(
            extension.updated,
            extension.deferred,
          )
        : a.body;
    final iconAvatar = CircleAvatar(
      radius: 20,
      backgroundColor: tint.withValues(alpha: 0.14),
      child: Icon(icon, color: tint, size: 20),
    );
    // Announcement/push images are payload-chosen: only a
    // public https URL is fetched for the thumbnail. Episode
    // covers are the show's own artwork and keep their path.
    final hasImage =
        a.imageUrl != null &&
        a.imageUrl!.isNotEmpty &&
        (a.isEpisodeAlert ||
            isPublicHttpsUrl(Uri.tryParse(a.imageUrl!) ?? Uri()));
    final tile = ListTile(
      // A new-episode alert opens that show; anything else re-opens the full
      // message (with its action button) in the sheet.
      onTap: () => _openAnnouncement(a),
      leading: hasImage
          ? ClipRRect(
              borderRadius: BorderRadius.circular(a.isEpisodeAlert ? 6 : 8),
              child: SizedBox(
                width: 44,
                // A show's cover is a portrait poster; a news image is square.
                height: a.isEpisodeAlert ? 62 : 44,
                child: CachedNetworkImage(
                  imageUrl: a.imageUrl!,
                  httpHeaders: a.imageHeaders,
                  fit: BoxFit.cover,
                  // 44px icon: decode small.
                  memCacheWidth: 132,
                  errorWidget: (_, _, _) => iconAvatar,
                ),
              ),
            )
          : iconAvatar,
      title: Row(
        children: [
          if (!a.seenFor(_ctx.profileId)) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.accent,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.body.copyWith(
                color: AppColors.textPrimary,
                fontWeight: a.seenFor(_ctx.profileId) ? FontWeight.w400 : FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      subtitle: body.isEmpty
          ? null
          : Text(
              body,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.caption,
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!a.seenFor(_ctx.profileId))
            IconButton(
              icon: Icon(
                Icons.done_rounded,
                color: AppColors.textSecondary,
              ),
              tooltip: l10n.markRead,
              onPressed: () => _markRead(a),
            ),
          // The same delete action, for anyone who doesn't know
          // to swipe.
          IconButton(
            icon: Icon(Icons.close_rounded, color: AppColors.textSecondary),
            tooltip: l10n.delete,
            onPressed: () => _deleteAnnouncement(a),
          ),
        ],
      ),
    );
    return Dismissible(
      key: ValueKey('announcement-${a.id}'),
      onDismissed: (_) => _deleteAnnouncement(a),
      background: _swipeBackground(Alignment.centerLeft),
      secondaryBackground: _swipeBackground(Alignment.centerRight),
      child: tile,
    );
  }

  Widget _swipeBackground(Alignment alignment) => Container(
    alignment: alignment,
    padding: const EdgeInsets.symmetric(horizontal: 20),
    color: AppColors.accent.withValues(alpha: 0.85),
    child: const Icon(Icons.delete_outline_rounded, color: AppColors.textPrimary),
  );

  Widget _subscriptionTile(Subscription s) {
    final missing = _sourceMissing(s);
    return ListTile(
      onTap: missing ? _openSources : () => _openDetail(s),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          width: 44,
          height: 62,
          child: (s.cover != null && s.cover!.isNotEmpty)
              ? CachedNetworkImage(
                  imageUrl: s.cover!,
                  httpHeaders: s.coverHeaders,
                  fit: BoxFit.cover,
                  // 44x62 thumb: decode small, not full poster.
                  memCacheWidth: 132,
                  errorWidget: (_, _, _) =>
                      ColoredBox(color: AppColors.surface2),
                )
              : ColoredBox(color: AppColors.surface2),
        ),
      ),
      title: Text(
        s.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: AppText.body.copyWith(color: AppColors.textPrimary),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_sourceLabel(s), style: AppText.caption),
          if (missing)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                _installHint(s),
                style: AppText.caption.copyWith(color: AppColors.accent),
              ),
            ),
        ],
      ),
      trailing: IconButton(
        icon: const Icon(
          Icons.notifications_off_outlined,
          color: AppColors.textSecondary,
        ),
        tooltip: context.l10n.turnOff,
        onPressed: () => _remove(s),
      ),
    );
  }
}
