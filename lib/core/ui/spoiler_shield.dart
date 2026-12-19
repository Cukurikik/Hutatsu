import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../../l10n/l10n.dart';

/// Spoiler shield (UX10): when on, the synopsis of a title the viewer has
/// not started and the thumbnail + description of an episode they have not
/// watched are blurred until tapped open, one item at a time.
///
/// Off by default — it changes what every Detail screen shows, so it is
/// strictly opt-in. The reveal is session-only and per item: nothing is
/// written when an item is opened, so leaving and coming back shields it
/// again (the point is not seeing it by accident, not a permanent unlock).
/// Watched or in-progress items are never shielded; there is nothing left
/// to spoil about something already under way.
class SpoilerShieldPrefs {
  static const String boxName = 'ui_prefs';
  static const String _key = 'spoilerShield';

  /// Live value read by every shield. Off until the viewer turns it on in
  /// Settings > Appearance > Display.
  static bool enabled = false;

  /// Bumped when the toggle changes so shields already on screen apply it
  /// at once instead of waiting for the next navigation.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static Future<Box> _open() async => Hive.isBoxOpen(boxName)
      ? Hive.box(boxName)
      : await openBoxSafely(boxName);

  static Future<void> init() async {
    final box = await _open();
    enabled = box.get(_key, defaultValue: false) as bool;
  }

  static Future<void> setEnabled(bool value) async {
    enabled = value;
    revision.value++;
    await (await _open()).put(_key, value);
  }
}

/// The one decision every surface shares: shield only when the viewer opted
/// in, the item is untouched, and this item has not been tapped open yet.
bool spoilerShielded({
  required bool enabled,
  required bool started,
  required bool revealed,
}) => enabled && !started && !revealed;

/// Blur strength for shielded content. Strong enough that episode stills
/// and synopsis text are unreadable, light enough that the layout (and
/// where the tap target is) stays obvious.
const double kSpoilerBlurSigma = 14;

/// Wraps [child] in the shield: blurred with a "hidden, tap to reveal"
/// cover while [spoilerShielded] holds, plain [child] otherwise.
///
/// [itemKey] identifies the item (episode id, synopsis text): when a list
/// cell is recycled for a different item the reveal resets, so opening one
/// episode's description never unshields the next episode that reuses the
/// slot. [started] is watched/in-progress for an episode, has-any-mark for
/// a title synopsis.
///
/// The cover is a real button for screen readers and the blurred child is
/// excluded from semantics, so a spoiler is never read aloud either. The
/// tap is consumed here — inside an episode row it reveals instead of
/// starting playback.
class SpoilerShield extends StatefulWidget {
  const SpoilerShield({
    super.key,
    required this.itemKey,
    required this.started,
    required this.child,
    this.compact = false,
  });

  final Object itemKey;
  final bool started;
  final Widget child;

  /// Small cover (icon only) for tight slots like an episode description;
  /// the full cover also names what is hidden.
  final bool compact;

  @override
  State<SpoilerShield> createState() => _SpoilerShieldState();
}

class _SpoilerShieldState extends State<SpoilerShield> {
  bool _revealed = false;

  @override
  void didUpdateWidget(SpoilerShield oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemKey != widget.itemKey) _revealed = false;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: SpoilerShieldPrefs.revision,
      builder: (context, _, _) {
        final shielded = spoilerShielded(
          enabled: SpoilerShieldPrefs.enabled,
          started: widget.started,
          revealed: _revealed,
        );
        if (!shielded) return widget.child;
        return Semantics(
          button: true,
          label: context.l10n.spoilerHiddenTapToReveal,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _revealed = true),
            child: Stack(
              children: [
                ExcludeSemantics(
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(
                      sigmaX: kSpoilerBlurSigma,
                      sigmaY: kSpoilerBlurSigma,
                    ),
                    child: widget.child,
                  ),
                ),
                // Visual only: the Semantics above already names the
                // cover once; without this the cover text merges into
                // that label and it is announced twice.
                Positioned.fill(
                  child: ExcludeSemantics(
                    child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.bg.withValues(alpha: 0.35),
                    ),
                    child: Center(
                      child: widget.compact
                          ? const Icon(
                              Icons.visibility_off_rounded,
                              color: Colors.white,
                              size: 18,
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.visibility_off_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    context.l10n.spoilerHiddenTapToReveal,
                                    style: AppText.caption.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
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
          ),
        );
      },
    );
  }
}

/// Thumbnail-only shield for episode stills: the still is blurred while
/// the episode is untouched, but the row keeps its own tap (play) and
/// long-press, so there is no reveal tap here — watching the episode, or
/// turning the shield off, is what unblurs it. Decorative: the row's
/// semantics already announce watched/not-watched.
class SpoilerShieldedArt extends StatelessWidget {
  const SpoilerShieldedArt({
    super.key,
    required this.started,
    required this.child,
  });

  final bool started;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: SpoilerShieldPrefs.revision,
      builder: (context, _, _) {
        final shielded = spoilerShielded(
          enabled: SpoilerShieldPrefs.enabled,
          started: started,
          revealed: false,
        );
        if (!shielded) return child;
        return Stack(
          fit: StackFit.expand,
          children: [
            ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: kSpoilerBlurSigma,
                sigmaY: kSpoilerBlurSigma,
              ),
              child: child,
            ),
            const Positioned(
              right: 4,
              bottom: 4,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0xB3000000),
                  borderRadius: BorderRadius.all(Radius.circular(6)),
                ),
                child: Padding(
                  padding: EdgeInsets.all(3),
                  child: Icon(
                    Icons.visibility_off_rounded,
                    color: Colors.white,
                    size: 11,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
