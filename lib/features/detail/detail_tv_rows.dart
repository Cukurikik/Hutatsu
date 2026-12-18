// Cast and related-title rows for the TV detail page.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/models/media_extras.dart';
import '../../core/models/person.dart';
import '../../core/theme/app_colors.dart';
import '../../core/tv/tv_focusable.dart';

import 'detail_tab_widgets.dart';

import 'detail_tv_backdrop.dart';

/// The cast as a row of round portraits with name and role; OK opens the
/// person's page when the cast entry links to one.
class TvDetailCastRow extends StatelessWidget {
  const TvDetailCastRow({super.key, required this.cast, required this.onOpen});

  final List<CastMember> cast;

  /// Opens a person's page.
  final void Function(PersonRef) onOpen;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return SizedBox(
      height: 128,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: const EdgeInsetsDirectional.only(
          start: kTvDetailEdge,
          end: kTvDetailEdge * 2,
          top: 4,
        ),
        itemCount: cast.length,
        separatorBuilder: (_, _) => const SizedBox(width: 18),
        itemBuilder: (context, i) {
          final m = cast[i];
          final ref = m.person;
          final photo = m.photo;
          final role = m.role;
          return TvFocusable(
            key: ValueKey('tv-cast-$i'),
            variant: TvFocusVariant.none,
            focusScrollEdgeMargin: kTvDetailRowEdge,
            focusScrollAlignment: kTvDetailRowAlignment,
            focusScrollCurve: Curves.easeOutCubic,
            focusScrollDuration: const Duration(milliseconds: 380),
            onTap: ref == null ? () {} : () => onOpen(ref),
            semanticLabel: role == null || role.isEmpty
                ? m.name
                : '${m.name}, $role',
            builder: (focused) => ExcludeSemantics(
              child: SizedBox(
                width: 84,
                child: Column(
                  children: [
                    AnimatedScale(
                      scale: focused ? 1.08 : 1,
                      duration: const Duration(milliseconds: 160),
                      child: Container(
                        width: 72,
                        height: 72,
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: focused ? Colors.white : Colors.transparent,
                        ),
                        child: ClipOval(
                          child: photo != null && photo.isNotEmpty
                              ? CachedNetworkImage(
                                  imageUrl: photo,
                                  fit: BoxFit.cover,
                                  memCacheWidth: (72 * dpr).round(),
                                  placeholder: (_, _) =>
                                      ColoredBox(color: AppColors.surface2),
                                  errorWidget: (_, _, _) =>
                                      const AvatarFallback(),
                                )
                              : const AvatarFallback(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      m.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (role != null && role.isNotEmpty)
                      Text(
                        role,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.55),
                          fontSize: 10,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Seasons and related titles as a row of posters with their relation
/// ("Sequel", "Season 2") above the name; OK opens the title.
class TvDetailRelatedRow extends StatelessWidget {
  const TvDetailRelatedRow({super.key, required this.related, required this.onOpen});

  final List<MediaRelation> related;

  /// Opens a related title.
  final void Function(MediaRelation) onOpen;

  @override
  Widget build(BuildContext context) {
    const width = 96.0;
    const height = width * 3 / 2;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return SizedBox(
      height: height + 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: const EdgeInsetsDirectional.only(
          start: kTvDetailEdge,
          end: kTvDetailEdge * 2,
          top: 4,
        ),
        itemCount: related.length,
        separatorBuilder: (_, _) => const SizedBox(width: 14),
        itemBuilder: (context, i) {
          final r = related[i];
          final cover = r.cover;
          final tag = r.relation;
          return TvFocusable(
            key: ValueKey('tv-rel-$i'),
            variant: TvFocusVariant.none,
            focusScrollEdgeMargin: kTvDetailRowEdge,
            focusScrollAlignment: kTvDetailRowAlignment,
            focusScrollCurve: Curves.easeOutCubic,
            focusScrollDuration: const Duration(milliseconds: 380),
            onTap: () => onOpen(r),
            semanticLabel: tag == null || tag.isEmpty
                ? r.title
                : '$tag, ${r.title}',
            builder: (focused) => ExcludeSemantics(
              child: SizedBox(
                width: width,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedScale(
                      scale: focused ? 1.06 : 1,
                      duration: const Duration(milliseconds: 160),
                      child: Container(
                        width: width,
                        height: height,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: focused ? Colors.white : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: cover != null && cover.isNotEmpty
                              ? CachedNetworkImage(
                                  imageUrl: cover,
                                  fit: BoxFit.cover,
                                  memCacheWidth: (width * dpr).round(),
                                  placeholder: (_, _) =>
                                      ColoredBox(color: AppColors.surface2),
                                  errorWidget: (_, _, _) =>
                                      ColoredBox(color: AppColors.surface2),
                                )
                              : ColoredBox(color: AppColors.surface2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (tag != null && tag.isNotEmpty)
                      Text(
                        tag.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.accent,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                        ),
                      ),
                    Text(
                      r.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
