import 'package:flutter/material.dart';
import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import 'player_controller.dart';
import 'color_profiles.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_sheets_delay.dart';

/// Play/pause button whose icon MORPHS between play and pause (the YouTube
/// style) instead of a hard swap. Driven by [playing]; sits in a soft ringed
/// circle. Pure UI — [onTap] is the same togglePlay call as before.
/// Soft, rounded play/pause — the stock [AnimatedIcons]
/// morph uses sharp, blocky shapes; the `_rounded` variants have the pill
/// corners we want. Cross-fades + gently scales between the two on toggle.
class SheetSurface extends StatelessWidget {
  const SheetSurface({super.key,     bool blur = true,
    double opacity = 0.75,
    BorderRadius? borderRadius,
    required this.child,
  });
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(24);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        0,
        10,
        MediaQuery.of(context).padding.bottom + 12,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: r,
                  border: Border.all(color: AppColors.hairline),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x66000000),
                      blurRadius: 40,
                      offset: Offset(0, 14),
                    ),
                  ],
                ),
                child: ClipRRect(borderRadius: r, child: child),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
/// Colour-adjustment sheet: quick-preset chips + individual sliders for mpv's
/// video equalizer (brightness/contrast/saturation/gamma/hue, -100..100). Live
/// preview on drag; persists on release.
class ColorSheet extends StatefulWidget {
  const ColorSheet({super.key, required this.controller, required this.onInteract});
  final PlayerCubit controller;
  final VoidCallback onInteract;
  @override
  State<ColorSheet> createState() => ColorSheetState();
}
class ColorSheetState extends State<ColorSheet> {
  late int psB, psC, psS, psG, psH;

  static const quick = [
    'natural',
    'anime',
    'anime_vibrant',
    'vivid',
    'cinema',
    'grayscale',
  ];

  @override
  void initState() {
    super.initState();
    final p = sl<PlaybackPrefs>();
    psB = p.colorBrightness;
    psC = p.colorContrast;
    psS = p.colorSaturation;
    psG = p.colorGamma;
    psH = p.colorHue;
  }

  void applyPreset(ColorProfile prof) {
    widget.controller.applyColorPreset(prof);
    setState(() {
      psB = prof.brightness;
      psC = prof.contrast;
      psS = prof.saturation;
      psG = prof.gamma;
      psH = prof.hue;
    });
    widget.onInteract();
  }

  Widget slider(String label, String prop, int value, ValueChanged<int> set) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: AppText.body),
              Text(
                value > 0 ? '+$value' : '$value',
                style: AppText.body.copyWith(
                  color: value == 0 ? AppColors.textTertiary : AppColors.accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AppColors.accent,
              thumbColor: AppColors.accent,
              inactiveTrackColor: AppColors.textSecondary.withValues(
                alpha: 0.3,
              ),
              overlayColor: AppColors.accent.withValues(alpha: 0.2),
            ),
            child: Slider(
              min: -100,
              max: 100,
              divisions: 200,
              value: value.toDouble(),
              label: '$value',
              onChanged: (v) {
                set(v.round());
                widget.controller.previewColor(prop, v.round());
              },
              onChangeEnd: (v) => widget.controller.setColor(prop, v.round()),
            ),
          ),
        ],
      ),
    );
  }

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
          padding: const EdgeInsets.fromLTRB(20, 4, 12, 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(context.l10n.colour, style: AppText.headline),
              TextButton(
                onPressed: () {
                  widget.controller.resetColor();
                  setState(() => psB = psC = psS = psG = psH = 0);
                  widget.onInteract();
                },
                child: Text(context.l10n.reset),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (final id in quick)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: GestureDetector(
                    onTap: () => applyPreset(ColorProfiles.byId(EntityId(id))),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface2,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Text(
                        ColorProfiles.byId(EntityId(id)).label,
                        style: AppText.body,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
            children: [
              slider(
                context.l10n.brightness,
                'brightness',
                psB,
                (v) => setState(() => psB = v),
              ),
              slider(
                context.l10n.contrast,
                'contrast',
                psC,
                (v) => setState(() => psC = v),
              ),
              slider(
                context.l10n.saturation,
                'saturation',
                psS,
                (v) => setState(() => psS = v),
              ),
              slider(
                context.l10n.gamma,
                'gamma',
                psG,
                (v) => setState(() => psG = v),
              ),
              slider(
                context.l10n.hue,
                'hue',
                psH,
                (v) => setState(() => psH = v),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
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
class SheetColumn extends StatelessWidget {
  const SheetColumn({super.key, required this.header, required this.children});
  final String header;
  final List<Widget> children;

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
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: Text(header, style: AppText.headline),
        ),
        // Cap the list height so a long sheet (e.g. the ~25-language translate
        // list) scrolls instead of overflowing and clipping at whatever fits.
        // Short sheets are shorter than the cap, so shrinkWrap still sizes them
        // to their content and they look/behave exactly as before.
        Flexible(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.6,
            ),
            child: ListView(shrinkWrap: true, children: children),
          ),
        ),
      ],
    );
  }
}
/// Source-picker row label: the provider's per-source name with its resolution
/// appended (e.g. "MovieBox (Hindi Audio) · 1080p"), so the quality shows even
/// when the source carries its own name. Skips a non-resolution quality
/// ("auto"/empty) and never doubles up a resolution the name already contains.
String sourceLabelWithQuality(String label, String? quality) {
  final q = (quality ?? '').trim();
  if (q.isEmpty || q.toLowerCase() == 'auto') return label;
  if (label.toLowerCase().contains(q.toLowerCase())) return label;
  return '$label · $q';
}
class SheetRow extends StatelessWidget {
  const SheetRow({super.key,     required this.label,
    required this.active,
    required this.onTap,
    this.icon,
    this.subtitle,
    this.toggleValue,
    this.loading = false,
    this.onRemove,
    this.onLongPress,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Optional trailing icon (e.g. upload for "Load from file…").
  final IconData? icon;

  /// Optional secondary line under the label — explains what a setting does
  /// (e.g. for jargon like "Audio normalization") so it's self-describing.
  final String? subtitle;

  /// When non-null, the row is a toggle: renders a trailing Switch reflecting
  /// this value (instead of the icon/check), and stays plain (no accent tint).
  final bool? toggleValue;

  /// Show a trailing spinner (e.g. while a font downloads).
  final bool loading;

  /// When non-null the row gets a trailing remove button — used by the fonts
  /// the user added themselves, which are the only rows that can be deleted.
  /// Kept as a button rather than a long-press so it is discoverable.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    // Netflix-style: the selected row is tinted + accent-bold with a trailing
    // check; others are plain.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: Material(
        color: toggleValue == null && active
            ? AppColors.accentSoft
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: AppText.body.copyWith(
                          color: toggleValue == null && active
                              ? AppColors.accent
                              : AppColors.textPrimary,
                          fontWeight: toggleValue == null && active
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: AppText.caption.copyWith(
                            color: AppColors.textSecondary,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (loading)
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.accent,
                    ),
                  )
                else if (toggleValue != null)
                  Switch.adaptive(
                    value: toggleValue!,
                    onChanged: (_) => onTap(),
                    activeThumbColor: AppColors.accent,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  )
                else if (icon != null)
                  Icon(icon, color: AppColors.textSecondary, size: 20)
                else ...[
                  if (active)
                    Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.accent,
                      size: 20,
                    ),
                  if (onRemove != null)
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      // Free localised label so the bare icon isn't silent to
                      // screen readers.
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).deleteButtonTooltip,
                      color: AppColors.textSecondary,
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(),
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      onPressed: onRemove,
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
/// A −/value/+ stepper for a sync delay (subtitle or audio), in 0.25s steps.
/// Holds its own value so the sheet updates live.
class DelayAdjuster extends StatefulWidget {
  const DelayAdjuster({super.key,     required this.label,
    required this.initial,
    required this.onChanged,
    this.sync,
  });
  final String label;
  final Duration initial;
  final ValueChanged<Duration> onChanged;

  /// When set, shows the Aniyomi-style two-tap auto-sync below the stepper.
  /// [capture] records a tap (voice/text) and returns the applied delta (ms)
  /// once both are set; [currentMs] reads the resulting delay; [voiceOn]/
  /// [textOn] report which point is currently captured (for the highlight).
  final ({
    int? Function(bool voice) capture,
    void Function() clear,
    int Function() currentMs,
    bool Function() voiceOn,
    bool Function() textOn,
  })?
  sync;

  @override
  State<DelayAdjuster> createState() => DelayAdjusterState();
}
