import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/source_health_dashboard.dart';
import '../../core/playback/source_health_store.dart';
import '../../core/playback/source_transparency.dart'
    show SourceTransparencyBlock, SourceTransparencyContext;
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/profile_scope.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/provider/provider_registry.dart';
import '../../core/repository/source_repository.dart';
import '../../core/state/active_source_cubit.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/settings_widgets.dart';
import '../../core/ui/source_switcher.dart' show categorizedSources;
import 'package:hutatsu/core/types/id_url_types.dart';

/// UX5 source health dashboard (Settings > Extensions, and the
/// Detail source section button).
///
/// Reads only what search/probes already recorded — opening this
/// screen probes nothing, downloads nothing and installs nothing.
/// A source never checked says so; a failed source shows when it
/// last actually responded. One-tap switching goes through
/// [ActiveSourceCubit] and only to a source the dashboard model
/// cleared (privacy gate allowed, installed, recently responded,
/// provenance proven). Community sources are labelled and are
/// never installed from here.
class SourceHealthDashboardScreen extends StatefulWidget {
  const SourceHealthDashboardScreen({super.key});

  @override
  State<SourceHealthDashboardScreen> createState() =>
      _SourceHealthDashboardScreenState();
}

class _SourceHealthDashboardScreenState
    extends State<SourceHealthDashboardScreen> {
  SourceHealthStore get _health => sl<SourceHealthStore>();

  /// Provenance walks every installed manager; resolve it once
  /// per screen, not per health-store rebuild.
  late final Map<EntityId, SourceTrustLabel> _trust = _trustById();

  @override
  void initState() {
    super.initState();
    if (sl.isRegistered<SourceHealthStore>()) {
      _health.addListener(_onHealth);
    }
  }

  @override
  void dispose() {
    if (sl.isRegistered<SourceHealthStore>()) {
      _health.removeListener(_onHealth);
    }
    super.dispose();
  }

  void _onHealth() {
    if (mounted) setState(() {});
  }

  /// Same fail-closed privacy context as the Detail transparency
  /// section, minus the title: Kids / guest / incognito / an
  /// identity that has not loaded yet refuse the whole dashboard.
  SourceTransparencyContext _readContext() {
    final profiles = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    final prefs = sl.isRegistered<PlaybackPrefs>()
        ? sl<PlaybackPrefs>()
        : null;
    if (profiles == null || prefs == null) {
      return SourceTransparencyContext(
        identityLoaded: false,
        isKids: false,
        isGuest: false,
        isIncognito: IncognitoMode.on,
        adultToggle18: false,
        titleAdult: false,
        profileId: null,
        identityKey: '',
      );
    }
    return SourceTransparencyContext(
      identityLoaded: profiles.isLoadedForCurrentUser,
      isKids: profiles.activeProfile.isKids,
      isGuest: profiles.dataProfileId == kGuestProfileId,
      isIncognito: IncognitoMode.on,
      adultToggle18: prefs.nsfwSources,
      titleAdult: false,
      profileId: profiles.dataProfileId,
      identityKey: profiles.torrentIdentity,
    );
  }

  /// Proven provenance only: a known origin repo means community;
  /// a bare bundled provider id means official; anything else is
  /// honestly unverified, never upgraded by guessing.
  Map<EntityId, SourceTrustLabel> _trustById() {
    final trust = <EntityId, SourceTrustLabel>{};
    try {
      final b = categorizedSources();
      for (final r in [
        ...b.anime,
        ...b.movies,
        ...b.nsfw,
        ...b.manga,
        ...b.novel,
      ]) {
        if (r.repo != null && r.repo!.isNotEmpty) {
          trust[r.id] = SourceTrustLabel.community;
        } else if (!r.id.contains(':')) {
          trust.putIfAbsent(r.id, () => SourceTrustLabel.official);
        }
      }
    } catch (_) {
      // Provenance is best-effort; unknown stays unverified.
    }
    return trust;
  }

  SourceHealthDashboard _dashboard(SourceTransparencyContext ctx) {
    var sources = sl<SourceRepository>().loadedSources;
    if (!ctx.adultToggle18) {
      // NSFW-flagged sources are neither named nor switchable
      // while the 18+ toggle is off.
      try {
        final nsfw = sl<ProviderRegistry>().nsfwSourceIds();
        sources = [
          for (final s in sources)
            if (!nsfw.contains(SourceId(s.id))) s,
        ];
      } catch (_) {
        // Unreadable registry: fail closed, name nothing.
        return const SourceHealthDashboard(
          entries: [],
          block: SourceTransparencyBlock.unknownContext,
        );
      }
    }
    return buildSourceHealthDashboard(
      sources: sources,
      recordOf: _health.recordOf,
      trustById: _trust,
      activeId: sl.isRegistered<ActiveSourceCubit>()
          ? EntityId(sl<ActiveSourceCubit>().state)
          : null,
      block: ctx.block,
    );
  }

  void _switchTo(SourceDashboardEntry entry) {
    // Re-read the gate at tap time: a profile/incognito flip
    // since the row was built must not let the switch through.
    final ctx = _readContext();
    if (ctx.block != null) return;
    // Rebuild the verdict at tap time: health, active source or
    // the loaded list may have changed since the row was built.
    final fresh = _dashboard(ctx).entries.where((e) => e.id == entry.id);
    if (fresh.isEmpty || !fresh.first.canSwitch) return;
    if (!sl.isRegistered<ActiveSourceCubit>()) return;
    sl<ActiveSourceCubit>().setSource(entry.id);
    setState(() {});
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text('Active source: ${entry.name}')),
      );
  }

  String _timeText(DateTime at) {
    final local = MaterialLocalizations.of(context);
    return '${local.formatShortDate(at)} '
        '${local.formatTimeOfDay(TimeOfDay.fromDateTime(at))}';
  }

  @override
  Widget build(BuildContext context) {
    final ctx = _readContext();
    final dashboard = _dashboard(ctx);
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar('Source health dashboard'),
      body: dashboard.block != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Source health is hidden in this profile or mode.',
                  style: AppText.body,
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : dashboard.entries.isEmpty
          ? Center(
              child: Text(
                'No sources installed yet.',
                style: AppText.body,
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                  child: Text(
                    '${dashboard.countOf(SourceDashboardStatus.healthy)} healthy · '
                    '${dashboard.countOf(SourceDashboardStatus.slow)} slow · '
                    '${dashboard.countOf(SourceDashboardStatus.failed)} failed · '
                    '${dashboard.countOf(SourceDashboardStatus.notChecked)} not checked yet. '
                    'From recorded checks only; opening this screen '
                    'tests nothing.',
                    style: AppText.caption,
                  ),
                ),
                Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < dashboard.entries.length; i++) ...[
                        if (i > 0)
                          const Divider(
                            height: 0.5,
                            thickness: 0.5,
                            color: AppColors.hairline,
                          ),
                        _DashboardRow(
                          entry: dashboard.entries[i],
                          timeText: _timeText,
                          onSwitch: dashboard.entries[i].canSwitch
                              ? () => _switchTo(dashboard.entries[i])
                              : null,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _DashboardRow extends StatelessWidget {
  const _DashboardRow({
    required this.entry,
    required this.timeText,
    required this.onSwitch,
  });

  final SourceDashboardEntry entry;
  final String Function(DateTime) timeText;
  final VoidCallback? onSwitch;

  ({Color color, IconData icon, String label}) get _status =>
      switch (entry.status) {
        SourceDashboardStatus.healthy => (
          color: AppColors.success,
          icon: Icons.check_circle_rounded,
          label: 'Healthy',
        ),
        SourceDashboardStatus.slow => (
          color: AppColors.warning,
          icon: Icons.hourglass_bottom_rounded,
          label: 'Slow',
        ),
        SourceDashboardStatus.failed => (
          color: AppColors.accent,
          icon: Icons.cancel_rounded,
          label: 'Failed',
        ),
        SourceDashboardStatus.notChecked => (
          color: AppColors.textSecondary,
          icon: Icons.help_outline_rounded,
          label: 'Not checked yet',
        ),
      };

  String get _trustLabel => switch (entry.trust) {
    SourceTrustLabel.official => 'Official',
    SourceTrustLabel.community => 'Community',
    SourceTrustLabel.unverified => 'Unverified',
  };

  String? get _meta {
    final parts = <String>[
      if (entry.latencyMs != null) '${entry.latencyMs} ms',
      if (entry.lastSuccessAt != null)
        'last worked ${timeText(entry.lastSuccessAt!)}'
      else if (entry.status == SourceDashboardStatus.failed)
        'never recorded working',
      if (entry.lastCheckedAt != null &&
          entry.status == SourceDashboardStatus.failed)
        'checked ${timeText(entry.lastCheckedAt!)}',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.isActive ? '${entry.name} · Active' : entry.name,
                  style: AppText.headline.copyWith(fontSize: 15),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(s.icon, size: 14, color: s.color),
                    const SizedBox(width: 5),
                    Text(
                      s.label,
                      style: AppText.caption.copyWith(
                        color: s.color,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text('  ·  $_trustLabel', style: AppText.caption),
                  ],
                ),
                if (_meta != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    _meta!,
                    style: AppText.caption,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (onSwitch != null)
            TextButton(onPressed: onSwitch, child: const Text('Switch')),
        ],
      ),
    );
  }
}
