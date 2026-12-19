import 'package:flutter/material.dart';

import '../../core/download/download_size_estimate.dart'
    show formatApproxBytes;
import '../../core/download/metered_download_policy.dart';
import '../../core/download/smart_download.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_focusable.dart';
import '../../l10n/l10n.dart';

/// Cap choices offered in the UI, in GiB. 0 = no limit (never shown as
/// "0 GB"). The planner accepts any byte cap; these are just the steps.
const List<int> smartCapChoicesGb = [0, 1, 2, 5, 10, 20, 50];

int smartCapStepGb(int capBytes, int direction) =>
    smartCapStepBytes(capBytes, direction) ~/
    SmartDownloadPrefs.bytesPerGb;

/// Next cap/budget step in bytes from ANY current value, including
/// off-choice ones an older build or a restore could leave behind:
/// minus goes to the largest choice below the current value (a
/// sub-1GB budget steps down to 0 = off, so it can always be turned
/// off), plus to the smallest choice above it. At the ends it stays.
int smartCapStepBytes(int currentBytes, int direction) {
  final choices = [
    for (final gb in smartCapChoicesGb)
      gb * SmartDownloadPrefs.bytesPerGb,
  ];
  if (direction < 0) {
    var below = 0;
    for (final choice in choices) {
      if (choice < currentBytes) below = choice;
    }
    return below;
  }
  for (final choice in choices) {
    if (choice > currentBytes) return choice;
  }
  return choices.last;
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
    this.meteredPolicy,
    this.onMeteredPolicyChanged,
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

  /// B8 metered policy for manual downloads. Null hides the row (TV
  /// dialog until it is wired there); the phone sheet always passes it.
  final MeteredPolicy? meteredPolicy;
  final ValueChanged<MeteredPolicy>? onMeteredPolicyChanged;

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
    // Exact GiB choices keep the clean "5 GB"; an off-choice value
    // (e.g. a sub-1GB budget) shows its real approximate size —
    // never "0 GB" and never "No limit" while a limit is set.
    String bytesLabel(int bytes) =>
        bytes % SmartDownloadPrefs.bytesPerGb == 0
        ? l10n.smartCapGb(bytes ~/ SmartDownloadPrefs.bytesPerGb)
        : formatApproxBytes(bytes);
    final livePool = poolOf?.call();
    final effectivePoolBytes = livePool?.poolBytes ?? poolBytes;
    final effectivePoolUnknown =
        livePool?.poolUnknownCount ?? poolUnknownCount;
    final effectiveHold = holdOf != null ? holdOf!() : hold;
    final liveBudget = budgetOf?.call();
    final effectiveBudgetUsage = liveBudget?.usageBytes ?? budgetUsageBytes;
    final effectiveBudgetUnknown =
        liveBudget?.unknownCount ?? budgetUnknownCount;
    final budgetRemaining = prefs.clampedBudgetBytes > effectiveBudgetUsage
        ? prefs.clampedBudgetBytes - effectiveBudgetUsage
        : 0;
    // A corrupt stored limit is shown honestly as unknown/held,
    // never as "No limit": the steppers below rewrite it (minus
    // turns it off, plus sets 1 GB), clearing the corrupt flag.
    var budgetLabel = prefs.budgetCorrupt
        ? l10n.smartBudgetCorrupt
        : prefs.clampedBudgetBytes > 0
        ? l10n.smartBudgetUsage(
            formatApproxBytes(effectiveBudgetUsage),
            bytesLabel(prefs.clampedBudgetBytes),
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
    final poolLabel = prefs.capCorrupt
        ? l10n.smartCapCorrupt
        : prefs.clampedCapBytes > 0
        ? l10n.smartPoolUsage(
            formatApproxBytes(effectivePoolBytes),
            bytesLabel(prefs.clampedCapBytes),
          )
        : l10n.smartPoolUsageNoCap(formatApproxBytes(effectivePoolBytes));
    // No hold label while smart downloads are off: nothing is being
    // held, and a stale reason (or an unknown-size fallback) under a
    // disabled toggle only misleads.
    // A corrupt limit is cleared by its stepper, never by
    // deleting a download: when corruption is (part of) why
    // smart is held, the hold label must say so instead of
    // reusing the unknown-size delete-record advice.
    final corruptHoldLabel = prefs.budgetCorrupt
        ? l10n.smartBudgetCorrupt
        : prefs.capCorrupt
        ? l10n.smartCapCorrupt
        : null;
    final holdLabel = !enabled
        ? null
        : switch (effectiveHold) {
            SmartHoldReason.waitingWifi => l10n.smartWaitingWifi,
            SmartHoldReason.storageFull => l10n.smartStorageFull,
            SmartHoldReason.unknownSize =>
              corruptHoldLabel ?? l10n.smartUnknownSize,
            SmartHoldReason.budgetExceeded => l10n.smartBudgetExceeded,
            SmartHoldReason.budgetUnknownSize =>
              corruptHoldLabel ?? l10n.smartBudgetUnknownSize,
            _ => corruptHoldLabel ??
                (effectiveBudgetUnknown > 0 &&
                        prefs.clampedBudgetBytes > 0
                    ? l10n.smartBudgetUnknownSize
                    : effectivePoolUnknown > 0 &&
                          prefs.clampedCapBytes > 0
                    ? l10n.smartUnknownSize
                    : null),
          };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (meteredPolicy != null && onMeteredPolicyChanged != null)
          _stepperRow(
            context,
            title:
                '${l10n.meteredPolicyTitle}: '
                '${switch (meteredPolicy!) {
                  MeteredPolicy.warn => l10n.meteredPolicyWarn,
                  MeteredPolicy.wifiOnly => l10n.meteredPolicyWifiOnly,
                  MeteredPolicy.allow => l10n.meteredPolicyAllow,
                }}',
            subtitle: l10n.meteredPolicySubtitle,
            enabled: true,
            minusKey: const ValueKey('metered-policy-minus'),
            plusKey: const ValueKey('metered-policy-plus'),
            onMinus: meteredPolicy!.index > 0
                ? () => onMeteredPolicyChanged!(
                    MeteredPolicy.values[meteredPolicy!.index - 1],
                  )
                : null,
            onPlus: meteredPolicy!.index < MeteredPolicy.values.length - 1
                ? () => onMeteredPolicyChanged!(
                    MeteredPolicy.values[meteredPolicy!.index + 1],
                  )
                : null,
          ),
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
              '${prefs.capCorrupt ? '?' : prefs.clampedCapBytes == 0 ? l10n.smartNoCap : bytesLabel(prefs.clampedCapBytes)}',
          subtitle: poolLabel,
          enabled: enabled,
          minusKey: const ValueKey('smart-cap-minus'),
          plusKey: const ValueKey('smart-cap-plus'),
          onMinus: prefs.clampedCapBytes > 0 || prefs.capCorrupt
              ? () => onChanged(
                  prefs.copyWith(
                    capBytes: smartCapStepBytes(prefs.clampedCapBytes, -1),
                    capCorrupt: false,
                  ),
                )
              : null,
          onPlus:
              prefs.clampedCapBytes <
                  smartCapChoicesGb.last * SmartDownloadPrefs.bytesPerGb
              ? () => onChanged(
                  prefs.copyWith(
                    capBytes: smartCapStepBytes(prefs.clampedCapBytes, 1),
                    capCorrupt: false,
                  ),
                )
              : null,
        ),
        _stepperRow(
          context,
          title:
              '${l10n.smartBudget}: '
              '${prefs.budgetCorrupt ? '?' : prefs.clampedBudgetBytes == 0 ? l10n.smartNoCap : bytesLabel(prefs.clampedBudgetBytes)}',
          subtitle: budgetLabel,
          enabled: enabled,
          minusKey: const ValueKey('smart-budget-minus'),
          plusKey: const ValueKey('smart-budget-plus'),
          // Any positive budget can step down — a sub-1GB budget
          // steps to 0 (off), never stuck on with a dead minus.
          onMinus: prefs.clampedBudgetBytes > 0 || prefs.budgetCorrupt
              ? () => onChanged(
                  prefs.copyWith(
                    budgetBytes: smartCapStepBytes(
                      prefs.clampedBudgetBytes,
                      -1,
                    ),
                    budgetCorrupt: false,
                  ),
                )
              : null,
          onPlus:
              prefs.clampedBudgetBytes <
                  smartCapChoicesGb.last * SmartDownloadPrefs.bytesPerGb
              ? () => onChanged(
                  prefs.copyWith(
                    budgetBytes: smartCapStepBytes(
                      prefs.clampedBudgetBytes,
                      1,
                    ),
                    budgetCorrupt: false,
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
