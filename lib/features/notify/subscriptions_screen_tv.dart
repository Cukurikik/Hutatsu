import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/announce/announcement.dart';
import '../../core/di/injector.dart';
import '../../core/notify/inbox_context.dart';
import '../../core/notify/inbox_gate.dart';
import '../../core/notify/inbox_log.dart';
import '../../core/notify/notification_router.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/models/media_item.dart';
import '../../core/models/provider_info.dart';
import '../../core/notify/subscription_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_back_button.dart';
import '../../core/tv/tv_list_focusable.dart';
import '../../core/ui/states.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// TV notification inbox (UX4) + subscriptions — D-pad focusable
/// vertical list. Inbox rows come first (OK marks read and opens
/// the row's destination), then subscribed shows. Both sections
/// obey the same live gate as the phone inbox and bell badge. Reuses the existing subscription row widget (ListTile +
/// cover) and [_openDetail] logic from the phone screen unchanged; only the
/// interaction model shifts from tap to D-pad + OK via [TvFocusable].
///
/// The phone [SubscriptionsScreen] stays byte-identical except for the single
/// `if (sl<AppMode>().isTv) return const SubscriptionsScreenTv();` branch
/// added at the top of [_SubscriptionsScreenState.build].
class SubscriptionsScreenTv extends StatefulWidget {
  const SubscriptionsScreenTv({
    super.key,
    this.actionTimeout = const Duration(seconds: 30),
    this.writeOverride,
    this.openShowOverride,
  });

  /// Deadline for inbox writes (mark seen / mark all read). A hung
  /// store must not swallow the OK press or keep the destination
  /// from ever opening (RB4 siklus 30; phone twin isi ulang 28).
  /// Seam so tests prove the timeout path.
  final Duration actionTimeout;

  /// Test seam: replaces each guarded write so hang/throw paths are
  /// provable. Null runs the real write. Production passes none.
  final Future<void> Function(Future<void> Function() write)? writeOverride;

  /// Test seam: replaces opening an episode alert's show so the
  /// busy-across-open and throw paths are provable. Null runs the
  /// real router. Production passes none.
  final Future<void> Function(String payload)? openShowOverride;

  @override
  State<SubscriptionsScreenTv> createState() => _SubscriptionsScreenTvState();
}

class _SubscriptionsScreenTvState extends State<SubscriptionsScreenTv> {
  SubscriptionStore get _store => sl<SubscriptionStore>();
  AnnouncementStore get _announcements => sl<AnnouncementStore>();

  InboxContext get _ctx => inboxContextOf(
    sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null,
  );

  void _refresh() {
    if (mounted) setState(() {});
  }

  /// True while a guarded inbox write is in flight: repeat OK presses
  /// on a row / mark-all are ignored instead of racing the same store
  /// write (and double-opening the destination) twice.
  bool _writeBusy = false;

  /// True while a subscription detail route is open: repeat OK
  /// presses are ignored instead of pushing the detail twice
  /// (RB4 siklus 32, jarum review31 #1).
  bool _detailBusy = false;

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

  @override
  void initState() {
    super.initState();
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

  Future<void> _openAnnouncement(Announcement a) async {
    if (!inboxVisible(a, _ctx) || _writeBusy) return;
    _writeBusy = true;
    try {
      // A hung/throwing mark-seen must not swallow the OK press: the
      // deadline + honest snackbar fire, then the destination opens.
      await _guardedWrite(() => _announcements.markSeen(a.id, profileId: _ctx.profileId));
      _refresh();
      if (!mounted) return;
      // No deadline on the destination open, on purpose:
      // openShowFromNotification fetches nothing -- its future
      // completes when the detail route is popped, so timing it out
      // would report a false error while the user is legitimately
      // viewing the show (RB4 siklus 32, jarum review31 #4). Busy
      // stays held across the open so a repeat OK during the
      // transition cannot double-push, and a throw from the open
      // surfaces honestly instead of staying unhandled.
      if (a.isEpisodeAlert) {
        await (widget.openShowOverride?.call('${a.sourceId}|${a.showUrl}') ??
            openShowFromNotification('${a.sourceId}|${a.showUrl}'));
      } else if (a.type == 'download') {
        await Navigator.of(context).pushDownloads<void>();
      } else if (a.type == 'extension') {
        await Navigator.of(context).pushProvidersHub<void>();
      }
    } catch (_) {
      _showWriteError();
    } finally {
      _writeBusy = false;
      _refresh();
    }
  }

  Future<void> _markAllRead(List<Announcement> visible) async {
    final ids = [
      for (final a in visible)
        if (!a.seenFor(_ctx.profileId)) a.id,
    ];
    if (ids.isEmpty || _writeBusy) return;
    _writeBusy = true;
    await _guardedWrite(() => _announcements.markSeenIds(ids, profileId: _ctx.profileId));
    _writeBusy = false;
    _refresh();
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

  String _sourceLabel(Subscription s) =>
      s.sourceName ??
      (s.sourceId.startsWith('cs:') ? s.sourceId.substring(3) : s.sourceId);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ctx = _ctx;
    final personalVisible =
        ctx.identityLoaded && !ctx.isKids && !ctx.incognito;
    final subs = personalVisible ? _store.all() : const <Subscription>[];
    final announcements = inboxVisibleItems(_announcements.all(), ctx);
    final unread = announcements.where((a) => !a.seenFor(_ctx.profileId)).length;
    final empty = subs.isEmpty && announcements.isEmpty;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TvBackHeader(title: l10n.notifications),
            if (unread > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 4),
                child: TvListFocusable(
                  semanticLabel: l10n.markAllRead,
                  onTap: () => _markAllRead(announcements),
                  child: ListTile(
                    leading: const Icon(Icons.done_all_rounded),
                    title: Text(l10n.markAllRead),
                  ),
                ),
              ),
            Expanded(
              child: empty
                  ? EmptyState(
                      icon: Icons.notifications_none_rounded,
                      message: personalVisible
                          ? l10n.noNotificationsYet
                          : l10n.inboxPrivateHidden,
                      actionLabel: context.l10n.findSomething,
                      autofocus: true,
                      onAction: () => Navigator.of(
                        context,
                      ).pushSearch<void>(SearchRouteArgs()),
                    )
                  : ListView(
                      clipBehavior: Clip.none,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      children: [
                        for (var i = 0; i < announcements.length; i++)
                          _announcementRow(announcements[i], autofocus: i == 0),
                        for (var i = 0; i < subs.length; i++)
                          _subscriptionRow(
                            subs[i],
                            autofocus: announcements.isEmpty && i == 0,
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _announcementRow(Announcement a, {required bool autofocus}) {
    final l10n = context.l10n;
    final download = a.type == 'download' ? parseDownloadBody(a.body) : null;
    final extension = a.type == 'extension'
        ? parseExtensionBody(a.body)
        : null;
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
    final icon = switch (a.type) {
      'episode' => Icons.play_circle_outline_rounded,
      'download' => download?.done == false
          ? Icons.error_outline_rounded
          : Icons.download_done_rounded,
      'extension' => Icons.extension_rounded,
      'warning' => Icons.warning_amber_rounded,
      'update' => Icons.system_update_rounded,
      _ => Icons.campaign_rounded,
    };
    return TvListFocusable(
      autofocus: autofocus,
      semanticLabel: a.seenFor(_ctx.profileId) ? title : '${l10n.markRead}: $title',
      onTap: () => _openAnnouncement(a),
      child: ListTile(
        leading: CircleAvatar(
          radius: 20,
          backgroundColor: AppColors.accent.withValues(alpha: 0.14),
          child: Icon(icon, color: AppColors.accent, size: 20),
        ),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.body.copyWith(
            color: AppColors.textPrimary,
            fontWeight: a.seenFor(_ctx.profileId) ? FontWeight.w400 : FontWeight.w700,
          ),
        ),
        subtitle: body.isEmpty
            ? null
            : Text(body, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: a.seenFor(_ctx.profileId)
            ? null
            : Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.accent,
                ),
              ),
      ),
    );
  }

  Widget _subscriptionRow(Subscription s, {required bool autofocus}) {
    final missing = sl.isRegistered<CatalogueRepository>() &&
        !sl<CatalogueRepository>().hasSource(s.sourceId);
    return TvListFocusable(
      autofocus: autofocus,
      semanticLabel: s.title,
      onTap: () => _openDetail(s),
      child: ListTile(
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
                  s.sourceName != null
                      ? context.l10n.installSourceForAlerts(s.sourceName!)
                      : context.l10n.installShowSourceForAlerts,
                  style: AppText.caption.copyWith(color: AppColors.accent),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
