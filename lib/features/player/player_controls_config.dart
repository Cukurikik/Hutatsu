import 'package:flutter/material.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

/// The set of player bottom-bar controls the user can arrange.
///
/// One list, shared by the player and the Settings screen that reorders them,
/// so the two can't drift apart: adding a control here is all it takes for it
/// to appear in Settings, and it lands in Hidden until someone puts it on the
/// bar (see [PlayerControlsConfig.hidden]).
class PlayerControl {
  const PlayerControl(this.id, this.label, this.icon, {this.pinned = false});

  /// Stable key written to prefs — never rename one of these, it's what a
  /// user's saved layout refers to.
  final EntityId id;
  final String label;
  final IconData icon;

  /// Can be moved and reordered but never hidden. Only ⋮ More, which is the
  /// way back to everything sitting in Hidden — without it you could hide
  /// your way into a bar with no route to the controls you put away.
  final bool pinned;
}

/// Every arrangeable control, in the order they appear in Settings' Hidden
/// section.
///
/// Back, Lock and Settings are deliberately absent: they're fixed in the top
/// bar. Losing the way out of the player, or the route to the screen that
/// arranges all this, isn't something to leave one tap away behind a toggle.
const List<PlayerControl> kPlayerControls = [
  PlayerControl(EntityId('speed'), 'Speed', Icons.speed_rounded),
  PlayerControl(EntityId('tracks'), 'Audio & subs', Icons.subtitles_rounded),
  PlayerControl(EntityId('quality'), 'Quality', Icons.high_quality_rounded),
  PlayerControl(EntityId('sources'), 'Sources', Icons.layers_rounded),
  PlayerControl(EntityId('more'), 'More', Icons.more_vert_rounded, pinned: true),
  PlayerControl(EntityId('episodes'), 'Episodes', Icons.video_library_outlined),
  PlayerControl(EntityId('fit'), 'Aspect ratio', Icons.fit_screen_rounded),
  PlayerControl(EntityId('rotate'), 'Portrait', Icons.screen_rotation_rounded),
  PlayerControl(EntityId('cast'), 'Cast', Icons.cast),
  PlayerControl(EntityId('info'), 'Playback stats', Icons.info_outline_rounded),
  PlayerControl(EntityId('decoder'), 'Decoder', Icons.memory_rounded),
  PlayerControl(EntityId('enhance'), 'Anime4K', Icons.auto_awesome_rounded),
  PlayerControl(EntityId('colour'), 'Colour', Icons.palette_outlined),
  PlayerControl(EntityId('snapshot'), 'Snapshot', Icons.photo_camera_rounded),
  PlayerControl(EntityId('sleep'), 'Sleep timer', Icons.bedtime_outlined),
  PlayerControl(EntityId('pip'), 'Picture-in-picture', Icons.picture_in_picture_alt_rounded),
  PlayerControl(EntityId('danmaku'), 'Danmaku', Icons.comment_outlined),
  PlayerControl(EntityId('eq'), 'Equalizer', Icons.equalizer_rounded),
  PlayerControl(EntityId('abRepeat'), 'A–B repeat', Icons.repeat_rounded),
];

/// Where a control can be put.
enum ControlSlot { top, left, right, hidden }

extension ControlSlotLabel on ControlSlot {
  /// English fallback, kept for contexts without localizations.
  String get label => switch (this) {
    ControlSlot.top => 'Top bar',
    ControlSlot.left => 'Left side',
    ControlSlot.right => 'Right side',
    ControlSlot.hidden => 'Hidden',
  };

  String localizedLabel(AppLocalizations l10n) => switch (this) {
    ControlSlot.top => l10n.controlSlotTop,
    ControlSlot.left => l10n.controlSlotLeft,
    ControlSlot.right => l10n.controlSlotRight,
    ControlSlot.hidden => l10n.controlSlotHidden,
  };
}

extension PlayerControlLabel on PlayerControl {
  /// The control's name in the user's language. [PlayerControl.label]
  /// stays as the English fallback/data label; every arrangeable
  /// control maps to an existing localized string (danmaku included),
  /// so the arrange-controls screen never leaks English. An unknown
  /// id from a newer build falls back to its data label.
  String localizedLabel(AppLocalizations l10n) => switch (id.value) {
    'speed' => l10n.speed,
    'tracks' => l10n.audioSubs,
    'quality' => l10n.quality,
    'sources' => l10n.sources,
    'more' => l10n.more,
    'episodes' => l10n.episodes,
    'fit' => l10n.aspectRatio,
    'rotate' => l10n.portrait,
    'cast' => l10n.cast,
    'info' => l10n.playbackStats,
    'decoder' => l10n.playerInfoDecoder,
    'enhance' => l10n.anime4kEnhancement,
    'colour' => l10n.colour,
    'snapshot' => l10n.snapshot,
    'sleep' => l10n.sleepTimer,
    'pip' => l10n.pictureInPicture,
    'danmaku' => l10n.danmakuShortLabel,
    'eq' => l10n.audioEqualizer,
    'abRepeat' => l10n.abRepeat,
    _ => label,
  };
}

PlayerControl? controlById(EntityId id) {
  for (final c in kPlayerControls) {
    if (c.id == id) return c;
  }
  return null; // an id from a newer build, or one we've since removed
}

/// A user's bar layout: what sits on the left, what sits on the right, and —
/// by subtraction — what's hidden.
///
/// Hidden is derived rather than stored, which is what makes this survive app
/// updates: a control added in a later version simply isn't in either saved
/// list, so it falls into Hidden on its own. Storing all three lists would
/// mean migrating every saved layout each time we add a button.
class PlayerControlsConfig {
  const PlayerControlsConfig({
    required this.top,
    required this.left,
    required this.right,
  });

  final List<String> top;
  final List<String> left;
  final List<String> right;

  /// What the player looks like out of the box — exactly the layout that
  /// shipped before this screen existed, so nobody's player changes unless
  /// they ask it to.
  /// The top bar shares its row with the show title, plus the fixed back,
  /// lock and settings buttons. Past five the title has no room left, so this
  /// is a hard cap rather than something to discover in the player.
  static const int maxTop = 5;

  static const List<String> defaultTop = ['cast', 'info'];
  static const List<String> defaultLeft = [
    'speed',
    'tracks',
    'quality',
    'sources',
    'more',
  ];
  static const List<String> defaultRight = ['episodes', 'rotate', 'fit'];

  static const PlayerControlsConfig defaults = PlayerControlsConfig(
    top: defaultTop,
    left: defaultLeft,
    right: defaultRight,
  );

  /// Everything not placed anywhere, in registry order.
  List<String> get hidden => [
    for (final c in kPlayerControls)
      if (!top.contains(c.id) &&
          !left.contains(c.id) &&
          !right.contains(c.id))
        c.id,
  ];

  List<String> forSlot(ControlSlot slot) => switch (slot) {
    ControlSlot.top => top,
    ControlSlot.left => left,
    ControlSlot.right => right,
    ControlSlot.hidden => hidden,
  };

  ControlSlot slotOf(EntityId id) {
    if (top.contains(id)) return ControlSlot.top;
    if (left.contains(id)) return ControlSlot.left;
    if (right.contains(id)) return ControlSlot.right;
    return ControlSlot.hidden;
  }

  /// Drops ids we no longer know about (a layout saved by a newer build, or a
  /// control since removed), removes any duplicate that ended up in two slots,
  /// and forces the pinned ones back if they've gone missing — so a stale or
  /// bad save can't leave someone with no route to what they put away.
  PlayerControlsConfig sanitised() {
    final seen = <String>{};
    List<String> clean(List<EntityId> ids) => [
      for (final id in ids)
        if (controlById(id) != null && seen.add(id)) id,
    ];
    final t = clean((top).map(EntityId.new).toList());
    final l = clean((left).map(EntityId.new).toList());
    final r = clean((right).map(EntityId.new).toList());
    // An over-full top bar (an older save, or one written by a build with a
    // higher cap) drops its extras rather than squeezing the title to nothing.
    // They fall to Hidden, which is recoverable — ⋮ More reaches everything.
    if (t.length > maxTop) t.removeRange(maxTop, t.length);
    for (final c in kPlayerControls) {
      if (c.pinned && !seen.contains(c.id)) l.add(c.id);
    }
    return PlayerControlsConfig(top: t, left: l, right: r);
  }
}
