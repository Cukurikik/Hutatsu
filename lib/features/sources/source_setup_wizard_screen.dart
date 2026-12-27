import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/playback/source_health_dashboard.dart';
import '../../core/playback/source_health_store.dart';
import '../../core/playback/source_setup_wizard.dart';
import '../../core/playback/source_transparency.dart'
    show SourceTransparencyBlock;
import '../../core/theme/app_colors.dart';
import '../../l10n/l10n.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/settings_widgets.dart';
import '../../core/zmode/source_order_prefs.dart';
import '../../core/zmode/zmode_ids.dart';
import '../../core/repository/source_repository.dart';
import '../../core/zmode/zmode_module.dart' show sweepCandidates;
import 'source_priority_screen.dart';
import 'source_health_dashboard_screen.dart';
import 'source_health_screen.dart';
import 'source_surface_wiring.dart';
import 'sources_screen.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// UX24 source setup wizard (Settings > Sources): first
/// extension install, health check, and the automatic fallback
/// order, as one guided sequence.
///
/// Opening the wizard probes, downloads and installs nothing:
/// step state comes from the UX5 recorded-health dashboard and
/// the fallback list is the Auto Resolve sweep's own candidate
/// order truncated to its cap — the order actually walked,
/// never a second ranking invented for display. Each step
/// hands off to the existing surface that does the work
/// (extension hub, the explicit health check, Source
/// Priority); community extensions are never installed here
/// and stay labelled unverified for the user to choose.
/// Kids / guest / incognito / unloaded identity refuse the
/// whole wizard and name no sources.
class SourceSetupWizardScreen extends StatefulWidget {
  const SourceSetupWizardScreen({super.key});

  @override
  State<SourceSetupWizardScreen> createState() =>
      _SourceSetupWizardScreenState();
}

class _SourceSetupWizardScreenState extends State<SourceSetupWizardScreen> {
  /// Provenance walks every installed manager; resolve it once
  /// per screen, not per health-store rebuild.
  late final Map<EntityId, SourceTrustLabel> _trust = sourceTrustById();

  @override
  void initState() {
    super.initState();
    if (sl.isRegistered<SourceHealthStore>()) {
      sl<SourceHealthStore>().addListener(_onHealth);
    }
  }

  @override
  void dispose() {
    if (sl.isRegistered<SourceHealthStore>()) {
      sl<SourceHealthStore>().removeListener(_onHealth);
    }
    super.dispose();
  }

  void _onHealth() {
    if (mounted) setState(() {});
  }

  SourceSetupWizard _wizard() {
    final ctx = readSourceGateContext();
    SourceSetupWizard blocked() => buildSourceSetupWizard(
      dashboard: const SourceHealthDashboard(
        entries: [],
        block: SourceTransparencyBlock.unknownContext,
      ),
      sweepCandidates: const [],
      cap: 0,
    );
    // Closed gate: name nothing and compute nothing — the
    // sweep list is not even read.
    if (ctx.block != null) {
      return buildSourceSetupWizard(
        dashboard: SourceHealthDashboard(entries: const [], block: ctx.block),
        sweepCandidates: const [],
        cap: 0,
      );
    }
    // Any missing registration fails closed: the wizard names
    // nothing rather than guessing at installed sources.
    if (!sl.isRegistered<SourceHealthStore>() ||
        !sl.isRegistered<SourceOrderPrefs>() ||
        !sl.isRegistered<SourceRepository>()) {
      return blocked();
    }
    try {
      return buildSourceSetupWizard(
        dashboard: buildRegisteredSourceDashboard(ctx, trust: _trust),
        // The sweep's own list, in the order it walks them.
        sweepCandidates: sweepCandidates(ZKind.anime),
        cap: sl<SourceOrderPrefs>().cap(ZKind.anime),
      );
    } catch (_) {
      return blocked();
    }
  }

  /// Hands off to an existing surface. The gate is re-read at
  /// tap time: a profile/incognito flip since the step was
  /// built must not let the hand-off through.
  Future<void> _open(Widget screen) async {
    if (readSourceGateContext().block != null) {
      setState(() {});
      return;
    }
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final wizard = _wizard();
    return Scaffold(
      backgroundColor: AppColors.bg,
      // Localized title (id: "Panduan penyiapan sumber") — was a
      // hardcoded English string on an Indonesian surface.
      appBar: settingsAppBar(context.l10n.settingsSourceSetupWizard),
      body: wizard.block != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Source setup is hidden in this profile or mode.',
                  style: AppText.body,
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                  child: Text(
                    wizard.isComplete
                        ? 'Your sources are set up: installed, '
                              'responding, and ordered for automatic '
                              'fallback.'
                        : 'Three steps: install extensions, check '
                              'they respond, and confirm the order '
                              'tried automatically when one fails.',
                    style: AppText.caption,
                  ),
                ),
                _StepCard(
                  number: 1,
                  title: 'Install extensions',
                  status: wizard.installStep,
                  body: wizard.installedCount == 0
                      ? 'No sources installed yet. Official '
                            'extensions are managed for you; '
                            'community extensions are never '
                            'installed automatically — they stay '
                            'labelled unverified and you choose '
                            'them yourself.'
                      : '${wizard.installedCount} sources '
                            'installed. Community extensions are '
                            'never installed automatically; they '
                            'stay labelled unverified and you '
                            'choose them yourself.',
                  actionLabel: 'Browse extensions',
                  onAction: () => _open(const SourcesScreen()),
                ),
                const SizedBox(height: 12),
                _StepCard(
                  number: 2,
                  title: 'Check source health',
                  status: wizard.healthStep,
                  body: wizard.installedCount == 0
                      ? 'Install a source first, then check it '
                            'responds.'
                      : '${wizard.healthyCount} healthy · '
                            '${wizard.slowCount} slow · '
                            '${wizard.failedCount} failed · '
                            '${wizard.notCheckedCount} not checked '
                            'yet, from recorded checks. Opening '
                            'this wizard tests nothing; a check '
                            'runs only when you start one.',
                  actionLabel: 'Run a check',
                  onAction: wizard.installedCount == 0
                      ? null
                      : () => _open(const SourceHealthScreen()),
                  secondaryLabel: 'Health dashboard',
                  onSecondary: wizard.installedCount == 0
                      ? null
                      : () => _open(
                          const SourceHealthDashboardScreen(),
                        ),
                ),
                const SizedBox(height: 12),
                _StepCard(
                  number: 3,
                  title: 'Automatic fallback order',
                  status: wizard.fallbackStep,
                  body: wizard.fallback.isEmpty
                      ? 'No fallback order yet: it appears once '
                            'sources are installed.'
                      : 'When a source fails, Auto Resolve tries '
                            'these in this order — up to '
                            '${wizard.cap} sources — until one '
                            'works. This is the order actually '
                            'used, from what has worked on this '
                            'device.',
                  actionLabel: 'Adjust order',
                  onAction: wizard.fallback.isEmpty
                      ? null
                      : () => _open(const SourcePriorityScreen()),
                  child: wizard.fallback.isEmpty
                      ? null
                      : Column(
                          children: [
                            for (final e in wizard.fallback)
                              _FallbackRow(entry: e),
                            if (wizard.hiddenFallbackCount > 0)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  'Some sources in this order are '
                                  'hidden while the 18+ source '
                                  'toggle is off.',
                                  style: AppText.caption,
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.number,
    required this.title,
    required this.status,
    required this.body,
    required this.actionLabel,
    required this.onAction,
    this.secondaryLabel,
    this.onSecondary,
    this.child,
  });

  final int number;
  final String title;
  final SourceSetupStepStatus status;
  final String body;
  final String actionLabel;
  final VoidCallback? onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final Widget? child;

  ({Color color, IconData icon, String label}) get _badge =>
      switch (status) {
        SourceSetupStepStatus.done => (
          color: AppColors.success,
          icon: Icons.check_circle_rounded,
          label: 'Done',
        ),
        SourceSetupStepStatus.todo => (
          color: AppColors.warning,
          icon: Icons.radio_button_unchecked_rounded,
          label: 'To do',
        ),
        SourceSetupStepStatus.blocked => (
          color: AppColors.textSecondary,
          icon: Icons.lock_outline_rounded,
          label: 'Waiting',
        ),
      };

  @override
  Widget build(BuildContext context) {
    final badge = _badge;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$number. $title',
                  style: AppText.headline.copyWith(fontSize: 15),
                ),
              ),
              Icon(badge.icon, size: 15, color: badge.color),
              const SizedBox(width: 5),
              Text(
                badge.label,
                style: AppText.caption.copyWith(
                  color: badge.color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(body, style: AppText.caption),
          if (child != null) ...[const SizedBox(height: 10), child!],
          Row(
            children: [
              TextButton(onPressed: onAction, child: Text(actionLabel)),
              if (secondaryLabel != null)
                TextButton(
                  onPressed: onSecondary,
                  child: Text(secondaryLabel!),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FallbackRow extends StatelessWidget {
  const _FallbackRow({required this.entry});

  final SourceFallbackEntry entry;

  String get _statusLabel => switch (entry.status) {
    SourceDashboardStatus.healthy => 'Healthy',
    SourceDashboardStatus.slow => 'Slow',
    SourceDashboardStatus.failed => 'Failed',
    SourceDashboardStatus.notChecked => 'Not checked yet',
  };

  String get _trustLabel => switch (entry.trust) {
    SourceTrustLabel.official => 'Official',
    SourceTrustLabel.community => 'Community',
    SourceTrustLabel.unverified => 'Unverified',
  };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Text(
              '${entry.sweepPosition}.',
              style: AppText.caption.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              entry.name,
              style: AppText.body.copyWith(fontSize: 14),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(
            '$_statusLabel · $_trustLabel',
            style: AppText.caption,
          ),
        ],
      ),
    );
  }
}
