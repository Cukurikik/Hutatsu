import 'package:flutter/material.dart';

import '../../core/hutatsu_plugin/hutatsu_plugin.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';

/// Status executor deklaratif satu ekstensi, jujur:
/// menampilkan status nyata executor (idle/running/
/// succeeded/failed/blocked), operasi terakhir, jumlah
/// item terakhir, dan catatan bahwa hanya rencana
/// deklaratif terverifikasi yang dijalankan — kode pihak
/// ketiga arbitrer tidak pernah dijalankan. Widget ini
/// tidak memulai operasi apa pun; ia hanya membaca status.
class HutatsuPluginExecutorStatusCard extends StatefulWidget {
  const HutatsuPluginExecutorStatusCard({
    super.key,
    required this.executor,
  });

  final HutatsuPluginExecutor executor;

  @override
  State<HutatsuPluginExecutorStatusCard> createState() =>
      _HutatsuPluginExecutorStatusCardState();
}

class _HutatsuPluginExecutorStatusCardState
    extends State<HutatsuPluginExecutorStatusCard> {
  @override
  void initState() {
    super.initState();
    widget.executor.addListener(_onStatusChanged);
  }

  @override
  void didUpdateWidget(HutatsuPluginExecutorStatusCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.executor != widget.executor) {
      oldWidget.executor.removeListener(_onStatusChanged);
      widget.executor.addListener(_onStatusChanged);
    }
  }

  @override
  void dispose() {
    widget.executor.removeListener(_onStatusChanged);
    super.dispose();
  }

  void _onStatusChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final executor = widget.executor;
    final plan = executor.plan;
    final statusLabel = switch (executor.status) {
      HutatsuPluginExecutorStatus.idle => l10n.pluginExecutorStatusIdle,
      HutatsuPluginExecutorStatus.running =>
        l10n.pluginExecutorStatusRunning,
      HutatsuPluginExecutorStatus.succeeded =>
        l10n.pluginExecutorStatusSucceeded,
      HutatsuPluginExecutorStatus.failed =>
        l10n.pluginExecutorStatusFailed,
      HutatsuPluginExecutorStatus.blocked =>
        l10n.pluginExecutorStatusBlocked,
    };
    final operationLabel = switch (executor.lastOperation) {
      HutatsuPluginOperationKind.search =>
        l10n.pluginExecutorOperationSearch,
      HutatsuPluginOperationKind.detail =>
        l10n.pluginExecutorOperationDetail,
      HutatsuPluginOperationKind.episodes =>
        l10n.pluginExecutorOperationEpisodes,
      null => null,
    };
    return Semantics(
      label: '${l10n.pluginExecutorTitle}: $statusLabel',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surface2,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    _statusIcon(executor.status),
                    color: AppColors.textSecondary,
                    size: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l10n.pluginExecutorTitle,
                      style: AppText.headline,
                    ),
                  ),
                  Text(statusLabel, style: AppText.caption),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${plan.pluginId} · ${plan.version}',
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              if (operationLabel != null) ...[
                const SizedBox(height: 4),
                Text(
                  '${l10n.pluginExecutorLastOperation}: '
                  '$operationLabel · ${executor.lastItemCount}',
                  style: AppText.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                l10n.pluginExecutorDeclarativeOnly,
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _statusIcon(HutatsuPluginExecutorStatus status) {
    return switch (status) {
      HutatsuPluginExecutorStatus.idle => Icons.extension_outlined,
      HutatsuPluginExecutorStatus.running => Icons.sync_rounded,
      HutatsuPluginExecutorStatus.succeeded =>
        Icons.check_circle_outline_rounded,
      HutatsuPluginExecutorStatus.failed => Icons.error_outline_rounded,
      HutatsuPluginExecutorStatus.blocked => Icons.block_rounded,
    };
  }
}
