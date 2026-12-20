import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_focusable.dart';
import '../../l10n/l10n.dart';
import 'danmaku_overlay.dart';

/// Where a [DanmakuQuickButton] is rendered in the player.
enum DanmakuQuickStyle {
  /// Plain [IconButton] matching the player's top bar.
  topBar,

  /// Chip-less bar button matching the player's bottom bars.
  bar,

  /// Full-width row with a switch, for the player's More sheet.
  moreRow,

  /// Icon + label column for the TV D-pad control bar
  /// (`PlayerTvControls` geometry). Always D-pad focusable so a remote
  /// user can land on it and hear why it is unavailable; while off +
  /// gate closed, activating it is an honest no-op.
  tvBar,
}

/// Stored danmaku opt-in, read fail-closed: a wrong-typed stored value
/// or unregistered prefs read OFF, never crash the player.
bool danmakuOptInOn() {
  try {
    return sl.isRegistered<PlaybackPrefs>()
        ? sl<PlaybackPrefs>().danmakuEnabled
        : false;
  } on Object {
    return false;
  }
}

/// Whether the opt-in may be turned ON right now (identity half of the
/// overlay gate). A profile store that is not registered yet reads
/// closed: unloaded identity + Kids.
bool danmakuCanEnableNow() {
  final store = sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
  return danmakuOptInCanEnable(
    identityLoaded: store?.isLoadedForCurrentUser ?? false,
    isKidsProfile: store?.activeProfile.isKids ?? true,
    incognito: IncognitoMode.on,
  );
}

bool _danmakuToggling = false;

/// Flip the opt-in with the gate re-checked at activation time, so a
/// stale button can never enable danmaku after a profile/incognito
/// flip. Turning OFF never consults the gate. One write at a time
/// across every surface: a double activation while the pref write is
/// in flight must not compute the same next value twice.
Future<void> toggleDanmakuOptIn() async {
  if (_danmakuToggling) return;
  _danmakuToggling = true;
  try {
    final next = !danmakuOptInOn();
    if (next && !danmakuCanEnableNow()) return;
    if (!sl.isRegistered<PlaybackPrefs>()) return;
    try {
      await sl<PlaybackPrefs>().setDanmakuEnabled(next);
    } on Object {
      // A failed pref write leaves the opt-in as it was; surfaces
      // re-read the stored value instead of showing unsaved state.
    }
  } finally {
    _danmakuToggling = false;
  }
}

/// Quick danmaku (scrolling comments) toggle inside the player.
///
/// Same opt-in pref and same fail-closed gate as the Settings row
/// (`danmakuOptInCanEnable`): turning danmaku ON requires a loaded
/// identity, a non-Kids profile and incognito off, re-checked at tap
/// time so a stale button can never enable it after a profile or
/// incognito flip. Turning it OFF is always allowed. While the gate
/// is closed and danmaku is off, the button is disabled rather than
/// pretending a tap did something; the More-row variant also says
/// why. The content half of the gate (proven-safe title or the 18+
/// toggle) stays a per-title playback check in the overlay, so this
/// button alone never shows danmaku on an unproven-safe title.
///
/// Self-binding like the overlay: it listens to the opt-in, incognito
/// and profile notifiers, so Settings, the bar button and the More
/// row can never disagree about the current state. A profile store
/// registered after this button mounts is picked up on the next
/// rebuild; until then the gate reads closed (fail-closed).
class DanmakuQuickButton extends StatefulWidget {
  const DanmakuQuickButton({super.key, required this.style, this.onInteract});

  final DanmakuQuickStyle style;

  /// Bumps the player's controls auto-hide timer, like every other
  /// control interaction. Optional: the More sheet already counts as
  /// interaction when it opens.
  final VoidCallback? onInteract;

  @override
  State<DanmakuQuickButton> createState() => _DanmakuQuickButtonState();
}

class _DanmakuQuickButtonState extends State<DanmakuQuickButton> {
  ViewerProfileStore? _store;

  @override
  void initState() {
    super.initState();
    _store = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    PlaybackPrefs.danmakuChanges.addListener(_refresh);
    IncognitoMode.notifier.addListener(_refresh);
    _store?.active.addListener(_refresh);
    _store?.identityRevision.addListener(_refresh);
  }

  @override
  void dispose() {
    PlaybackPrefs.danmakuChanges.removeListener(_refresh);
    IncognitoMode.notifier.removeListener(_refresh);
    _store?.active.removeListener(_refresh);
    _store?.identityRevision.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _toggle() async {
    widget.onInteract?.call();
    await toggleDanmakuOptIn();
    // Re-read the stored value: a gate-closed activation or a failed
    // write must not leave a stale on/off rendering behind.
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return DanmakuQuickButtonView(
      style: widget.style,
      value: danmakuOptInOn(),
      canEnable: danmakuCanEnableNow(),
      onToggle: _toggle,
    );
  }
}

/// Pure presentation for [DanmakuQuickButton], split out so the
/// enabled/disabled and on/off states are widget-testable without DI.
class DanmakuQuickButtonView extends StatelessWidget {
  const DanmakuQuickButtonView({
    super.key,
    required this.style,
    required this.value,
    required this.canEnable,
    required this.onToggle,
  });

  final DanmakuQuickStyle style;

  /// Current opt-in value.
  final bool value;

  /// Whether turning the opt-in on is allowed in the current state.
  final bool canEnable;

  final VoidCallback onToggle;

  /// Off + gate closed is the only dead state; an already-on opt-in
  /// can always be turned back off.
  bool get _enabled => value || canEnable;

  IconData get _icon =>
      value ? Icons.comment_rounded : Icons.comment_outlined;

  Color get _iconColor {
    if (!_enabled) return AppColors.textSecondary;
    return value ? AppColors.accent : AppColors.textPrimary;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final label = '${l10n.danmakuComments}: ${value ? l10n.on : l10n.off}';
    // A disabled bar/top button has no room for the reason text the
    // More row shows, so its tooltip/semantics carry it instead of
    // leaving a dead button unexplained.
    final tooltipLabel = _enabled
        ? label
        : '$label. ${l10n.danmakuCommentsUnavailableSubtitle}';
    switch (style) {
      case DanmakuQuickStyle.topBar:
        return IconButton(
          icon: Icon(_icon, color: _iconColor),
          tooltip: tooltipLabel,
          onPressed: _enabled ? onToggle : null,
        );
      case DanmakuQuickStyle.bar:
        return Tooltip(
          message: tooltipLabel,
          child: Semantics(
            button: true,
            enabled: _enabled,
            label: tooltipLabel,
            child: InkWell(
              onTap: _enabled ? onToggle : null,
              customBorder: const CircleBorder(),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Icon(_icon, color: _iconColor, size: 24),
              ),
            ),
          ),
        );
      case DanmakuQuickStyle.tvBar:
        // Same geometry as PlayerTvControls._barButton so the row
        // stays even; state is icon fill + accent, never colour alone
        // (the label and semantics carry On/Off too).
        return TvFocusable(
          onTap: _enabled ? onToggle : null,
          isButton: _enabled,
          semanticLabel: tooltipLabel,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _icon,
                  color: !_enabled
                      ? Colors.white38
                      : value
                      ? AppColors.accent
                      : Colors.white,
                  size: 26,
                ),
                const SizedBox(height: 4),
                ExcludeSemantics(
                  child: Text(
                    l10n.danmakuShortLabel,
                    style: AppText.caption.copyWith(
                      color: _enabled ? Colors.white : Colors.white38,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      case DanmakuQuickStyle.moreRow:
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _enabled ? onToggle : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 11,
                ),
                child: Row(
                  children: [
                    Icon(_icon, color: _iconColor, size: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            label,
                            style: AppText.body.copyWith(
                              color: _enabled
                                  ? AppColors.textPrimary
                                  : AppColors.textSecondary,
                              fontSize: 14,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (!_enabled)
                            Text(
                              l10n.danmakuCommentsUnavailableSubtitle,
                              style: AppText.body.copyWith(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      value: value,
                      onChanged: _enabled ? (_) => onToggle() : null,
                      activeTrackColor: AppColors.accent,
                      activeThumbColor: AppColors.textPrimary,
                      inactiveTrackColor: AppColors.surface2,
                      inactiveThumbColor: AppColors.textSecondary,
                      materialTapTargetSize:
                          MaterialTapTargetSize.shrinkWrap,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
    }
  }
}
