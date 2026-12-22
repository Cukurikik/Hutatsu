import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/mihon/mihon_extension_service.dart';
import '../../core/mangayomi/mangayomi_cloudflare.dart';
import '../../core/provider/cf_solve_needed.dart';
import '../../core/provider/provider_manager.dart';
import '../../core/repository/source_actions.dart' as source_actions;
import '../../core/repository/source_repository.dart';
import '../../core/theme/app_colors.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Per-source overflow actions shared by Home and the detail source picker.
class SourcePickerRowActions extends StatefulWidget {
  const SourcePickerRowActions({
    super.key,
    required this.sourceId,
    this.onCloudflareSolved,
  });

  final SourceId sourceId;
  final Future<void> Function(SourceId sourceId)? onCloudflareSolved;

  static const Color _cfOrange = Color(0xFFF48120);

  @override
  State<SourcePickerRowActions> createState() =>
      _SourcePickerRowActionsState();
}

class _SourcePickerRowActionsState extends State<SourcePickerRowActions> {
  // Cached in state, not created in build: hasSourceSettings can call
  // into native code, and a rebuild must not re-ask (or flicker the
  // gear away while it waits).
  late Future<bool> _hasSettings;

  SourceId get sourceId => widget.sourceId;

  Future<bool> _check() => source_actions
      .hasSourceSettings(EntityId(widget.sourceId))
      .timeout(const Duration(seconds: 3));

  @override
  void initState() {
    super.initState();
    _hasSettings = _check();
  }

  @override
  void didUpdateWidget(SourcePickerRowActions old) {
    super.didUpdateWidget(old);
    if (old.sourceId != widget.sourceId) _hasSettings = _check();
  }

  @override
  Widget build(BuildContext context) {
    final flaggedUrl = CfSolveNeeded.urlFor(sourceId);
    final solveTarget =
        flaggedUrl ?? sl<SourceRepository>().baseUrlFor(sourceId);
    final showSolve = solveTarget.isNotEmpty;
    final showSignIn = source_actions.webViewUrlFor(sourceId) != null;
    final flagged = flaggedUrl != null;
    final isJs =
        !sourceId.startsWith('ani:') &&
        !sourceId.startsWith('mihon:') &&
        !sourceId.startsWith('cs:') &&
        !sourceId.startsWith('lnr:') &&
        !sourceId.startsWith('tsun:') &&
        !sourceId.startsWith('iread:') &&
        !sourceId.startsWith('kota:') &&
        !sourceId.startsWith('shos:') &&
        !sourceId.startsWith('mg:');

    return FutureBuilder<bool>(
      future: _hasSettings,
      builder: (context, snapshot) {
        final showSettings = snapshot.data == true;
        final checking =
            snapshot.connectionState == ConnectionState.waiting;
        final checkFailed = snapshot.hasError;
        final menuSolve = showSolve && !flagged;
        final hasMenu = menuSolve || showSignIn || showSettings;
        if (!flagged && !hasMenu && !checking && !checkFailed) {
          return const SizedBox.shrink();
        }
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (flagged)
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: context.l10n.solveCloudflare,
                icon: const Badge(
                  backgroundColor: SourcePickerRowActions._cfOrange,
                  smallSize: 8,
                  child: Icon(Icons.shield_rounded, size: 18),
                ),
                color: SourcePickerRowActions._cfOrange,
                onPressed: () => _solveCloudflare(
                  context,
                  EntityId(sourceId),
                  solveTarget,
                  isJs: isJs,
                ),
              ),
            if (checking && !hasMenu)
              const Padding(
                padding: EdgeInsets.all(10),
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            if (checkFailed && !hasMenu)
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: context.l10n.sourceSettingsCheckFailed,
                icon: const Icon(Icons.settings_outlined, size: 18),
                color: AppColors.textSecondary,
                onPressed: () => setState(() => _hasSettings = _check()),
              ),
            if (hasMenu)
              _overflow(
                context,
                EntityId(sourceId),
                solveTarget,
                isJs: isJs,
                showSolve: menuSolve,
                showSignIn: showSignIn,
                showSettings: showSettings,
              ),
          ],
        );
      },
    );
  }

  Widget _overflow(
    BuildContext context,
    EntityId id,
    String solveTarget, {
    required bool isJs,
    required bool showSolve,
    required bool showSignIn,
    required bool showSettings,
  }) => PopupMenuButton<VoidCallback>(
    tooltip: context.l10n.more,
    padding: EdgeInsets.zero,
    icon: const Icon(Icons.more_vert_rounded, size: 18),
    iconColor: AppColors.textSecondary,
    onSelected: (run) => run(),
    itemBuilder: (_) => [
      if (showSolve)
        PopupMenuItem<VoidCallback>(
          value: () => _solveCloudflare(context, id, solveTarget, isJs: isJs),
          child: Text(context.l10n.solveCloudflare),
        ),
      if (showSignIn)
        PopupMenuItem<VoidCallback>(
          value: () => source_actions.openSourceWebView(SourceId(id)),
          child: Text(context.l10n.signInToSource),
        ),
      if (showSettings)
        PopupMenuItem<VoidCallback>(
          value: () => source_actions.openSourceSettings(
            context,
            id,
            sl<SourceRepository>().displayName(SourceId(id)),
          ),
          child: Text(context.l10n.sourceSettings),
        ),
    ],
  );

  Future<void> _solveCloudflare(
    BuildContext context,
    EntityId id,
    String fallbackTarget, {
    required bool isJs,
  }) async {
    final target =
        await sl<SourceRepository>().cfSolveTargetFor(SourceId(id)) ?? fallbackTarget;
    if (target.isEmpty) return;
    if (id.startsWith('mg:')) {
      await MangayomiCloudflare.solve(WebUrl(target));
    } else if (isJs) {
      await sl<ProviderManager>().solveCloudflareForHost(
        HostName(Uri.parse(target).host),
        WebUrl(target),
      );
    } else {
      await MihonExtensionService.solveCloudflare(WebUrl(target));
    }
    await widget.onCloudflareSolved?.call(SourceId(id));
  }
}
