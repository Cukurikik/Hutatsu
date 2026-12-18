import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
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
                            final stillVisible =
                                visibleManagedExtensionEntries(
                              entries: widget.entries,
                              gate: _gate(),
                              origin: _origin,
                              query: _search.text,
                            ).any((candidate) => candidate.id == entry.id);
                            if (stillVisible) widget.onInstall!(entry);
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
  });

  final ManagedExtensionCatalogEntry entry;
  final bool isTv;
  final VoidCallback? onInstall;

  bool get _canInstall =>
      entry.origin == ManagedExtensionOrigin.community &&
      onInstall != null &&
      (entry.installState == ManagedExtensionInstallState.available ||
          entry.installState == ManagedExtensionInstallState.updateAvailable);

  String _stateLabel(BuildContext context) {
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
    final originLabel = entry.origin == ManagedExtensionOrigin.official
        ? context.l10n.managedExtensionsOfficial
        : context.l10n.managedExtensionsCommunity;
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
                  children: [
                    _Badge(originLabel),
                    if (entry.origin == ManagedExtensionOrigin.community)
                      _Badge(context.l10n.managedExtensionsUnverified),
                    if (entry.needsAdultToggle)
                      _Badge(context.l10n.managedExtensionsAdult),
                  ],
                ),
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

    if (!_canInstall) return content;
    final label = '${context.l10n.install} ${entry.name}';
    if (isTv) {
      return TvListFocusable(
        semanticLabel: label,
        onTap: onInstall!,
        child: content,
      );
    }
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onInstall,
        child: content,
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label, style: AppText.caption),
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
