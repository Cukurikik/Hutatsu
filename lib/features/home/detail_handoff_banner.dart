import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/routing/app_navigator.dart';
import '../../core/routing/app_routes.dart';
import '../../core/sync/detail_handoff.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_focusable.dart';
import '../../l10n/l10n.dart';
import '../detail/detail_handoff_wiring.dart';

/// "Continue on this device" offer for a Detail position
/// published by the viewer's other device (phone <-> TV) over
/// C5 sync. Honest by design: it never auto-navigates, it hides
/// the moment the profile/incognito gate closes (re-gated live,
/// not just at fetch), and a two-device conflict is shown as a
/// choice instead of being silently overwritten.
class DetailHandoffBanner extends StatefulWidget {
  const DetailHandoffBanner({super.key, this.isTv = false, this.service});

  final bool isTv;

  /// Test seam; production builds the wired service.
  final DetailHandoffService? service;

  @override
  State<DetailHandoffBanner> createState() => _DetailHandoffBannerState();
}

class _DetailHandoffBannerState extends State<DetailHandoffBanner>
    with WidgetsBindingObserver {
  DetailHandoffOffer _offer = const DetailHandoffNone();
  int _fetchSeq = 0;

  DetailHandoffService? get _service =>
      widget.service ?? detailHandoffService();

  @override
  void initState() {
    super.initState();
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().revision.addListener(_onGateChanged);
      sl<ViewerProfileStore>().contextRevision.addListener(_onGateChanged);
    }
    IncognitoMode.notifier.addListener(_onGateChanged);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_fetch());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The other device may have published while this one slept.
    if (state == AppLifecycleState.resumed) unawaited(_fetch());
  }

  @override
  void dispose() {
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().revision.removeListener(_onGateChanged);
      sl<ViewerProfileStore>().contextRevision.removeListener(_onGateChanged);
    }
    IncognitoMode.notifier.removeListener(_onGateChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onGateChanged() {
    // Hide first, then re-fetch under the new gate: a Kids or
    // incognito switch must never leave the previous profile's
    // title on screen while the network answers.
    if (mounted) setState(() => _offer = const DetailHandoffNone());
    unawaited(_fetch());
  }

  Future<void> _fetch() async {
    final seq = ++_fetchSeq;
    final service = _service;
    if (service == null) return;
    final offer = await service.fetchOffer();
    if (!mounted || seq != _fetchSeq) return;
    setState(() => _offer = offer);
  }

  void _open(DetailHandoff handoff) {
    final service = _service;
    if (service == null || !service.allowsNow(handoff)) {
      // Gate closed since the offer rendered: hide it and
      // re-fetch under the current gate instead of navigating
      // on a stale offer.
      if (mounted) setState(() => _offer = const DetailHandoffNone());
      unawaited(_fetch());
      return;
    }
    unawaited(
      Navigator.of(context).pushDetail<void>(
        DetailRouteArgs(
          item: mediaItemFromHandoff(handoff),
          initialTab: handoff.tab,
          initialSeason: handoff.season,
          initialCategory: handoff.category,
          initialEpisodeId: handoff.episodeId,
          initialScrollFraction: handoff.scrollFraction,
        ),
      ),
    );
  }

  Future<void> _dismiss(DetailHandoff handoff) async {
    setState(() => _offer = const DetailHandoffNone());
    await _service?.dismiss(handoff);
  }

  Future<void> _resolve({required bool keepLocal}) async {
    setState(() => _offer = const DetailHandoffNone());
    await _service?.resolveConflict(keepLocal: keepLocal);
    await _fetch();
  }

  String _subtitle(BuildContext context, DetailHandoff handoff) {
    final l10n = context.l10n;
    final from = handoff.origin == DetailHandoffOrigin.tv
        ? l10n.detailHandoffFromTv
        : l10n.detailHandoffFromPhone;
    final number = handoff.episodeNumber;
    if (number == null) return from;
    final label = number == number.roundToDouble()
        ? '${number.toInt()}'
        : '$number';
    final unit = handoff.type == 'manga' || handoff.type == 'novel'
        ? l10n.chapter
        : l10n.episodes;
    return '$from · $unit $label';
  }

  Widget _action(
    BuildContext context, {
    required String label,
    required VoidCallback onTap,
    bool primary = false,
  }) {
    if (widget.isTv) {
      return TvFocusable(
        onTap: onTap,
        semanticLabel: label,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            color: primary ? AppColors.accent : AppColors.surface2,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            style: AppText.body.copyWith(
              color: primary ? Colors.white : AppColors.textPrimary,
            ),
          ),
        ),
      );
    }
    return primary
        ? FilledButton(onPressed: onTap, child: Text(label))
        : TextButton(onPressed: onTap, child: Text(label));
  }

  @override
  Widget build(BuildContext context) {
    final offer = _offer;
    if (offer is DetailHandoffNone) return const SizedBox.shrink();
    final l10n = context.l10n;
    final (title, subtitle, actions) = switch (offer) {
      DetailHandoffAvailable(:final handoff) => (
        handoff.title,
        '${l10n.detailHandoffOffer}\n${_subtitle(context, handoff)}',
        <Widget>[
          _action(
            context,
            label: l10n.detailHandoffOpen,
            primary: true,
            onTap: () => _open(handoff),
          ),
          _action(
            context,
            label: l10n.dismiss,
            onTap: () => unawaited(_dismiss(handoff)),
          ),
        ],
      ),
      DetailHandoffConflict(:final local, :final server) => (
        (server ?? local)?.title ?? l10n.detailHandoffOffer,
        l10n.detailHandoffConflict,
        <Widget>[
          _action(
            context,
            label: l10n.detailHandoffKeepMine,
            onTap: () => unawaited(_resolve(keepLocal: true)),
          ),
          _action(
            context,
            label: l10n.detailHandoffKeepOther,
            primary: true,
            onTap: () => unawaited(_resolve(keepLocal: false)),
          ),
        ],
      ),
      DetailHandoffNone() => ('', '', const <Widget>[]),
    };
    return Semantics(
      container: true,
      label: '$title. $subtitle',
      child: Container(
        margin: EdgeInsets.fromLTRB(16, 12, 16, widget.isTv ? 20 : 4),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.hairline),
        ),
        child: Row(
          children: [
            Icon(
              Icons.devices_other_outlined,
              color: AppColors.accent,
              size: widget.isTv ? 36 : 28,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.title.copyWith(
                      fontSize: widget.isTv ? 24 : 17,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: AppText.caption.copyWith(
                      color: AppColors.textSecondary,
                      fontSize: widget.isTv ? 16 : 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Wrap(spacing: 8, children: actions),
          ],
        ),
      ),
    );
  }
}
