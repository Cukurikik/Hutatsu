import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../core/di/injector.dart';
import '../../core/mode/content_mode.dart';
import '../../core/mode/content_mode_cubit.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/nav_prefs.dart';
import '../../core/ui/liquid_nav_glass.dart';
import '../../core/ui/settings_widgets.dart';
import '../../l10n/l10n.dart';
import '../../core/zmode/zmode_prefs.dart';
import '../../l10n/ui_strings.dart';
import '../../core/ui/dock_icons.dart';
import '../../core/ui/mode_bar.dart' show iconForMode;

/// Choose which tabs the bottom bar shows, and in what order.
///
/// Laid out like `PlayerControlsScreen` — a live miniature on top, then the
/// lists — for the same reason: editing a list of names and guessing what the
/// bar ends up looking like is the part that doesn't work.
class NavTabsScreen extends StatefulWidget {
  const NavTabsScreen({
    super.key,
    this.actionTimeout = const Duration(seconds: 30),
  });

  /// Deadline for every NavPrefs write. A hung prefs layer must not
  /// leave the editor claiming a save that never landed; seam so
  /// tests prove the timeout path.
  final Duration actionTimeout;

  @override
  State<NavTabsScreen> createState() => _NavTabsScreenState();
}

class _NavTabsScreenState extends State<NavTabsScreen> {
  NavPrefs get _prefs => sl<NavPrefs>();

  late List<DockTab> _shown = List.of(_prefs.tabs);

  List<DockTab> get _hidden => [
    for (final t in DockTab.values)
      if (!_shown.contains(t)) t,
  ];

  bool get _canRemove => _shown.length > NavPrefs.minTabs;
  bool get _canAdd => _shown.length < NavPrefs.maxTabs;

  late DockTab _start = _prefs.startTab;
  late bool _keepDockExpanded = _prefs.keepDockExpanded;
  late NavBarStyle _style = _prefs.style;
  late double _glassTint = _prefs.glassTint;
  late GlassQuality _glassQuality = _prefs.glassQuality;
  late bool _glassBlurEnabled = _prefs.glassBlurEnabled;
  late double _glassVisibility = _prefs.glassVisibility;

  /// The centre button is drawn from a real [DockTab]'s slot count, so it has
  /// to be mirrored here too: it is always on the bar and never editable.
  bool get _hasSwitcher => ZModePrefs.enabled;

  void _showError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.somethingWentWrong)),
    );
  }

  /// Run one optimistic write. Throw/hang used to be unhandled or
  /// silent forever while the UI claimed the new value was saved;
  /// now it reverts via [revert] and says so, so the user can retry.
  Future<void> _run(
    Future<void> Function() action,
    void Function() revert,
  ) async {
    try {
      await action().timeout(widget.actionTimeout);
    } catch (_) {
      if (mounted) setState(revert);
      _showError();
    }
  }

  Future<void> _save(List<DockTab> previous, DockTab previousStart) =>
      _run(() => _prefs.setTabs(_shown), () {
        _shown = previous;
        _start = previousStart;
      });

  Future<void> _setStart(DockTab t) async {
    final previous = _start;
    setState(() => _start = t);
    await _run(() => _prefs.setStartTab(t), () => _start = previous);
  }

  Future<void> _setKeepDockExpanded(bool value) async {
    final previous = _keepDockExpanded;
    setState(() => _keepDockExpanded = value);
    await _run(
      () => _prefs.setKeepDockExpanded(value),
      () => _keepDockExpanded = previous,
    );
    if (mounted) {
      // The app-bar Reset action reads the persisted preference too.
      setState(() => _keepDockExpanded = _prefs.keepDockExpanded);
    }
  }

  Future<void> _setStyle(NavBarStyle value) async {
    final previous = _style;
    setState(() => _style = value);
    await _run(() => _prefs.setStyle(value), () => _style = previous);
  }

  Future<void> _saveGlassTint(double value) async {
    final previous = _prefs.glassTint;
    await _run(
      () => _prefs.setGlassTint(value),
      () => _glassTint = previous,
    );
  }

  Future<void> _setGlassQuality(GlassQuality value) async {
    final previous = _glassQuality;
    setState(() => _glassQuality = value);
    await _run(
      () => _prefs.setGlassQuality(value),
      () => _glassQuality = previous,
    );
  }

  Future<void> _setGlassBlurEnabled(bool value) async {
    final previous = _glassBlurEnabled;
    setState(() => _glassBlurEnabled = value);
    await _run(
      () => _prefs.setGlassBlurEnabled(value),
      () => _glassBlurEnabled = previous,
    );
  }

  Future<void> _resetGlassTint() async {
    final previous = _glassTint;
    setState(() => _glassTint = NavPrefs.defaultGlassTint);
    await _run(
      () => _prefs.setGlassTint(NavPrefs.defaultGlassTint),
      () => _glassTint = previous,
    );
  }

  void _remove(DockTab t) {
    if (t.isPinned || !_canRemove) return;
    final previous = List.of(_shown);
    final previousStart = _start;
    setState(() => _shown.remove(t));
    _save(previous, previousStart);
    // Dropping the landing tab would leave the picker with nothing checked
    // until the next launch re-resolved it. Move it now, visibly.
    if (_start == t) _setStart(_shown.first);
  }

  void _add(DockTab t) {
    if (!_canAdd) return;
    final previous = List.of(_shown);
    final previousStart = _start;
    // Insert before the pinned tab so Profile stays at the end, where the
    // thumb expects it.
    final pinnedAt = _shown.indexWhere((x) => x.isPinned);
    setState(() => _shown.insert(pinnedAt < 0 ? _shown.length : pinnedAt, t));
    _save(previous, previousStart);
  }

  /// [ReorderableListView.onReorderItem] hands back a newIndex already
  /// adjusted for the removed row, so there's no off-by-one fixup to do here.
  void _reorder(int oldIndex, int newIndex) {
    final previous = List.of(_shown);
    final previousStart = _start;
    setState(() {
      final t = _shown.removeAt(oldIndex);
      _shown.insert(newIndex, t);
    });
    _save(previous, previousStart);
  }

  Future<void> _reset() async {
    try {
      await _prefs.reset().timeout(widget.actionTimeout);
    } catch (_) {
      _showError();
      return;
    }
    if (!mounted) return;
    setState(() {
      _shown = List.of(_prefs.tabs);
      _start = _prefs.startTab;
      _keepDockExpanded = _prefs.keepDockExpanded;
      _style = _prefs.style;
      _glassTint = _prefs.glassTint;
      _glassQuality = _prefs.glassQuality;
      _glassBlurEnabled = _prefs.glassBlurEnabled;
      _glassVisibility = _prefs.glassVisibility;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final hidden = _hidden;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar(
        l10n.navigationBar,
        actions: [
          TextButton(
            onPressed: _prefs.isDefault ? null : _reset,
            child: Text(
              l10n.reset,
              style: AppText.button.copyWith(
                color: _prefs.isDefault
                    ? AppColors.textTertiary
                    : AppColors.accent,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
        children: [
          _preview(),
          const SizedBox(height: 4),
          SettingsSectionLabel(l10n.navStyleSection, first: true),
          SettingsCard(
            children: [
              for (final style in NavBarStyle.values)
                SettingsTile(
                  icon: style == NavBarStyle.dock
                      ? Icons.dock_rounded
                      : Icons.blur_on_rounded,
                  title: style == NavBarStyle.dock
                      ? l10n.navStyleDock
                      : l10n.navStyleLiquidGlass,
                  trailing: Icon(
                    _style == style
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: _style == style
                        ? AppColors.accent
                        : AppColors.textTertiary,
                  ),
                  onTap: () => _setStyle(style),
                ),
              if (_style == NavBarStyle.liquid) _glassTintControl(),
            ],
          ),
          if (_style == NavBarStyle.liquid) ...[
            SettingsSectionLabel(l10n.navGlassQualitySection),
            SettingsCard(
              children: [
                for (final quality in [
                  GlassQuality.premium,
                  GlassQuality.standard,
                ])
                  SettingsTile(
                    icon: _glassQualityIcon(quality),
                    title: _glassQualityTitle(l10n, quality),
                    subtitle: _glassQualitySubtitle(l10n, quality),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (quality == NavPrefs.defaultGlassQuality) ...[
                          Text(
                            l10n.defaultLabel,
                            style: AppText.caption.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Icon(
                          _glassQuality == quality
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_unchecked_rounded,
                          color: _glassQuality == quality
                              ? AppColors.accent
                              : AppColors.textTertiary,
                        ),
                      ],
                    ),
                    onTap: () => _setGlassQuality(quality),
                  ),
                SettingsTile(
                  icon: Icons.blur_on_rounded,
                  title: l10n.navGlassBlurBackground,
                  subtitle: l10n.navGlassBlurBackgroundSubtitle,
                  onTap: () => _setGlassBlurEnabled(!_glassBlurEnabled),
                  trailing: Switch.adaptive(
                    key: const ValueKey('glass-blur-switch'),
                    value: _glassBlurEnabled,
                    activeThumbColor: AppColors.accent,
                    onChanged: _setGlassBlurEnabled,
                  ),
                ),
                _glassVisibilityControl(),
              ],
            ),
          ],
          SettingsSectionLabel(
            // The cap is visible before you hit it, rather than discovered as
            // a greyed-out button.
            l10n.navTabsOnBar(_shown.length, NavPrefs.maxTabs),
          ),
          SettingsCard(
            children: [
              ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                onReorderItem: _reorder,
                children: [
                  for (var i = 0; i < _shown.length; i++)
                    _row(_shown[i], index: i),
                ],
              ),
              // Listed but not editable: it explains the sixth icon in the
              // preview, which otherwise looks like the count is wrong.
              if (_hasSwitcher) _switcherRow(),
            ],
          ),
          SettingsSectionLabel(
            _style == NavBarStyle.liquid
                ? l10n.navLiquidBehavior
                : l10n.navDockBehavior,
          ),
          SettingsCard(
            children: [
              SettingsTile(
                icon: Icons.unfold_more_rounded,
                title: _style == NavBarStyle.liquid
                    ? l10n.navKeepExpanded
                    : l10n.keepDockExpanded,
                subtitle: _style == NavBarStyle.liquid
                    ? l10n.navKeepExpandedSubtitle
                    : l10n.keepDockExpandedSubtitle,
                onTap: () => _setKeepDockExpanded(!_keepDockExpanded),
                trailing: Switch.adaptive(
                  key: const ValueKey('keep-dock-expanded-switch'),
                  value: _keepDockExpanded,
                  activeThumbColor: AppColors.accent,
                  onChanged: _setKeepDockExpanded,
                ),
              ),
            ],
          ),
          SettingsSectionLabel(l10n.navTabsOpensOn),
          SettingsCard(children: [for (final t in _shown) _startRow(t)]),
          SettingsSectionLabel(l10n.navTabsNotShown),
          SettingsCard(
            children: hidden.isEmpty
                ? [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      child: Center(
                        child: Text(
                          l10n.navTabsEveryTabOnBar,
                          style: AppText.caption.copyWith(
                            color: AppColors.textTertiary,
                          ),
                        ),
                      ),
                    ),
                  ]
                : [for (final t in hidden) _row(t)],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 14, 8, 0),
            child: Text(
              l10n.navTabsHelp(NavPrefs.minTabs, NavPrefs.maxTabs),
              style: AppText.caption.copyWith(color: AppColors.textTertiary),
            ),
          ),
        ],
      ),
    );
  }

  /// The dock as it will actually look — same frosted capsule, same glyphs,
  /// same outline→fill active state, redrawn as you edit.
  Widget _preview() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: 104,
        child: DecoratedBox(
          decoration: BoxDecoration(color: AppColors.surface2),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: _style == NavBarStyle.liquid
                  ? _liquidPreview()
                  : _dockPreview(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _glassVisibilityControl() {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.navNavbarVisibility,
                  style: AppText.body.copyWith(color: AppColors.textPrimary),
                ),
              ),
              Text(
                _glassVisibility == 0
                    ? l10n.navVisibilityOffDefault
                    : '${(_glassVisibility * 100).round()}%',
                style: AppText.caption,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            l10n.navVisibilitySubtitle,
            style: AppText.caption,
          ),
          Slider(
            key: const ValueKey('glass-visibility-slider'),
            value: _glassVisibility,
            divisions: 20,
            label: _glassVisibility == 0
                ? l10n.navVisibilityOff
                : '${(_glassVisibility * 100).round()}%',
            activeColor: AppColors.accent,
            onChanged: (value) => setState(() => _glassVisibility = value),
            onChangeEnd: (value) async {
              final previous = _prefs.glassVisibility;
              await _run(
                () => _prefs.setGlassVisibility(value),
                () => _glassVisibility = previous,
              );
              if (mounted) setState(() {});
            },
          ),
        ],
      ),
    );
  }

  Widget _dockPreview() => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
        ),
        child: Row(
          children: [
            for (final t in _shown.take(_shown.length ~/ 2))
              Expanded(child: _previewItem(t, t == _start)),
            if (_hasSwitcher) _previewFab(),
            for (final t in _shown.skip(_shown.length ~/ 2))
              Expanded(child: _previewItem(t, t == _start)),
          ],
        ),
      ),
    ),
  );

  Widget _liquidPreview() {
    final glass = liquidNavGlassSettings(
      _glassTint,
      extraBlur: _glassBlurEnabled,
      glassVisibility: _glassVisibility,
    );
    // Live miniature (R30): tapping a preview tab makes it the start
    // tab — the selected index already mirrors _start, and the start
    // rows below stay in sync. The mode-menu button stays a passive
    // glass miniature (below): there is no mode to switch from here.
    return Row(
      children: [
        Expanded(
          child: GlassTabBar.bottom(
            tabs: [
              for (final tab in _shown)
                GlassTab(
                  icon: _liquidPreviewIcon(tab, selected: false),
                  activeIcon: _liquidPreviewIcon(tab, selected: true),
                  label: tab.localizedLabel(context),
                ),
            ],
            selectedIndex: _shown.indexOf(_start).clamp(0, _shown.length - 1),
            onTabSelected: (i) => _setStart(_shown[i]),
            horizontalPadding: 4,
            verticalPadding: 4,
            barHeight: 48,
            barBorderRadius: 24,
            tabPadding: EdgeInsets.zero,
            iconSize: 16,
            labelFontSize: 8,
            quality: _glassQuality,
            backgroundQuality: _glassQuality,
            settings: glass,
            indicatorColor: AppColors.accent.withValues(alpha: 0.14),
            selectedIconColor: AppColors.accent,
            unselectedIconColor: AppColors.textPrimary,
            selectedLabelColor: AppColors.textPrimary,
            unselectedLabelColor: AppColors.textSecondary,
            indicatorExpansion: const EdgeInsets.symmetric(
              horizontal: 4,
              vertical: 4,
            ),
            magnification: 1.02,
          ),
        ),
        if (_hasSwitcher) ...[
          const SizedBox(width: 6),
          // Passive miniature of the mode-menu button: a glass
          // container, not a button with a dead handler (R30).
          IgnorePointer(
            child: ExcludeSemantics(
              child: GlassContainer(
                width: 42,
                height: 42,
                shape: const LiquidOval(),
                quality: _glassQuality,
                settings: glass,
                alignment: Alignment.center,
                child: Icon(
                  Icons.menu_rounded,
                  size: 24,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _liquidPreviewIcon(DockTab tab, {required bool selected}) {
    final color = selected ? AppColors.accent : AppColors.textPrimary;
    final glyph = dockGlyphFor(tab);
    return glyph == null
        ? Icon(_iconFor(tab, selected), size: 16, color: color)
        : DockIcon(glyph, color: color, filled: selected, size: 16);
  }

  IconData _glassQualityIcon(GlassQuality quality) =>
      quality == GlassQuality.premium
      ? Icons.auto_awesome_rounded
      : Icons.speed_rounded;

  String _glassQualityTitle(AppLocalizations l10n, GlassQuality quality) =>
      quality == GlassQuality.premium
      ? l10n.navGlassQualityPremium
      : l10n.navGlassQualityStandard;

  String _glassQualitySubtitle(AppLocalizations l10n, GlassQuality quality) =>
      quality == GlassQuality.premium
      ? l10n.navGlassQualityPremiumSubtitle
      : l10n.navGlassQualityStandardSubtitle;

  Widget _glassTintControl() {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.navGlassTint,
                  style: AppText.body.copyWith(
                    color: AppColors.textPrimary,
                    fontSize: 14.5,
                  ),
                ),
              ),
              if (_glassTint == NavPrefs.defaultGlassTint)
                Text(
                  l10n.defaultLabel,
                  style: AppText.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                )
              else
                TextButton(
                  onPressed: _resetGlassTint,
                  child: Text(l10n.reset),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            l10n.navGlassTintSubtitle,
            style: AppText.caption.copyWith(color: AppColors.textTertiary),
          ),
          const SizedBox(height: 8),
          Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox(
              height: 50,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const inset = 15.0;
                  final trackWidth = constraints.maxWidth - inset * 2;
                  final defaultX =
                      inset + trackWidth * NavPrefs.defaultGlassTint;
                  return Stack(
                    children: [
                      Positioned(
                        left: (defaultX - 20).clamp(
                          0,
                          constraints.maxWidth - 40,
                        ),
                        top: 0,
                        child: Text(
                          l10n.defaultLabel,
                          style: AppText.caption.copyWith(
                            color: AppColors.textTertiary,
                            fontSize: 9,
                          ),
                        ),
                      ),
                      Positioned(
                        left: inset,
                        right: inset,
                        top: 24,
                        child: Container(
                          height: 4,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Colors.white, Colors.black],
                            ),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                      Positioned(
                        left: defaultX - 1,
                        top: 18,
                        child: Container(
                          width: 2,
                          height: 16,
                          decoration: BoxDecoration(
                            color: AppColors.textSecondary,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 4,
                            activeTrackColor: Colors.transparent,
                            inactiveTrackColor: Colors.transparent,
                            thumbColor: AppColors.accent,
                            overlayColor: AppColors.accent.withValues(
                              alpha: 0.12,
                            ),
                          ),
                          child: Slider(
                            value: _glassTint,
                            semanticFormatterCallback: (value) =>
                                l10n.navGlassTintBlackPercent((value * 100).round()),
                            onChanged: (value) =>
                                setState(() => _glassTint = value),
                            onChangeEnd: _saveGlassTint,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                l10n.navGlassTintWhite,
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 11,
                ),
              ),
              Text(
                l10n.navGlassTintBlack,
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _previewItem(DockTab t, bool active) {
    final color = active ? AppColors.accent : AppColors.textSecondary;
    final glyph = dockGlyphFor(t);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 19,
          child: Center(
            child: glyph != null
                ? DockIcon(glyph, color: color, filled: active, size: 18)
                : Icon(_iconFor(t, active), size: 18, color: color),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          t.localizedLabel(context),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 8,
            letterSpacing: 0.1,
            color: color,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ],
    );
  }

  /// The mode switcher, at the preview's scale. Static: this screen edits the
  /// bar, not the mode, so tapping it here would be a trap.
  Widget _previewFab() {
    final mode = sl.isRegistered<ContentModeCubit>()
        ? sl<ContentModeCubit>().state
        : ContentMode.anime;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: AppColors.accent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Icon(
          iconForMode(mode, ZModePrefs.streamKind),
          color: Colors.white,
          size: 15,
        ),
      ),
    );
  }

  Widget _switcherRow() {
    final l10n = context.l10n;
    final mode = sl.isRegistered<ContentModeCubit>()
        ? sl<ContentModeCubit>().state
        : ContentMode.anime;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      child: Row(
        children: [
          const SizedBox(width: 29),
          SizedBox(
            width: 20,
            child: Center(
              child: Icon(
                iconForMode(mode, ZModePrefs.streamKind),
                size: 19,
                color: AppColors.accent,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.navTabsSwitcher,
                  style: AppText.body.copyWith(
                    color: AppColors.textPrimary,
                    fontSize: 14.5,
                  ),
                ),
                Text(
                  l10n.navTabsSwitcherWhy,
                  style: AppText.caption.copyWith(
                    color: AppColors.textTertiary,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: Text(
              l10n.pinned,
              style: AppText.caption.copyWith(
                color: AppColors.textTertiary,
                fontSize: 11.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _startRow(DockTab t) {
    final chosen = t == _start;
    final glyph = dockGlyphFor(t);
    final tint = chosen ? AppColors.accent : AppColors.textSecondary;
    return InkWell(
      onTap: chosen ? null : () => _setStart(t),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          children: [
            SizedBox(
              width: 20,
              child: Center(
                child: glyph != null
                    ? DockIcon(glyph, color: tint, filled: chosen, size: 19)
                    : Icon(_iconFor(t, chosen), size: 19, color: tint),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                t.localizedLabel(context),
                style: AppText.body.copyWith(
                  color: chosen
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                  fontSize: 14.5,
                ),
              ),
            ),
            if (chosen)
              // Not const: accent is repainted from the wallpaper at runtime.
              Icon(Icons.check_rounded, size: 19, color: AppColors.accent),
          ],
        ),
      ),
    );
  }

  IconData _iconFor(DockTab t, bool active) => switch (t) {
    DockTab.downloads =>
      active ? Icons.download_rounded : Icons.download_outlined,
    DockTab.history => active ? Icons.history_rounded : Icons.history_outlined,
    DockTab.music =>
      active ? Icons.library_music_rounded : Icons.library_music_outlined,
    _ => active ? Icons.person_rounded : Icons.person_outline_rounded,
  };

  Widget _row(DockTab t, {int? index}) {
    final l10n = context.l10n;
    final onBar = index != null;
    final tint = onBar ? AppColors.textPrimary : AppColors.textTertiary;
    final glyph = dockGlyphFor(t);
    return Padding(
      key: ValueKey('${onBar ? 'on' : 'off'}_${t.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        children: [
          if (onBar)
            ReorderableDragStartListener(
              index: index,
              child: const Padding(
                padding: EdgeInsetsDirectional.only(end: 10),
                child: Icon(
                  Icons.drag_indicator_rounded,
                  size: 19,
                  color: AppColors.textTertiary,
                ),
              ),
            )
          else
            const SizedBox(width: 29),
          SizedBox(
            width: 20,
            child: Center(
              child: glyph != null
                  ? DockIcon(glyph, color: tint, size: 19)
                  : Icon(_iconFor(t, false), size: 19, color: tint),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              t.localizedLabel(context),
              style: AppText.body.copyWith(color: tint, fontSize: 14.5),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (t.isPinned)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: Text(
                l10n.pinned,
                style: AppText.caption.copyWith(
                  color: AppColors.textTertiary,
                  fontSize: 11.5,
                ),
              ),
            )
          else
            _action(t, onBar),
        ],
      ),
    );
  }

  Widget _action(DockTab t, bool onBar) {
    final l10n = context.l10n;
    final enabled = onBar ? _canRemove : _canAdd;
    return IconButton(
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      tooltip: onBar
          ? (enabled
                ? l10n.navTabsRemove
                : l10n.navTabsKeepMinTabs(NavPrefs.minTabs))
          : (enabled ? l10n.navTabsAdd : l10n.navTabsBarFull),
      icon: Icon(
        onBar
            ? Icons.remove_circle_outline_rounded
            : Icons.add_circle_outline_rounded,
        size: 20,
        color: enabled
            ? (onBar ? AppColors.textSecondary : AppColors.accent)
            : AppColors.textTertiary.withValues(alpha: 0.35),
      ),
      onPressed: enabled ? () => onBar ? _remove(t) : _add(t) : null,
    );
  }
}
