import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/data_saver_prefs.dart';
import '../../core/ui/settings_widgets.dart';
import '../../l10n/l10n.dart';

/// T8 — the one global Data Saver switch. The rows under it spell out
/// exactly what the switch caps, so nobody has to guess; the saved
/// per-surface preferences underneath are never rewritten, and
/// turning Data Saver off restores them as they were.
class DataSaverSettingsScreen extends StatefulWidget {
  const DataSaverSettingsScreen({super.key});

  @override
  State<DataSaverSettingsScreen> createState() =>
      _DataSaverSettingsScreenState();
}

class _DataSaverSettingsScreenState extends State<DataSaverSettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final on = DataSaverPrefs.enabled;
    final effects = <(IconData, String)>[
      (Icons.high_quality_outlined, l10n.dataSaverEffectQuality),
      (Icons.bolt_outlined, l10n.dataSaverEffectPrefetch),
      (Icons.image_outlined, l10n.dataSaverEffectImages),
      (Icons.wifi_outlined, l10n.dataSaverEffectDownloads),
      (Icons.movie_outlined, l10n.dataSaverEffectTrailer),
    ];
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar(l10n.dataSaver),
      body: ListView(
        padding: const EdgeInsets.only(top: 4, bottom: 28),
        children: [
          SettingsSectionLabel(l10n.dataSection),
          SettingsCard(
            children: [
              SwitchListTile.adaptive(
                value: on,
                onChanged: (v) async {
                  await DataSaverPrefs.setEnabled(v);
                  if (mounted) setState(() {});
                },
                activeTrackColor: AppColors.accent,
                activeThumbColor: AppColors.textPrimary,
                inactiveTrackColor: AppColors.surface2,
                inactiveThumbColor: AppColors.textSecondary,
                contentPadding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                secondary: const Icon(
                  Icons.data_saver_on_outlined,
                  color: AppColors.textSecondary,
                  size: 22,
                ),
                title: Text(
                  l10n.dataSaver,
                  style: AppText.headline.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w500,
                    fontSize: 15,
                  ),
                ),
                subtitle: Text(
                  l10n.dataSaverSubtitle,
                  style: AppText.caption,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: Text(l10n.dataSaverBlurb, style: AppText.caption),
          ),
          SettingsCard(
            children: [
              for (final (icon, label) in effects)
                ListTile(
                  contentPadding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                  leading: Icon(
                    icon,
                    color: on
                        ? AppColors.accent
                        : AppColors.textTertiary,
                    size: 22,
                  ),
                  title: Text(
                    label,
                    style: AppText.body.copyWith(
                      color: on
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                      fontSize: 14,
                    ),
                  ),
                  trailing: Icon(
                    on
                        ? Icons.check_circle_rounded
                        : Icons.circle_outlined,
                    color: on
                        ? AppColors.accent
                        : AppColors.textTertiary,
                    size: 20,
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: Text(l10n.dataSaverManualNote, style: AppText.caption),
          ),
        ],
      ),
    );
  }
}
