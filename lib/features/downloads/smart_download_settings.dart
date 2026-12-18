import 'package:flutter/material.dart';

import '../../core/download/download_size_estimate.dart'
    show formatApproxBytes;
import '../../core/download/smart_download.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_focusable.dart';
import '../../l10n/l10n.dart';

/// Cap choices offered in the UI, in GiB. 0 = no limit (never shown as
/// "0 GB"). The planner accepts any byte cap; these are just the steps.
const List<int> smartCapChoicesGb = [0, 1, 2, 5, 10, 20, 50];

int smartCapStepGb(int capBytes, int direction) {
  final currentGb = capBytes ~/ SmartDownloadPrefs.bytesPerGb;
  var idx = smartCapChoicesGb.indexOf(currentGb);
  if (idx < 0) {
    // A cap set outside the choices (older build): snap to nearest step.
    idx = smartCapChoicesGb.lastIndexWhere((gb) => gb <= currentGb);
    if (idx < 0) idx = 0;
  }
  final next = (idx + direction).clamp(0, smartCapChoicesGb.length - 1);
  return smartCapChoicesGb[next];
}

/// Smart-download settings section (ronde 68), shared by the phone
/// download-settings sheet and the TV dialog. Stateless: the parent owns
/// persistence and calls the service on every change.
///
/// Honest labels: the pool figure is the smart pool only (manual downloads
/// are not counted there), while the budget figure counts ALL downloads
/// (manual included) against the total-storage budget; unknown sizes are
/// called out instead of shown as 0,
/// and the Wi-Fi gate is described as a start gate. Sub-controls stay
/// visible but disabled while the opt-in is off.
class SmartDownloadSettingsSection extends StatelessWidget {
  const SmartDownloadSettingsSection({
    super.key,
    required this.prefs,
    required this.onChanged,
    this.poolBytes = 0,
    this.poolUnknownCount = 0,
    this.budgetUsageBytes = 0,
    this.budgetUnknownCount = 0,
    this.hold,
    this.tv = false,
    this.statusListenable,
    this.poolOf,
    this.budgetOf,
    this.holdOf,
  });

  final SmartDownloadPrefs prefs;
  final ValueChanged<SmartDownloadPrefs> onChanged;
  final int poolBytes;
  final int poolUnknownCount;

  /// Known bytes of ALL downloads (manual + smart) and how many final
  /// sizes are unknown, for the total-storage budget row.
  final int budgetUsageBytes;
  final int budgetUnknownCount;
  final SmartHoldReason? hold;
  final bool tv;

  /// Live status source: when set, the pool/hold labels re-read through
  /// [poolOf]/[holdOf] on every notification instead of freezing at
  /// the snapshot the sheet/dialog opened with.
  final Listenable? statusListenable;
  final ({int poolBytes, int poolUnknownCount}) Function()? poolOf;
  final ({int usageBytes, int unknownCount}) Function()? budgetOf;
  final SmartHoldReason? Function()? holdOf;

  @override
  Widget build(BuildContext context) {
    final listenable = statusListenable;
    if (listenable == null) return _content(context);
    return ListenableBuilder(
      listenable: listenable,
      builder: (context, _) => _content(context),
    );
  }

  Widget _content(BuildContext context) {
    final l10n = context.l10n;
    final enabled = prefs.enabled;
    final capGb = prefs.clampedCapBytes ~/ SmartDownloadPrefs.bytesPerGb;
    final livePool = poolOf?.call();
    final effectivePoolBytes = livePool?.poolBytes ?? poolBytes;
    final effectivePoolUnknown =
        livePool?.poolUnknownCount ?? poolUnknownCount;
    final effectiveHold = holdOf != null ? holdOf!() : hold;
    final budgetGb =
        prefs.clampedBudgetBytes ~/ SmartDownloadPrefs.bytesPerGb;
    final liveBudget = budgetOf?.call();
    final effectiveBudgetUsage = liveBudget?.usageBytes ?? budgetUsageBytes;
    final effectiveBudgetUnknown =
        liveBudget?.unknownCount ?? budgetUnknownCount;
    final budgetRemaining = prefs.clampedBudgetBytes > effectiveBudgetUsage
        ? prefs.clampedBudgetBytes - effectiveBudgetUsage
        : 0;
    var budgetLabel = prefs.clampedBudgetBytes > 0
        ? l10n.smartBudgetUsage(
            formatApproxBytes(effectiveBudgetUsage),
            l10n.smartCapGb(budgetGb),
            formatApproxBytes(budgetRemaining),
          )
        : l10n.smartBudgetUsageNoLimit(
            formatApproxBytes(effectiveBudgetUsage),
          );
    if (effectiveBudgetUnknown > 0) {
      budgetLabel =
          '$budgetLabel \u00b7 '
          '${l10n.smartBudgetUnknown(effectiveBudgetUnknown)}';
    }
    final poolLabel = prefs.clampedCapBytes > 0
        ? l10n.smartPoolUsage(
            formatApproxBytes(effectivePoolBytes),
            l10n.smartCapGb(capGb),
          )
        : l10n.smartPoolUsageNoCap(formatApproxBytes(effectivePoolBytes));
    final holdLabel = switch (effectiveHold) {
      SmartHoldReason.waitingWifi => l10n.smartWaitingWifi,
      SmartHoldReason.storageFull => l10n.smartStorageFull,
      SmartHoldReason.unknownSize => l10n.smartUnknownSize,
      SmartHoldReason.budgetExceeded => l10n.smartBudgetExceeded,
      SmartHoldReason.budgetUnknownSize => l10n.smartBudgetUnknownSize,
      _ => effectiveBudgetUnknown > 0 && prefs.clampedBudgetBytes > 0
          ? l10n.smartBudgetUnknownSize
          : effectivePoolUnknown > 0 && prefs.clampedCapBytes > 0
          ? l10n.smartUnknownSize
          : null,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _toggleRow(
          context,
          key: const ValueKey('smart-enabled'),
          title: l10n.smartDownloads,
          subtitle: l10n.smartDownloadsSubtitle,
          value: enabled,
          onChanged: (v) => onChanged(prefs.copyWith(enabled: v)),
          autofocus: tv,
        ),
        _stepperRow(
          context,
          title: l10n.smartNextCount(prefs.count),
          enabled: enabled,
          minusKey: const ValueKey('smart-count-minus'),
          plusKey: const ValueKey('smart-count-plus'),
          onMinus: prefs.count > SmartDownloadPrefs.countMin
              ? () => onChanged(prefs.copyWith(count: prefs.count - 1))
              : null,
          onPlus: prefs.count < SmartDownloadPrefs.countMax
              ? () => onChanged(prefs.copyWith(count: prefs.count + 1))
              : null,
        ),
        _toggleRow(
          context,
          key: const ValueKey('smart-wifi'),
          title: l10n.smartWifiOnly,
          subtitle: l10n.smartWifiOnlySubtitle,
          value: prefs.wifiOnly,
          onChanged: enabled
              ? (v) => onChanged(prefs.copyWith(wifiOnly: v))
              : null,
        ),
        _stepperRow(
          context,
          title:
              '${l10n.smartStorageCap}: '
              '${prefs.clampedCapBytes == 0 ? l10n.smartNoCap : l10n.smartCapGb(capGb)}',
          subtitle: poolLabel,
          enabled: enabled,
          minusKey: const ValueKey('smart-cap-minus'),
          plusKey: const ValueKey('smart-cap-plus'),
          onMinus: capGb > 0
              ? () => onChanged(
                  prefs.copyWith(
                    capBytes:
                        smartCapStepGb(prefs.clampedCapBytes, -1) *
                        SmartDownloadPrefs.bytesPerGb,
                  ),
                )
              : null,
          onPlus: capGb < smartCapChoicesGb.last
              ? () => onChanged(
                  prefs.copyWith(
                    capBytes:
                        smartCapStepGb(prefs.clampedCapBytes, 1) *
                        SmartDownloadPrefs.bytesPerGb,
                  ),
                )
              : null,
        ),
        _stepperRow(
          context,
          title:
              '${l10n.smartBudget}: '
              '${prefs.clampedBudgetBytes == 0 ? l10n.smartNoCap : l10n.smartCapGb(budgetGb)}',
          subtitle: budgetLabel,
          enabled: enabled,
          minusKey: const ValueKey('smart-budget-minus'),
          plusKey: const ValueKey('smart-budget-plus'),
          onMinus: budgetGb > 0
              ? () => onChanged(
                  prefs.copyWith(
                    budgetBytes:
                        smartCapStepGb(prefs.clampedBudgetBytes, -1) *
                        SmartDownloadPrefs.bytesPerGb,
                  ),
                )
              : null,
          onPlus: budgetGb < smartCapChoicesGb.last
              ? () => onChanged(
                  prefs.copyWith(
                    budgetBytes:
                        smartCapStepGb(prefs.clampedBudgetBytes, 1) *
                        SmartDownloadPrefs.bytesPerGb,
                  ),
                )
              : null,
        ),
        _toggleRow(
          context,
          key: const ValueKey('smart-delete-finished'),
          title: l10n.smartDeleteFinished,
          subtitle: l10n.smartDeleteFinishedSubtitle,
          value: prefs.deleteFinished,
          onChanged: enabled
              ? (v) => onChanged(prefs.copyWith(deleteFinished: v))
              : null,
        ),
        if (holdLabel != null)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 0),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: AppColors.accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    holdLabel,
                    key: const ValueKey('smart-status'),
                    style: AppText.caption.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 0),
          child: Text(l10n.smartLimitsNote, style: AppText.caption),
        ),
      ],
    );
  }

  Widget _toggleRow(
    BuildContext context, {
    required Key key,
    required String title,
    String? subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
    bool autofocus = false,
  }) {
    final row = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 6, 12, 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppText.headline.copyWith(
                    color: onChanged == null
                        ? AppColors.textTertiary
                        : AppColors.textPrimary,
                  ),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(subtitle, style: AppText.caption),
                  ),
              ],
            ),
          ),
          Semantics(
            label: title,
            toggled: value,
            child: Switch.adaptive(
              key: key,
              value: value,
              activeThumbColor: AppColors.accent,
              onChanged: tv ? null : onChanged,
            ),
          ),
        ],
      ),
    );
    if (!tv) return row;
    // TV: the whole row is the D-pad target; OK toggles. A disabled row
    // (opt-in off) is not focusable, so focus never lands on a dead end.
    if (onChanged == null) return row;
    return TvFocusable(
      autofocus: autofocus,
      semanticLabel: title,
      onTap: () => onChanged(!value),
      child: row,
    );
  }

  Widget _stepperRow(
    BuildContext context, {
    required String title,
    String? subtitle,
    required bool enabled,
    required Key minusKey,
    required Key plusKey,
    required VoidCallback? onMinus,
    required VoidCallback? onPlus,
  }) {
    Widget button(Key key, IconData icon, VoidCallback? onTap, String label) {
      final child = Padding(
        padding: const EdgeInsets.all(8),
        child: Icon(
          icon,
          size: 22,
          color: onTap == null
              ? AppColors.textTertiary
              : AppColors.textPrimary,
        ),
      );
      if (tv) {
        if (onTap == null) return child;
        return TvFocusable(
          key: key,
          semanticLabel: label,
          onTap: onTap,
          child: child,
        );
      }
      return IconButton(
        key: key,
        tooltip: label,
        onPressed: onTap,
        icon: Icon(icon, size: 22),
        color: AppColors.textPrimary,
        disabledColor: AppColors.textTertiary,
      );
    }

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 6, 12, 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppText.headline.copyWith(
                    color: enabled
                        ? AppColors.textPrimary
                        : AppColors.textTertiary,
                  ),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(subtitle, style: AppText.caption),
                  ),
              ],
            ),
          ),
          button(
            minusKey,
            Icons.remove_circle_outline_rounded,
            enabled ? onMinus : null,
            '$title -',
          ),
          button(
            plusKey,
            Icons.add_circle_outline_rounded,
            enabled ? onPlus : null,
            '$title +',
          ),
        ],
      ),
    );
  }
}
