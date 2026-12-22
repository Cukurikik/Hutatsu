import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/repository/repo_lifecycle.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_list_focusable.dart';
import '../../core/ui/settings_widgets.dart';
import '../../l10n/l10n.dart';

/// Where a managed-catalog entry comes from.
///
/// Official per-site extensions are Hutatsu's own managed target and are
/// maintained automatically. Community extensions come from the many
/// community ecosystems/repositories and are never installed automatically:
/// the user must choose to download/install them from inside the app.
enum ManagedExtensionOrigin { official, community }

enum ManagedExtensionInstallState {
  available,
  installed,
  updateAvailable,
  unavailable,
}

/// Immutable catalog contract consumed by the UI.
///
/// The backend/index rounds can populate this without the screen depending on
/// Cloudflare, R2, a repository format, or an ecosystem adapter. The screen
/// deliberately performs no network or install work itself.
class ManagedExtensionCatalogEntry {
  const ManagedExtensionCatalogEntry({
    required this.id,
    required this.name,
    required this.origin,
    this.ecosystem = '',
    this.category = '',
    this.version = '',
    this.installState = ManagedExtensionInstallState.available,
    this.needsAdultToggle = false,
    this.installProgress,
    this.changelog = '',
  });

  final String id;
  final String name;
  final ManagedExtensionOrigin origin;
  final String ecosystem;
  final String category;
  final String version;
  final ManagedExtensionInstallState installState;

  /// True when the entry is adult/NSFW-flagged or its classification is not
  /// proven safe. Such entries stay hidden until the 18+ source toggle is on.
  final bool needsAdultToggle;

  /// Download/install progress 0..1 while an install or update is running,
  /// null when idle. Supplied by the index/install rounds; the screen only
  /// renders it and blocks a second install tap while it is non-null.
  final double? installProgress;

  /// Release notes for [version] as plain lines (one change per line,
  /// optionally bulleted). Empty hides the changelog affordance entirely.
  final String changelog;

  /// Tahap instal bersama AY24: progress berjalan adalah
  /// installing; terpasang tanpa info sakelar dinyatakan
  /// sakelar-tak-diketahui, bukan diklaim menyala.
  ExtensionInstallStage get installStage => switch (installState) {
    ManagedExtensionInstallState.unavailable =>
      ExtensionInstallStage.unavailable,
    _ when installProgress != null => ExtensionInstallStage.installing,
    ManagedExtensionInstallState.available =>
      ExtensionInstallStage.notInstalled,
    ManagedExtensionInstallState.installed =>
      ExtensionInstallStage.installedSwitchUnknown,
    ManagedExtensionInstallState.updateAvailable =>
      ExtensionInstallStage.updateAvailable,
  };
}

/// Trust shown at a glance on every catalog row (UR9): official entries are
/// Hutatsu-managed; community entries are always unverified and must never
/// read as official, however they are labelled elsewhere.
enum ManagedExtensionTrust { official, communityUnverified }

ManagedExtensionTrust managedExtensionTrust(
  ManagedExtensionCatalogEntry entry,
) =>
    entry.origin == ManagedExtensionOrigin.official
        ? ManagedExtensionTrust.official
        : ManagedExtensionTrust.communityUnverified;

/// Clamped install progress, or null when idle / not a usable number.
double? managedExtensionProgress(ManagedExtensionCatalogEntry entry) {
  final raw = entry.installProgress;
  if (raw == null || raw.isNaN) return null;
  if (raw <= 0) return 0;
  if (raw >= 1) return 1;
  return raw;
}

/// Changelog as clean display lines: bullets stripped, blanks dropped,
/// capped so a hostile or broken index cannot flood the sheet.
List<String> managedExtensionChangelogLines(
  ManagedExtensionCatalogEntry entry,
) {
  final lines = <String>[];
  for (final raw in entry.changelog.split('\n')) {
    var line = raw.trim();
    if (line.startsWith('- ') || line.startsWith('\u2022 ')) {
      line = line.substring(2).trim();
    }
    if (line.isEmpty) continue;
    lines.add(line);
    if (lines.length >= 20) break;
  }
  return lines;
}

/// Fail-closed visibility gate. Defaults are closed on purpose.
class ManagedExtensionCatalogGate {
  const ManagedExtensionCatalogGate({
    this.identityLoaded = false,
    this.isKidsProfile = true,
    this.incognito = true,
    this.adultSourcesAllowed = false,
  });

  final bool identityLoaded;
  final bool isKidsProfile;
  final bool incognito;
  final bool adultSourcesAllowed;

  bool get mayShowCatalog => identityLoaded && !isKidsProfile && !incognito;
}

/// Pure catalog filtering used by both phone and TV.
///
/// Duplicate IDs are dropped entirely: a community entry must not be able to
/// impersonate an official entry by reusing its ID (or vice versa). Blank
/// IDs/names are invalid catalog data and are also dropped.
List<ManagedExtensionCatalogEntry> visibleManagedExtensionEntries({
  required Iterable<ManagedExtensionCatalogEntry> entries,
  required ManagedExtensionCatalogGate gate,
  ManagedExtensionOrigin? origin,
  String query = '',
}) {
  if (!gate.mayShowCatalog) return const [];

  final materialized = entries.toList(growable: false);
  final counts = <String, int>{};
  for (final entry in materialized) {
    final id = entry.id.trim();
    if (id.isNotEmpty) counts[id] = (counts[id] ?? 0) + 1;
  }

  final needle = query.trim().toLowerCase();
  return materialized.where((entry) {
    final id = entry.id.trim();
    if (id.isEmpty || entry.name.trim().isEmpty || counts[id] != 1) {
      return false;
    }
    if (origin != null && entry.origin != origin) return false;
    if (entry.needsAdultToggle && !gate.adultSourcesAllowed) return false;
    if (needle.isEmpty) return true;
    return entry.name.toLowerCase().contains(needle) ||
        entry.ecosystem.toLowerCase().contains(needle) ||
        entry.category.toLowerCase().contains(needle);
  }).toList(growable: false);
}

/// UI katalog Ekstensi Terkelola (phone + TV).
///
/// Production currently opens this with no entries until the managed index
/// rounds publish a verified catalog, so the empty/index status is honest
/// rather than a fabricated list. [onInstall] is only invoked for an
/// available/updateable community entry; official entries are managed
/// automatically and expose no manual install action.
class ManagedExtensionCatalogScreen extends StatefulWidget {
  const ManagedExtensionCatalogScreen({
    super.key,
    this.entries = const [],
    this.gateOverride,
    this.isTvOverride,
    this.onInstall,
  });

  final List<ManagedExtensionCatalogEntry> entries;
  final ManagedExtensionCatalogGate? gateOverride;
  final bool? isTvOverride;
  final ValueChanged<ManagedExtensionCatalogEntry>? onInstall;

  @override
  State<ManagedExtensionCatalogScreen> createState() =>
      _ManagedExtensionCatalogScreenState();
}

class _ManagedExtensionCatalogScreenState
    extends State<ManagedExtensionCatalogScreen> {
  final TextEditingController _search = TextEditingController();
  ManagedExtensionOrigin? _origin;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  ManagedExtensionCatalogGate _gate() {
    final override = widget.gateOverride;
    if (override != null) return override;
    if (!sl.isRegistered<ViewerProfileStore>()) {
      return const ManagedExtensionCatalogGate();
    }
    final profiles = sl<ViewerProfileStore>();
    return ManagedExtensionCatalogGate(
      identityLoaded: profiles.isLoadedForCurrentUser,
      isKidsProfile: profiles.activeProfile.isKids,
      incognito: IncognitoMode.on,
      adultSourcesAllowed:
          sl.isRegistered<PlaybackPrefs>() && sl<PlaybackPrefs>().nsfwSources,
    );
  }

  Listenable _gateListenable() {
    if (widget.gateOverride != null || !sl.isRegistered<ViewerProfileStore>()) {
      return IncognitoMode.notifier;
    }
    final profiles = sl<ViewerProfileStore>();
    return Listenable.merge([
      profiles.active,
      profiles.revision,
      profiles.contextRevision,
      profiles.identityRevision,
      IncognitoMode.notifier,
      PlaybackPrefs.nsfwSourcesChanges,
    ]);
  }

  bool get _isTv =>
      widget.isTvOverride ??
      (sl.isRegistered<AppMode>() && sl<AppMode>().isTv);

  bool _stillVisible(ManagedExtensionCatalogEntry entry) =>
      visibleManagedExtensionEntries(
        entries: widget.entries,
        gate: _gate(),
        origin: _origin,
        query: _search.text,
      ).any((candidate) => candidate.id == entry.id);

  void _showChangelog(ManagedExtensionCatalogEntry entry) {
    final sheet = _ChangelogSheet(
      entry: entry,
      gateListenable: _gateListenable(),
      stillVisible: () => _stillVisible(entry),
      autofocusClose: _isTv,
    );
    if (_isTv) {
      showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          backgroundColor: AppColors.surface,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: sheet,
          ),
        ),
      );
    } else {
      showModalBottomSheet<void>(
        context: context,
        backgroundColor: AppColors.surface,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => sheet,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _gateListenable(),
      builder: (context, _) {
        final gate = _gate();
        final visible = visibleManagedExtensionEntries(
          entries: widget.entries,
          gate: gate,
          origin: _origin,
          query: _search.text,
        );
        return Scaffold(
          backgroundColor: AppColors.bg,
          appBar: settingsAppBar(context.l10n.managedExtensions),
          body: ListView(
            padding: EdgeInsets.fromLTRB(
              _isTv ? 48 : 20,
              8,
              _isTv ? 48 : 20,
              40,
            ),
            children: [
              Text(
                context.l10n.managedExtensionsDesc,
                style: AppText.body,
              ),
              const SizedBox(height: 16),
              _Notice(
                icon: Icons.verified_user_outlined,
                text: context.l10n.managedExtensionsOfficialNote,
              ),
              const SizedBox(height: 10),
              _Notice(
                icon: Icons.groups_outlined,
                text: context.l10n.managedExtensionsCommunityNote,
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _search,
                enabled: gate.mayShowCatalog,
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: context.l10n.managedExtensionsSearch,
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: AppColors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _FilterChip(
                    label: context.l10n.all,
                    selected: _origin == null,
                    enabled: gate.mayShowCatalog,
                    isTv: _isTv,
                    autofocus: _isTv,
                    onTap: () => setState(() => _origin = null),
                  ),
                  _FilterChip(
                    label: context.l10n.managedExtensionsOfficial,
                    selected: _origin == ManagedExtensionOrigin.official,
                    enabled: gate.mayShowCatalog,
                    isTv: _isTv,
                    onTap: () => setState(
                      () => _origin = ManagedExtensionOrigin.official,
                    ),
                  ),
                  _FilterChip(
                    label: context.l10n.managedExtensionsCommunity,
                    selected: _origin == ManagedExtensionOrigin.community,
                    enabled: gate.mayShowCatalog,
                    isTv: _isTv,
                    onTap: () => setState(
                      () => _origin = ManagedExtensionOrigin.community,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              if (gate.mayShowCatalog && visible.isNotEmpty) ...[
                Text(
                  '${context.l10n.managedExtensionsOfficial} '
                  '${visible.where((e) => e.origin == ManagedExtensionOrigin.official).length}'
                  ' \u00b7 ${context.l10n.managedExtensionsCommunity} '
                  '${visible.where((e) => e.origin == ManagedExtensionOrigin.community).length}'
                  ' \u00b7 ${context.l10n.managedExtensionsUnverified} '
                  '${visible.where((e) => managedExtensionTrust(e) == ManagedExtensionTrust.communityUnverified).length}',
                  style: AppText.caption.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (!gate.mayShowCatalog)
                _EmptyState(
                  icon: Icons.lock_outline_rounded,
                  text: context.l10n.managedExtensionsUnavailable,
                )
              else if (widget.entries.isEmpty)
                _EmptyState(
                  icon: Icons.cloud_off_outlined,
                  text: context.l10n.managedExtensionsIndexUnavailable,
                )
              else if (visible.isEmpty)
                _EmptyState(
                  icon: Icons.search_off_rounded,
                  text: context.l10n.managedExtensionsNoMatches,
                )
              else
                for (final entry in visible) ...[
                  _EntryRow(
                    entry: entry,
                    isTv: _isTv,
                    onInstall: widget.onInstall == null
                        ? null
                        : () {
                            // Re-check at tap time: a profile/incognito/adult
                            // gate may have flipped after this row was built.
                            if (_stillVisible(entry)) {
                              widget.onInstall!(entry);
                            }
                          },
                    onChangelog: () {
                      if (_stillVisible(entry)) {
                        _showChangelog(entry);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                ],
            ],
          ),
        );
      },
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.textSecondary, size: 22),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: AppText.body)),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.isTv,
    required this.onTap,
    this.autofocus = false,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final bool isTv;
  final VoidCallback onTap;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final chip = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: selected ? AppColors.accentSoft : AppColors.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: selected ? AppColors.accent : AppColors.hairline,
        ),
      ),
      child: Text(
        label,
        style: AppText.body.copyWith(
          color: enabled
              ? AppColors.textPrimary
              : AppColors.textTertiary,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    );
    if (!enabled) return chip;
    if (isTv) {
      return TvListFocusable(
        autofocus: autofocus,
        semanticLabel: label,
        onTap: onTap,
        child: chip,
      );
    }
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: chip,
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.isTv,
    required this.onInstall,
    required this.onChangelog,
  });

  final ManagedExtensionCatalogEntry entry;
  final bool isTv;
  final VoidCallback? onInstall;
  final VoidCallback onChangelog;

  bool get _canInstall =>
      entry.origin == ManagedExtensionOrigin.community &&
      onInstall != null &&
      managedExtensionProgress(entry) == null &&
      (entry.installState == ManagedExtensionInstallState.available ||
          entry.installState == ManagedExtensionInstallState.updateAvailable);

  String _stateLabel(BuildContext context) {
    final progress = managedExtensionProgress(entry);
    if (progress != null) {
      return context.l10n.downloadingPercent((progress * 100).round());
    }
    if (entry.origin == ManagedExtensionOrigin.official &&
        entry.installState != ManagedExtensionInstallState.unavailable) {
      return context.l10n.managedExtensionsManagedAutomatically;
    }
    return switch (entry.installState) {
      ManagedExtensionInstallState.available => context.l10n.install,
      ManagedExtensionInstallState.installed => context.l10n.installed,
      ManagedExtensionInstallState.updateAvailable =>
        context.l10n.updateAvailable,
      ManagedExtensionInstallState.unavailable =>
        context.l10n.managedExtensionsUnavailable,
    };
  }

  @override
  Widget build(BuildContext context) {
    final details = [
      if (entry.ecosystem.trim().isNotEmpty) entry.ecosystem.trim(),
      if (entry.category.trim().isNotEmpty) entry.category.trim(),
      if (entry.version.trim().isNotEmpty)
        context.l10n.versionLabel(entry.version.trim()),
    ].join(' · ');
    final progress = managedExtensionProgress(entry);
    final hasChangelog = managedExtensionChangelogLines(entry).isNotEmpty;
    final content = Container(
      constraints: const BoxConstraints(minHeight: 72),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              entry.origin == ManagedExtensionOrigin.official
                  ? Icons.verified_outlined
                  : Icons.groups_outlined,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.name, style: AppText.headline),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(details, style: AppText.caption),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ..._trustBadges(context, entry),
                    if (hasChangelog)
                      _ChangelogChip(
                        label: context.l10n.managedExtensionsChangelog,
                        isTv: isTv,
                        onTap: onChangelog,
                      ),
                  ],
                ),
                if (progress != null) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 6,
                      backgroundColor: AppColors.surface2,
                      color: AppColors.accent,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            _stateLabel(context),
            textAlign: TextAlign.end,
            style: AppText.body.copyWith(
              color: _canInstall
                  ? AppColors.accent
                  : AppColors.textSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );

    // Row tap installs when installable; otherwise it opens the changelog
    // when there is one, so official/installed rows are not dead ends.
    final VoidCallback? rowTap =
        _canInstall ? onInstall : (hasChangelog ? onChangelog : null);
    if (rowTap == null) return content;
    final label = _canInstall
        ? '${context.l10n.install} ${entry.name}'
        : '${context.l10n.managedExtensionsChangelog} ${entry.name}';
    if (isTv) {
      return TvListFocusable(
        semanticLabel: label,
        onTap: rowTap,
        child: content,
      );
    }
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: rowTap,
        child: content,
      ),
    );
  }
}

/// Origin/trust badges with icon + colour so official, community and
/// unverified read at a glance and never share one grey pill (UR9).
List<Widget> _trustBadges(
  BuildContext context,
  ManagedExtensionCatalogEntry entry,
) {
  final official =
      managedExtensionTrust(entry) == ManagedExtensionTrust.official;
  return [
    _Badge(
      official
          ? context.l10n.managedExtensionsOfficial
          : context.l10n.managedExtensionsCommunity,
      icon: official ? Icons.verified_outlined : Icons.groups_outlined,
      foreground: official ? AppColors.success : AppColors.textSecondary,
      background: official ? AppColors.successSoft : AppColors.surface2,
    ),
    if (!official)
      _Badge(
        context.l10n.managedExtensionsUnverified,
        icon: Icons.gpp_maybe_outlined,
        foreground: AppColors.warning,
        background: AppColors.warning.withValues(alpha: 0.14),
      ),
    if (entry.needsAdultToggle)
      _Badge(
        context.l10n.managedExtensionsAdult,
        icon: Icons.lock_outline_rounded,
        foreground: AppColors.warning,
        background: AppColors.warning.withValues(alpha: 0.14),
      ),
  ];
}

class _Badge extends StatelessWidget {
  const _Badge(
    this.label, {
    this.icon,
    this.foreground = AppColors.textSecondary,
    this.background,
  });

  final String label;
  final IconData? icon;
  final Color foreground;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background ?? AppColors.surface2,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: foreground),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: AppText.caption.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChangelogChip extends StatelessWidget {
  const _ChangelogChip({
    required this.label,
    required this.isTv,
    required this.onTap,
  });

  final String label;
  final bool isTv;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final chip = _Badge(label, icon: Icons.history_rounded);
    if (isTv) {
      return TvListFocusable(
        semanticLabel: label,
        onTap: onTap,
        child: chip,
      );
    }
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: chip,
      ),
    );
  }
}

/// Read-only changelog sheet/dialog: name, trust badges, version, install
/// progress when running, and the release-note lines. No install action
/// lives here, so opening it can never trigger a download.
class _ChangelogSheet extends StatelessWidget {
  const _ChangelogSheet({
    required this.entry,
    required this.gateListenable,
    required this.stillVisible,
    required this.autofocusClose,
  });

  final ManagedExtensionCatalogEntry entry;
  final Listenable gateListenable;
  final bool Function() stillVisible;
  final bool autofocusClose;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: gateListenable,
      builder: (context, _) {
        // Fail closed if the profile/incognito/adult gate flips while the
        // sheet is open: no entry name or notes stay on screen.
        if (!stillVisible()) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                context.l10n.managedExtensionsUnavailable,
                style: AppText.body,
              ),
            ),
          );
        }
        return _content(context);
      },
    );
  }

  Widget _content(BuildContext context) {
    final progress = managedExtensionProgress(entry);
    final lines = managedExtensionChangelogLines(entry);
    final details = [
      if (entry.ecosystem.trim().isNotEmpty) entry.ecosystem.trim(),
      if (entry.category.trim().isNotEmpty) entry.category.trim(),
      if (entry.version.trim().isNotEmpty)
        context.l10n.versionLabel(entry.version.trim()),
    ].join(' \u00b7 ');
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(entry.name, style: AppText.headline),
            if (details.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(details, style: AppText.caption),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _trustBadges(context, entry),
            ),
            if (progress != null) ...[
              const SizedBox(height: 14),
              Text(
                context.l10n
                    .downloadingPercent((progress * 100).round()),
                style: AppText.body,
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: AppColors.surface2,
                  color: AppColors.accent,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              context.l10n.managedExtensionsChangelog,
              style: AppText.body.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('\u2022  ', style: AppText.body),
                    Expanded(child: Text(line, style: AppText.body)),
                  ],
                ),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                autofocus: autofocusClose,
                onPressed: () => Navigator.of(context).pop(),
                child: Text(context.l10n.close),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(icon, color: AppColors.textTertiary, size: 34),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: AppText.body),
        ],
      ),
    );
  }
}
