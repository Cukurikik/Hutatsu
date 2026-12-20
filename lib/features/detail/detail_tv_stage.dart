// The loaded TV detail page: hero, section pills, rows and Details.
import 'dart:async';

import 'package:flutter/foundation.dart'
    show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/analytics/detail_funnel.dart';
import '../../core/models/film.dart';
import '../../core/models/episode.dart';
import '../../core/models/media_detail.dart';
import '../../core/models/media_extras.dart';
import '../../core/models/provider_info.dart';
import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/zmode/match_store.dart';
import '../../core/zmode/zmode_ids.dart';
import 'cubit/detail_cubit.dart';
import 'wrong_title_sheet.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'detail_cast_relations.dart';
import 'detail_hero_meta.dart';
import 'detail_media_gallery.dart';
import 'detail_metadata_provenance.dart';
import 'detail_personal_section.dart';
import 'detail_source_transparency.dart';
import 'detail_prefetch.dart';
import 'detail_source_label.dart';
import 'detail_subtitle_section.dart';

import 'detail_player_picker.dart';
import 'detail_overview_tab.dart';
import 'detail_relations_tab.dart';

import 'detail_screen_tv.dart';
import 'detail_tv_playback.dart';
import 'detail_tv_actions.dart';
import 'detail_tv_episode_list.dart';
import 'detail_tv_backdrop.dart';
import 'detail_tv_hero_widgets.dart';
import 'detail_tv_rows.dart';
import 'detail_tv_synopsis.dart';

extension DetailScreenTvStage on DetailScreenTvState {
  /// The page: the title's art behind everything, its logo, actions and
  /// synopsis filling the first screen, then the episodes, the cast and the
  /// related titles as rows below.
  Widget buildStage(
    BuildContext context,
    DetailState state,
    MediaDetail detail,
  ) {
    if (detailBlockedForKids(
      isKids: detailIsKidsProfile(),
      itemIsAdult: widget.item.isAdult,
      detailIsAdult: detail.isAdult,
      genres: [...widget.item.genres, ...detail.genres],
      ageRating: state.badges?.ageRating,
    )) {
      widget.onPrefetchCancel?.call();
      return const DetailKidsBlocked();
    }
    final item = widget.item;
    final category = state.category;
    final eps = detail.episodes;
    // Kick the (cached, once-per-malId) filler lookup for the FILLER badge.
    ensureFiller(detail.malId ?? item.malId);
    // Once-per-detail tracker-progress lookup for episode grey-out.
    maybeFetchTrackerProgress(detail);

    loadHistory(detail.malId ?? item.malId);
    // Resume / play label (mirrors _DetailViewState._buildBody).
    final resume = resumeTarget(eps);
    final resumeIdx = resume.index;
    if (eps.isNotEmpty && detail.type != ProviderType.novel) {
      // Manga warms the chapter after the READING resume point, same
      // as the phone: the video resume target knows nothing about
      // read marks, so it must not decide the chapter guess.
      final prefetchResumeIdx = detail.type == ProviderType.manga
          ? readResumeIndex(
              eps,
              sourceId: detail.sourceId.isNotEmpty
                  ? detail.sourceId
                  : item.sourceId,
            ).index
          : resumeIdx;
      widget.onDetailPrefetch?.call(
        DetailPrefetchRequest(
          detail: detail,
          resumeIndex: prefetchResumeIdx,
          category: category,
          ageRating: state.badges?.ageRating,
        ),
      );
    }
    final hasAnyMark = hasResumePoint(eps);
    final episodeNum = eps.isNotEmpty
        ? (eps[resumeIdx].number?.toInt() ?? resumeIdx + 1)
        : 1;
    final buttonLabel = resume.hasResume
        ? context.l10n.continueEpisode(episodeNum)
        : context.l10n.play;

    final coverUrl = detail.cover ?? item.cover ?? '';
    final coverHeaders = detail.coverHeaders ?? item.coverHeaders;

    // Season data (mirrors _DetailViewState._buildBody).
    final seasonSet = seasonsOf(eps);
    final hasMultipleSeasons = seasonSet.length > 1;
    final currentSeason = hasMultipleSeasons
        ? (seasonSet.contains(state.selectedSeason)
              ? state.selectedSeason
              : seasonSet.first)
        : 1;
    final seasonEps = hasMultipleSeasons
        ? episodesInSeason(eps, currentSeason)
        : eps;

    final episodesBySeason = <int, List<Episode>>{};
    if (hasMultipleSeasons) {
      for (final e in eps) {
        (episodesBySeason[seasonOf(e) ?? 1] ??= <Episode>[]).add(e);
      }
    } else {
      episodesBySeason[1] = eps;
    }

    final sourceName = detailSourceLabel(item.sourceId);
    final statusStr = statusLabel(detail.status);

    // Season/episode length rides beside the hero rating/year/genres.
    final metaParts = <String>[
      if (hasMultipleSeasons)
        context.l10n.seasonCount(seasonSet.length)
      else if (eps.length > 1)
        context.l10n.episodeCount(eps.length),
    ];
    final score = detail.score;
    final facts = <String>[
      if (statusStr.isNotEmpty) statusStr,
      if (detail.studios.isNotEmpty) detail.studios.first,
      if (sourceName.isNotEmpty) sourceName,
    ];
    final synopsis = gatedDetailSynopsis(item, detail);

    // Same fail-closed adult gate + cleaning as the phone Overview.
    final extrasAllowed = detailSensitiveMediaAllowedNow(
      isAdult: detail.isAdult || widget.item.isAdult,
    );
    final cast = extrasAllowed
        ? detailCastCleaned(
            state.cast.isNotEmpty
                ? state.cast
                : [for (final n in detail.cast) CastMember(name: n)],
          )
        : const <CastMember>[];
    final relations = RelationsTab(
      relations: extrasAllowed
          ? detailRelationsCleaned(state.relations)
          : const [],
      seasons: extrasAllowed ? state.seasons : const [],
      onOpen: openRelation,
    );
    final related = [
      if (extrasAllowed)
        for (final s in state.seasons) RelationsTab.asRelation(context, s),
      // The TV has no reader, so a show's source manga or light novel is
      // left out; only watchable titles are listed.
      for (final r in relations.restRelations)
        if (!r.isReading) r,
    ];

    void play() {
      if (eps.isEmpty) return;
      openPlayer(
        eps,
        resumeIdx,
        detail,
        category,
        origin: DetailFunnelOrigin.hero,
      );
    }

    void download() => openDownloadSheet(
      detail: detail,
      category: category,
      episodesBySeason: episodesBySeason,
      initialSeason: currentSeason,
    );

    final size = MediaQuery.sizeOf(context);
    final heroInputs = <Object?>[
      detail,
      buttonLabel,
      inMyList,
      status,
      tracked,
      epQuery,
      category,
      resumeIdx,
      size,
      eps.length,
      trackingAvailable(detail),
      state.badges,
      item.quality,
      item.isAdult,
      detailIsKidsProfile(),
      extrasAllowed,
      synopsis,
      Localizations.localeOf(context),
    ];
    final cached = heroCache;
    final hero =
        cached != null &&
            heroCacheInputs != null &&
            listEquals(heroInputs, heroCacheInputs)
        ? cached
        : heroCache = SizedBox(
            height: size.height,
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                kTvDetailEdge,
                24,
                size.width * 0.38,
                30,
              ),
              child: FocusScope(
                node: heroScope,
                onKeyEvent: onHeroKey,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TvDetailTitle(item: item, title: detail.title),
                    const SizedBox(height: 20),
                    // The buttons and lines below rise in one after another.
                    TvRise(
                      delay: Duration.zero,
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          TvDetailAction(
                            focusKey: const ValueKey('tv-detail-play'),
                            icon: Icons.play_arrow_rounded,
                            label: buttonLabel,
                            primary: true,
                            autofocus: true,
                            onTap: play,
                          ),
                          TvDetailAction(
                            focusKey: const ValueKey('tv-detail-download'),
                            icon: Icons.download_rounded,
                            label: context.l10n.download,
                            onTap: download,
                          ),
                          TvDetailAction(
                            focusKey: const ValueKey('tv-detail-mylist'),
                            icon: inMyList
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            label: status?.shortLabel ?? context.l10n.myList,
                            active: inMyList,
                            toggleable: true,
                            onTap: () => openListSheet(detail),
                          ),
                          if (trackingAvailable(detail))
                            TvDetailAction(
                              focusKey: const ValueKey('tv-detail-tracking'),
                              icon: tracked
                                  ? Icons.published_with_changes_rounded
                                  : Icons.sync_rounded,
                              label: context.l10n.tracking,
                              active: tracked,
                              toggleable: true,
                              onTap: () => openTrackingSheet(detail),
                            ),
                          if (eps.length > 1)
                            TvDetailAction(
                              focusKey: const ValueKey('tv-detail-ep-search'),
                              icon: epQuery.isEmpty
                                  ? Icons.search_rounded
                                  : Icons.filter_alt_rounded,
                              label: epQuery.isEmpty
                                  ? context.l10n.searchEpisodes
                                  : context.l10n.searchColon(epQuery),
                              active: epQuery.isNotEmpty,
                              toggleable: true,
                              onTap: openEpisodeSearch,
                            ),
                        ],
                      ),
                    ),
                    // Z Mode: matched source + "Wrong title?", same as the phone.
                    if (ZmodeIds.isZ(item.url)) ...[
                      const SizedBox(height: 12),
                      MatchLine(
                        canonical: ZmodeIds.parseShow(item.url)!,
                        title: detail.title,
                        altTitle: detail.englishTitle,
                        malId: detail.malId,
                        metadataAliases: [
                          if (detail.englishTitle != null) detail.englishTitle!,
                          if (detail.nativeTitle != null) detail.nativeTitle!,
                          ...detail.synonyms,
                        ],
                      ),
                    ],
                    if (synopsis.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      // Three lines here; "Show more" takes you to the Details
                      // section below, which has the whole text.
                      TvRise(
                        delay: const Duration(milliseconds: 90),
                        child: TvDetailSynopsis(
                          text: synopsis,
                          onShowMore: showDetails,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    TvRise(
                      delay: const Duration(milliseconds: 160),
                      child: DetailHeroMeta(
                        imdbRating: state.badges?.imdbRating,
                        score: detail.score,
                        year: detail.year,
                        genres: detail.genres,
                        ageRating: state.badges?.ageRating,
                        quality: item.quality,
                        isAdult: detail.isAdult || item.isAdult,
                        extraFacts: metaParts,
                      ),
                    ),
                    if (facts.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      TvRise(
                        delay: const Duration(milliseconds: 220),
                        child: Text(
                          facts.join('   ·   '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.55),
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
    heroCacheInputs = heroInputs;

    final versions = <Widget>[
      if (showSubDubFor(detail))
        for (final (i, version, label) in [
          (0, 'sub', context.l10n.sub),
          (1, 'dub', context.l10n.dub),
        ])
          TvDetailPill(
            focusKey: ValueKey('tv-version-$i'),
            label: label,
            selected: category == version,
            onTap: () => changeDetailEpisodeVersion(context, version),
          ),
    ];

    // The source that would actually resolve episodes, for the
    // subtitle matrix NSFW gate (matched source for a metadata
    // title, a local lookup — no network).
    final subtitleMatched = sl.isRegistered<MatchStore>()
        ? () {
            final parsed = ZmodeIds.parseShow(item.url);
            return parsed == null
                ? null
                : sl<MatchStore>().bestFor(parsed)?.sourceId;
          }()
        : null;
    final subtitleEffectiveSourceId =
        detail.sourceId.isNotEmpty && detail.sourceId != ZmodeIds.sourceId
        ? detail.sourceId
        : (subtitleMatched ?? item.sourceId);

    // The sections behind the pills under the first screen. Cast and
    // Relations only appear when the title has them.
    final personalAllowed = detailPersonalAllowedNow(
      isAdult: detail.isAdult || widget.item.isAdult,
    );
    final sections = <(String, Widget Function())>[
      (
        context.l10n.episodes,
        () => TvEpisodeList(
          key: const ValueKey('tv-detail-episodes'),
          eps: eps,
          seasonEps: seasonEps,
          fillerEps: fillerEps,
          query: epQuery,
          hasMultipleSeasons: hasMultipleSeasons,
          seasonSet: seasonSet,
          currentSeason: currentSeason,
          onSelectSeason: context.read<DetailCubit>().selectSeason,
          sourceId: item.sourceId,
          showId: ShowId(item.id),
          showUrl: ShowUrl(item.url),
          coverUrl: ImageUrl(coverUrl),
          coverHeaders: coverHeaders,
          hasAnyMark: hasAnyMark,
          resumeIndex: resumeIndex,
          trackerProgress: trackerProgress,
          onOpen: (i) {
            if (i >= 0 && i < eps.length) {
              publishHandoff(episode: eps[i]);
            }
            openPlayer(
              eps,
              i,
              detail,
              category,
              origin: DetailFunnelOrigin.episode,
            );
          },
          onDownload: (ep) => pickSourceAndDownload(ep, detail, category),
          onBulkMarked: (ep) =>
              unawaited(scrobbleManualMark(item: item, ep: ep, detail: detail)),
          hasScheduledVideos: detail.hasScheduledVideos,
          extraPills: versions,
          subtitleKnownTracks: widget.subtitleKnownTracks,
          episodeKnownSources: widget.episodeKnownSources,
          subtitleCategory: category,
          subtitleGateInputs: DetailSubtitleGateInputs(
            itemIsAdult: item.isAdult,
            detailIsAdult: detail.isAdult,
            genres: [...item.genres, ...detail.genres],
            ageRating: state.badges?.ageRating,
            effectiveSourceId: subtitleEffectiveSourceId,
            titleIsMetadata: item.sourceId == ZmodeIds.sourceId,
            isReading:
                detail.type == ProviderType.manga ||
                detail.type == ProviderType.novel,
          ),
        ),
      ),
      if (cast.isNotEmpty)
        (
          context.l10n.cast,
          () => TvDetailCastRow(
            cast: cast,
            // The person page keeps this show's art behind it, so it
            // carries on from the show page instead of a plain screen.
            onOpen: (ref) {
              if (!detailSensitiveMediaAllowedNow(
                isAdult: detail.isAdult || widget.item.isAdult,
              )) {
                return;
              }
              Navigator.of(context).pushPerson<void>(PersonRouteArgs(person: ref, sourceId: item.sourceId, tvBackdrop: TvDetailBackdrop(
                  item: item,
                  banner: detail.banner ?? item.banner,
                  cover: ImageUrl(coverUrl),
                  headers: coverHeaders,
                  // The person page dims the art evenly over the whole
                  // screen instead.
                  edgeFades: false,
                )));
            },
          ),
        ),
      if (related.isNotEmpty)
        (
          context.l10n.relations,
          () => TvDetailRelatedRow(related: related, onOpen: openRelation),
        ),
      // Personal rating/notes/tags. The section gates itself
      // fail-closed; the pill only exists while the gate is open,
      // so a closed gate (Kids/incognito/adult toggle off/profile
      // not loaded) leaves no trace of it on the page. Gate flips
      // rebuild this page via gateChanges, like cast/relations.
      if (personalAllowed)
        (
          context.l10n.personalNotesTitle,
          () => DetailPersonalSection(
            item: widget.item,
            isAdult: detail.isAdult || widget.item.isAdult,
            episodes: eps,
            isReading:
                detail.type == ProviderType.manga ||
                detail.type == ProviderType.novel ||
                widget.item.type == ProviderType.manga ||
                widget.item.type == ProviderType.novel,
            tv: true,
          ),
        ),
    ];
    final section = sectionIndex.clamp(0, sections.length - 1);
    final personalVanishing =
        personalGateWasOpen &&
        !personalAllowed &&
        personalSectionWasSelected;
    final focusWasInSection =
        FocusManager.instance.primaryFocus?.ancestors.contains(
          sectionBody,
        ) ??
        false;
    personalGateWasOpen = personalAllowed;
    personalSectionWasSelected =
        personalAllowed && section == sections.length - 1;
    if (personalVanishing) {
      sectionIndex = section;
      if (focusWasInSection) {
        // The focused action is about to leave the tree with the
        // personal section; hand D-pad focus to the first live
        // row control instead of stranding it on a dead subtree.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final current = FocusManager.instance.primaryFocus;
          if (current != null &&
              current.context != null &&
              current.canRequestFocus) {
            return;
          }
          rowsScope.traversalDescendants
              .where((n) => n.canRequestFocus)
              .firstOrNull
              ?.requestFocus();
        });
      }
    }

    return Focus(
      onKeyEvent: onRootBackKey,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: Stack(
          fit: StackFit.expand,
          children: [
            TvDetailBackdrop(
              key: backdropKey,
              item: item,
              banner: detail.banner ?? item.banner,
              cover: ImageUrl(coverUrl),
              headers: coverHeaders,
              scroll: page,
            ),
            SingleChildScrollView(
              controller: page,
              clipBehavior: Clip.none,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  hero,
                  // Cast and relations came back empty (the lookup services
                  // refuse or time out now and then): ask once more, like the
                  // phone's Overview does.
                  // Keyed on fetched state, not the drawn rows: plain
                  // source cast names fill the row without a fetch and
                  // must not block the retry that loads relations after
                  // the adult gate opens.
                  if (extrasAllowed &&
                      !state.extrasLoading &&
                      !state.episodesLoading &&
                      state.cast.isEmpty &&
                      state.relations.isEmpty &&
                      state.seasons.isEmpty)
                    RetryOnce(
                      onRetry: context.read<DetailCubit>().retryExtras,
                    ),
                  FocusScope(
                    node: rowsScope,
                    onKeyEvent: onRowsKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Each part below the first screen is built a moment
                        // after the one before, once the buttons have risen in,
                        // so the page never builds everything in one frame.
                        TvLater(
                          delay: const Duration(milliseconds: 420),
                          child: TvDetailSections(
                            labels: [for (final s in sections) s.$1],
                            selected: section,
                            onSelect: (i) {
                              setState(() => sectionIndex = i);
                              publishHandoff();
                            },
                          ),
                        ),
                        // Switching sections cross-fades the rows with a
                        // short rise while the page height eases to fit.
                        TvLater(
                          delay: const Duration(milliseconds: 520),
                          child: Focus(
                            focusNode: sectionBody,
                            child: AnimatedSize(
                              duration: personalVanishing
                                  ? Duration.zero
                                  : const Duration(milliseconds: 320),
                              curve: Curves.easeOutCubic,
                              alignment: Alignment.topCenter,
                              child: AnimatedSwitcher(
                                // Gate-closed personal section: no
                                // fade-out of private notes, swap now.
                                duration: personalVanishing
                                    ? Duration.zero
                                    : const Duration(milliseconds: 300),
                                switchInCurve: Curves.easeOutCubic,
                                switchOutCurve: Curves.easeInCubic,
                                layoutBuilder: (current, previous) => Stack(
                                  alignment: Alignment.topLeft,
                                  children: [
                                    // The fading-out rows must not take focus.
                                    // Same wrapper and key on both sides, so a
                                    // row is kept, not rebuilt, as it leaves.
                                    for (final p in previous)
                                      ExcludeFocus(
                                        key: ValueKey(p.key),
                                        child: p,
                                      ),
                                    if (current != null)
                                      ExcludeFocus(
                                        key: ValueKey(current.key),
                                        excluding: false,
                                        child: current,
                                      ),
                                  ],
                                ),
                                transitionBuilder: (child, anim) =>
                                    FadeTransition(
                                      opacity: anim,
                                      child: SlideTransition(
                                        position: Tween(
                                          begin: const Offset(0, 0.06),
                                          end: Offset.zero,
                                        ).animate(anim),
                                        child: child,
                                      ),
                                    ),
                                child: KeyedSubtree(
                                  key: ValueKey('tv-detail-body-$section'),
                                  child: sections[section].$2(),
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Source transparency sits above Details inside
                        // the rows scope: Details consumes Down to glide
                        // its own scroll, so anything below it would be
                        // unreachable by D-pad.
                        if (detail.type != ProviderType.manga &&
                            detail.type != ProviderType.novel)
                          TvLater(
                            delay: const Duration(milliseconds: 600),
                            child: DetailSourceTransparency(
                              item: item,
                              detail: detail,
                              episode: eps.isEmpty ? null : eps[resumeIdx],
                              category: category,
                              isTv: true,
                            ),
                          ),
                        // Below the section pills, not one of them: the full
                        // synopsis and every fact about the title.
                        TvLater(
                          delay: const Duration(milliseconds: 640),
                          child: TvDetailInfo(
                            focusNode: detailsFocus,
                            onUpOut: upFromDetails,
                            scroll: page,
                            synopsis: synopsis,
                            facts: [
                              if (sourceName.isNotEmpty)
                                (context.l10n.playerInfoSource, sourceName),
                              if (statusStr.isNotEmpty)
                                (context.l10n.status, statusStr),
                              if ((detail.year ?? '').isNotEmpty)
                                (context.l10n.year, detail.year!),
                              if (!detail.isFilm && eps.isNotEmpty)
                                (context.l10n.episodes, '${eps.length}'),
                              if (detail.studios.isNotEmpty)
                                (
                                  context.l10n.studio,
                                  detail.studios.join(', '),
                                ),
                              if (detail.genres.isNotEmpty)
                                (context.l10n.genres, detail.genres.join(', ')),
                              if (score != null && score > 0)
                                ('Score', (score / 10).toStringAsFixed(1)),
                              if ((detail.englishTitle ?? '').isNotEmpty &&
                                  detail.englishTitle != detail.title)
                                ('English', detail.englishTitle!),
                              if ((detail.nativeTitle ?? '').isNotEmpty)
                                ('Native', detail.nativeTitle!),
                              // Metadata provenance/conflicts ride the
                              // same D-pad focusable facts section; no
                              // new focus stop, no layout change.
                              ...detailMetadataFacts(context, item, detail),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: size.height * 0.3),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
