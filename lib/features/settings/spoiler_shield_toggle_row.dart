import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/ui/settings_widgets.dart';
import '../../l10n/l10n.dart';

/// Settings row for the spoiler shield opt-in (Appearance).
///
/// Default OFF. The switch is disabled while [canToggle] is false
/// (identity not loaded — the per-profile preference must never be
/// written into the wrong bucket), with a subtitle saying why; a row
/// that is already on stays tappable so it can always be turned back
/// off. Kids profiles may toggle (the shield is protective) and
/// incognito toggles session-only — both handled by the caller.
class SpoilerShieldToggleRow extends StatelessWidget {
  const SpoilerShieldToggleRow({
    super.key,
    required this.value,
    required this.canToggle,
    required this.onChanged,
  });

  final bool value;
  final bool canToggle;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final enabled = value || canToggle;
    return SettingsTile(
      icon: Icons.visibility_off_outlined,
      title: l10n.spoilerShield,
      subtitle: enabled
          ? l10n.spoilerShieldSubtitle
          : l10n.spoilerShieldUnavailableSubtitle,
      subtitleMaxLines: null,
      semanticLabel: '${l10n.spoilerShield}: ${value ? l10n.on : l10n.off}',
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
