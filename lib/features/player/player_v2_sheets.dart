import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import 'player_ab_repeat.dart';
import 'player_audio_eq.dart';
import 'player_speed.dart';

/// A sheet whose options are one wrapping row of chips rather than a vertical
/// list. For short lists of short values — the kind where a full-height list
/// costs the whole screen for six words. Same grab handle and header as
/// [SheetColumn] so the two read as the same family.
class SheetChips extends StatelessWidget {
  const SheetChips({super.key,     required this.header,
    required this.labels,
    required this.selected,
    required this.onSelect,
  });

  final String header;
  final List<String> labels;
  final int selected; // -1 = nothing matches
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.surface2,
                borderRadius: BorderRadius.circular(2),
              ),
              child: const SizedBox(width: 36, height: 4),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
          child: Text(header, style: AppText.headline),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < labels.length; i++)
                Material(
                  color: i == selected ? AppColors.accent : Colors.transparent,
                  shape: StadiumBorder(
                    side: i == selected
                        ? BorderSide.none
                        : BorderSide(
                            color: Colors.white.withValues(alpha: 0.16),
                          ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onSelect(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Text(
                        labels[i],
                        style: AppText.body.copyWith(
                          color: i == selected
                              ? Colors.white
                              : AppColors.textSecondary,
                          fontWeight: i == selected
                              ? FontWeight.w700
                              : FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Player v2 phone sheets: fine speed, 10-band EQ, A–B repeat. All three
/// apply live (no Apply button) and are reachable from the More panel and,
/// once placed, from the arrangeable control bars.

/// Speed presets + a fine slider. Chips keep the old one-tap behaviour;
/// dragging the slider applies live and persists on release, quantized to
/// 0.05× so prefs, chip highlight and mpv rate agree.
class SpeedSheet extends StatefulWidget {
  const SpeedSheet({
    super.key,
    required this.currentRate,
    required this.onSelect,
    this.onFineSelect,
  });

  final double currentRate;

  /// Preset chip picked.
  final ValueChanged<double> onSelect;

  /// Fine slider released. Separate from [onSelect] so releasing the
  /// slider exactly on a preset value does not close the sheet.
  final ValueChanged<double>? onFineSelect;

  static const List<double> presets = [
    0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0,
  ];

  @override
  State<SpeedSheet> createState() => _SpeedSheetState();
}

class _SpeedSheetState extends State<SpeedSheet> {
  late double _rate = quantizeSpeed(widget.currentRate);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetChips(
          header: l10n.playbackSpeed,
          labels: [
            for (final r in SpeedSheet.presets)
              r == 1.0 ? l10n.normalSpeed : '${r}x',
          ],
          selected: SpeedSheet.presets.indexWhere(
            (r) => (widget.currentRate - r).abs() < 0.01,
          ),
          onSelect: (i) => widget.onSelect(SpeedSheet.presets[i]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Row(
            children: [
              Text(l10n.fineSpeed, style: AppText.body),
              const Spacer(),
              Text(
                formatSpeed(_rate),
                style: AppText.body.copyWith(
                  color: AppColors.accent,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: Semantics(
            label: l10n.fineSpeed,
            value: formatSpeed(_rate),
            child: Slider(
              min: kSpeedSliderMin,
              max: kSpeedSliderMax,
              divisions:
                  ((kSpeedSliderMax - kSpeedSliderMin) / kSpeedStep).round(),
              value: _rate,
              onChanged: (v) => setState(() => _rate = quantizeSpeed(v)),
              onChangeEnd: (v) =>
                  (widget.onFineSelect ?? widget.onSelect)(quantizeSpeed(v)),
            ),
          ),
        ),
      ],
    );
  }
}

/// 10-band EQ: preset chips, one slider row per band, enable switch.
/// Sliders apply on release (one af-chain write per adjustment, not per
/// frame) and any manual move switches the preset to Custom.
class EqSheet extends StatefulWidget {
  const EqSheet({
    super.key,
    required this.initialGains,
    required this.initialEnabled,
    required this.onBand,
    required this.onPreset,
    required this.onEnabled,
  });

  final List<double> initialGains;
  final bool initialEnabled;
  final void Function(int band, double gainDb) onBand;
  final ValueChanged<String> onPreset;
  final ValueChanged<bool> onEnabled;

  @override
  State<EqSheet> createState() => _EqSheetState();
}

class _EqSheetState extends State<EqSheet> {
  late List<double> _gains = [...widget.initialGains];
  late bool _enabled = widget.initialEnabled;

  String _presetLabel(BuildContext context, String id) {
    final l10n = context.l10n;
    return switch (id) {
      'flat' => l10n.eqPresetFlat,
      'bass' => l10n.eqPresetBass,
      'voice' => l10n.eqPresetVoice,
      'treble' => l10n.eqPresetTreble,
      'night' => l10n.eqPresetNight,
      'anime' => l10n.eqPresetAnime,
      _ => l10n.eqPresetCustom,
    };
  }

  String _bandLabel(int hz) =>
      hz >= 1000 ? '${hz ~/ 1000}k' : '$hz';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final presetId = eqPresetIdFor(_gains);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetChips(
              header: l10n.audioEqualizer,
              labels: [
                for (final p in kEqPresets) _presetLabel(context, p.id),
                if (presetId == 'custom') _presetLabel(context, 'custom'),
              ],
              selected: kEqPresets.indexWhere((p) => p.id == presetId),
              onSelect: (i) {
                if (i >= kEqPresets.length) return;
                final preset = kEqPresets[i];
                setState(() {
                  _gains = [...preset.gains];
                  _enabled = preset.id != 'flat';
                });
                widget.onPreset(preset.id);
              },
            ),
            SwitchListTile(
              title: Text(l10n.audioEqualizer, style: AppText.body),
              value: _enabled,
              onChanged: (v) {
                setState(() => _enabled = v);
                widget.onEnabled(v);
              },
            ),
            for (var i = 0; i < kEqBandFrequencies.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    SizedBox(
                      width: 36,
                      child: Text(
                        _bandLabel(kEqBandFrequencies[i]),
                        style: AppText.caption,
                      ),
                    ),
                    Expanded(
                      child: Semantics(
                        label:
                            '${l10n.audioEqualizer} ${_bandLabel(kEqBandFrequencies[i])} Hz',
                        value: '${_gains[i]} dB',
                        child: Slider(
                          min: kEqMinGainDb,
                          max: kEqMaxGainDb,
                          divisions: 48,
                          value: _gains[i],
                          onChanged: _enabled
                              ? (v) => setState(
                                  () => _gains[i] = sanitiseEqGain(v),
                                )
                              : null,
                          onChangeEnd: _enabled
                              ? (v) => widget.onBand(i, v)
                              : null,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 44,
                      child: Text(
                        '${_gains[i] > 0 ? '+' : ''}${_gains[i] == _gains[i].roundToDouble() ? _gains[i].round() : _gains[i]} dB',
                        style: AppText.caption.copyWith(
                          fontFeatures: const [
                            FontFeature.tabularFigures(),
                          ],
                        ),
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

/// A–B repeat sheet: shows the armed range and the one next action.
/// The control itself cycles off → A → B → off; this sheet is the
/// discoverable surface (More panel) with the same cycle plus Clear.
class AbRepeatSheet extends StatelessWidget {
  const AbRepeatSheet({
    super.key,
    required this.abRepeat,
    required this.onCycle,
  });

  final ValueListenable<AbRepeat> abRepeat;
  final VoidCallback onCycle;

  static String _fmtDur(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ValueListenableBuilder<AbRepeat>(
      valueListenable: abRepeat,
      builder: (context, ab, _) {
        final status = switch (ab.phase) {
          AbRepeatPhase.off => l10n.abRepeatOff,
          AbRepeatPhase.aSet =>
            '${l10n.abRepeatStartSet} · ${_fmtDur(ab.start)}',
          AbRepeatPhase.active =>
            '${_fmtDur(ab.start)} – ${_fmtDur(ab.end)}'
                '${ab.loops > 0 ? ' · ${l10n.abRepeatLoops(ab.loops)}' : ''}',
        };
        final action = switch (ab.phase) {
          AbRepeatPhase.off => l10n.abRepeatSetStart,
          AbRepeatPhase.aSet => l10n.abRepeatSetEnd,
          AbRepeatPhase.active => l10n.abRepeatClear,
        };
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Text(l10n.abRepeat, style: AppText.headline),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                status,
                style: AppText.body.copyWith(
                  color: ab.isActive
                      ? AppColors.accent
                      : AppColors.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: FilledButton(
                onPressed: onCycle,
                child: Text(action),
              ),
            ),
          ],
        );
      },
    );
  }
}
