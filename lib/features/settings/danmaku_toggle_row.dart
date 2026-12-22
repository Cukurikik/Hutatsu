import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/ui/settings_widgets.dart';
import '../../l10n/l10n.dart';

/// Settings row for the danmaku (scrolling comments) opt-in.
///
/// Default OFF. The switch is disabled in the enable direction while
/// [canEnable] is false (identity not loaded, Kids profile, or
/// incognito — see `danmakuOptInCanEnable`), with a subtitle saying
/// why; a row that is already on stays tappable so it can always be
/// turned back off, gate or no gate. On TV the disabled row is not
/// D-pad focusable (SettingsTile only wraps tappable rows), so focus
/// never lands on a dead control.
class DanmakuToggleRow extends StatelessWidget {
  const DanmakuToggleRow({
    super.key,
    required this.value,
    required this.canEnable,
    required this.onChanged,
    this.sourceAvailable = true,
  });

  /// Current opt-in value.
  final bool value;

  /// Whether turning the opt-in on is allowed in the current state.
  final bool canEnable;

  final ValueChanged<bool> onChanged;

  /// Whether a real danmaku source is registered (AY29). While the
  /// production registry is empty the row declares that honestly
  /// and cannot be turned on — an opt-in that silently shows
  /// nothing would claim a feature that does not exist yet. A row
  /// already on stays tappable so it can always be turned off.
  final bool sourceAvailable;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final enabled = value || (canEnable && sourceAvailable);
    return SettingsTile(
      icon: Icons.comment_outlined,
      title: l10n.danmakuComments,
      subtitle: !sourceAvailable
          ? l10n.danmakuNoSourceSubtitle
          : enabled
          ? l10n.danmakuCommentsSubtitle
          : l10n.danmakuCommentsUnavailableSubtitle,
      subtitleMaxLines: null,
      semanticLabel:
          '${l10n.danmakuComments}: ${value ? l10n.on : l10n.off}',
      onTap: enabled ? () => onChanged(!value) : null,
      trailing: Switch.adaptive(
        value: value,
        onChanged: enabled ? onChanged : null,
        activeTrackColor: AppColors.accent,
        activeThumbColor: AppColors.textPrimary,
        inactiveTrackColor: AppColors.surface2,
        inactiveThumbColor: AppColors.textSecondary,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}
