import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_alert_dialog.dart';
import '../../core/tv/tv_list_focusable.dart';
import '../../core/tv/tv_text_field.dart';
import '../../l10n/l10n.dart';
import 'stremio_directory.dart';
import 'suggested_repo_health.dart';

/// The bundled Stremio addon directory (ronde 50), opened from the
/// Stremio panel below the curated suggestions so manual paste and
/// the curated eight stay first.
///
/// Opening, searching, filtering, and scrolling this screen fetch
/// and install nothing: the bundled asset loads lazily on open, the
/// list is a builder over precomputed search keys, and the only
/// network action is the per-entry Check button, which fetches that
/// one manifest through the ronde-48 checker. There is no
/// check-everything action. A tap installs through the exact manual
/// path the parent hands in ([onInstall]); a broken or unknown
/// health badge never blocks that tap.
///
/// Adult-suspected or adult-proven entries are gated by the existing
/// 18+ sources toggle ([PlaybackPrefs.nsfwSources], off by default):
/// while it is off they are absent from the list, search, filters,
/// and counts; while it is on they appear badged. A manifest check
/// that proves `adult: true` removes the entry immediately while
/// the toggle is off. Installed addons and the curated section are
/// not gated by this screen.
class StremioDirectoryScreen extends StatefulWidget {
  const StremioDirectoryScreen({
    super.key,
    required this.onInstall,
    required this.isAdded,
    this.isTv = false,
    this.loadDirectory,
    this.healthChecker,
    this.nsfwEnabledOverride,
  });

  /// The manual install path, verbatim: one tap hands the entry URL
  /// to the same install the paste field uses.
  final Future<void> Function(String url) onInstall;

  /// Whether the active profile already has this entry, compared by
  /// public urlDigest in the parent — the installed URL itself
  /// never reaches this screen.
  final bool Function(StremioDirectoryEntry entry) isAdded;

  final bool isTv;

  /// Asset loader override for tests; null loads the bundled asset.
  final Future<String> Function()? loadDirectory;

  /// Health checker override for tests; null uses the shared one.
  final SuggestedRepoHealthChecker? healthChecker;

  /// 18+ gate override for tests; null reads
  /// [PlaybackPrefs.nsfwSources] (off when unregistered).
  final bool? nsfwEnabledOverride;

  @override
  State<StremioDirectoryScreen> createState() =>
      _StremioDirectoryScreenState();
}

class _StremioDirectoryScreenState extends State<StremioDirectoryScreen> {
  final _search = TextEditingController();
  StremioDirectoryData? _data;
  var _loadFailed = false;
  var _query = '';
  var _filter = StremioDirectoryFilter.all;
  var _installing = false;
  final Map<String, SuggestedRepoHealth> _health = {};
  final Map<String, StremioManifestHints> _hints = {};
  final Set<String> _checking = {};
  final _checkToken = SuggestedRepoHealthCheckToken();

  SuggestedRepoHealthChecker get _checker =>
      widget.healthChecker ?? SuggestedRepoHealthChecker.shared;

  bool get _nsfwEnabled =>
      widget.nsfwEnabledOverride ??
      (sl.isRegistered<PlaybackPrefs>() &&
          sl<PlaybackPrefs>().nsfwSources);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _checkToken.cancel();
    _search.dispose();
    super.dispose();
  }

  /// Loads and parses the bundled asset. This is the only work
  /// opening the directory does: no manifest is fetched and nothing
  /// is installed or seeded. Fresh cached health/hints from earlier
  /// checks badge immediately, still without a fetch.
  Future<void> _load() async {
    try {
      final text = await (widget.loadDirectory ??
              () => rootBundle.loadString('assets/stremio_directory.json'))();
      final data = parseStremioDirectory(text);
      if (!mounted) return;
      setState(() {
        _data = data;
        for (final entry in data.entries) {
          final repo = entry.toSuggestedRepo();
          final health = _checker.peekDirectory(repo);
          if (health != null) _health[entry.key] = health;
          final hints = _checker.peekStremioHints(repo);
          if (hints != null) _hints[entry.key] = hints;
        }
      });
    } catch (_) {
      // A missing or damaged asset degrades to an empty directory
      // with an explanation; the Stremio panel and manual paste
      // behind this screen keep working.
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  /// One explicit check for one entry: exactly one manifest fetch
  /// (or zero inside the TTL), never a sweep. The proven hints
  /// re-badge and re-gate the entry as soon as they land.
  Future<void> _check(StremioDirectoryEntry entry) async {
    if (!_checking.add(entry.key)) return;
    setState(() {});
    try {
      final result = await _checker.checkDirectoryEntry(
        entry.toSuggestedRepo(),
        token: _checkToken,
      );
      if (!mounted) return;
      setState(() {
        _health[entry.key] = result.health;
        final hints = result.hints;
        if (hints != null) _hints[entry.key] = hints;
      });
    } finally {
      _checking.remove(entry.key);
      if (mounted) setState(() {});
    }
  }

  Future<void> _tap(StremioDirectoryEntry entry) async {
    if (_installing || widget.isAdded(entry)) return;
    if (entry.hasPlaceholderConfig) {
      // The documented URL carries an empty placeholder
      // configuration segment. It is never installed silently
      // as-is: the user confirms first, or cancels and configures
      // the addon properly through its own settings page instead.
      final confirmed = await _confirmPlaceholder(entry);
      if (confirmed != true || !mounted) return;
    }
    setState(() => _installing = true);
    try {
      await widget.onInstall(entry.url);
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  Future<bool?> _confirmPlaceholder(StremioDirectoryEntry entry) {
    final l10n = context.l10n;
    return showDialog<bool>(
      context: context,
      builder: (dialog) => widget.isTv
          ? TvAlertDialog(
              title: l10n.stremioDirectoryPlaceholderTitle,
              body: Text(l10n.stremioDirectoryPlaceholderBody),
              actions: [
                TvAlertAction(
                  label: l10n.cancel,
                  autofocus: true,
                  onTap: () => Navigator.of(dialog).pop(false),
                ),
                TvAlertAction(
                  label: l10n.stremioDirectoryInstallAnyway,
                  primary: true,
                  onTap: () => Navigator.of(dialog).pop(true),
                ),
              ],
            )
          : AlertDialog(
              title: Text(l10n.stremioDirectoryPlaceholderTitle),
              content: Text(l10n.stremioDirectoryPlaceholderBody),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialog).pop(false),
                  child: Text(l10n.cancel),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialog).pop(true),
                  child: Text(l10n.stremioDirectoryInstallAnyway),
                ),
              ],
            ),
    );
  }

  String _filterLabel(StremioDirectoryFilter filter) {
    final l10n = context.l10n;
    return switch (filter) {
      StremioDirectoryFilter.all => l10n.all,
      StremioDirectoryFilter.recommended =>
        l10n.stremioDirectoryBadgeRecommended,
      StremioDirectoryFilter.indonesia =>
        l10n.stremioDirectoryChipIndonesia,
      StremioDirectoryFilter.subtitles =>
        l10n.stremioDirectoryChipSubtitles,
      StremioDirectoryFilter.torrent => l10n.stremioDirectoryBadgeP2pSuspected,
      StremioDirectoryFilter.needsConfig =>
        l10n.stremioDirectoryBadgeConfigSuspected,
      StremioDirectoryFilter.adult => l10n.stremioDirectoryBadgeAdultSuspected,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final data = _data;
    final nsfw = _nsfwEnabled;
    // The adult chip exists only while the toggle is on; with it
    // off there is no adult surface to filter to.
    final filters = [
      for (final filter in StremioDirectoryFilter.values)
        if (nsfw || filter != StremioDirectoryFilter.adult) filter,
    ];
    final effectiveFilter = filters.contains(_filter)
        ? _filter
        : StremioDirectoryFilter.all;
    final visible = data == null
        ? const <StremioDirectoryEntry>[]
        : filterStremioDirectory(
            data.entries,
            query: _query,
            filter: effectiveFilter,
            nsfwEnabled: nsfw,
            hintsByKey: _hints,
          );
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        title: Text(l10n.stremioDirectoryTitle, style: AppText.barTitle),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.stremioDirectoryNote, style: AppText.caption),
                const SizedBox(height: 4),
                Text(
                  l10n.suggestedStremioPrivacyNote,
                  style: AppText.caption,
                ),
                const SizedBox(height: 12),
                if (widget.isTv)
                  TvTextField(
                    controller: _search,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (value) => setState(() => _query = value),
                    decoration: InputDecoration(
                      hintText: l10n.stremioDirectorySearchHint,
                    ),
                  )
                else
                  TextField(
                    controller: _search,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (value) => setState(() => _query = value),
                    decoration: InputDecoration(
                      hintText: l10n.stremioDirectorySearchHint,
                      filled: true,
                      fillColor: AppColors.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.all(18),
                    ),
                  ),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final filter in filters)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(
                              data == null
                                  ? _filterLabel(filter)
                                  : '${_filterLabel(filter)} '
                                        '(${stremioDirectoryFilterCount(data.entries, filter, nsfwEnabled: nsfw, hintsByKey: _hints)})',
                            ),
                            selected: effectiveFilter == filter,
                            showCheckmark: false,
                            shape: const StadiumBorder(),
                            side: widget.isTv
                                ? WidgetStateBorderSide.resolveWith(
                                    (states) =>
                                        states.contains(WidgetState.focused)
                                        ? const BorderSide(
                                            color: Colors.white,
                                            width: 2,
                                          )
                                        : BorderSide.none,
                                  )
                                : BorderSide.none,
                            backgroundColor: AppColors.surface,
                            selectedColor: AppColors.accentSoft,
                            labelStyle: AppText.caption.copyWith(
                              color: effectiveFilter == filter
                                  ? AppColors.textPrimary
                                  : AppColors.textSecondary,
                              fontWeight: effectiveFilter == filter
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            onSelected: (_) =>
                                setState(() => _filter = filter),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.stremioDirectoryCount(visible.length),
                  style: AppText.caption,
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
          Expanded(child: _body(data, visible)),
        ],
      ),
    );
  }

  Widget _body(
    StremioDirectoryData? data,
    List<StremioDirectoryEntry> visible,
  ) {
    final l10n = context.l10n;
    if (_loadFailed) {
      return _emptyMessage(l10n.stremioDirectoryLoadFailed);
    }
    if (data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (data.entries.isEmpty) {
      return _emptyMessage(l10n.stremioDirectoryEmpty);
    }
    if (visible.isEmpty) {
      return _emptyMessage(l10n.stremioDirectoryNoResults);
    }
    // Builder, never a column of every tile: only the visible rows
    // exist, however long the directory is.
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
      itemCount: visible.length,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: _tile(visible[index]),
      ),
    );
  }

  Widget _emptyMessage(String text) => Padding(
    padding: const EdgeInsets.all(20),
    child: Text(text, style: AppText.caption),
  );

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

  /// Badge labels for one entry, strongest evidence first. Suspected
  /// badges say so in words; unknown gets no badge at all.
  List<String> _badgeLabels(StremioDirectoryEntry entry) {
    final l10n = context.l10n;
    final badges = stremioDirectoryBadges(
      entry,
      lazyHints: _hints[entry.key],
    );
    return [
      if (badges.recommended) l10n.stremioDirectoryBadgeRecommended,
      if (badges.adult == StremioEvidence.proven)
        l10n.stremioDirectoryBadgeAdult
      else if (badges.adult == StremioEvidence.suspected)
        l10n.stremioDirectoryBadgeAdultSuspected,
      if (badges.p2p == StremioEvidence.proven)
        l10n.stremioDirectoryBadgeP2p
      else if (badges.p2p == StremioEvidence.suspected)
        l10n.stremioDirectoryBadgeP2pSuspected,
      if (badges.needsConfig == StremioEvidence.proven)
        l10n.stremioDirectoryBadgeConfig
      else if (badges.needsConfig == StremioEvidence.suspected)
        l10n.stremioDirectoryBadgeConfigSuspected,
      if (badges.configurableProven) l10n.suggestedStremioConfigurable,
      if (badges.freemium) l10n.suggestedStremioFreemium,
      if (badges.outdatedSuspected) l10n.stremioDirectoryBadgeOutdated,
      if (_health[entry.key] == SuggestedRepoHealth.healthy)
        l10n.suggestedRepoAvailable
      else if (_health[entry.key] == SuggestedRepoHealth.broken)
        l10n.suggestedRepoUnavailable
      else if (_health[entry.key] == SuggestedRepoHealth.rateLimited)
        l10n.suggestedRepoRateLimited
      else if (_health[entry.key] == SuggestedRepoHealth.blocked)
        l10n.suggestedRepoBlocked
      else if (_health[entry.key] == SuggestedRepoHealth.unknown)
        l10n.suggestedRepoAvailabilityUnknown,
    ];
  }

  Widget _tile(StremioDirectoryEntry entry) {
    final l10n = context.l10n;
    final added = widget.isAdded(entry);
    final tappable = !added && !_installing;
    final labels = _badgeLabels(entry);
    final content = Container(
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
                  entry.displayName,
                  style: AppText.body.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                // The host, not a guessed function: honest, and it
                // tells same-named addons apart.
                Text(
                  entry.host,
                  style: AppText.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 18),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [for (final label in labels) _badge(label)],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (added)
            Text(
              l10n.suggestedRepoAlreadyAdded,
              style: AppText.body.copyWith(color: AppColors.textTertiary),
            )
          else
            Text(
              l10n.navTabsAdd,
              style: AppText.body.copyWith(
                color: tappable ? AppColors.accent : AppColors.textTertiary,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
    final checkLabel = _checking.contains(entry.key)
        ? l10n.suggestedRepoChecking
        : l10n.stremioDirectoryCheck;
    final checkButton = widget.isTv
        ? TvListFocusable(
            onTap: () => _check(entry),
            semanticLabel: '${entry.displayName}, $checkLabel',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Text(
                checkLabel,
                style: AppText.body.copyWith(
                  color: AppColors.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          )
        : TextButton(
            onPressed: _checking.contains(entry.key)
                ? null
                : () => _check(entry),
            child: Text(checkLabel),
          );
    final tile = widget.isTv
        ? (tappable
              ? TvListFocusable(
                  onTap: () => _tap(entry),
                  semanticLabel: [
                    entry.displayName,
                    ...labels,
                  ].join(', '),
                  child: content,
                )
              : content)
        : Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: tappable ? () => _tap(entry) : null,
              child: content,
            ),
          );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: tile),
        const SizedBox(width: 4),
        checkButton,
      ],
    );
  }
}
