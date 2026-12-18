import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_list_focusable.dart';
import '../../l10n/l10n.dart';
import 'suggested_repo_health.dart';
import 'suggested_repos.dart';

/// The "Suggested" section inside a format's add-repo dialog: one tile per
/// curated repository, Add on tap, or a disabled Added label when the
/// active profile already has it. Tapping a tile only hands the repo URL
/// to the dialog's existing submit path ([onAdd]) — this widget stores
/// nothing and knows no format's persistence.
///
/// Availability (ronde 48) is lazy and explicit: opening the section
/// fetches nothing, exactly as before. Fresh cached results badge
/// immediately; the "Check availability" button runs the polite
/// index/manifest-only check for the shown entries and badges each
/// tile healthy / unavailable / unknown as results land. A broken or
/// unknown entry stays listed and tappable — the badge warns, it
/// never removes or blocks the manual-equivalent add path. Closing
/// the surface cancels its check run: no new fetch starts after
/// dispose, though a result already proven may stay cached.
class SuggestedRepoSection extends StatefulWidget {
  const SuggestedRepoSection({
    super.key,
    required this.repos,
    this.addedUrls = const [],
    required this.onAdd,
    this.isTv = false,
    this.enabled = true,
    this.isAdded,
    this.header,
    this.healthChecker,
  });

  final List<SuggestedRepo> repos;

  /// Repo URLs the active profile has already added for this format.
  final Iterable<String> addedUrls;

  /// Overrides the Added check (Stremio: the installed URL lives in
  /// secure storage and must never reach the UI, so the screen
  /// compares public urlDigests instead of passing plaintext URLs).
  /// Null keeps the [addedUrls] comparison every other format uses.
  final bool Function(SuggestedRepo repo)? isAdded;

  /// Section header; null keeps the repositories wording. The Stremio
  /// panel passes the addons wording.
  final String? header;

  /// Called with the tapped suggestion; the dialog routes it through the
  /// same submit path as its manual URL field.
  final void Function(SuggestedRepo repo) onAdd;

  /// TV tiles are D-pad focusable rows instead of InkWells.
  final bool isTv;

  /// False while an add is in flight (the native dialog's loading state).
  final bool enabled;

  /// Health checker override for tests; null uses the shared
  /// process-wide checker so results stay fresh across dialogs.
  final SuggestedRepoHealthChecker? healthChecker;

  @override
  State<SuggestedRepoSection> createState() => _SuggestedRepoSectionState();
}

class _SuggestedRepoSectionState extends State<SuggestedRepoSection> {
  final Map<String, SuggestedRepoHealth> _health = {};
  bool _checking = false;

  /// Cancellation handle of the running check, cancelled on
  /// dispose so closing the dialog/panel stops the run instead of
  /// letting a long serial queue fetch for nobody.
  SuggestedRepoHealthCheckToken? _checkToken;

  SuggestedRepoHealthChecker get _checker =>
      widget.healthChecker ?? SuggestedRepoHealthChecker.shared;

  String _key(SuggestedRepo repo) =>
      suggestedRepoUrlKey(repo.format, repo.url);

  @override
  void initState() {
    super.initState();
    _loadCached();
  }

  @override
  void dispose() {
    _checkToken?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(SuggestedRepoSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    _loadCached();
  }

  /// Fresh cached results only — a pure read, zero fetches on open.
  void _loadCached() {
    for (final repo in widget.repos) {
      final cached = _checker.peek(repo);
      if (cached != null) _health[_key(repo)] = cached;
    }
  }

  Future<void> _checkAvailability() async {
    if (_checking) return;
    final token = SuggestedRepoHealthCheckToken();
    _checkToken = token;
    setState(() => _checking = true);
    try {
      await _checker.checkAll(
        widget.repos,
        token: token,
        onResult: (repo, health) {
          if (!mounted) return;
          setState(() => _health[_key(repo)] = health);
        },
      );
    } finally {
      if (identical(_checkToken, token)) _checkToken = null;
      if (mounted) setState(() => _checking = false);
    }
  }

  Widget _checkButton(BuildContext context) {
    final label = _checking
        ? context.l10n.suggestedRepoChecking
        : context.l10n.suggestedRepoCheckAvailability;
    if (widget.isTv) {
      // A real D-pad stop: availability must be reachable on TV too.
      return TvListFocusable(
        onTap: _checkAvailability,
        semanticLabel: label,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Text(
            label,
            style: AppText.body.copyWith(
              color: _checking
                  ? AppColors.textTertiary
                  : AppColors.accent,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }
    return TextButton(
      onPressed: _checking ? null : _checkAvailability,
      child: Text(label),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repos = widget.repos;
    if (repos.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Header + check button share a row only when both fit: on a
        // narrow phone at large text sizes the long button label
        // overflowed the row, so it drops under the header instead.
        // Screen width, not LayoutBuilder: sections live inside
        // AlertDialogs, whose intrinsic sizing LayoutBuilder breaks.
        if (MediaQuery.sizeOf(context).width < 420) ...[
          Text(
            (widget.header ?? context.l10n.suggestedRepositories)
                .toUpperCase(),
            style: AppText.overline,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: _checkButton(context),
          ),
        ] else
          Row(
            children: [
              Expanded(
                child: Text(
                  (widget.header ?? context.l10n.suggestedRepositories)
                      .toUpperCase(),
                  style: AppText.overline,
                ),
              ),
              _checkButton(context),
            ],
          ),
        const SizedBox(height: 8),
        for (var i = 0; i < repos.length; i++) ...[
          if (repos[i].group != null &&
              (i == 0 || repos[i - 1].group != repos[i].group)) ...[
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 8, bottom: 8),
              child: Text(
                suggestedRepoGroupLabel(context, repos[i].group!),
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          _SuggestedRepoTile(
            repo: repos[i],
            added: widget.isAdded?.call(repos[i]) ??
                isSuggestedRepoAdded(repos[i], widget.addedUrls),
            isTv: widget.isTv,
            enabled: widget.enabled,
            health: _health[_key(repos[i])],
            onAdd: () => widget.onAdd(repos[i]),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 4),
      ],
    );
  }
}

/// Localised language/region group header for a suggestion group.
String suggestedRepoGroupLabel(
  BuildContext context,
  SuggestedRepoGroup group,
) {
  final l10n = context.l10n;
  return switch (group) {
    SuggestedRepoGroup.indonesia => l10n.suggestedGroupIndonesia,
    SuggestedRepoGroup.arabic => l10n.suggestedGroupArabic,
    SuggestedRepoGroup.french => l10n.suggestedGroupFrench,
    SuggestedRepoGroup.italian => l10n.suggestedGroupItalian,
    SuggestedRepoGroup.german => l10n.suggestedGroupGerman,
    SuggestedRepoGroup.ukrainian => l10n.suggestedGroupUkrainian,
    SuggestedRepoGroup.turkish => l10n.suggestedGroupTurkish,
    SuggestedRepoGroup.portuguese => l10n.suggestedGroupPortuguese,
    SuggestedRepoGroup.spanish => l10n.suggestedGroupSpanish,
    SuggestedRepoGroup.hindi => l10n.suggestedGroupHindi,
    SuggestedRepoGroup.bengali => l10n.suggestedGroupBengali,
    SuggestedRepoGroup.nordic => l10n.suggestedGroupNordic,
    SuggestedRepoGroup.vietnamese => l10n.suggestedGroupVietnamese,
    SuggestedRepoGroup.general => l10n.suggestedGroupGeneral,
    SuggestedRepoGroup.special => l10n.suggestedGroupSpecial,
  };
}

class _SuggestedRepoTile extends StatelessWidget {
  const _SuggestedRepoTile({
    required this.repo,
    required this.added,
    required this.isTv,
    required this.enabled,
    required this.health,
    required this.onAdd,
  });

  final SuggestedRepo repo;
  final bool added;
  final bool isTv;
  final bool enabled;

  /// Proven availability, or null before any check reached this
  /// entry (no badge — unchecked is not displayed as broken).
  final SuggestedRepoHealth? health;
  final VoidCallback onAdd;

  String _subtitle(BuildContext context) {
    final l10n = context.l10n;
    final format = switch (repo.format) {
      SuggestedRepoFormat.hutatsu => l10n.zangetsu,
      SuggestedRepoFormat.mangayomi => 'Mangayomi',
      SuggestedRepoFormat.aniyomi => l10n.aniyomi,
      SuggestedRepoFormat.mihon => l10n.mihon,
      SuggestedRepoFormat.tsundoku => l10n.tsundoku,
      SuggestedRepoFormat.ireader => l10n.ireader,
      SuggestedRepoFormat.kotatsu => l10n.kotatsu,
      SuggestedRepoFormat.lnreader => l10n.lnreader,
      SuggestedRepoFormat.cloudstream => l10n.cloudStream,
      SuggestedRepoFormat.stremio => 'Stremio',
      SuggestedRepoFormat.nuvio => 'Nuvio',
      SuggestedRepoFormat.seanime => 'Seanime',
      SuggestedRepoFormat.shosetsu => 'Shosetsu',
      SuggestedRepoFormat.hayase => 'Hayase',
      SuggestedRepoFormat.echo => 'Echo',
    };
    final kind = switch (repo.kind) {
      SuggestedRepoKind.streaming => l10n.suggestedKindStreaming,
      SuggestedRepoKind.anime => l10n.anime,
      SuggestedRepoKind.manga => l10n.suggestedKindManga,
      SuggestedRepoKind.novel => l10n.suggestedKindNovel,
      SuggestedRepoKind.animeManga => l10n.suggestedKindAnimeManga,
      SuggestedRepoKind.music => l10n.suggestedKindMusic,
    };
    // Stremio tiles subtitle by primary function, not catalogue kind.
    if (repo.format == SuggestedRepoFormat.stremio) {
      final function = switch (repo.stremioFunction) {
        SuggestedStremioFunction.catalog =>
          l10n.suggestedStremioFunctionCatalog,
        SuggestedStremioFunction.stream => l10n.suggestedStremioFunctionStream,
        SuggestedStremioFunction.subtitles =>
          l10n.suggestedStremioFunctionSubtitles,
        SuggestedStremioFunction.meta => l10n.suggestedStremioFunctionMeta,
        null => kind,
      };
      return '$format · $function';
    }
    // LNReader plugins carry no 18+ marking to filter by — say so on the
    // tile instead of implying the catalogue is filtered.
    // Nuvio manifests carry no 18+ marking either — same honesty.
    if (repo.format == SuggestedRepoFormat.lnreader ||
        repo.format == SuggestedRepoFormat.nuvio ||
        repo.format == SuggestedRepoFormat.seanime ||
        repo.format == SuggestedRepoFormat.shosetsu ||
        repo.format == SuggestedRepoFormat.hayase ||
        repo.format == SuggestedRepoFormat.echo) {
      return '$format · $kind · ${l10n.suggestedRepoNsfwUnmarked}';
    }
    final group = repo.group;
    if (group != null) {
      return '$format · $kind · ${suggestedRepoGroupLabel(context, group)}';
    }
    return '$format · $kind';
  }

  Widget _badge(String label, {Color? color}) {
    final effective = color ?? AppColors.accent;
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: effective.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: AppText.overline.copyWith(
            color: effective,
            fontSize: 9,
            letterSpacing: 0.4,
          ),
        ),
      );
  }

  /// The availability badge: hidup / mati / 429 / blacklist /
  /// unknown each get their own wording — unknown and rate-limited
  /// are never rendered as unavailable.
  Widget? _healthBadge(BuildContext context) {
    final l10n = context.l10n;
    return switch (health) {
      SuggestedRepoHealth.healthy => _badge(
        l10n.suggestedRepoAvailable,
        color: AppColors.success,
      ),
      SuggestedRepoHealth.broken => _badge(
        l10n.suggestedRepoUnavailable,
        color: AppColors.warning,
      ),
      SuggestedRepoHealth.rateLimited => _badge(
        l10n.suggestedRepoRateLimited,
        color: AppColors.textTertiary,
      ),
      SuggestedRepoHealth.blocked => _badge(
        l10n.suggestedRepoBlocked,
        color: AppColors.warning,
      ),
      SuggestedRepoHealth.unknown => _badge(
        l10n.suggestedRepoAvailabilityUnknown,
        color: AppColors.textTertiary,
      ),
      null => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final tappable = enabled && !added;
    final row = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  repo.name,
                  style: AppText.body.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(_subtitle(context), style: AppText.caption),
                // Honesty badges under the subtitle, wrapping instead
                // of squeezing the name row: a long name plus a badge
                // overflowed narrow phones at large text sizes. The
                // Stremio badges come from the verified manifest
                // only; there is deliberately no p2p or adult badge —
                // no suggested addon declares either true, and
                // undeclared is not claimed as false.
                // The badge row's height is always reserved, so a
                // health badge landing after a check never grows
                // the tile or shifts D-pad focus/layout on TV.
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 18),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (repo.nsfw == SuggestedRepoNsfw.mixed)
                        _badge(context.l10n.suggestedRepoContainsNsfw),
                      if (repo.configurable == true)
                        _badge(context.l10n.suggestedStremioConfigurable),
                      if (repo.freemium)
                        _badge(context.l10n.suggestedStremioFreemium),
                      ?_healthBadge(context),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (added)
            Text(
              context.l10n.suggestedRepoAlreadyAdded,
              style: AppText.body.copyWith(color: AppColors.textTertiary),
            )
          else
            Text(
              context.l10n.navTabsAdd,
              style: AppText.body.copyWith(
                color: tappable ? AppColors.accent : AppColors.textTertiary,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
    if (isTv) {
      if (!tappable) return row;
      final healthLabel = switch (health) {
        SuggestedRepoHealth.healthy =>
          context.l10n.suggestedRepoAvailable,
        SuggestedRepoHealth.broken =>
          context.l10n.suggestedRepoUnavailable,
        SuggestedRepoHealth.rateLimited =>
          context.l10n.suggestedRepoRateLimited,
        SuggestedRepoHealth.blocked => context.l10n.suggestedRepoBlocked,
        SuggestedRepoHealth.unknown =>
          context.l10n.suggestedRepoAvailabilityUnknown,
        null => null,
      };
      return TvListFocusable(
        onTap: onAdd,
        // Status is read aloud with the name: a TV/screen-reader
        // user must learn a repo is unavailable before tapping Add.
        semanticLabel: healthLabel == null
            ? repo.name
            : '${repo.name}, $healthLabel',
        child: row,
      );
    }
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: tappable ? onAdd : null, child: row),
    );
  }
}
