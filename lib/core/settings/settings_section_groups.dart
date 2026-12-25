import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

import '../playback/playback_prefs.dart';

/// UR8 Settings groups: every Settings section gets an icon, a
/// one-line explanation, and a per-section reset.
///
/// Reset is whitelist-only: it deletes exactly the preference keys
/// listed for that section from the playback prefs box, so defaults
/// return through the existing getters. Identity, tracker, account
/// and secret keys are never listed and can never be reset here;
/// sections without resettable keys (account, about, ...) expose
/// no reset at all instead of a fake one.
///
/// Fail-closed: identity not loaded, a Kids actor, or incognito
/// blocks reset with zero deletes (reset is a persistent device
/// change; Kids/incognito must not alter adult settings).
class SettingsSectionGroup {
  const SettingsSectionGroup({
    required this.section,
    required this.icon,
    required this.description,
    this.resetKeys = const [],
  });
  final String section;
  final IconData icon;
  final String description;
  final List<String> resetKeys;
  bool get resettable => resetKeys.isNotEmpty;
}

const settingsSectionGroups = <SettingsSectionGroup>[
  SettingsSectionGroup(
    section: 'account',
    icon: Icons.person_rounded,
    description: 'Connected services and your account.',
  ),
  SettingsSectionGroup(
    section: 'watchParty',
    icon: Icons.groups_rounded,
    description: 'Watch together with other people.',
  ),
  SettingsSectionGroup(
    section: 'sources',
    icon: Icons.extension_rounded,
    description: 'Extensions and content sources.',
  ),
  SettingsSectionGroup(
    section: 'playback',
    icon: Icons.play_circle_rounded,
    description: 'Quality, autoplay, subtitles and the player.',
    resetKeys: [
      'defaultQuality',
      'defaultCategory',
      'autoplayNext',
      'autoplayTrailer',
      'trailerHd',
      'defaultSpeed',
      'seekSeconds',
      'tvSeekSeconds',
      'seekButtons',
      'keepScreenOn',
      'autoResume',
    ],
  ),
  SettingsSectionGroup(
    section: 'reading',
    icon: Icons.menu_book_rounded,
    description: 'Reader layout and reading behaviour.',
  ),
  SettingsSectionGroup(
    section: 'history',
    icon: Icons.history_rounded,
    description: 'Watch and reading history.',
  ),
  SettingsSectionGroup(
    section: 'downloads',
    icon: Icons.download_rounded,
    description: 'Downloads, storage and offline copies.',
  ),
  SettingsSectionGroup(
    section: 'interface',
    icon: Icons.palette_rounded,
    description: 'Appearance, layout and accessibility.',
  ),
  SettingsSectionGroup(
    section: 'notifications',
    icon: Icons.notifications_rounded,
    description: 'Episode and download notifications.',
  ),
  SettingsSectionGroup(
    section: 'advanced',
    icon: Icons.tune_rounded,
    description: 'Advanced and experimental options.',
  ),
  SettingsSectionGroup(
    section: 'about',
    icon: Icons.info_rounded,
    description: 'Version, contributors and licences.',
  ),
];

SettingsSectionGroup? settingsSectionGroup(String section) {
  for (final g in settingsSectionGroups) {
    if (g.section == section) return g;
  }
  return null;
}

enum SettingsResetBlock { identityNotLoaded, incognito, notResettable }

/// Deletes only [SettingsSectionGroup.resetKeys] for [section].
/// Returns the block when gated (zero deletes), null on success.
/// Unknown sections are not resettable, never a broad wipe.
Future<SettingsResetBlock?> resetSettingsSection(
  String section, {
  required bool identityLoaded,
  required bool incognito,
  Box<dynamic>? box,
}) async {
  if (!identityLoaded) return SettingsResetBlock.identityNotLoaded;
  if (incognito) return SettingsResetBlock.incognito;
  final group = settingsSectionGroup(section);
  if (group == null || !group.resettable) {
    return SettingsResetBlock.notResettable;
  }
  final delete = box != null
      ? box.delete
      : _resetDeleteOrNull();
  if (delete == null) return SettingsResetBlock.notResettable;
  for (final key in group.resetKeys) {
    await delete(key);
  }
  return null;
}

/// Box playback_prefs yang terbuka sebagai dynamic/Object?/Object dari
/// jalur lain tetap ter-reset (whitelist saja); tipe asing/tertutup
/// fail-closed (null di pemanggil, zero delete) tanpa menyentuh box
/// asing. `Hive.box<dynamic>` polos throw pada kedua keadaan itu.
Future<void> Function(String key)? _resetDeleteOrNull() {
  if (!Hive.isBoxOpen(PlaybackPrefs.boxName)) return null;
  for (final open in <Future<void> Function(String) Function()>[
    () => Hive.box<dynamic>(PlaybackPrefs.boxName).delete,
    () => Hive.box<Object?>(PlaybackPrefs.boxName).delete,
    () => Hive.box<Object>(PlaybackPrefs.boxName).delete,
  ]) {
    try {
      return open();
    } catch (_) {}
  }
  return null;
}
