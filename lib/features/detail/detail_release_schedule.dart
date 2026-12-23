import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/di/injector.dart';
import '../../core/models/media_detail.dart';
import '../../core/notify/notification_service.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/models/release_schedule.dart';
import '../../core/schedule/release_subscription_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/types/id_url_types.dart';
import '../../core/ui/app_toast.dart';
import '../../l10n/l10n.dart';
import '../auth/auth_cubit.dart';

/// Detail "Release schedule" section (phone Overview + TV section pill).
///
/// Shows the next episode instant only when a metadata source actually
/// published one with provenance ([ReleaseSchedule]); otherwise it says
/// the schedule is unknown — for an ongoing title only, since a finished
/// title has no next release to be unknown about. The instant is kept in
/// UTC and rendered in the device zone with the zone named; the
/// countdown is recomputed from absolute instants on a timer, so a zone
/// or clock change can never leave a stale or negative countdown.
///
/// The per-title notification opt-in is local and stored per
/// account+profile. It is fail-closed on identity only: guest,
/// incognito, or an unloaded profile block subscribing, and an adult
/// title's schedule is hidden entirely under the same gate. No age or
/// adult-toggle leg (age gate deleted). TV shows the schedule without the
/// toggle — tvOS/Android TV has no local-notification surface here, and
/// a toggle that cannot fire would be a lie.
class DetailReleaseScheduleSection extends StatefulWidget {
  const DetailReleaseScheduleSection({
    super.key,
    required this.detail,
    required this.itemTitle,
    required this.sourceId,
    required this.url,
    required this.isAdult,
    this.tv = false,
    this.gateOverride,
    this.identityOverride,
    this.storeOverride,
    this.nowOverride,
  });

  final MediaDetail detail;
  final String itemTitle;
  final SourceId sourceId;
  final WebUrl url;
  final bool isAdult;
  final bool tv;

  /// Test seams: a fixed gate/identity/store/clock instead of the live
  /// singletons. Production callers leave these null.
  final ReleaseGate? gateOverride;
  final ({String owner, String profileId})? identityOverride;
  final ReleaseSubscriptionStore? storeOverride;
  final DateTime Function()? nowOverride;

  ReleaseSchedule get schedule => ReleaseSchedule.fromFields(
    episode: detail.nextEpisode,
    airsAt: detail.airingAt,
    source: detail.scheduleSource,
    fetchedAt: detail.scheduleFetchedAt,
  );

  /// Live gate from the singletons, fail-closed on any read that is not
  /// ready yet (profile store unloaded, prefs box unopened in a test
  /// harness): an unreadable gate is a closed gate, never a crash and
  /// never an open one.
  static ReleaseGate resolveGate(bool isAdult) {
    var signedIn = false;
    var profileLoaded = false;
    try {
      signedIn =
          sl.isRegistered<AuthCubit>() && sl<AuthCubit>().state.isLoggedIn;
    } catch (_) {
      // Auth cubit absent in standalone/test trees: signedIn stays
      // false, the fail-closed default above.
    }
    try {
      if (sl.isRegistered<ViewerProfileStore>()) {
        final profiles = sl<ViewerProfileStore>();
        profileLoaded = profiles.isLoadedForCurrentUser;
      }
    } catch (_) {
      profileLoaded = false;
    }
    return ReleaseGate(
      signedIn: signedIn,
      profileLoaded: profileLoaded,
      incognito: IncognitoMode.on,
      isAdult: isAdult,
    );
  }

  /// Whether the privacy gate lets this title's schedule show at all.
  /// TV checks this before adding its section pill, so an adult title
  /// never gets a pill that opens an empty (gate-closed) section.
  bool get gateAllowsShow => (gateOverride ?? resolveGate(isAdult)).canShow;

  /// Whether the section has anything honest to say at all.
  bool get hasContent =>
      schedule.isKnown ||
      detail.status == MediaStatus.ongoing ||
      detail.status == MediaStatus.hiatus;

  @override
  State<DetailReleaseScheduleSection> createState() =>
      _DetailReleaseScheduleSectionState();
}

class _DetailReleaseScheduleSectionState
    extends State<DetailReleaseScheduleSection> {
  Timer? _ticker;
  bool _busy = false;
  StreamSubscription<AuthState>? _authSub;

  DateTime _now() => widget.nowOverride?.call() ?? DateTime.now();

  ReleaseGate get _gate =>
      widget.gateOverride ??
      DetailReleaseScheduleSection.resolveGate(widget.isAdult);

  ({String owner, String profileId})? get _identity {
    final override = widget.identityOverride;
    if (override != null) return override;
    if (!sl.isRegistered<ViewerProfileStore>()) return null;
    final profiles = sl<ViewerProfileStore>();
    if (!profiles.isLoadedForCurrentUser) return null;
    return (owner: profiles.ownerKey, profileId: profiles.dataProfileId);
  }

  ReleaseSubscriptionStore? get _store =>
      widget.storeOverride ??
      (sl.isRegistered<ReleaseSubscriptionStore>()
          ? sl<ReleaseSubscriptionStore>()
          : null);

  ReleaseSubscription? get _subscription {
    final identity = _identity;
    final store = _store;
    if (identity == null || store == null) return null;
    return store.get(
      identity.owner,
      identity.profileId,
      widget.sourceId,
      widget.url,
    );
  }

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
    IncognitoMode.notifier.addListener(_refresh);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().contextRevision.addListener(_refresh);
    }
    if (sl.isRegistered<AuthCubit>()) {
      _authSub = sl<AuthCubit>().stream.listen((_) => _refresh());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncSubscription());
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ticker?.cancel();
    IncognitoMode.notifier.removeListener(_refresh);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().contextRevision.removeListener(_refresh);
    }
    _authSub?.cancel();
    super.dispose();
  }

  /// A subscribed title whose published instant moved (delay, next
  /// episode) gets its stored row and scheduled alert replaced under the
  /// same id — but only while the gate is still open for this identity.
  Future<void> _syncSubscription() async {
    final schedule = widget.schedule;
    final sub = _subscription;
    if (sub == null || !schedule.isKnown || !_gate.canSubscribe) return;
    if (sub.episode == schedule.episode &&
        sub.airsAtUtc == schedule.airsAtUtc) {
      return;
    }
    if (schedule.stateAt(_now()) != ReleaseScheduleState.upcoming) return;
    final identity = _identity;
    final store = _store;
    if (identity == null || store == null) return;
    await store.put(_row(identity, schedule));
    if (!_stillSameIdentity(identity)) return;
    await _scheduleAlert(identity, schedule);
  }

  ReleaseSubscription _row(
    ({String owner, String profileId}) identity,
    ReleaseSchedule schedule,
  ) => ReleaseSubscription(
    owner: identity.owner,
    profileId: identity.profileId,
    sourceId: widget.sourceId,
    url: widget.url,
    episode: schedule.episode!,
    airsAtUtc: schedule.airsAtUtc!,
    source: schedule.source!,
    isAdult: widget.isAdult,
    createdAtMs: _now().millisecondsSinceEpoch,
  );

  bool _stillSameIdentity(({String owner, String profileId}) identity) {
    final current = _identity;
    return current != null &&
        current.owner == identity.owner &&
        current.profileId == identity.profileId &&
        _gate.canSubscribe;
  }

  Future<void> _scheduleAlert(
    ({String owner, String profileId}) identity,
    ReleaseSchedule schedule,
  ) async {
    final l10n = context.l10n;
    await NotificationService.instance.scheduleReleaseAlert(
      id: EntityNumericId(
        releaseNotificationId(
          '${identity.owner}|${identity.profileId}|'
          '${widget.sourceId}|${widget.url}',
        ),
      ),
      title: releaseNotificationTitle(
        title: widget.itemTitle.isNotEmpty
            ? widget.itemTitle
            : widget.detail.title,
        isAdult: widget.isAdult,
        generic: l10n.releaseScheduleGenericTitle,
      ),
      body: l10n.releaseScheduleBody(schedule.episode!),
      airsAtUtc: schedule.airsAtUtc!,
      payload: '${widget.sourceId}|${widget.url}',
    );
  }

  Future<void> _toggle() async {
    if (_busy) return;
    final schedule = widget.schedule;
    final identity = _identity;
    final store = _store;
    if (identity == null) {
      // Unloaded identity fails closed here too (siklus46,
      // jarum review45 #1): never a silent dead toggle.
      if (mounted) {
        showAppToast(context, context.l10n.backupProfileStillLoading);
      }
      return;
    }
    if (store == null || !_gate.canSubscribe) return;
    setState(() => _busy = true);
    try {
      final notifId = EntityNumericId(
        releaseNotificationId(
          '${identity.owner}|${identity.profileId}|'
          '${widget.sourceId}|${widget.url}',
        ),
      );
      if (_subscription != null) {
        await store.remove(
          identity.owner,
          identity.profileId,
          widget.sourceId,
          widget.url,
        );
        await NotificationService.instance.cancelReleaseAlert(notifId);
        if (mounted) showAppToast(context, context.l10n.releaseScheduleNotifyOff);
      } else if (schedule.isKnown &&
          schedule.stateAt(_now()) == ReleaseScheduleState.upcoming) {
        await store.put(_row(identity, schedule));
        // Identity/gate flipped mid-write: roll the row back rather than
        // leave an opt-in (or an alert) under the wrong profile.
        if (!_stillSameIdentity(identity)) {
          await store.remove(
            identity.owner,
            identity.profileId,
            widget.sourceId,
            widget.url,
          );
          await NotificationService.instance.cancelReleaseAlert(notifId);
          return;
        }
        await NotificationService.instance.init();
        // Just-in-time: ask when the user turns the release
        // alert on, never at init/boot. Denied keeps the
        // subscription and the toast below says so honestly.
        final canShow =
            await NotificationService.instance.requestAlertPermission();
        // The prompt is a long await: identity/gate may have
        // flipped under it. Roll back rather than schedule an
        // alert under the wrong profile.
        if (!_stillSameIdentity(identity)) {
          await store.remove(
            identity.owner,
            identity.profileId,
            widget.sourceId,
            widget.url,
          );
          await NotificationService.instance.cancelReleaseAlert(notifId);
          return;
        }
        await _scheduleAlert(identity, schedule);
        if (mounted) {
          showAppToast(
            context,
            canShow
                ? context.l10n.releaseScheduleNotifyOn
                : context.l10n.allowNotificationsForAlerts,
          );
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _zoneLabel(DateTime local) {
    final offset = local.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final hh = offset.inHours.abs().toString().padLeft(2, '0');
    final mm = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');
    final name = local.timeZoneName;
    return name.isEmpty
        ? 'UTC$sign$hh:$mm'
        : '$name (UTC$sign$hh:$mm)';
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.hasContent) return const SizedBox.shrink();
    final gate = _gate;
    if (!gate.canShow) return const SizedBox.shrink();
    final l10n = context.l10n;
    final schedule = widget.schedule;
    final now = _now();
    final locale = Localizations.localeOf(context).toString();
    final subscribed = _subscription != null;

    final lines = <Widget>[];
    if (!schedule.isKnown) {
      lines.add(_line(l10n.releaseScheduleUnknown));
    } else {
      final local = schedule.airsAtUtc!.toLocal();
      final when =
          '${DateFormat('EEE, MMM d, HH:mm', locale).format(local)} '
          '${_zoneLabel(local)}';
      lines.add(_line(l10n.releaseScheduleNext(schedule.episode!, when)));
      switch (schedule.stateAt(now)) {
        case ReleaseScheduleState.upcoming:
          final parts = schedule.countdownPartsAt(now);
          final countdown = parts.days > 0
              ? '${parts.days}d ${parts.hours}h ${parts.minutes}m'
              : parts.hours > 0
              ? '${parts.hours}h ${parts.minutes}m'
              : '${parts.minutes}m';
          lines.add(_line(l10n.releaseScheduleIn(countdown), accent: true));
        case ReleaseScheduleState.released:
          lines.add(_line(l10n.releaseScheduleReleased));
        case ReleaseScheduleState.unknown:
          break;
      }
      lines.add(_line(l10n.releaseScheduleSource(schedule.source!)));
      if (schedule.isStaleAt(now)) {
        lines.add(_line(l10n.releaseScheduleStale));
      } else if (schedule.freshnessUnknown) {
        lines.add(_line(l10n.releaseScheduleFreshnessUnknown));
      }
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(16, widget.tv ? 8 : 20, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.releaseScheduleTitle,
            style: AppText.headline.copyWith(
              color: AppColors.textPrimary,
              fontSize: widget.tv ? 24 : 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          ...lines,
          if (!widget.tv && schedule.isKnown) ...[
            const SizedBox(height: 10),
            if (gate.canSubscribe &&
                (subscribed ||
                    schedule.stateAt(now) ==
                        ReleaseScheduleState.upcoming))
              _NotifyToggle(
                subscribed: subscribed,
                busy: _busy,
                label: l10n.releaseScheduleNotify,
                onTap: _toggle,
              )
            else if (!gate.canSubscribe &&
                !gate.signedIn &&
                !gate.incognito)
              // Guest only: name the fix. Incognito/unloaded say
              // nothing — never announce incognito, and an unloaded
              // profile may still resolve to a signed-in account.
              _line(l10n.signInFirst),
          ],
        ],
      ),
    );
  }

  Widget _line(String text, {bool accent = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      text,
      style: AppText.caption.copyWith(
        color: accent ? AppColors.accent : AppColors.textSecondary,
        fontSize: widget.tv ? 16 : 13.5,
        fontWeight: accent ? FontWeight.w700 : FontWeight.w500,
      ),
    ),
  );
}

class _NotifyToggle extends StatelessWidget {
  const _NotifyToggle({
    required this.subscribed,
    required this.busy,
    required this.label,
    required this.onTap,
  });

  final bool subscribed;
  final bool busy;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = subscribed ? Colors.white : AppColors.textPrimary;
    return Semantics(
      button: true,
      toggled: subscribed,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: busy ? null : onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: subscribed ? AppColors.accent : AppColors.surface2,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.hairline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                subscribed
                    ? Icons.notifications_active_rounded
                    : Icons.notifications_none_rounded,
                size: 18,
                color: fg,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: AppText.caption.copyWith(
                    color: fg,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
