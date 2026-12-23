import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import '../../core/ui/settings_widgets.dart';
import '../../core/ui/settings_search_target.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/app_toast.dart';
import '../../core/theme/app_font_prefs.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/di/injector.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../l10n/l10n.dart';
import '../../core/ui/animation_prefs.dart';
import '../../core/ui/haptics.dart';
import '../../core/ui/coach_marks.dart';
import '../../core/ui/detail_prefs.dart';
import '../../core/ui/spoiler_shield.dart';
import '../../core/privacy/incognito_mode.dart';
import 'spoiler_shield_toggle_row.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Theme and colour: accent as preview cards (+ a Custom colour picker), the
/// pure-black AMOLED toggle, the adaptive poster tint, the app font and how
/// lists animate.
///
/// The app icon, splash and Home banner pickers used to live at the bottom of
/// this page, below four other sections. They answer a different question —
/// which face the app wears — so they have their own page now
/// ([AppFaceScreen]); nothing about what they do changed in the move.
class AppearanceScreen extends StatefulWidget {
  const AppearanceScreen({
    super.key,
    this.actionTimeout = const Duration(seconds: 30),
    this.setHaptics,
    this.setCoachMarks,
    this.setReverseEpisodes,
    this.setSpoilerShield,
    this.writeProfileTheme,
  });

  /// Deadline for Appearance writes. A hung prefs layer must
  /// not leave this screen silent or tappable-racing forever; seam so
  /// tests prove the timeout path.
  final Duration actionTimeout;

  /// Test seams; null uses the real prefs writers.
  final Future<void> Function(bool value)? setHaptics;
  final Future<void> Function(bool value)? setCoachMarks;
  final Future<void> Function(bool value)? setReverseEpisodes;
  final Future<void> Function(bool value)? setSpoilerShield;

  /// Seam for the profile-theme write (accent / Material You / AMOLED).
  final Future<void> Function()? writeProfileTheme;

  @override
  State<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<AppearanceScreen> {
  /// Android 12+ only. Resolved once; the row stays hidden everywhere else
  /// rather than showing a switch that couldn't do anything.
  bool _wallpaperSupported = false;

  @override
  void initState() {
    super.initState();
    ThemeController.supported().then((ok) {
      if (mounted) setState(() => _wallpaperSupported = ok);
    });
    SpoilerShieldPrefs.changes.addListener(_onShieldChanged);
    IncognitoMode.notifier.addListener(_onShieldChanged);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().contextRevision.addListener(_onShieldChanged);
      sl<ViewerProfileStore>().identityRevision.addListener(_onShieldChanged);
    }
  }

  @override
  void dispose() {
    SpoilerShieldPrefs.changes.removeListener(_onShieldChanged);
    IncognitoMode.notifier.removeListener(_onShieldChanged);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().contextRevision.removeListener(_onShieldChanged);
      sl<ViewerProfileStore>().identityRevision.removeListener(_onShieldChanged);
    }
    super.dispose();
  }

  void _onShieldChanged() {
    if (mounted) setState(() {});
  }

  bool _writeBusy = false;

  /// Runs one Appearance write under the deadline with shared busy
  /// state. Throw/hang shows an honest error and re-enables the
  /// controls for retry instead of an unhandled error, a silent dead
  /// tap, or a busy flag stuck forever on a hung write.
  Future<void> _runGuarded(Future<void> Function() action) async {
    if (_writeBusy) return;
    setState(() => _writeBusy = true);
    try {
      await action().timeout(widget.actionTimeout);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(content: Text(context.l10n.somethingWentWrong)),
          );
      }
    } finally {
      if (mounted) setState(() => _writeBusy = false);
    }
  }

  Future<void> _onSpoilerShieldChanged(bool value) async {
    final shield = spoilerShieldNow(isAdultTitle: false);
    if (!shield.canToggle && widget.setSpoilerShield == null) {
      if (mounted) setState(() {});
      return;
    }
    await _runGuarded(() async {
      final seam = widget.setSpoilerShield;
      if (seam != null) {
        await seam(value);
        return;
      }
      final store = sl<ViewerProfileStore>();
      await SpoilerShieldPrefs.setEnabled(
        store.dataProfileId,
        value,
        incognito: IncognitoMode.on,
      );
    });
    if (mounted) setState(() {});
  }

  bool get _accentIsCustom => !ThemeController.accentPresets.any(
    (p) => p.$2.toARGB32() == AppColors.accent.toARGB32(),
  );

  String _accentName(BuildContext context, String name) => switch (name) {
    'Coral' => context.l10n.accentCoral,
    'Blue' => context.l10n.accentBlue,
    'Violet' => context.l10n.accentViolet,
    'Emerald' => context.l10n.accentEmerald,
    'Amber' => context.l10n.accentAmber,
    'Rose' => context.l10n.accentRose,
    'Cyan' => context.l10n.accentCyan,
    'Crimson' => context.l10n.accentCrimson,
    _ => name,
  };

  Future<void> _pickCustom() async {
    final result = await _showColourPicker(
      title: context.l10n.customColour,
      initial: AppColors.accent,
    );
    if (result != null) {
      await _updateProfileTheme(accentColor: result.toARGB32());
    }
  }

  /// The accent colour wheel. (The background has its own picker below —
  /// the wheel's brightness track cannot be capped.)
  Future<Color?> _showColourPicker({
    required String title,
    required Color initial,
  }) {
    var temp = initial;
    return showDialog<Color>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(title, style: AppText.headline),
        content: SingleChildScrollView(
          child: ColorPicker(
            pickerColor: temp,
            onColorChanged: (c) => temp = c,
            enableAlpha: false,
            displayThumbColor: true,
            paletteType: PaletteType.hueWheel,
            labelTypes: const [],
            pickerAreaBorderRadius: BorderRadius.circular(12),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              context.l10n.cancel,
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, temp),
            child: Text(
              context.l10n.apply,
              style: TextStyle(color: AppColors.accent),
            ),
          ),
        ],
      ),
    );
  }

  /// Background picker: sliders instead of the wheel, whose brightness track
  /// paints the whole range no matter what. Here the slider simply ends at
  /// [ThemeController.maxBackgroundValue] — the top IS the readable maximum,
  /// so nothing the picker offers gets silently darkened afterwards.
  Future<Color?> _showBackgroundPicker() {
    var hsv = HSVColor.fromColor(AppColors.bg);
    if (hsv.value > ThemeController.maxBackgroundValue) {
      hsv = hsv.withValue(ThemeController.maxBackgroundValue);
    }

    final l10n = context.l10n;
    String hueName(double h) => [
      l10n.colourRed,
      l10n.colourOrange,
      l10n.colourYellow,
      l10n.colourLime,
      l10n.colourGreen,
      l10n.colourTeal,
      l10n.colourCyan,
      l10n.colourAzure,
      l10n.colourBlue,
      l10n.colourIndigo,
      l10n.colourViolet,
      l10n.colourMagenta,
    ][((h % 360) / 30).floor() % 12];
    String satName(double s) => s < 0.15
        ? l10n.colourMuted
        : s < 0.45
        ? l10n.colourSoft
        : s < 0.75
        ? l10n.colourRich
        : l10n.colourFull;
    String brightName(double v) => v < 0.14
        ? l10n.colourDim
        : v < 0.28
        ? l10n.colourSoft
        : v < 0.4
        ? l10n.colourDeep
        : l10n.colourMax;

    return showDialog<Color>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final colour = hsv.toColor();

          Widget trackRow(
            String label,
            String valueLabel,
            List<Color> gradient,
            double value,
            double max,
            HSVColor Function(double) apply,
          ) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    label,
                    style: AppText.body.copyWith(
                      color: const Color(0xFFE9E9EF),
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                  ),
                  const Spacer(),
                  Text(valueLabel, style: AppText.caption),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 34,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                      child: Container(
                        height: 12,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          gradient: LinearGradient(colors: gradient),
                          border: Border.all(color: AppColors.hairline),
                        ),
                      ),
                    ),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 12,
                        activeTrackColor: Colors.transparent,
                        inactiveTrackColor: Colors.transparent,
                        overlayShape: SliderComponentShape.noOverlay,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 11,
                          elevation: 5,
                        ),
                        thumbColor: AppColors.textPrimary,
                      ),
                      child: Slider(
                        value: value,
                        max: max,
                        onChanged: (v) => setDialogState(() => hsv = apply(v)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 17),
            ],
          );

          return Dialog(
            backgroundColor: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(context.l10n.backgroundColour, style: AppText.headline),
                    const SizedBox(height: 16),
                    // A Stack, not `color` + `gradient` in one BoxDecoration:
                    // when a gradient is present Flutter ignores the colour, so
                    // the preview would stay the dialog's surface colour.
                    Container(
                      height: 88,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: colour,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.hairline),
                      ),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.centerRight,
                                  colors: [
                                    AppColors.textPrimary.withValues(alpha: 0.14),
                                    Colors.transparent,
                                  ],
                                  stops: const [0, 0.42],
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 10,
                            bottom: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.4),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                context.l10n.backgroundColourPreview(hueName(hsv.hue)),
                                style: const TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    trackRow(
                      context.l10n.hue,
                      hueName(hsv.hue),
                      const [
                        Color(0xFFF43F5E),
                        Color(0xFFF59E0B),
                        Color(0xFF84CC16),
                        Color(0xFF10B981),
                        Color(0xFF06B6D4),
                        Color(0xFF3B82F6),
                        Color(0xFF8B5CF6),
                        Color(0xFFEC4899),
                        Color(0xFFF43F5E),
                      ],
                      hsv.hue,
                      360,
                      (v) => hsv.withHue(v),
                    ),
                    trackRow(
                      context.l10n.saturation,
                      satName(hsv.saturation),
                      [
                        HSVColor.fromAHSV(1, hsv.hue, 0, hsv.value).toColor(),
                        HSVColor.fromAHSV(1, hsv.hue, 1, hsv.value).toColor(),
                      ],
                      hsv.saturation,
                      1,
                      (v) => hsv.withSaturation(v),
                    ),
                    trackRow(
                      context.l10n.brightness,
                      brightName(hsv.value),
                      [
                        const Color(0xFF050507),
                        Color.lerp(Colors.black, colour, 0.55)!,
                        colour,
                      ],
                      hsv.value,
                      ThemeController.maxBackgroundValue,
                      (v) => hsv.withValue(v),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () =>
                              Navigator.pop(ctx, AppColors.defaultBg),
                          child: Text(
                            context.l10n.reset,
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: Text(
                            context.l10n.cancel,
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        ),
                        const SizedBox(width: 4),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.accent,
                            foregroundColor: AppColors.textPrimary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 11,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          onPressed: () => Navigator.pop(ctx, hsv.toColor()),
                          child: Text(context.l10n.apply),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _pickBackground() async {
    if (_blockedByMaterialYou()) return;
    if (ThemeController.amoled) {
      showAppToast(context, context.l10n.turnOffPureBlackBackgroundFirst);
      return;
    }
    final result = await _showBackgroundPicker();
    if (result == null) return;
    await _runGuarded(() => ThemeController.setBackgroundColour(result));
    if (mounted) setState(() {});
  }

  Future<void> _updateProfileTheme({
    int? accentColor,
    bool? materialYou,
    bool? amoled,
  }) async {
    await _runGuarded(() async {
      final seam = widget.writeProfileTheme;
      if (seam != null) {
        await seam();
        return;
      }
      final profiles = sl<ViewerProfileStore>();
      await profiles.updateTheme(
        ProfileId(profiles.activeId),
        accentColor: accentColor,
        materialYou: materialYou,
        amoled: amoled,
      );
    });
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final presets = ThemeController.accentPresets;
    return Scaffold(
      backgroundColor: AppColors.bg,
      // Matches the row that opens it in Interface → Look.
      appBar: settingsAppBar(context.l10n.settingsThemeColour),
      body: SettingsSearchList(
        padding: const EdgeInsets.only(top: 4, bottom: 32),
        children: [
          // ── Accent colour ─────────────────────────────────────────────────
          // The swatch strip stays exactly as it was, and stays first.
          SettingsSectionLabel(context.l10n.accentColour, first: true),
          _blurb(context.l10n.accentColourBlurb),
          Opacity(
            // Dimmed while the wallpaper is choosing — the swatches still work,
            // and tapping one takes you back to picking by hand.
            opacity: ThemeController.materialYou ? 0.4 : 1,
            child: SizedBox(
              height: 100,
              child: SettingsSearchList(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                clipBehavior: Clip.none,
                children: [
                  for (final (name, color) in presets) ...[
                    _AccentCard(
                      name: _accentName(context, name),
                      color: color,
                      selected:
                          !_accentIsCustom &&
                          AppColors.accent.toARGB32() == color.toARGB32(),
                      isDefault: ThemeController.isDefault(color),
                      onTap: () async {
                        if (_blockedByMaterialYou()) return;
                        await _updateProfileTheme(
                          accentColor: color.toARGB32(),
                        );
                      },
                    ),
                    const SizedBox(width: 10),
                  ],
                  SettingsSearchTarget.reveal(
                    context,
                    context.l10n.customColour,
                    (_) => _CustomCard(
                      selected: _accentIsCustom,
                      currentColor: AppColors.accent,
                      onTap: () {
                        if (_blockedByMaterialYou()) return;
                        _pickCustom();
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          // ── Theme ─────────────────────────────────────────────────────────
          SettingsSectionLabel(context.l10n.theme),
          SettingsCard(
            children: [
              if (_wallpaperSupported)
                _switchTile(
                  icon: Icons.palette_outlined,
                  title: context.l10n.materialYou,
                  // Doubles as the hint that the strip above still works.
                  subtitle: context.l10n.coloursFromYourWallpaper,
                  value: ThemeController.materialYou,
                  onChanged: (value) => _updateProfileTheme(materialYou: value),
                ),
              _switchTile(
                icon: Icons.dark_mode_outlined,
                title: context.l10n.pureBlackBackground,
                subtitle: context.l10n.trueBlackForOLED,
                value: ThemeController.amoled,
                onChanged: (value) => _updateProfileTheme(amoled: value),
              ),
              SettingsTile(
                icon: Icons.format_color_fill_rounded,
                title: context.l10n.backgroundColour,
                subtitle:
                    context.l10n.backgroundColourSubtitle,
                subtitleMaxLines: null,
                trailing: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: AppColors.bg,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.hairline),
                  ),
                ),
                onTap: _pickBackground,
              ),
              _switchTile(
                icon: Icons.auto_awesome_outlined,
                title: context.l10n.adaptiveColour,
                subtitle:
                    context.l10n.adaptiveColourSubtitle,
                value: ThemeController.adaptiveColour,
                onChanged: ThemeController.setAdaptiveColour,
                subtitleMaxLines: null,
                guarded: true,
              ),
              _switchTile(
                icon: Icons.color_lens_outlined,
                title: context.l10n.posterAccent,
                subtitle: context.l10n.posterAccentSubtitle,
                value: ThemeController.posterAccent,
                onChanged: ThemeController.setPosterAccent,
                subtitleMaxLines: null,
                guarded: true,
              ),
              _switchTile(
                icon: Icons.title_rounded,
                title: context.l10n.titleArtwork,
                subtitle:
                    context.l10n.titleArtworkSubtitle,
                value: ThemeController.titleLogo,
                onChanged: ThemeController.setTitleLogo,
                subtitleMaxLines: null,
                guarded: true,
              ),
            ],
          ),

          // ── Font ──────────────────────────────────────────────────────────
          SettingsSectionLabel(context.l10n.font),
          SettingsCard(
            children: [
              SettingsTile(
                icon: Icons.text_fields_rounded,
                title: context.l10n.appFont,
                subtitle: context.l10n.appFontSubtitle,
                trailing: Text(
                  AppFontPrefs.isSystem(AppFontPrefs.family)
                      ? context.l10n.system
                      : AppFontPrefs.label,
                  style: AppText.caption,
                ),
                onTap: _pickFont,
              ),
            ],
          ),

          // ── Display ───────────────────────────────────────────────────────
          SettingsSectionLabel(context.l10n.display),
          SettingsCard(
            children: [
              _switchTile(
                icon: Icons.auto_awesome_motion_outlined,
                title: context.l10n.animateLists,
                subtitle: context.l10n.cardsFadeInAsYouScroll,
                value: AnimationPrefs.listAnimations,
                onChanged: AnimationPrefs.setListAnimations,
                guarded: true,
              ),
              // Only meaningful while the animation is on.
              if (AnimationPrefs.listAnimations)
                SettingsTile(
                  icon: Icons.animation_outlined,
                  title: context.l10n.animationStyle,
                  subtitle: _animStyleBlurb(context),
                  trailing: Text(
                    _animStyleName(context),
                    style: AppText.caption,
                  ),
                  onTap: _pickAnimStyle,
                ),
            ],
          ),
          // ── Behaviour ─────────────────────────────────────────────────────
          SettingsSectionLabel(context.l10n.behaviour),
          SettingsCard(
            children: [
              SpoilerShieldToggleRow(
                value: spoilerShieldNow(isAdultTitle: false).enabled,
                canToggle: !_writeBusy &&
                    spoilerShieldNow(isAdultTitle: false).canToggle,
                onChanged: _onSpoilerShieldChanged,
              ),
              _switchTile(
                icon: Icons.swap_vert_rounded,
                title: context.l10n.reverseEpisodeListAlwaysOn,
                subtitle:
                    context.l10n.reverseEpisodeListSubtitle,
                value: DetailPrefs.reverseEpisodesDefault,
                onChanged:
                    widget.setReverseEpisodes ??
                    DetailPrefs.setReverseEpisodesDefault,
                subtitleMaxLines: null,
                guarded: true,
              ),
              _switchTile(
                icon: Icons.vibration_rounded,
                title: context.l10n.hapticFeedback,
                subtitle:
                    context.l10n.hapticFeedbackSubtitle,
                value: HapticsPrefs.enabled,
                onChanged: widget.setHaptics ?? HapticsPrefs.setEnabled,
                subtitleMaxLines: null,
                guarded: true,
              ),
              _switchTile(
                icon: Icons.lightbulb_outline_rounded,
                title: context.l10n.coachMarksSetting,
                subtitle: context.l10n.coachMarksSettingSubtitle,
                value: CoachMarks.enabled,
                onChanged: widget.setCoachMarks ?? CoachMarks.setEnabled,
                subtitleMaxLines: null,
                guarded: true,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// True when the wallpaper is choosing the accent, so a swatch tap can't
  /// apply. Says so rather than doing nothing — the swatches are dimmed, but a
  /// dim control that swallows taps is still confusing.
  bool _blockedByMaterialYou() {
    if (!ThemeController.materialYou) return false;
    // FToast, matching the shell's exit toast — the app doesn't use SnackBars.
    (FToast()..init(context)).showToast(
      gravity: ToastGravity.BOTTOM,
      toastDuration: const Duration(seconds: 2),
      child: Container(
        margin: const EdgeInsets.only(bottom: 40),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xF01C1C1E),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Text(
          context.l10n.turnOffMaterialYouToPickAColourYourself,
          style: TextStyle(color: AppColors.textPrimary, fontSize: 14),
        ),
      ),
    );
    return true;
  }

  /// Every choice previewed in its OWN face — a list of names all set in the
  /// current font tells you nothing about what you are picking.
  Future<void> _pickFont() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Row(
                  children: [Text(ctx.l10n.appFont, style: AppText.headline)],
                ),
              ),
              const Divider(color: AppColors.hairline, height: 1),
              for (final f in AppFontPrefs.fonts)
                ListTile(
                  onTap: () => Navigator.pop(ctx, f.family),
                  // Previewed in its OWN face — but only once it is on the
                  // device. Naming an unfetched font in a family Flutter has
                  // never loaded just draws the platform default, so the row
                  // would advertise a face you aren't going to get.
                  title: Text(
                    AppFontPrefs.isSystem(f.family) ? ctx.l10n.system : f.label,
                    style: AppText.body.copyWith(
                      fontFamily: f.bundled ? f.family : null,
                      color: AppColors.textPrimary,
                      fontSize: 16,
                    ),
                  ),
                  subtitle: Text(
                    AppFontPrefs.isSystem(f.family)
                        ? ctx.l10n.systemDefaultFontSubtitle
                        : f.bundled
                        ? ctx.l10n.fontPreviewSubtitle
                        : ctx.l10n.downloadsOnFirstUse,
                    style: AppText.caption.copyWith(
                      fontFamily: f.bundled ? f.family : null,
                    ),
                  ),
                  trailing: f.family == AppFontPrefs.family
                      ? Icon(Icons.check, color: AppColors.accent)
                      : (f.bundled || AppFontPrefs.isSystem(f.family)
                            ? null
                            : Icon(
                                Icons.download_outlined,
                                size: 18,
                                color: AppColors.textTertiary,
                              )),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !mounted || picked == AppFontPrefs.family) return;
    // Fetch BEFORE saving. Saving first would restart the app into a family
    // Flutter has never loaded, which draws the platform default and reads as
    // the setting having been ignored.
    if (!AppFontPrefs.isBundled(picked)) {
      // The sheet is already closed; without this the download ran
      // in silence and the pick read as a dead tap until it landed
      // (or, on a stalled body, forever).
      showAppToast(context, context.l10n.downloading);
      final ok = await AppFontPrefs.ensure(picked);
      if (!mounted) return;
      if (!ok) {
        showAppToast(context, context.l10n.fontDownloadFailed);
        return;
      }
    }
    await AppFontPrefs.setFamily(picked);
    if (mounted) setState(() {});
  }

  /// Section description under a [SettingsSectionLabel], indented to match it.
  Widget _blurb(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(28, 0, 22, 10),
    child: Text(text, style: AppText.caption),
  );

  /// A [SettingsTile] with a switch. The whole row toggles, which is how the
  /// rest of Settings behaves — the switch alone was a small target.
  Widget _switchTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required Future<void> Function(bool) onChanged,
    int? subtitleMaxLines = 1,
    bool guarded = false,
  }) {
    final disabled = guarded && _writeBusy;
    Future<void> flip(bool v) async {
      if (guarded) {
        await _runGuarded(() => onChanged(v));
      } else {
        await onChanged(v);
      }
      if (mounted) setState(() {});
    }

    return SettingsTile(
      icon: icon,
      title: title,
      subtitle: subtitle,
      subtitleMaxLines: subtitleMaxLines,
      onTap: disabled ? null : () => flip(!value),
      trailing: Switch.adaptive(
        value: value,
        activeTrackColor: AppColors.accent,
        activeThumbColor: AppColors.textPrimary,
        inactiveTrackColor: AppColors.surface2,
        inactiveThumbColor: AppColors.textSecondary,
        onChanged: disabled ? null : flip,
      ),
    );
  }

  static List<(ListAnimStyle, String, String)> _animStyles(
    BuildContext context,
  ) => [
    (ListAnimStyle.rise, context.l10n.animRise, context.l10n.animRiseDesc),
    (ListAnimStyle.fade, context.l10n.animFade, context.l10n.animFadeDesc),
    (ListAnimStyle.zoom, context.l10n.animZoom, context.l10n.animZoomDesc),
  ];

  (ListAnimStyle, String, String) _animStyle(BuildContext context) =>
      _animStyles(context).firstWhere(
        (o) => o.$1 == AnimationPrefs.style,
        orElse: () => _animStyles(context).first,
      );
  String _animStyleName(BuildContext context) => _animStyle(context).$2;
  String _animStyleBlurb(BuildContext context) => _animStyle(context).$3;

  /// Style picker. Was three rows always on the page; a sheet keeps the screen
  /// short and matches how the other settings pickers behave.
  Future<void> _pickAnimStyle() async {
    final picked = await showModalBottomSheet<ListAnimStyle>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Row(
                children: [
                  Text(context.l10n.animationStyle, style: AppText.headline),
                ],
              ),
            ),
            const Divider(color: AppColors.hairline, height: 1),
            for (final (style, name, blurb) in _animStyles(context))
              ListTile(
                onTap: () => Navigator.pop(ctx, style),
                title: Text(
                  name,
                  style: AppText.body.copyWith(color: AppColors.textPrimary),
                ),
                subtitle: Text(blurb, style: AppText.caption),
                trailing: AnimationPrefs.style == style
                    ? Icon(Icons.check, color: AppColors.accent)
                    : null,
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null) return;
    await _runGuarded(() => AnimationPrefs.setStyle(picked));
    if (mounted) setState(() {});
  }
}

/// A single accent option, rendered as a mini app preview in that colour.
class _AccentCard extends StatelessWidget {
  const _AccentCard({
    required this.name,
    required this.color,
    required this.selected,
    required this.isDefault,
    required this.onTap,
  });

  final String name;
  final Color color;
  final bool selected;
  final bool isDefault;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 98,
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? color : AppColors.hairline,
              width: selected ? 2 : 1,
            ),
          ),
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: 58, child: _preview(color, selected)),
              const SizedBox(height: 8),
              Text(
                isDefault ? context.l10n.defaultLabel : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption.copyWith(
                  color: selected
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The "Custom" option — opens a colour wheel. Preview shows a rainbow sweep,
/// or the current custom colour when one is active.
class _CustomCard extends StatelessWidget {
  const _CustomCard({
    required this.selected,
    required this.currentColor,
    required this.onTap,
  });
  final bool selected;
  final Color currentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 98,
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? currentColor : AppColors.hairline,
              width: selected ? 2 : 1,
            ),
          ),
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 58,
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: const SweepGradient(
                      colors: [
                        Color(0xFFFF4D57),
                        Color(0xFFFFB020),
                        Color(0xFF32D583),
                        Color(0xFF3DD6D0),
                        Color(0xFF4D8DFF),
                        Color(0xFF9B6DFF),
                        Color(0xFFFF5FA2),
                        Color(0xFFFF4D57),
                      ],
                    ),
                  ),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: AppColors.surface2,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        selected ? Icons.check_rounded : Icons.colorize_rounded,
                        color: AppColors.textPrimary,
                        size: 18,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                context.l10n.custom,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption.copyWith(
                  color: selected
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _preview(Color color, bool selected) => Stack(
  children: [
    Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.all(9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Container(
            height: 5,
            width: 34,
            decoration: BoxDecoration(
              color: AppColors.textTertiary,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          Row(
            children: [
              Container(
                width: 40,
                height: 13,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.22),
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          Container(
            height: 4,
            width: 58,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ],
      ),
    ),
    if (selected)
      Positioned(
        top: 3,
        right: 3,
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.surface2, width: 2),
          ),
          child: const Icon(Icons.check_rounded, color: AppColors.textPrimary, size: 11),
        ),
      ),
  ],
);
