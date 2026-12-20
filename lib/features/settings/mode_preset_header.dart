import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/settings/mode_preset.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';

/// UX1 preset header at the top of Settings, directly under the
/// unified Settings search field. Chips: Sinema / Hemat / Anak / TV.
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

const _labels = <ModePreset, String>{
  ModePreset.cinema: 'Sinema',
  ModePreset.saver: 'Hemat',
  ModePreset.kids: 'Anak',
  ModePreset.tv: 'TV',
};

class _ModePresetHeaderState extends State<ModePresetHeader> {
  ViewerProfileStore get _profiles =>
      widget.profileStore ?? sl<ViewerProfileStore>();
  PlaybackPrefs get _playback => widget.playback ?? sl<PlaybackPrefs>();

  ModePresetBlock? _block(ModePreset p) => modePresetBlock(
        p,
        identityLoaded: _profiles.isLoadedForCurrentUser,
        actorIsKids: _profiles.activeProfile.isKids,
        incognito: IncognitoMode.on,
      );

  Future<void> _tap(ModePreset preset) async {
    if (_block(preset) != null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Mode ${_labels[preset]}', style: AppText.headline),
        content: Text(
          'Apply this preset to playback quality, autoplay, trailer '
          'and seek settings? Individual rows can still be changed '
          'afterwards.',
          style: AppText.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final block = await applyModePreset(
      preset,
      _playback,
      identityLoaded: _profiles.isLoadedForCurrentUser,
      actorIsKids: _profiles.activeProfile.isKids,
      incognito: IncognitoMode.on,
    );
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          block == null
              ? 'Mode ${_labels[preset]} applied'
              : 'Mode preset is locked for this profile',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = currentModePreset(_playback);
    final anyBlock = ModePreset.values.any((p) => _block(p) != null);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Mode preset', style: AppText.headline),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final preset in ModePreset.values)
                ChoiceChip(
                  label: Text(_labels[preset]!),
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
                    ? 'Presets are not saved in incognito.'
                    : 'Some presets are locked for this profile.',
                style: AppText.caption,
              ),
            ),
        ],
      ),
    );
  }
}
