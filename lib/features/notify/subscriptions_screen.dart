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
  const SubscriptionsScreen({super.key});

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
    await _announcements.markSeen(a.id, profileId: _ctx.profileId);
    _refresh();
  }

  Future<void> _markAllRead(List<Announcement> visible) async {
    final ids = [
      for (final a in visible)
        if (!a.seenFor(_ctx.profileId)) a.id,
    ];
    if (ids.isEmpty) return;
    await _announcements.markSeenIds(ids, profileId: _ctx.profileId);
    _refresh();
  }

  Future<void> _openDetail(Subscription s) async {
    await Navigator.of(context).pushDetail<void>(DetailRouteArgs(item: MediaItem(
          id: EntityId(s.url),
          title: s.title,
          url: s.url,
          type: ProviderType.anime,
          sourceId: s.sourceId,
          cover: s.cover,
          coverHeaders: s.coverHeaders,
        )));
    if (mounted) setState(() {}); // reflect an unsubscribe done from the detail
  }

  Future<void> _remove(Subscription s) async {
    await _store.remove(s.sourceId, s.url);
    await CsNotify.sync(_store.all()); // drop it from the native worker too
    if (mounted) setState(() {});
  }

  /// Deletes one notification for good, with Undo. It stays deleted: the feed
  /// and push code ask the store before adding anything back.
  Future<void> _deleteAnnouncement(Announcement a) async {
    final messenger = ScaffoldMessenger.of(context);
    // Re-read after awaits below: the locale may have changed meanwhile.
    var l10n = context.l10n;
    setState(() => _hidden.add(a.id));
    final removed = await _announcements.remove(a.id);
    // Re-read after the await: the locale may have changed meanwhile.
    if (mounted) {
      l10n = context.l10n;
    }
    if (mounted) setState(() => _hidden.remove(a.id));
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.notificationDeleted),
          action: removed == null
              ? null
              : SnackBarAction(
                  label: l10n.undo,
                  onPressed: () async {
                    await _announcements.putBack(removed);
                    if (mounted) setState(() {});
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
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    // Re-read after awaits below: the locale may have changed meanwhile.
    var l10n = context.l10n;
    // Only rows this viewer may see are cleared: another
    // profile's inbox is not this viewer's to delete.
    final visible = inboxVisibleItems(_announcements.all(), _ctx);
    setState(() => _hidden.addAll(visible.map((a) => a.id)));
    final removed = <Map>[];
    for (final a in visible) {
      final raw = await _announcements.remove(a.id);
      if (raw != null) removed.add(raw);
    }
    // Re-read after the await: the locale may have changed meanwhile.
    if (mounted) {
      l10n = context.l10n;
    }
    if (mounted) setState(_hidden.clear);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.notificationsCleared),
          action: removed.isEmpty
              ? null
              : SnackBarAction(
                  label: l10n.undo,
                  onPressed: () async {
                    for (final raw in removed) {
                      await _announcements.putBack(raw);
                    }
                    if (mounted) setState(() {});
                  },
                ),
        ),
      );
  }

  Future<void> _checkNow() async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(content: Text(context.l10n.checkingForNewEpisodes)),
    );
    await sl<SubscriptionChecker>().checkAll(); // JS sources
    await CsNotify.checkNow(); // CS sources (native worker)
    if (mounted) setState(() {});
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
    await Navigator.of(
      context,
    ).pushProvidersHub<void>();
    if (mounted) setState(() {});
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
              onPressed: () => _markAllRead(announcements),
            ),
          if (announcements.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              tooltip: context.l10n.clearAll,
              onPressed: _clearAnnouncements,
            ),
          if (subs.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: context.l10n.checkNow,
              onPressed: _checkNow,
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
      onTap: () async {
        await _markRead(a);
        if (!mounted) return;
        if (a.isEpisodeAlert) {
          await openShowFromNotification('${a.sourceId}|${a.showUrl}');
        } else if (a.type == 'download') {
          await Navigator.of(context).pushDownloads<void>();
        } else if (a.type == 'extension') {
          await Navigator.of(context).pushProvidersHub<void>();
        } else {
          await showAnnouncementSheet(context, a);
        }
      },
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
