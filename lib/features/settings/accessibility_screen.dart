import 'package:flutter/material.dart';

import '../../core/accessibility/accessibility_prefs.dart';
import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/settings_widgets.dart';
import '../../l10n/l10n.dart';
import '../player/subtitle_style.dart';

/// Accessibility centre (UX18): font size, high contrast, reduced
/// motion and subtitle size with a live preview before saving.
///
/// Every control edits a local [AccessibilityDraft] only. The
/// preview card renders that draft in isolation (its own
/// [MediaQuery] text scaler / high-contrast / disable-animations
/// override plus draft colours and the real subtitle style
/// builder), so trying a value changes nothing outside the card.
/// Apply asks for confirmation first, then writes the existing
/// seams; Cancel — or leaving — discards the draft with zero
/// persistent change.
///
/// Fail-closed: an unloaded identity sees a locked message
/// and no controls. Incognito may preview and
/// apply for the session only — nothing is persisted. The gate is
/// re-read at apply time, not only at build time.
class AccessibilityScreen extends StatefulWidget {
  const AccessibilityScreen({
    super.key,
    this.profileStore,
    this.playback,
    this.applyPersisted,
    this.applyTimeout = const Duration(seconds: 30),
  });

  /// Test seams; production resolves both from the injector.
  final ViewerProfileStore? profileStore;
  final PlaybackPrefs? playback;

  /// Test seam for the persisted write; production uses
  /// [AccessibilityPrefs.applyPersisted].
  final Future<void> Function(AccessibilityDraft, PlaybackPrefs)?
  applyPersisted;

  /// Deadline for the persisted write. A hung prefs/Hive layer must
  /// not leave Apply/Cancel dead forever; seam so tests prove the
  /// timeout path. The confirm dialog is user wait, not cut.
  final Duration applyTimeout;

  @override
  State<AccessibilityScreen> createState() => _AccessibilityScreenState();
}

class _AccessibilityScreenState extends State<AccessibilityScreen> {
  late AccessibilityDraft _baseline;
  late AccessibilityDraft _draft;
  bool _busy = false;

  ViewerProfileStore get _profiles =>
      widget.profileStore ?? sl<ViewerProfileStore>();
  PlaybackPrefs get _playback => widget.playback ?? sl<PlaybackPrefs>();

  AccessibilityBlock? get _block => accessibilityBlock(
    identityLoaded: _profiles.isLoadedForCurrentUser,
  );

  bool get _dirty => _draft != _baseline;

  @override
  void initState() {
    super.initState();
    _baseline = AccessibilityPrefs.current(_playback);
    _draft = _baseline;
    // Incognito flipping while this page is open changes what an
    // apply means (session-only vs persisted); rebuild so the
    // banner never lies. The apply path re-reads it regardless.
    IncognitoMode.notifier.addListener(_onIncognitoChanged);
  }

  void _onIncognitoChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    IncognitoMode.notifier.removeListener(_onIncognitoChanged);
    super.dispose();
  }

  Future<void> _confirmApply() async {
    if (_busy || !_dirty) return;
    final l10n = context.l10n;
    final sessionOnly = IncognitoMode.on;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.accessibilityConfirmTitle, style: AppText.headline),
        content: Text(
          sessionOnly
              ? l10n.accessibilityConfirmSessionBody
              : l10n.accessibilityConfirmBody,
          style: AppText.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              l10n.cancel,
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              l10n.apply,
              style: TextStyle(color: AppColors.accent),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    // Re-read the gate at write time: the profile or incognito may
    // have changed while the dialog was open.
    if (_block != null) {
      _toast(context.l10n.accessibilityBlocked);
      setState(() {});
      return;
    }
    setState(() => _busy = true);
    try {
      if (IncognitoMode.on) {
        AccessibilityPrefs.applySession(_draft);
        _toast(context.l10n.accessibilitySessionApplied);
      } else {
        final apply = widget.applyPersisted ??
            AccessibilityPrefs.applyPersisted;
        await apply(_draft, _playback).timeout(widget.applyTimeout);
        if (!mounted) return;
        _toast(context.l10n.accessibilitySaved);
      }
      if (mounted) setState(() => _baseline = _draft);
    } catch (_) {
      // Throw/hang must not strand the user: busy clears in finally,
      // the draft stays dirty so Apply can be retried, and the
      // failure is said out loud instead of an unhandled error.
      if (mounted) _toast(context.l10n.somethingWentWrong);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _percent(double scale) => '${(scale * 100).round()}%';

  Widget _preview(BuildContext context) {
    final l10n = context.l10n;
    final secondary = _draft.highContrast
        ? AppColors.textSecondaryHighContrast
        : AppColors.textSecondary;
    final tertiary = _draft.highContrast
        ? AppColors.textTertiaryHighContrast
        : AppColors.textTertiary;
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(
        textScaler: TextScaler.linear(
          (mq.textScaler.scale(1) * _draft.fontScale).clamp(0.8, 2.0),
        ),
        highContrast: _draft.highContrast || mq.highContrast,
        disableAnimations: _draft.reduceMotion || mq.disableAnimations,
      ),
      child: Container(
        key: const Key('accessibility-preview'),
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _draft.highContrast
                ? AppColors.hairlineHighContrast
                : AppColors.hairline,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.accessibilityPreview, style: AppText.caption.copyWith(color: tertiary)),
            const SizedBox(height: 8),
            Text(l10n.accessibilityPreviewSample, style: AppText.headline),
            const SizedBox(height: 4),
            Text(
              l10n.accessibilityPreviewSample,
              style: AppText.body.copyWith(color: secondary),
            ),
            const SizedBox(height: 12),
            // Motion sample: animates in only when the draft keeps
            // motion on; reduced motion renders it already settled.
            TweenAnimationBuilder<double>(
              key: ValueKey(_draft.reduceMotion),
              tween: Tween(begin: 0, end: 1),
              duration: _draft.reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 600),
              builder: (context, t, child) => Opacity(
                opacity: t,
                child: Transform.translate(
                  offset: Offset(0, 8 * (1 - t)),
                  child: child,
                ),
              ),
              child: Container(
                height: 10,
                width: 120,
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                l10n.theQuickBrownFox,
                textAlign: TextAlign.center,
                style: buildSubtitleTextStyle(
                  _playback,
                  fontSize: 22.0 * _draft.subtitleScale,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sliderRow({
    required String title,
    required String subtitle,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: AppText.body.copyWith(color: AppColors.textPrimary))),
              Text(_percent(value), style: AppText.caption),
            ],
          ),
          Text(subtitle, style: AppText.caption),
          Semantics(
            label: title,
            value: _percent(value),
            child: Slider.adaptive(
              value: value,
              min: min,
              max: max,
              divisions: divisions,
              activeColor: AppColors.accent,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }

  Widget _switchRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SettingsTile(
      icon: icon,
      title: title,
      subtitle: subtitle,
      subtitleMaxLines: null,
      onTap: () => onChanged(!value),
      trailing: Switch.adaptive(
        value: value,
        activeTrackColor: AppColors.accent,
        activeThumbColor: AppColors.textPrimary,
        inactiveTrackColor: AppColors.surface2,
        inactiveThumbColor: AppColors.textSecondary,
        onChanged: onChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (_block != null) {
      return Scaffold(
        appBar: settingsAppBar(l10n.accessibilityTitle),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(l10n.accessibilityBlocked, style: AppText.body),
        ),
      );
    }
    return Scaffold(
      appBar: settingsAppBar(l10n.accessibilityTitle),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Text(l10n.accessibilityBlurb, style: AppText.body),
          if (IncognitoMode.on) ...[
            const SizedBox(height: 8),
            Text(l10n.accessibilitySessionOnly, style: AppText.caption),
          ],
          const SizedBox(height: 16),
          _preview(context),
          const SizedBox(height: 16),
          SettingsCard(
            children: [
              _sliderRow(
                title: l10n.accessibilityFontSize,
                subtitle: l10n.accessibilityFontSizeHint,
                value: _draft.fontScale,
                min: AccessibilityDraft.minFontScale,
                max: AccessibilityDraft.maxFontScale,
                divisions: 13,
                onChanged: (v) =>
                    setState(() => _draft = _draft.copyWith(fontScale: v)),
              ),
              _switchRow(
                icon: Icons.contrast_outlined,
                title: l10n.accessibilityHighContrast,
                subtitle: l10n.accessibilityHighContrastHint,
                value: _draft.highContrast,
                onChanged: (v) =>
                    setState(() => _draft = _draft.copyWith(highContrast: v)),
              ),
              _switchRow(
                icon: Icons.motion_photos_off_outlined,
                title: l10n.accessibilityReduceMotion,
                subtitle: l10n.accessibilityReduceMotionHint,
                value: _draft.reduceMotion,
                onChanged: (v) =>
                    setState(() => _draft = _draft.copyWith(reduceMotion: v)),
              ),
              _sliderRow(
                title: l10n.accessibilitySubtitleSize,
                subtitle: l10n.accessibilitySubtitleSizeHint,
                value: _draft.subtitleScale,
                min: AccessibilityDraft.minSubtitleScale,
                max: AccessibilityDraft.maxSubtitleScale,
                divisions: 8,
                onChanged: (v) => setState(
                  () => _draft = _draft.copyWith(subtitleScale: v),
                ),
              ),
            ],
          ),
          if (_dirty) ...[
            const SizedBox(height: 12),
            Text(l10n.accessibilityUnsaved, style: AppText.caption),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _dirty && !_busy
                      ? () => setState(() => _draft = _baseline)
                      : null,
                  child: Text(l10n.cancel),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _dirty && !_busy ? _confirmApply : null,
                  child: Text(l10n.apply),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
