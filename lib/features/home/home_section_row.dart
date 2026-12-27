import 'package:flutter/material.dart';
import '../../core/stremio/stremio_poster_shape.dart';
import '../../core/models/home_section.dart';
import '../../core/models/media_item.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/ui/content_row.dart';
import '../../core/ui/poster_card.dart';
import '../../core/poster_source/custom_poster_prefs.dart';

/// Display title for a catalogue section on Home. Catalogue rows carry
/// English literals ("Recently released", "Trending", …) that the hero
/// matcher also keys on, so translation happens here at the surface —
/// Indonesian locale reads Indonesian (owner vc23956), other locales
/// keep the catalogue's own title. Unknown titles pass through.
String homeSectionDisplayTitle(BuildContext context, String title) {
  if (Localizations.localeOf(context).languageCode != 'id') return title;
  return switch (title) {
    'Recently released' => 'Baru dirilis',
    'Trending' || 'Trending Now' => 'Sedang tren',
    'Trending movies' => 'Film sedang tren',
    'Trending series' => 'Serial sedang tren',
    _ => title,
  };
}

/// One home content row, extracted from the home screen state as its own
/// widget class (god-file split round 1). Layout and text unchanged;
/// state dependencies arrive as fields/callbacks.
class HomeSectionRow extends StatelessWidget {
  const HomeSectionRow({
    super.key,
    required this.section,
    this.sourceCatalogue = false,
    required this.openDetail,
    required this.openSourceCatalogueDetail,
    required this.showInfo,
    required this.showSourceCatalogueInfo,
    required this.openSeeAll,
  });

  final HomeSection section;
  final bool sourceCatalogue;
  final void Function(MediaItem item) openDetail;
  final void Function(MediaItem item) openSourceCatalogueDetail;
  final void Function(MediaItem item) showInfo;
  final void Function(MediaItem item) showSourceCatalogueInfo;
  final void Function(HomeSection section, {bool sourceCatalogue}) openSeeAll;

  @override
  Widget build(BuildContext context) => _sectionRow(context);

  Widget _animated(Widget child) => child;

  Widget _sectionRow(BuildContext context) {
    final items = section.items;
    final aspects = items
        .map(
          (item) => stremioPosterAspect(
            item,
            landscape: posterLayout(context) == PosterCardLayout.wide,
          ),
        )
        .toList();
    // The portrait width follows posterRowWidth (the new 96 base), not a
    // second hardcoded copy; landscape (184) and square (144) are
    // art-shape widths and stay as they were. In the wide layout the
    // portrait branch multiplies the same 96 base by the scale itself —
    // posterRowWidth there is the 184 wide base, not the portrait one.
    final portraitBase = posterLayout(context) == PosterCardLayout.wide
        ? 96 * posterCardScale(context)
        : posterRowWidth(context);
    final widths = [
      for (final aspect in aspects)
        aspect == null
            ? posterRowWidth(context)
            : aspect > 1
            ? 184 * posterCardScale(context)
            : aspect == 1
            ? 144 * posterCardScale(context)
            : portraitBase,
    ];
    final heights = [
      for (var i = 0; i < items.length; i++)
        aspects[i] == null
            ? posterRowHeight(context)
            : posterCellHeight(
                widths[i],
                artAspectRatio: aspects[i],
                textScaler: MediaQuery.textScalerOf(context),
                titleInside: posterTitleInside(
                  context,
                  wide: aspects[i]! > 1,
                  item: items[i],
                ),
              ),
    ];
    // Latest episode per item, from real data only: the larger of the
    // provider's Sub/Dub episode counts (poster_card.dart documents the
    // contract). Null when neither count is reported, so the episode pill
    // hides instead of guessing. No catalogue reports a new-release flag
    // on MediaItem, so isNewRelease stays at its false default.
    final episodeNumbers = <int?>[
      for (final item in items)
        switch ((item.subCount, item.dubCount)) {
          (null, null) => null,
          (final s, null) => s,
          (null, final d) => d,
          (final int s, final int d) => s >= d ? s : d,
        },
    ];
    return _animated(
      ContentRow(
        title: homeSectionDisplayTitle(context, section.title),
        // The reference's bright "See All" pill belongs to the Recently
        // Released section only (one bright pill per viewport). The title
        // is the catalogue's own literal (AniList/MAL) — HomeSection
        // carries no section id — so a renamed row simply falls back to
        // the accent text variant.
        seeAllStyle: section.title == 'Recently released'
            ? SeeAllStyle.pill
            : SeeAllStyle.text,
        itemWidth: posterRowWidth(context),
        itemWidthForIndex: (i) => widths[i],
        itemHeight: heights.fold<double>(0, (a, b) => a > b ? a : b),
        itemCount: items.length,
        prefetchUrl: (i) => items[i].cover,
        prefetchHeaders: (i) => items[i].coverHeaders,
        onSeeAll: () => openSeeAll(section, sourceCatalogue: sourceCatalogue),
        itemBuilder: (c, i) => Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            height: heights[i],
            child: PosterCard(
              title: items[i].title,
              logoItem: items[i],
              surface: CustomPosterSurface.home,
              imageUrl: items[i].cover,
              headers: items[i].coverHeaders,
              cellWidth: widths[i],
              wideOverride: aspects[i] == null ? null : aspects[i]! > 1,
              wideImageUrl: items[i].banner,
              genres: items[i].genres,
              isAdult: items[i].isAdult,
              qualityBadge: items[i].quality,
              scoreBadge: items[i].score,
              dubBadge: items[i].dubBadge,
              episodeNumber: episodeNumbers[i],
              onTap: () => sourceCatalogue
                  ? openSourceCatalogueDetail(items[i])
                  : openDetail(items[i]),
              onLongPress: () => sourceCatalogue
                  ? showSourceCatalogueInfo(items[i])
                  : showInfo(items[i]),
            ),
          ),
        ),
      ),
    );
  }

  /// Open one streaming service's catalogue from the rail.
  ///
  /// Goes straight to the paginated grid rather than via the services screen —
  /// the rail already IS the service picker, so a stop in between would be a
  /// screen you pass through.
}
