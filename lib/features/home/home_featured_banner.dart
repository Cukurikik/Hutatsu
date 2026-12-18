import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/di/injector.dart';
import '../../core/mode/content_mode_cubit.dart';
import '../../core/models/media_item.dart';
import '../../core/playback/my_list.dart';
import '../../core/ui/banner_style.dart';
import '../../core/ui/featured_banner_edge.dart';
import '../../core/ui/featured_banner_panels.dart';
import '../../core/ui/featured_carousel.dart';
import '../../core/ui/featured_hero.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/ui/poster_palette.dart';
import '../../core/ui/list_status_sheet.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Featured hero banner, extracted from the home screen state as its own
/// widget class (god-file split round 1). Behaviour and text unchanged;
/// state dependencies arrive as fields/callbacks.
class HomeFeaturedBanner extends StatelessWidget {
  const HomeFeaturedBanner({
    super.key,
    required this.bannerId,
    required this.heroItems,
    required this.isActive,
    required this.sourceCatalogueSelected,
    required this.heroTint,
    required this.myList,
    required this.heroMeta,
    required this.playFeatured,
    required this.openDetail,
    required this.openSourceCatalogueDetail,
    required this.withSourceCatalogueItem,
    required this.clearHeroTintSoon,
    required this.onListChanged,
  });

  final BannerId bannerId;
  final List<MediaItem> heroItems;
  final bool isActive;
  final bool sourceCatalogueSelected;
  final ValueNotifier<Color?> heroTint;
  final MyListStore myList;
  final Future<HeroMeta?> Function(MediaItem m) heroMeta;
  final Future<void> Function(MediaItem item) playFeatured;
  final void Function(MediaItem item) openDetail;
  final void Function(MediaItem item) openSourceCatalogueDetail;
  final Future<void> Function(
      MediaItem item, FutureOr<void> Function(MediaItem) action)
      withSourceCatalogueItem;
  final VoidCallback clearHeroTintSoon;
  final VoidCallback onListChanged;

  @override
  Widget build(BuildContext context) => _featuredBanner(context);

  Widget _featuredBanner(BuildContext context) {
    final reading = sl<ContentModeCubit>().state.isReading;
    void toggleList(MediaItem m) {
      Future<void> showSheet(MediaItem target) => showListStatusSheet(
        context,
        item: target,
        onChanged: () {
          onListChanged();
        },
      );
      if (sourceCatalogueSelected) {
        unawaited(withSourceCatalogueItem(m, showSheet));
      } else {
        unawaited(showSheet(m));
      }
    }

    void onInfo(MediaItem m) => sourceCatalogueSelected
        ? openSourceCatalogueDetail(m)
        : openDetail(m);
    void onPlay(MediaItem m) {
      if (sourceCatalogueSelected) {
        unawaited(withSourceCatalogueItem(m, playFeatured));
      } else {
        unawaited(playFeatured(m));
      }
    }

    switch (bannerId) {
      case BannerStyle.panelsId:
        clearHeroTintSoon();
        return FeaturedBannerPanels(
          items: heroItems,
          reading: reading,
          inList: (m) => myList.contains(m),
          onPlay: onPlay,
          onInfo: onInfo,
          onToggleList: toggleList,
          meta: heroMeta,
        );
      case BannerStyle.edgeId:
        return FeaturedBannerEdge(
          items: heroItems,
          reading: reading,
          isActive: isActive,
          inList: (m) => myList.contains(m),
          onPlay: onPlay,
          onInfo: onInfo,
          onToggleList: toggleList,
          meta: heroMeta,
          onArtColor: ThemeController.adaptiveColour
              ? (c) => heroTint.value = c == null
                    ? null
                    : tintFromDominant(c, blend: adaptiveColourBlend)
              : null,
          backgroundTint: ThemeController.adaptiveColour ? heroTint : null,
        );
      default:
        // Auto-rotating carousel (up to 6 trending items)
        return FeaturedCarousel(
          items: heroItems,
          reading: reading,
          inList: (m) => myList.contains(m),
          onPlay: onPlay,
          onInfo: onInfo,
          onToggleList: toggleList,
          meta: heroMeta,
          style: HeroTransition.cinematic,
          onArtColor: ThemeController.adaptiveColour
              ? (c) => heroTint.value = c == null
                    ? null
                    : tintFromDominant(c, blend: adaptiveColourBlend)
              : null,
          backgroundTint: ThemeController.adaptiveColour ? heroTint : null,
          isActive: isActive,
        );
    }
  }

  /// Flat bell → Notifications screen. The accent dot shows while any
  /// announcement is unseen and clears itself reactively (the screen calls
  /// markAllSeen, the Hive box updates, the listenable rebuilds).
}
