import 'package:flutter/material.dart';

import '../../core/di/injector.dart' show sl;
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/search/search_filter_preset.dart';
import '../../core/theme/app_colors.dart';
import '../../core/types/id_url_types.dart';
import '../../core/tv/tv_focusable.dart';
import '../../core/zmode/metadata_filters.dart';
import '../../core/zmode/zmode_ids.dart';
import '../../l10n/l10n.dart';
import '../../core/ui/tv_glass_pill.dart';
import '../../core/ui/tv_search_tint.dart';
import 'meta_filter_options.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';

/// Full-screen "Filters & Genres" page for TV.
///
/// Genres sit as a grid of colour tiles on the left; Sort by, Format,
/// Status, Season, Year and Minimum score are chip rows on the right, so
/// every option is one D-pad move away with no pop-up pickers. Back leaves
/// without applying; Show results returns the picked filters.
///
/// The page is opaque and tinted with the colours of the show last opened
/// from search, so the screen behind it is not painted at all (cheap on
/// low-end TVs) and no blur is used.
Future<MetaFilters?> showMetaFilterDialogTv(
  BuildContext context,
  ZKind kind,
  MetaFilters current, {
  bool showStatus = true,
}) {
  return Navigator.of(context, rootNavigator: true).pushMetaFilters<MetaFilters>(FadePageRouteArgs(pageBuilder: (_, _, _) => _MetaFilterPageTv(
        kind: kind,
        initial: current,
        showStatus: showStatus,
      ), transitionDuration: Duration(
        milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 180,
      ), reverseTransitionDuration: Duration(
        milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 140,
      )));
}

/// The Filters & Genres page; see [showMetaFilterDialogTv].
class _MetaFilterPageTv extends StatefulWidget {
  /// [kind] picks the genre list and which rows apply.
  const _MetaFilterPageTv({
    required this.kind,
    required this.initial,
    required this.showStatus,
  });

  /// Anime, movie or TV catalogue.
  final ZKind kind;

  /// Filters already applied when the page opens.
  final MetaFilters initial;

  /// Whether the Status row applies to this catalogue.
  final bool showStatus;

  @override
  State<_MetaFilterPageTv> createState() => _MetaFilterPageTvState();
}

/// Holds the filters being edited until Show results.
class _MetaFilterPageTvState extends State<_MetaFilterPageTv> {
  late MetaFilters _f = widget.initial;

  /// Genre names for this catalogue, computed once.
  late final List<String> _genres = metaGenresFor(
    widget.kind,
    adult: widget.initial.adult,
  );

  /// Years offered in the Year row, newest first.
  late final List<int> _years = metaFilterYears();

  bool get _isVideo => metaKindIsVideo(widget.kind);

  /// Filters switched on. Sort counts only when moved off its default.
  int get _count =>
      _f.genres.length +
      _f.excludedGenres.length +
      _f.tags.length +
      (_f.year != null ? 1 : 0) +
      (_f.season != null ? 1 : 0) +
      (_f.format != null ? 1 : 0) +
      (widget.showStatus && _f.status != null ? 1 : 0) +
      (_f.minScore != null ? 1 : 0) +
      (_f.sort != MetaSort.popularity ? 1 : 0);

  /// Formats this catalogue can filter by.
  List<MetaFormat> get _formats => metaFormatsFor(widget.kind);

  /// AY12: one OK cycles include -> exclude (NOT) -> off, the
  /// phone sheet's gesture, so TV teaches the same operator.
  void _toggleGenre(String genre) {
    setState(() => _f = _f.cycleGenre(genre));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      child: Scaffold(
        // The tint below paints the page colour; no second full-screen fill.
        backgroundColor: Colors.transparent,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const Positioned.fill(child: TvSearchBackdropTint(dimmed: true)),
            FocusScope(
              autofocus: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(40, 28, 40, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _header(context),
                    const SizedBox(height: 20),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 11, child: _genreGrid(context)),
                          const SizedBox(width: 32),
                          Expanded(
                            flex: 10,
                            child: ListView(
                              key: const ValueKey('tv-meta-filter-dialog'),
                              clipBehavior: Clip.none,
                              padding: const EdgeInsets.only(bottom: 32),
                              children: _optionRows(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Title, picked count, Reset and Show results.
  Widget _header(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${l10n.filters} & ${l10n.genres}',
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 32,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _count == 0 ? l10n.any : '$_count picked',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 15,
                  height: 1,
                ),
              ),
            ],
          ),
        ),
        // Always built: hiding Reset when it empties the filters would drop
        // the D-pad focus that was on it.
        TvGlassPill(
          key: const ValueKey('tv-meta-filter-reset'),
          label: l10n.reset,
          height: 36,
          fontSize: 15,
          horizontalPadding: 16,
          onTap: () => setState(() => _f = MetaFilters(adult: _f.adult)),
        ),
        const SizedBox(width: 10),
        TvGlassPill(
          key: const ValueKey('tv-meta-filter-apply'),
          label: _count == 0 ? l10n.apply : '${l10n.apply} · $_count',
          height: 36,
          fontSize: 15,
          horizontalPadding: 16,
          onTap: () => Navigator.of(context).pop(_f),
        ),
      ],
    );
  }

  /// Genres as a lazy 4-column grid of colour tiles.
  Widget _genreGrid(BuildContext context) {
    final picked = _f.genres.length + _f.excludedGenres.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel(
          picked == 0
              ? context.l10n.genres
              : '${context.l10n.genres} · $picked picked',
        ),
        Expanded(
          child: GridView.builder(
            key: const ValueKey('tv-meta-filter-genres'),
            clipBehavior: Clip.none,
            padding: const EdgeInsets.only(bottom: 32, top: 2),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisExtent: 62,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: _genres.length,
            itemBuilder: (context, i) => _GenreTile(
              key: ValueKey('tv-genre-${_genres[i]}'),
              genre: _genres[i],
              colour: _tileColours[i % _tileColours.length],
              picked: _f.genres.contains(_genres[i]),
              excluded: _f.excludedGenres.contains(_genres[i]),
              autofocus: i == 0,
              onTap: () => _toggleGenre(_genres[i]),
            ),
          ),
        ),
      ],
    );
  }

  /// Sort, Format, Status, Season, Year and Minimum score chip rows.
  List<Widget> _optionRows(BuildContext context) {
    final l10n = context.l10n;
    return [
      // AY12: genre operator (Any=OR / All=AND) as D-pad chips,
      // same labels the phone sheet uses.
      Padding(
        key: const ValueKey('tv-meta-filter-genre-mode'),
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _sectionLabel(l10n.genres),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                TvGlassPill(
                  key: const ValueKey('tv-meta-filter-genre-mode-any'),
                  label: l10n.genreMatchAny,
                  icon: _f.genreMode == MetaGenreMode.any
                      ? Icons.check_rounded
                      : null,
                  selected: _f.genreMode == MetaGenreMode.any,
                  height: 32,
                  fontSize: 13.5,
                  onTap: () => setState(
                    () => _f = _f.copyWith(genreMode: MetaGenreMode.any),
                  ),
                ),
                TvGlassPill(
                  key: const ValueKey('tv-meta-filter-genre-mode-all'),
                  label: l10n.genreMatchAll,
                  icon: _f.genreMode == MetaGenreMode.all
                      ? Icons.check_rounded
                      : null,
                  selected: _f.genreMode == MetaGenreMode.all,
                  height: 32,
                  fontSize: 13.5,
                  onTap: () => setState(
                    () => _f = _f.copyWith(genreMode: MetaGenreMode.all),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      // AY12: named presets per profile (fail-closed section).
      _PresetRowTv(
        current: _f,
        onApply: (filters) => setState(() => _f = filters),
      ),
      _chipRow<MetaSort>(
        key: 'sort',
        title: l10n.sortBy,
        values: MetaSort.values,
        current: _f.sort,
        label: (v) => metaSortLabel(context, v),
        onPick: (v) => _f.copyWith(sort: v ?? MetaSort.popularity),
        clearable: false,
      ),
      if (_formats.isNotEmpty)
        _chipRow<MetaFormat>(
          key: 'format',
          title: l10n.format,
          values: _formats,
          current: _f.format,
          label: metaFormatLabel,
          onPick: (v) => v == null
              ? _f.copyWith(format: null)
              : _f.copyWith(format: v),
        ),
      if (widget.showStatus)
        _chipRow<MetaStatus>(
          key: 'status',
          title: l10n.status,
          values: MetaStatus.values,
          current: _f.status,
          label: metaStatusLabel,
          onPick: (v) => v == null
              ? _f.copyWith(status: null)
              : _f.copyWith(status: v),
        ),
      if (!_isVideo)
        _chipRow<MetaSeason>(
          key: 'season',
          title: l10n.season,
          values: MetaSeason.values,
          current: _f.season,
          label: metaSeasonLabel,
          onPick: (v) => v == null
              ? _f.copyWith(season: null)
              : _f.copyWith(season: v),
        ),
      _chipRow<int>(
        key: 'year',
        title: l10n.year,
        values: _years,
        current: _f.year,
        label: (y) => '$y',
        onPick: (v) =>
            v == null ? _f.copyWith(year: null) : _f.copyWith(year: v),
        scrolls: true,
      ),
      _chipRow<int>(
        key: 'score',
        title: l10n.minimumScore,
        values: metaFilterScores,
        current: _f.minScore,
        label: (v) => '$v+',
        onPick: (v) => v == null
            ? _f.copyWith(minScore: null)
            : _f.copyWith(minScore: v),
      ),
    ];
  }

  /// One titled row of chips. Picking the chip that is already on turns it
  /// off (back to Any), unless the row is not [clearable]. [scrolls] lays
  /// a long row (years) out lazily in one sideways line.
  Widget _chipRow<T>({
    required String key,
    required String title,
    required List<T> values,
    required T? current,
    required String Function(T) label,
    required MetaFilters Function(T? value) onPick,
    bool clearable = true,
    bool scrolls = false,
  }) {
    final l10n = context.l10n;
    final entries = <(T?, String)>[
      if (clearable) (null, l10n.any),
      for (final v in values) (v, label(v)),
    ];
    Widget chip((T?, String) e) {
      final (value, text) = e;
      final on = value == current;
      return TvGlassPill(
        key: ValueKey('tv-meta-filter-$key-$text'),
        label: text,
        icon: on ? Icons.check_rounded : null,
        selected: on,
        height: 32,
        fontSize: 13.5,
        onTap: () =>
            setState(() => _f = onPick(on && clearable ? null : value)),
      );
    }

    return Padding(
      key: ValueKey('tv-meta-filter-$key'),
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _sectionLabel(title),
          if (scrolls)
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: const EdgeInsets.symmetric(vertical: 3),
                itemCount: entries.length,
                separatorBuilder: (_, _) => const SizedBox(width: 7),
                itemBuilder: (_, i) => chip(entries[i]),
              ),
            )
          else
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [for (final e in entries) chip(e)],
            ),
        ],
      ),
    );
  }

  /// Small grey heading above a section.
  Widget _sectionLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: const TextStyle(
        color: AppColors.textSecondary,
        fontSize: 14,
        height: 1,
      ),
    ),
  );
}

/// Base colours of the genre tiles, cycled through the grid.
const _tileColours = [
  Color(0xFF7A2F3A),
  Color(0xFF2F5A7A),
  Color(0xFF7A6A2F),
  Color(0xFF4A2F7A),
  Color(0xFF2F7A55),
  Color(0xFF5A2F2F),
  Color(0xFF2F4A5A),
  Color(0xFF7A2F6A),
];

/// One genre tile: a rounded colour gradient with the name at the bottom
/// left and a white tick when picked; solid white with black text while
/// focused.
class _GenreTile extends StatelessWidget {
  /// Builds the tile for [genre].
  const _GenreTile({
    super.key,
    required this.genre,
    required this.colour,
    required this.picked,
    this.excluded = false,
    required this.onTap,
    this.autofocus = false,
  });

  /// Genre name.
  final String genre;

  /// Base colour of the gradient.
  final Color colour;

  /// Whether the genre is switched on.
  final bool picked;

  /// AY12: whether the genre is excluded (NOT) — shown as
  /// '− Genre' with a minus badge, never colour alone.
  final bool excluded;

  /// Toggles the genre.
  final VoidCallback onTap;

  /// Whether the tile takes focus when the page opens.
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      autofocus: autofocus,
      waitForKeyUp: true,
      requireKeyDown: true,
      scale: 1.05,
      variant: TvFocusVariant.none,
      borderRadius: 18,
      semanticLabel: excluded ? '- $genre' : genre,
      onTap: onTap,
      builder: (focused) => Container(
        padding: const EdgeInsets.fromLTRB(13, 0, 10, 11),
        alignment: Alignment.bottomLeft,
        decoration: BoxDecoration(
          color: focused ? Colors.white : null,
          gradient: focused
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    (picked || excluded)
                        ? colour
                        : colour.withValues(alpha: 0.6),
                    const Color(0x8C14141A),
                  ],
                ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: Colors.white.withValues(alpha: focused ? 1 : 0.07),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Text(
                excluded ? '− $genre' : genre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: focused
                      ? Colors.black
                      : ((picked || excluded)
                            ? Colors.white
                            : const Color(0xFFD5D5DD)),
                  fontSize: 14.5,
                  height: 1,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (picked || excluded)
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: focused ? Colors.black : Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  excluded ? Icons.remove_rounded : Icons.check_rounded,
                  size: 13,
                  color: focused ? Colors.white : Colors.black,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// AY12: named metadata-filter presets on the TV page, per
/// profile. Fail-closed like the phone sheet: incognito, an
/// unregistered profile store, or identity not yet loaded shows
/// nothing and writes nothing. Chips are D-pad pills; OK applies,
/// held OK deletes; Save names the preset from its own genre
/// summary (TV has no honest text entry on this page). Applying
/// never resurrects the adult genre or the adult flag the page
/// opened without.
class _PresetRowTv extends StatefulWidget {
  const _PresetRowTv({required this.current, required this.onApply});

  final MetaFilters current;
  final void Function(MetaFilters filters) onApply;

  @override
  State<_PresetRowTv> createState() => _PresetRowTvState();
}

class _PresetRowTvState extends State<_PresetRowTv> {
  final SearchFilterPresetStore _store = SearchFilterPresetStore();
  bool _ready = false;

  ProfileId? get _profileId {
    // AY13: incognito seals the section itself, like the phone
    // sheet — before this only the store sealed, so the save pill
    // rendered in incognito and silently did nothing on tap.
    if (IncognitoMode.on) return null;
    if (!sl.isRegistered<ViewerProfileStore>()) return null;
    final profiles = sl<ViewerProfileStore>();
    if (!profiles.isLoadedForCurrentUser) return null;
    return profiles.dataProfileId;
  }

  @override
  void initState() {
    super.initState();
    // Fail-closed: no loaded profile, no box touched at all.
    if (_profileId == null) return;
    SearchFilterPresetStore.init().then((_) {
      if (mounted) setState(() => _ready = true);
    }).catchError((_) {
      // Box unavailable: section stays empty, page still works.
    });
  }

  String _summaryName(MetaFilters f, String fallback) {
    final parts = [
      ...f.genres,
      for (final g in f.excludedGenres) '−$g',
    ];
    var name = parts.isEmpty ? fallback : parts.join(' · ');
    if (name.length > SearchFilterPresetStore.maxNameLength) {
      name = name.substring(0, SearchFilterPresetStore.maxNameLength);
    }
    return name;
  }

  MetaFilters _applied(MetaFilters stored) {
    final adult = widget.current.adult;
    return MetaFilters(
      genres: [
        for (final g in stored.genres)
          if (adult || g != kAdultGenre) g,
      ],
      excludedGenres: stored.excludedGenres,
      genreMode: stored.genreMode,
      tags: stored.tags,
      year: stored.year,
      season: stored.season,
      format: stored.format,
      status: stored.status,
      sort: stored.sort,
      minScore: stored.minScore,
      adult: adult,
    );
  }

  @override
  Widget build(BuildContext context) {
    final profileId = _profileId;
    if (profileId == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final names = _ready ? _store.metaNames(profileId) : const <String>[];
    return Padding(
      key: const ValueKey('tv-meta-filter-presets'),
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              l10n.filterPresets,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
                height: 1,
              ),
            ),
          ),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final name in names)
                TvGlassPill(
                  key: ValueKey('tv-meta-filter-preset-$name'),
                  label: name,
                  height: 32,
                  fontSize: 13.5,
                  onTap: () {
                    // AY13 identity pin at tap time (see phone sheet).
                    if (_profileId != profileId) return;
                    final stored = _store.metaLoad(profileId, name);
                    if (stored != null) widget.onApply(_applied(stored));
                  },
                  onLongPress: () async {
                    if (_profileId != profileId) return;
                    await _store.metaDelete(profileId, name);
                    if (mounted) setState(() {});
                  },
                ),
              TvGlassPill(
                key: const ValueKey('tv-meta-filter-preset-save'),
                label: l10n.saveFilterPreset,
                height: 32,
                fontSize: 13.5,
                onTap: () async {
                  if (_profileId != profileId) return;
                  final name = _summaryName(
                    widget.current,
                    l10n.filterPresets,
                  );
                  await _store.metaSave(profileId, name, widget.current);
                  if (mounted) setState(() {});
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Label for a sort order.
String metaSortLabel(BuildContext c, MetaSort s) => switch (s) {
  MetaSort.popularity => c.l10n.sortPopularity,
  MetaSort.score => c.l10n.sortScore,
  MetaSort.trending => c.l10n.sortTrending,
  MetaSort.newest => c.l10n.sortNewest,
  MetaSort.title => c.l10n.sortTitle,
};

/// Label for an anime season.
String metaSeasonLabel(MetaSeason s) => s.label;

/// Label for a format.
String metaFormatLabel(MetaFormat f) => f.label;

/// Label for a release status.
String metaStatusLabel(MetaStatus s) => s.label;
