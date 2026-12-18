// Hero action buttons, pills and section pills for the TV detail page.

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/tv/tv_focusable.dart';

import 'detail_tv_backdrop.dart';

/// A TV detail action: the Play pill, or a round icon button that opens out
/// to show its label while focused. White when focused, glass otherwise.
class TvDetailAction extends StatelessWidget {
  const TvDetailAction({
    super.key,
    this.focusKey,
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.active = false,
    this.toggleable = false,
    this.autofocus = false,
  });

  /// Key for the focusable button itself.
  final Key? focusKey;

  /// The button's icon.
  final IconData icon;

  /// The button's name; always shown on [primary], on focus otherwise.
  final String label;

  /// What OK does.
  final VoidCallback onTap;

  /// The wide Play pill.
  final bool primary;

  /// Tints the icon to show the action is on (in My List, tracked, filtered).
  final bool active;

  /// True when [active] is an on/off state worth announcing, not just
  /// a tint.
  final bool toggleable;

  /// Takes focus when the page opens.
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: toggleable ? active : null,
      child: TvFocusable(
      key: focusKey,
      autofocus: autofocus,
      variant: TvFocusVariant.none,
      // Bottom-align against the page so focusing an action always shows the
      // page from its top.
      focusScrollAlignment: 1,
      focusScrollCurve: Curves.easeOutCubic,
      focusScrollDuration: const Duration(milliseconds: 420),
      onTap: onTap,
      semanticLabel: label,
      builder: (focused) {
        final fg = focused ? Colors.black : Colors.white;
        final showLabel = primary || focused;
        return AnimatedScale(
          scale: focused ? 1.05 : 1,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            height: 44,
            padding: EdgeInsets.symmetric(horizontal: showLabel ? 20 : 11),
            decoration: BoxDecoration(
              color: focused
                  ? Colors.white
                  : Colors.white.withValues(alpha: primary ? 0.22 : 0.12),
              borderRadius: BorderRadius.circular(22),
              boxShadow: focused
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.4),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: ExcludeSemantics(
              child: AnimatedSize(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 22,
                      color: active && !focused ? AppColors.accent : fg,
                    ),
                    if (showLabel) ...[
                      const SizedBox(width: 8),
                      Text(
                        label,
                        style: TextStyle(
                          color: fg,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
      ),
    );
  }
}

/// A small rounded chip on the TV detail page: a season, an episode range or
/// Sub / Dub. White while focused, lighter glass when [selected].
class TvDetailPill extends StatelessWidget {
  const TvDetailPill({
    super.key,
    this.focusKey,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  /// Key for the chip itself: on the focusable chip when enabled,
  /// on the disabled semantics node when not, so the pill is
  /// findable (and provably focus-free) in both states.
  final Key? focusKey;

  /// The chip's text.
  final String label;

  /// Whether this is the season / range / version being shown.
  final bool selected;

  /// What OK does. Null renders an honestly disabled pill: not
  /// focusable, semantics disabled, dimmed — never a focusable
  /// no-op the D-pad can land on.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final onTap = this.onTap;
    if (onTap == null) {
      return Semantics(
        key: focusKey,
        selected: selected,
        enabled: false,
        label: label,
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(17),
          ),
          child: ExcludeSemantics(
            child: Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.35),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      );
    }
    return Semantics(
      selected: selected,
      child: TvFocusable(
        key: focusKey,
        variant: TvFocusVariant.none,
        focusScrollEdgeMargin: kTvDetailRowEdge,
        focusScrollAlignment: 0.4,
        focusScrollCurve: Curves.easeOutCubic,
        focusScrollDuration: const Duration(milliseconds: 380),
        onTap: onTap,
        semanticLabel: label,
        builder: (focused) => AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: focused
                ? Colors.white
                : Colors.white.withValues(alpha: selected ? 0.22 : 0.08),
            borderRadius: BorderRadius.circular(17),
          ),
          child: ExcludeSemantics(
            child: Text(
              label,
              style: TextStyle(
                color: focused ? Colors.black : Colors.white,
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The TV detail page's section pills (Episodes, Cast, Relations) on a dark
/// glass strip, styled like the home's catalogue pills. Moving onto a pill
/// shows its section below; OK does the same.
class TvDetailSections extends StatelessWidget {
  const TvDetailSections({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelect,
  });

  /// One label per section, in order.
  final List<String> labels;

  /// Index of the section shown below.
  final int selected;

  /// Shows section [index].
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(kTvDetailEdge, 20, 0, 6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (i, label) in labels.indexed)
                Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  onFocusChange: (has) {
                    if (has && i != selected) onSelect(i);
                  },
                  child: Semantics(
                    selected: i == selected,
                    child: TvFocusable(
                      key: ValueKey('tv-detail-section-$i'),
                      onTap: () => onSelect(i),
                      variant: TvFocusVariant.none,
                      focusScrollEdgeMargin: kTvDetailRowEdge,
                      focusScrollAlignment: 0.4,
                      focusScrollCurve: Curves.easeOutCubic,
                      focusScrollDuration: const Duration(milliseconds: 380),
                      semanticLabel: label,
                      // One eased value drives fill, text colour and lift so
                      // focus and selection glide instead of snapping.
                      builder: (focused) => TweenAnimationBuilder<double>(
                        tween: Tween(
                          end: focused ? 1 : (i == selected ? 0.85 : 0),
                        ),
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                        builder: (context, t, _) => Transform.scale(
                          scale: 1 + 0.06 * (focused ? t : 0),
                          child: Container(
                            height: 34,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: t),
                              borderRadius: BorderRadius.circular(17),
                            ),
                            child: ExcludeSemantics(
                              child: Text(
                                label,
                                style: TextStyle(
                                  color: Color.lerp(
                                    Colors.white.withValues(alpha: 0.78),
                                    Colors.black,
                                    (t * 1.6).clamp(0.0, 1.0),
                                  ),
                                  fontSize: 14,
                                  fontWeight: i == selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
