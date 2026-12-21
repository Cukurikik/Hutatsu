import 'package:flutter/material.dart';

import '../../core/anilist/anilist_service.dart';
import '../../core/di/injector.dart';
import '../../core/discord/discord_rpc.dart';
import '../../core/platform/apple_tv.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tracker/betaseries_service.dart';
import '../../core/tracker/mal_service.dart';
import '../../core/tracker/mangabaka_service.dart';
import '../../core/tracker/simkl_service.dart';
import '../../core/tracker/tracker.dart';
import '../../core/ui/settings_widgets.dart';
import '../../l10n/l10n.dart';
import '../../l10n/ui_strings.dart';
import '../auth/tv_tracker_connect_screen.dart';
import 'discord_settings_screen.dart';
import '../../core/routing/settings_route.dart';
import 'tracker_settings_screen.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

typedef _TrackerRow = ({EntityId id, String name, Tracker tracker});

List<_TrackerRow> _trackerRows() => [
  (id: EntityId('anilist'), name: 'AniList', tracker: sl<AniListService>()),
  (id: EntityId('mal'), name: 'MyAnimeList', tracker: sl<MalService>()),
  (id: EntityId('simkl'), name: 'Simkl', tracker: sl<SimklService>()),
  if (sl.isRegistered<MangaBakaService>())
    (id: EntityId('mangabaka'), name: 'MangaBaka', tracker: sl<MangaBakaService>()),
  if (sl.isRegistered<BetaSeriesService>())
    (id: EntityId('betaseries'), name: 'BetaSeries', tracker: sl<BetaSeriesService>()),
];

class ConnectedServicesScreen extends StatefulWidget {
  const ConnectedServicesScreen({super.key, required this.isTv});

  final bool isTv;

  static int get connectedTrackerCount =>
      _trackerRows().where((row) => row.tracker.isConnected).length;

  @override
  State<ConnectedServicesScreen> createState() =>
      _ConnectedServicesScreenState();
}

class _ConnectedServicesScreenState extends State<ConnectedServicesScreen> {
  Future<void> _open(Widget screen, {Rect? originRect}) async {
    await pushSettingsRoute<void>(
      context,
      AppRoutes.settingsLeafRoute(
        originRect: originRect,
        builder: (_) => screen,
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _manageTracker(_TrackerRow row, BuildContext rowContext) async {
    final origin = settingsNavigatorOriginRect(rowContext);
    if (!widget.isTv) {
      await _open(
        TrackerSettingsScreen(tracker: row.tracker),
        originRect: origin,
      );
    } else if (row.tracker.isConnected) {
      await row.tracker.disconnect();
      if (mounted) setState(() {});
    } else {
      await _open(
        TvTrackerConnectScreen(trackerId: TrackerId(row.id)),
        originRect: origin,
      );
    }
  }

  Widget _serviceLogo(EntityId id) {
    if (id == 'betaseries') {
      // No provider logo asset yet — an icon tile beats a missing-asset
      // crash; swap in assets/icon/providers/betaseries.png when it exists.
      return Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: AppColors.defaultSurface2,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(Icons.live_tv_outlined, size: 20),
      );
    }
    final discord = id == 'discord';
    return Container(
      width: 34,
      height: 34,
      padding: discord ? const EdgeInsets.all(7) : EdgeInsets.zero,
      decoration: BoxDecoration(
        // Brand tile kept as-is (Discord blurple) — third-party logos are
        // never recoloured (UI-OWNER-DESIGNS §0 exception a).
        color: discord ? const Color(0xFF5865F2) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        'assets/icon/providers/$id.png',
        fit: BoxFit.contain,
        excludeFromSemantics: true,
      ),
    );
  }

  Widget _trackerTile(_TrackerRow row, {required bool autofocus}) {
    final l10n = context.l10n;
    final connected = row.tracker.isConnected;
    final name = connected ? row.tracker.viewerName : null;
    final betaSeriesUnconfigured = row.tracker is BetaSeriesService &&
        !(row.tracker as BetaSeriesService).isConfigured;
    final status = betaSeriesUnconfigured
        ? l10n.betaSeriesNotConfigured
        : name != null && name.isNotEmpty
        ? l10n.connectedAs(name)
        : connected
        ? l10n.connected
        : l10n.notConnected;
    return Builder(
      builder: (rowContext) => SettingsTile(
        icon: Icons.menu_book_outlined,
        leading: _serviceLogo(row.id),
        title: row.name,
        subtitle: status,
        semanticLabel: '${row.name}, $status',
        autofocus: autofocus,
        trailing: widget.isTv
            ? Text(
                connected ? l10n.disconnect : l10n.connect,
                style: AppText.caption.copyWith(color: AppColors.textSecondary),
              )
            : null,
        onTap: () => _manageTracker(row, rowContext),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final trackers = _trackerRows();
    final discord = sl.isRegistered<DiscordRpc>() ? sl<DiscordRpc>() : null;
    final discordStatus = discord != null && discord.loggedIn && discord.enabled
        ? l10n.on
        : l10n.off;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar(
        settingsSectionTitle(l10n, SettingsSection.account),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            clipBehavior: widget.isTv ? Clip.none : Clip.hardEdge,
            padding: const EdgeInsets.only(top: 8, bottom: 24),
            children: [
              SettingsSectionLabel(l10n.settingsWatchTracking, first: true),
              SettingsCard(
                radius: 26,
                children: [
                  for (var i = 0; i < trackers.length; i++)
                    _trackerTile(trackers[i], autofocus: widget.isTv && i == 0),
                ],
              ),
              if (discord != null && (!widget.isTv || !isAppleTv)) ...[
                SettingsSectionLabel(l10n.settingsActivitySharing),
                SettingsCard(
                  radius: 26,
                  children: [
                    Builder(
                      builder: (rowContext) => SettingsTile(
                        icon: Icons.gamepad_outlined,
                        leading: _serviceLogo(EntityId('discord')),
                        title: l10n.discord,
                        subtitle: l10n.settingsDiscordPresenceSubtitle,
                        subtitleMaxLines: 2,
                        semanticLabel: '${l10n.discord}, $discordStatus',
                        trailing: _StatusPill(
                          active: discord.loggedIn && discord.enabled,
                          label: discordStatus,
                        ),
                        onTap: () => _open(
                          const DiscordSettingsScreen(),
                          originRect: settingsNavigatorOriginRect(rowContext),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (widget.isTv)
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 18, 20, 0),
                  child: Text(
                    l10n.disconnectingHereOnlySignsThisTrackerOutOnTheTVYourPhoneStaysConnected,
                    style: AppText.caption.copyWith(
                      color: AppColors.textSecondary,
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

/// Status pill for a service row: inactive = accent tint (the design's
/// "Tidak aktif" pill), active = semantic green (Q7 — status only, never a
/// CTA colour). Text stays the existing l10n on/off string.
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.active, required this.label});

  final bool active;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: active ? AppColors.successSoft : AppColors.accentSoft,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: AppText.caption.copyWith(
        color: active ? AppColors.success : AppColors.accent,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
