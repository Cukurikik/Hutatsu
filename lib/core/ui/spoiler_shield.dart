import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../di/injector.dart';
import '../privacy/incognito_mode.dart';
import '../profiles/profile_scope.dart';
import '../profiles/viewer_profile.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';

/// Spoiler shield (UX10): opt-in blur over the synopsis and thumbnail of
/// episodes that have not been watched yet, revealed one item at a time.
///
/// Default OFF — with the shield off every surface renders exactly as
/// before. The preference is stored per profile; in incognito it is
/// session-only and never persisted, and per-item reveals are always
/// session-only (never written anywhere), keyed by profile + incognito
/// state so a reveal can never leak across profiles or out of incognito.
///
/// Fail-closed rules:
///  * Toggling needs a loaded identity, so the preference is never
///    written into the wrong profile's bucket. Kids profiles may toggle
///    (the shield is protective); incognito toggles session-only.
///  * Revealing needs a loaded identity, and a Kids profile can never
///    reveal an adult title's synopsis/thumbnail through the shield.
///    Adult content itself stays gated by the existing Kids/identity
///    gates — this is the spoiler layer, not a second adult gate.
///  * A wrong-typed stored value reads OFF, never crashes a list.

/// Whether an episode's synopsis/thumbnail should be covered.
bool spoilerShieldShouldCover({
  required bool enabled,
  required bool watched,
  required bool inProgress,
}) => enabled && !watched && !inProgress;

/// Whether the shield may be toggled right now.
bool spoilerShieldCanToggle({required bool identityLoaded}) => identityLoaded;

/// Whether a covered item may be revealed right now.
bool spoilerShieldCanReveal({
  required bool identityLoaded,
  required bool isKidsProfile,
  required bool isAdultTitle,
}) => identityLoaded && !(isKidsProfile && isAdultTitle);

/// Per-profile shield preference (Hive `ui_prefs`, profile-scoped key)
/// plus the incognito session-only override.
abstract final class SpoilerShieldPrefs {
  static const String boxName = 'ui_prefs';
  static const String _legacyKey = 'spoilerShield';

  /// Bumped on every preference change so live lists/settings agree.
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  /// Incognito session value. Null until toggled in incognito; never
  /// persisted, and dropped when incognito ends (see [resetSession]).
  static bool? _sessionValue;
  static bool _incognitoListenerArmed = false;

  static void _armIncognitoListener() {
    if (_incognitoListenerArmed) return;
    _incognitoListenerArmed = true;
    IncognitoMode.notifier.addListener(() {
      if (!IncognitoMode.on) resetSession();
    });
  }

  static String keyFor(ProfileId profileId) =>
      profileScopedKey(profileId, _legacyKey);

  /// The box, or null when closed or foreign-typed.
  ///
  /// If some other owner opened `ui_prefs` with a concrete type, a
  /// plain Hive.box call crashes HiveError — on the synchronous
  /// read list building uses. Fail closed instead: reads default
  /// OFF and writes stay inert, leaving the foreign box untouched
  /// and never reopening it (same whitelist as NavPrefs).
  static Box<dynamic>? get _box {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return Hive.box<dynamic>(boxName);
    } on HiveError {
      // Foreign-typed: fall through to the whitelist.
    }
    try {
      return Hive.box<Object?>(boxName);
    } on HiveError {
      // Not Object?-typed either.
    }
    try {
      return Hive.box<Object>(boxName);
    } on HiveError {
      return null;
    }
  }

  static Future<Box<dynamic>?> _open() async =>
      Hive.isBoxOpen(boxName) ? _box : await openBoxSafely(boxName);

  /// Synchronous read for list building. A box that is not open yet, or
  /// a wrong-typed value, reads OFF (the pre-UX10 behaviour).
  static bool enabledFor(ProfileId profileId, {required bool incognito}) {
    _armIncognitoListener();
    if (incognito) return _sessionValue ?? false;
    return _box?.get(keyFor(profileId)) == true;
  }

  static Future<void> setEnabled(
    ProfileId profileId,
    bool value, {
    required bool incognito,
  }) async {
    if (incognito) {
      _sessionValue = value;
    } else {
      await (await _open())?.put(keyFor(profileId), value);
    }
    changes.value++;
  }

  /// Drop the incognito session value (called when incognito ends, so
  /// the next incognito session starts from the stored preference's
  /// absence — OFF — rather than inheriting the last session's choice).
  static void resetSession() {
    if (_sessionValue == null) return;
    _sessionValue = null;
    changes.value++;
  }

  @visibleForTesting
  static void debugResetSession() => _sessionValue = null;
}


/// Current shield state resolved from the live stores, fail-closed:
/// no profile store / identity not loaded reads disabled + cannot
/// toggle + cannot reveal (old behaviour, nothing leaks by guessing).
({bool enabled, bool canToggle, bool canReveal, String itemScope})
spoilerShieldNow({required bool isAdultTitle}) {
  final store = sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
  final loaded = store?.isLoadedForCurrentUser ?? false;
  final incognito = IncognitoMode.on;
  if (store == null || !loaded) {
    return (
      enabled: false,
      canToggle: false,
      canReveal: false,
      itemScope: 'unloaded',
    );
  }
  final profileId = store.dataProfileId;
  return (
    enabled: SpoilerShieldPrefs.enabledFor(profileId, incognito: incognito),
    canToggle: spoilerShieldCanToggle(identityLoaded: true),
    canReveal: spoilerShieldCanReveal(
      identityLoaded: true,
      isKidsProfile: store.activeProfile.isKids,
      isAdultTitle: isAdultTitle,
    ),
    itemScope: '${store.ownerKey}|$profileId|${incognito ? 'incognito' : 'normal'}',
  );
}

/// Session-only revealed items, shared by every shield surface so
/// revealing an episode's thumbnail also reveals its synopsis.
abstract final class SpoilerShieldReveals {
  static final Set<String> _revealed = <String>{};
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static bool isRevealed(String itemKey) => _revealed.contains(itemKey);

  static void reveal(String itemKey) {
    if (!_revealed.add(itemKey)) return;
    revision.value++;
  }

  @visibleForTesting
  static void debugClear() {
    _revealed.clear();
    revision.value++;
  }
}

/// Covers [child] with a blur + reveal affordance while [covered] and
/// the item has not been revealed this session. The covered child is
/// excluded from semantics, so a screen reader cannot read the hidden
/// synopsis; the reveal control carries [revealLabel] instead. A tap
/// on the cover reveals only this item and never reaches the row's own
/// tap (play) underneath. When [canReveal] is false the cover is inert
/// (Kids + adult title, or identity not loaded).
class SpoilerShield extends StatefulWidget {
  const SpoilerShield({
    super.key,
    this.covered,
    this.canReveal,
    required this.itemKey,
    this.revealLabel,
    this.started = false,
    this.compact = false,
    required this.child,
  });

  final bool? covered;
  final bool? canReveal;
  final bool started;

  /// Session reveal identity: profile scope + show + episode.
  final Object itemKey;

  /// Accessible label / visible hint for the reveal control.
  final String? revealLabel;

  /// Icon-only cover for small thumbnails.
  final bool compact;

  final Widget child;

  @override
  State<SpoilerShield> createState() => _SpoilerShieldState();
}

class _SpoilerShieldState extends State<SpoilerShield> {
  @override
  void initState() {
    super.initState();
    SpoilerShieldReveals.revision.addListener(_refresh);
  }

  @override
  void dispose() {
    SpoilerShieldReveals.revision.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final now = spoilerShieldNow(isAdultTitle: false);
    final covered = widget.covered ?? (now.enabled && !widget.started);
    final canReveal = widget.canReveal ?? now.canReveal;
    final revealLabel = widget.revealLabel ?? 'Spoiler hidden. Tap to reveal.';
    if (!covered ||
        SpoilerShieldReveals.isRevealed(widget.itemKey.toString())) {
      return widget.child;
    }
    return Stack(
      fit: StackFit.passthrough,
      children: [
        ExcludeSemantics(
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: widget.child,
          ),
        ),
        Positioned.fill(
          child: Semantics(
            button: canReveal,
            label: revealLabel,
            child: Material(
              color: AppColors.bg.withValues(alpha: 0.35),
              child: InkWell(
                onTap: canReveal
                    ? () =>
                          SpoilerShieldReveals.reveal(widget.itemKey.toString())
                    : null,
                child: Center(
                  child: widget.compact
                      ? const Icon(
                          Icons.visibility_off_rounded,
                          color: Colors.white,
                          size: 20,
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.visibility_off_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                revealLabel,
                                style: AppText.caption.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Thumbnail-only shield (HEAD surface): blurred while untouched,
/// row tap stays with the row; no reveal tap here.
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
      valueListenable: SpoilerShieldPrefs.changes,
      builder: (context, _, _) {
        final shielded =
            spoilerShieldNow(isAdultTitle: false).enabled && !started;
        if (!shielded) return child;
        return Stack(
          fit: StackFit.expand,
          children: [
            ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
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
                    size: 14,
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
