import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import 'subtitle_style.dart';
import '../../core/theme/subtitle_font_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/app_mode.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/tv/tv_focusable.dart';
import 'player_controller.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_sheets_audio.dart';
import 'player_sheets_online.dart';
import 'player_sheets_color.dart';
import 'player_sheets_delay.dart';

class SubtitleStyleSheetState extends State<SubtitleStyleSheet> {
  PlaybackPrefs get psPrefs => sl<PlaybackPrefs>();

  /// Fresh fail-closed write gate (UX13): identity must be loaded for the
  /// current user, the active profile must not be Kids, and incognito must
  /// be off. Anything unknown reads as blocked, never as allowed.
  bool get styleWriteAllowed {
    final profiles = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    return subtitleStyleWriteAllowed(
      identityLoaded: profiles?.isLoadedForCurrentUser ?? false,
      isKidsProfile: profiles?.activeProfile.isKids ?? true,
      incognito: IncognitoMode.on,
    );
  }

  /// Which fonts are usable now (Default/bundled/downloaded). A font that isn't
  /// downloaded yet is fetched on tap. Populated in [initState].
  final Map<String, bool> fontAvailable = {};

  /// Fonts currently downloading — their row shows a spinner.
  final Set<String> downloading = {};

  @override
  void initState() {
    super.initState();
    () async {
      // Only the player registers cached fonts on start, so opening this from
      // Settings would preview every already-cached font in the default one.
      await SubtitleFontService.instance.registerCached();
      for (final f in kBundledSubtitleFonts) {
        if (f.isEmpty) continue;
        fontAvailable[f] = await SubtitleFontService.instance.isAvailable(f);
      }
      if (mounted) setState(() {});
    }();
  }

  /// Fonts the user added themselves, family → filename. Read fresh each build
  /// so adding or removing one updates the list without extra bookkeeping.
  ///
  /// Built-in families are filtered out: addCustomFont never stores one
  /// (it renumbers to `Name (2)`), so an entry keyed by one can only
  /// arrive from a backup/sync, and listing it would show a duplicate
  /// row under the built-in row above (both active, with a remove
  /// action for a built-in). The stored map is left alone.
  Map<String, String> get customFonts => {
        for (final e in psPrefs.customSubtitleFonts.entries)
          if (!kBundledSubtitleFonts.contains(e.key)) e.key: e.value,
      };

  /// Pick a .ttf/.otf/.ttc and add it. The family is read out of the file, so the
  /// name shown here is the one libass will match on.
  Future<void> addCustomFont() async {
    if (!styleWriteAllowed) return;
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['ttf', 'otf', 'ttc'],
      );
      final path = picked?.path;
      if (path == null) return;
      final family = await SubtitleFontService.instance.addCustomFont(path);
      if (!mounted) return;
      if (family == null) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text(context.l10n.couldntAddFont)));
        return;
      }
      // Select it straight away — picking a font you just added and having
      // nothing change would read as a failure.
      await psApply(() => psPrefs.setSubtitleFont(family));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text(context.l10n.couldntAddFont)));
      }
    }
  }

  /// Remove a custom font. [SubtitleFontService.removeCustomFont] also resets
  /// the selection when the removed font was the active one, so the sheet just
  /// has to re-read and re-apply.
  Future<void> removeCustomFont(String family) async {
    if (!styleWriteAllowed) return;
    await SubtitleFontService.instance.removeCustomFont(family);
    if (!mounted) return;
    await psApply(() async {});
  }

  /// Apply a font — downloading it first (with a spinner on its row) if it
  /// isn't cached yet.
  Future<void> pickFont(String f) async {
    if (!styleWriteAllowed) return;
    if (f.isNotEmpty && !(fontAvailable[f] ?? true)) {
      if (downloading.contains(f)) return; // already fetching
      setState(() => downloading.add(f));
      final ok = await SubtitleFontService.instance.ensure(f);
      if (!mounted) return;
      setState(() {
        downloading.remove(f);
        fontAvailable[f] = ok;
      });
      if (!ok) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(context.l10n.couldntDownloadFile(f))),
        );
        return;
      }
    }
    await psApply(() => psPrefs.setSubtitleFont(f));
  }

  // Text-colour swatches, stored as #RRGGBBAA (opaque).
  static const List<String> colorHexes = [
    '#FFFFFFFF',
    '#FFFF00FF',
    '#00E5FFFF',
    '#7CFC00FF',
    '#FF6B6BFF',
    '#000000FF',
  ];
  Future<void> psApply(Future<void> Function() mutate) async {
    // Re-checked fresh on every change: profile/incognito can flip while
    // the sheet is open, and a blocked change must not write, re-apply to
    // the player, or notify listeners.
    if (!styleWriteAllowed) return;
    await mutate();
    await widget.controller?.applySubtitleStyle();
    await widget.onStyleChanged?.call();
    if (mounted) setState(() {});
    widget.onInteract();
  }

  /// Reset every subtitle-style pref to its default value.
  Future<void> resetToDefault() => psApply(() async {
    await psPrefs.setSubtitleFont('');
    await psPrefs.setSubtitleColorHex('#FFFFFFFF');
    await psPrefs.setSubtitleTextOpacity(1.0);
    await psPrefs.setSubtitleOutlineType('soft');
    await psPrefs.setSubtitleOutlineColorHex('#000000FF');
    await psPrefs.setSubtitleOutlineWidth(2.0);
    await psPrefs.setSubtitleBgOpacity(0.0);
    await psPrefs.setSubtitlePosition(95);
    await psPrefs.setSubtitleScale(1.0);
  });

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height;
    final font = psPrefs.subtitleFont;
    final colorHex = psPrefs.subtitleColorHex.toUpperCase();
    final size = psPrefs.subtitleScale;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10),
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
            child: Text(context.l10n.subtitleStyle, style: AppText.headline),
          ),
          // Live WYSIWYG preview — pinned above the scrolling controls and
          // built with the SAME style builder + position mapping as the
          // real overlay (UX13), so size/colour/background/position all
          // move truthfully while a slider below is dragged.
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
            child: SubtitleStylePreview(
              prefs: psPrefs,
              sampleText: context.l10n.theQuickBrownFox,
            ),
          ),
          if (!styleWriteAllowed)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Row(
                children: [
                  const Icon(
                    Icons.lock_outline_rounded,
                    size: 16,
                    color: AppColors.textTertiary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.l10n.subtitleStyleLocked,
                      style: AppText.caption.copyWith(
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Flexible(
            child: ExcludeFocus(
              excluding: !styleWriteAllowed,
              child: IgnorePointer(
                ignoring: !styleWriteAllowed,
                child: Opacity(
                  opacity: styleWriteAllowed ? 1 : 0.45,
                  child: ListView(
              shrinkWrap: true,
              children: [
                SheetSectionHeader(context.l10n.font),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: h * 0.28),
                  child: ListView(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    children: [
                      for (final f in kBundledSubtitleFonts)
                        SheetRow(
                          label: f.isEmpty ? context.l10n.defaultLabel : f,
                          subtitle: downloading.contains(f)
                              ? context.l10n.downloading
                              : ((fontAvailable[f] ?? true)
                                    ? null
                                    : context.l10n.tapToDownloadFont),
                          loading: downloading.contains(f),
                          active: font == f,
                          onTap: () => pickFont(f),
                        ),
                      // The user's own fonts. Always local, so they skip the
                      // download/availability dance entirely.
                      for (final f in customFonts.keys)
                        SheetRow(
                          label: f,
                          active: font == f,
                          onTap: () => pickFont(f),
                          onRemove: () => removeCustomFont(f),
                        ),
                      SheetRow(
                        label: context.l10n.addFont,
                        icon: Icons.upload_file,
                        active: false,
                        onTap: addCustomFont,
                      ),
                    ],
                  ),
                ),
                SheetSectionHeader(context.l10n.textColour),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final hex in colorHexes)
                        ColorSwatch(
                          color: colorFromHex(hex),
                          label: subtitleColourLabel(context.l10n, hex),
                          active: colorHex == hex,
                          onTap: () =>
                              psApply(() => psPrefs.setSubtitleColorHex(hex)),
                        ),
                    ],
                  ),
                ),
                SheetSectionHeader(context.l10n.textOpacity),
                SliderRow(
                  value: psPrefs.subtitleTextOpacity,
                  min: 0.1,
                  max: 1,
                  divisions: 9,
                  label: '${(psPrefs.subtitleTextOpacity * 100).round()}%',
                  onChanged: (v) =>
                      psApply(() => psPrefs.setSubtitleTextOpacity(v)),
                ),
                SheetSectionHeader(context.l10n.outlineStyle),
                // Subtitles that carry their own styling (.ass signs, karaoke)
                // keep it while styled subtitles are on — that is the whole
                // point of that switch — so say so here rather than let this
                // sheet look broken for those tracks.
                if (psPrefs.styledSubtitles)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                    child: Text(
                      context.l10n.ownStylingKept,
                      style: AppText.caption.copyWith(
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ),
                for (final (id, _) in kSubtitleOutlineTypes)
                  SheetRow(
                    label: subtitleOutlineLabel(context.l10n, EntityId(id)),
                    active: psPrefs.subtitleOutlineType == id,
                    onTap: () =>
                        psApply(() => psPrefs.setSubtitleOutlineType(id)),
                  ),
                SheetSectionHeader(context.l10n.outlineColour),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final hex in colorHexes)
                        ColorSwatch(
                          color: colorFromHex(hex),
                          label: subtitleColourLabel(context.l10n, hex),
                          active:
                              psPrefs.subtitleOutlineColorHex.toUpperCase() ==
                              hex,
                          onTap: () => psApply(
                            () => psPrefs.setSubtitleOutlineColorHex(hex),
                          ),
                        ),
                    ],
                  ),
                ),
                SheetSectionHeader(context.l10n.outlineWidth),
                SliderRow(
                  value: psPrefs.subtitleOutlineWidth,
                  min: 0,
                  max: 8,
                  divisions: 16,
                  label: psPrefs.subtitleOutlineWidth.toStringAsFixed(1),
                  onChanged: (v) =>
                      psApply(() => psPrefs.setSubtitleOutlineWidth(v)),
                ),
                SheetSectionHeader(context.l10n.background),
                SliderRow(
                  value: psPrefs.subtitleBgOpacity,
                  min: 0,
                  max: 1,
                  divisions: 10,
                  label: '${(psPrefs.subtitleBgOpacity * 100).round()}%',
                  onChanged: (v) =>
                      psApply(() => psPrefs.setSubtitleBgOpacity(v)),
                ),
                SheetSectionHeader(context.l10n.positionLabel),
                SliderRow(
                  value: psPrefs.subtitlePosition.toDouble(),
                  min: 0,
                  max: 100,
                  divisions: 100,
                  label:
                      '${psPrefs.subtitlePosition}% · ${psPrefs.subtitlePosition >= 50 ? context.l10n.positionBottom : context.l10n.positionTop}',
                  onChanged: (v) =>
                      psApply(() => psPrefs.setSubtitlePosition(v.round())),
                ),
                SheetSectionHeader(context.l10n.subtitleSize),
                SliderRow(
                  value: size.clamp(0.25, 5.0),
                  min: 0.25,
                  max: 5.0,
                  divisions: 95,
                  label: '${(size * 100).round()}%',
                  onChanged: (v) => psApply(() => psPrefs.setSubtitleScale(v)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: OutlinedButton.icon(
                    onPressed: resetToDefault,
                    icon: const Icon(Icons.restart_alt_rounded, size: 19),
                    label: Text(context.l10n.resetToDefault),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: BorderSide(color: AppColors.hairline),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                  ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Color colorFromHex(String hex) {
    // Stored as #RRGGBBAA → Flutter wants 0xAARRGGBB.
    final h = hex.replaceFirst('#', '');
    if (h.length != 8) return Colors.white;
    final rgb = h.substring(0, 6);
    final a = h.substring(6, 8);
    return Color(int.parse('$a$rgb', radix: 16));
  }
}
/// A circular colour swatch with a label, accent-ringed when active.
class ColorSwatch extends StatelessWidget {
  const ColorSwatch({super.key,     required this.color,
    required this.label,
    required this.active,
    required this.onTap,
  });
  final Color color;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: active ? AppColors.accent : AppColors.hairline,
              width: active ? 3 : 1,
            ),
          ),
          child: active
              ? Icon(
                  Icons.check_rounded,
                  size: 18,
                  color: color.computeLuminance() > 0.5
                      ? Colors.black
                      : Colors.white,
                )
              : null,
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: AppText.caption.copyWith(
            color: active ? AppColors.accent : AppColors.textSecondary,
          ),
        ),
      ],
    );
    // TV: GestureDetector isn't D-pad focusable, so colours can't be selected.
    // Wrap in TvFocusable (OK selects, shows a focus ring). Mobile keeps the tap.
    if (sl<AppMode>().isTv) {
      return TvFocusable(onTap: onTap, child: content);
    }
    return GestureDetector(onTap: onTap, child: content);
  }
}
/// A labelled slider row used inside the Subtitle-style sheet.
class SliderRow extends StatelessWidget {
  const SliderRow({super.key,     required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.label,
    required this.onChanged,
  });
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String label;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    // On TV a focused Slider swallows D-pad ↑/↓ (you can't move off it). Swap in
    // a focusable ◄ value ► stepper: ◄/► adjust, ↑/↓ move to the next control.
    if (sl<AppMode>().isTv) {
      final step = (max - min) / divisions;
      return TvStepperRow(
        label: label,
        onDec: value <= min
            ? null
            : () => onChanged((value - step).clamp(min, max)),
        onInc: value >= max
            ? null
            : () => onChanged((value + step).clamp(min, max)),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Row(
        children: [
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: AppColors.accent,
                thumbColor: AppColors.accent,
                inactiveTrackColor: AppColors.surface2,
              ),
              child: Slider(
                value: value.clamp(min, max),
                min: min,
                max: max,
                divisions: divisions,
                onChanged: onChanged,
              ),
            ),
          ),
          SizedBox(
            width: 64,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: AppText.body.copyWith(
                color: AppColors.accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
/// TV replacement for [SliderRow]'s slider: one full-width focusable row so
/// D-pad ▲/▼ reliably land on it (edge buttons get skipped by directional
/// focus, and a Slider would trap ▲/▼). When focused (accent ring), ◀ decreases
/// and ▶ increases; ▲/▼/OK pass through to move to the next control.
class TvStepperRow extends StatefulWidget {
  const TvStepperRow({super.key, required this.label, this.onDec, this.onInc});
  final String label;
  final VoidCallback? onDec;
  final VoidCallback? onInc;
  @override
  State<TvStepperRow> createState() => TvStepperRowState();
}
class TvStepperRowState extends State<TvStepperRow> {
  bool focused = false;

  KeyEventResult onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (e.logicalKey == LogicalKeyboardKey.arrowLeft) {
      widget.onDec?.call();
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.arrowRight) {
      widget.onInc?.call();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored; // ▲/▼/OK propagate → focus traversal
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      onKeyEvent: onKey,
      onFocusChange: (f) => setState(() => focused = f),
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: focused
              ? AppColors.accent.withValues(alpha: 0.16)
              : Colors.transparent,
          border: Border.all(
            color: focused ? AppColors.accent : AppColors.surface2,
            width: focused ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.chevron_left,
              color: widget.onDec == null
                  ? AppColors.textTertiary
                  : AppColors.accent,
            ),
            Expanded(
              child: Text(
                widget.label,
                textAlign: TextAlign.center,
                style: AppText.body.copyWith(
                  color: AppColors.accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: widget.onInc == null
                  ? AppColors.textTertiary
                  : AppColors.accent,
            ),
          ],
        ),
      ),
    );
  }
}
