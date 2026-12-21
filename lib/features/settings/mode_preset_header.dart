import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../l10n/l10n.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/settings/mode_preset.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';

/// UX1 preset header at the top of Settings, directly under the
/// unified Settings search field. Chips: Sinema / Hemat / Ringan / TV.
/// The active chip is derived from the live prefs (no stored preset
/// name), gated chips are disabled with the reason shown, and the
/// gate is re-read after the confirmation dialog before any write.
class ModePresetHeader extends StatefulWidget {
  const ModePresetHeader({super.key, this.profileStore, this.playback});
  final ViewerProfileStore? profileStore;
  final PlaybackPrefs? playback;
  @override
  State<ModePresetHeader> createState() => _ModePresetHeaderState();
}

String _label(AppLocalizations l10n, ModePreset preset) => switch (preset) {
      ModePreset.cinema => l10n.modePresetCinema,
      ModePreset.saver => l10n.modePresetSaver,
      ModePreset.light => l10n.modePresetLight,
      ModePreset.tv => 'TV',
    };

class _ModePresetHeaderState extends State<ModePresetHeader> {
  ViewerProfileStore get _profiles =>
      widget.profileStore ?? sl<ViewerProfileStore>();
  PlaybackPrefs get _playback => widget.playback ?? sl<PlaybackPrefs>();

  ModePresetBlock? _block(ModePreset p) => modePresetBlock(
        p,
        identityLoaded: _profiles.isLoadedForCurrentUser,
        incognito: IncognitoMode.on,
      );

  Future<void> _tap(ModePreset preset) async {
    if (_block(preset) != null) return;
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.modePresetApplyTitle(_label(l10n, preset)),
            style: AppText.headline),
        content: Text(l10n.modePresetApplyBody, style: AppText.body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.apply),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final block = await applyModePreset(
      preset,
      _playback,
      identityLoaded: _profiles.isLoadedForCurrentUser,
      incognito: IncognitoMode.on,
    );
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          block == null
              ? l10n.modePresetApplied(_label(l10n, preset))
              : l10n.modePresetLocked,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final current = currentModePreset(_playback);
    final anyBlock = ModePreset.values.any((p) => _block(p) != null);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.modePresetTitle, style: AppText.headline),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final preset in ModePreset.values)
                ChoiceChip(
                  label: Text(_label(l10n, preset)),
                  selected: current == preset,
                  onSelected: _block(preset) == null
                      ? (_) => _tap(preset)
                      : null,
                ),
            ],
          ),
          if (anyBlock)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                IncognitoMode.on
                    ? l10n.modePresetIncognito
                    : l10n.modePresetSomeLocked,
                style: AppText.caption,
              ),
            ),
        ],
      ),
    );
  }
}
