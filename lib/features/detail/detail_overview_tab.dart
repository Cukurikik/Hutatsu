// Overview tab for the detail screen.
// Extracted from detail_tabs.dart (god-file split round 2); behaviour unchanged.
import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/zmode/season_chain.dart';
import '../../core/metadata/title_badges.dart';
import '../../core/models/media_extras.dart';
import '../../core/models/person.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/spoiler_shield.dart';
import '../../l10n/l10n.dart';

import 'detail_status_views.dart';

import 'detail_relations_tab.dart';
import 'detail_tab_widgets.dart';
import 'detail_cast_relations.dart';
import 'detail_scroll_rhythm.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Overview tab — Cast, Seasons/Relations and Details as one scrolling page of
// rows, in place of the separate Cast / Relations / Details tabs.
// ─────────────────────────────────────────────────────────────────────────────

class OverviewTab extends StatelessWidget {
  const OverviewTab({super.key, 
    required this.cast,
    required this.relations,
    required this.seasons,
    required this.onOpenRelation,
    required this.onOpenPerson,
    required this.details,
    this.sourceTransparency,
    required this.castLabel,
    this.personalSection,
    this.releaseSchedule,
    this.gallery,
    required this.synopsis,
    this.synopsisStarted = false,
    required this.genres,
    this.onGenre,
    this.year,
    this.runtimeMins,
    this.badges,
    this.score,
    this.onRetryExtras,
    this.loading = false,
    this.extrasMissing = false,
  });

  /// Called once, a moment after loading ends with no cast or relations at all,
  /// so a request that failed gets a second chance. Null in places that do not
  /// want that.
  final VoidCallback? onRetryExtras;

  /// The fetched extras (cast/relations/seasons in state) are all empty.
  /// Keyed on state, not on the rows drawn: plain source cast names fill
  /// the cast row without any fetch, and keying retry on the row would
  /// block the one retry that loads relations/badges after the adult
  /// gate opens.
  final bool extrasMissing;

  /// The facts for the top row: release year, run time, and — when found — the
  /// age tag and IMDb score. [score] (out of 100, from the anime trackers) stands
  /// in when there is no IMDb score.
  final String? year;
  final int? runtimeMins;
  final TitleBadges? badges;
  final int? score;

  final List<String> genres;

  /// Null leaves the genre chips as plain information.
  final void Function(String)? onGenre;

  final String synopsis;

  /// True once the viewer has any watch/read mark on this title; the
  /// spoiler shield (UX10) only covers the synopsis before that.
  final bool synopsisStarted;
  final List<CastMember> cast;
  final List<MediaRelation> relations;
  final List<SeasonEntry> seasons;
  final void Function(MediaRelation) onOpenRelation;
  final void Function(PersonRef) onOpenPerson;
  final Widget details;

  /// Source/quality transparency section, when the title is
  /// watchable. Null for reading titles.
  final Widget? sourceTransparency;
  final String castLabel;

  /// Personal rating/notes/tags section. It gates itself
  /// fail-closed (incognito/Kids/adult/profile-load) and renders
  /// nothing when closed, so Overview passes it unconditionally.
  final Widget? personalSection;

  /// Next-release schedule section, or null to omit it entirely.
  final Widget? releaseSchedule;

  /// Artwork gallery section. It lives here, under the tabs, not in the
  /// NestedScrollView header: hero + Play + Auto Resolve + actions +
  /// gallery filled a whole phone screen and pushed the tab bar below
  /// the fold (owner report, Detail Spirit Circle, 28 Dec 2026), so the
  /// page read as unscrollable with its tabs unreachable.
  final Widget? gallery;

  /// Cast and relations arrive on their own request after the detail does.
  final bool loading;

  Widget _header(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
    // A real section title: bigger, bold and in normal case, not a
    // faint label — and a heading for screen-reader navigation.
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: AppText.headline.copyWith(
          color: AppColors.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );

  /// Avatar size by screen width, the way a phone and a tablet each want it.
  static double _avatarFor(double width) => width >= 600
      ? 100
      : width >= 420
      ? 88
      : 80;

  /// "AB" for "Ada Byron", "Ma" for "Madonna" — what shows when there is no photo.
  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final list = parts.toList();
    if (list.isEmpty) return '';
    if (list.length == 1) {
      final w = list.first;
      return w.length <= 2 ? w.toUpperCase() : w.substring(0, 2);
    }
    return '${list.first[0]}${list.last[0]}'.toUpperCase();
  }

  Widget _castCard(CastMember m, double avatar) {
    final card = SizedBox(
      width: avatar + 12,
      child: Column(
        children: [
          Container(
            width: avatar,
            height: avatar,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.surface2,
              border: Border.all(color: AppColors.hairline),
            ),
            child: ClipOval(
              child: (m.photo != null && m.photo!.isNotEmpty)
                  ? CachedNetworkImage(
                      imageUrl: m.photo!,
                      fit: BoxFit.cover,
                      memCacheWidth: 240,
                      placeholder: (_, _) =>
                          Container(color: AppColors.surface2),
                      errorWidget: (_, _, _) =>
                          _InitialsAvatar(_initials(m.name)),
                    )
                  : _InitialsAvatar(_initials(m.name)),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            m.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppText.caption.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (m.role != null && m.role!.isNotEmpty)
            Text(
              m.role!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppText.caption.copyWith(
                color: AppColors.textSecondary,
                fontSize: 11,
              ),
            ),
        ],
      ),
    );
    final ref = m.person;
    final label = m.role == null || m.role!.isEmpty
        ? m.name
        : '${m.name}, ${m.role}';
    return ref == null
        ? Semantics(label: label, child: ExcludeSemantics(child: card))
        : PressableCard(
            onTap: () => onOpenPerson(ref),
            semanticLabel: label,
            child: card,
          );
  }

  Widget _row(double height, int count, Widget Function(int) item) => SizedBox(
    height: height,
    // Cast / seasons / relations rails fade the edge that still has
    // cards beyond it, so a half-cut card reads as scrollable.
    child: DetailHorizontalFade(
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: count,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) => item(i),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // A season is a relation card with its own title, same as the Relations tab.
    final rel = RelationsTab(
      relations: relations,
      seasons: seasons,
      onOpen: onOpenRelation,
      forcePortraitPosters: true,
    );
    final seasonCards = [
      for (final s in seasons) RelationsTab.asRelation(context, s),
    ];
    final rest = rel.restRelations;
    // On a manga the cast holds characters AND the people who made it; keep
    // them as two labelled rows, same split the old Cast tab made.
    final (:people, :crew) = detailCastSplit(cast);
    final avatar = _avatarFor(MediaQuery.sizeOf(context).width);
    final castRowHeight = avatar + 50;
    return SingleChildScrollView(
      // Always scrollable, like detailEmptyTab: when the overview fits
      // the viewport a drag on the body must still collapse the header
      // instead of dying on a scrollable with no extent.
      physics: const AlwaysScrollableScrollPhysics(),
      // Breathing room past the last section, plus the home-indicator
      // inset so Details never ends flush against it.
      padding: EdgeInsets.only(
        bottom: 40 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _OverviewMeta(
            year: year,
            runtime: formatRuntime(runtimeMins),
            ageRating: badges?.ageRating,
            imdbRating: badges?.imdbRating,
            score: score,
            animate: loading,
          ),
          _OverviewCredits(badges: badges, animate: loading),
          if (synopsis.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: SpoilerShield(
                itemKey: synopsis,
                started: synopsisStarted,
                child: _OverviewSynopsis(text: synopsis),
              ),
            ),
          if (genres.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Wrap(
                spacing: 6,
                runSpacing: 0,
                children: [
                  for (final g in genres)
                    _GenreChip(
                      text: g,
                      onTap: onGenre == null ? null : () => onGenre!(g),
                    ),
                ],
              ),
            ),
          ?gallery,
          ?releaseSchedule,
          ?personalSection,
          if (people.isNotEmpty)
            _Reveal(
              key: const ValueKey('ov-cast'),
              animate: loading,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _header(context, castLabel),
                  _row(
                    castRowHeight,
                    people.length,
                    (i) => _castCard(people[i], avatar),
                  ),
                ],
              ),
            )
          else if (loading && relations.isEmpty && seasons.isEmpty)
            // Nothing has arrived yet: one centred loader, not ghost rows.
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: Center(child: AppSpinner()),
            ),
          if (crew.isNotEmpty)
            _Reveal(
              key: const ValueKey('ov-crew'),
              animate: loading,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _header(context, context.l10n.creators),
                  _row(
                    castRowHeight,
                    crew.length,
                    (i) => _castCard(crew[i], avatar),
                  ),
                ],
              ),
            ),
          if (seasonCards.isNotEmpty)
            _Reveal(
              key: const ValueKey('ov-seasons'),
              animate: loading,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _header(context, context.l10n.seasons),
                  _row(
                    228,
                    seasonCards.length,
                    (i) => SizedBox(
                      width: 112,
                      child: rel.card(
                        context,
                        seasonCards[i],
                        i,
                        overlayBadge: false,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (rest.isNotEmpty)
            _Reveal(
              key: const ValueKey('ov-relations'),
              animate: loading,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _header(context, context.l10n.relations),
                  _row(
                    228,
                    rest.length,
                    (i) => SizedBox(
                      width: 112,
                      child: rel.card(
                        context,
                        rest[i],
                        seasonCards.length + i,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (!loading && onRetryExtras != null && extrasMissing)
            RetryOnce(onRetry: onRetryExtras!),
          ?sourceTransparency,
          _header(context, context.l10n.details),
          details,
        ],
      ),
    );
  }
}

/// The synopsis at the top of Overview: four lines, "Read more" opens
/// it in place — but only when the text is actually longer than four
/// lines at this width and text size. A short synopsis is plain text:
/// no toggle that expands nothing, no button semantics announcing one.
class _OverviewSynopsis extends StatefulWidget {
  const _OverviewSynopsis({required this.text});
  final String text;

  @override
  State<_OverviewSynopsis> createState() => _OverviewSynopsisState();
}

class _OverviewSynopsisState extends State<_OverviewSynopsis> {
  bool _open = false;

  @override
  void didUpdateWidget(_OverviewSynopsis oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A different title's synopsis starts collapsed, however the
    // previous one was left.
    if (oldWidget.text != widget.text) _open = false;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final overflows = detailSynopsisOverflows(
        text: widget.text,
        style: AppText.body,
        maxWidth: constraints.maxWidth,
        direction: Directionality.of(context),
        scaler: MediaQuery.textScalerOf(context),
      );
      if (!overflows && !_open) {
        return Text(widget.text, style: AppText.body);
      }
      return Semantics(
        button: true,
        expanded: _open,
        child: GestureDetector(
          onTap: () => setState(() => _open = !_open),
          behavior: HitTestBehavior.opaque,
          child: AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.text,
                  style: AppText.body,
                  maxLines: _open
                      ? null
                      : DetailScrollRhythm.synopsisCollapsedLines,
                  overflow: _open
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _open
                          ? context.l10n.watchSeeLess
                          : context.l10n.readMore,
                      style: AppText.caption.copyWith(
                        color: AppColors.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 2),
                    AnimatedRotation(
                      turns: _open ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOut,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: AppColors.accent,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Fades its child in the first time it appears (350ms, long soft ease) so a
/// section that arrives after the page opened eases in instead of popping.
class _Reveal extends StatelessWidget {
  const _Reveal({super.key, required this.child, required this.animate});
  final Widget child;

  /// False when the page is coming back with everything already loaded — it
  /// should simply be there, not fade in a second time.
  final bool animate;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: animate ? 0 : 1, end: 1),
    duration: const Duration(milliseconds: 350),
    curve: const Cubic(0.5, 0, 0.14, 1),
    builder: (context, v, child) => Opacity(opacity: v, child: child),
    child: child,
  );
}

/// The letters in a coloured circle, for a cast member with no photo.
class _InitialsAvatar extends StatelessWidget {
  const _InitialsAvatar(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    color: AppColors.surface2,
    alignment: Alignment.center,
    child: Text(
      text,
      style: AppText.headline.copyWith(
        color: AppColors.textSecondary,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// The app's own loader: a circle in the accent colour.
/// The top row of Overview: year, run time, the age tag, and a score — the IMDb
/// one when it was found, otherwise the tracker score. Shows only what exists,
/// and is not drawn at all when there is nothing.
class _OverviewMeta extends StatelessWidget {
  const _OverviewMeta({
    required this.year,
    required this.runtime,
    required this.ageRating,
    required this.imdbRating,
    required this.score,
    required this.animate,
  });

  final String? year;
  final String? runtime;
  final String? ageRating;
  final String? imdbRating;

  /// Out of 100.
  final int? score;

  /// The age tag and IMDb score arrive after the page opens; they fade in then,
  /// but not on a page that comes back with them already there.
  final bool animate;

  /// The yellow people know IMDb by, kept for the score and its label only.
  static const Color _imdb = Color(0xFFF5C518);

  @override
  Widget build(BuildContext context) {
    final strong = AppText.headline.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w700,
    );
    final items = <Widget>[
      if ((year ?? '').isNotEmpty) Text(year!, style: strong),
      if (runtime != null) Text(runtime!, style: strong),
      if (ageRating != null)
        _Reveal(
          key: const ValueKey('ov-age'),
          animate: animate,
          child: MetaBadge(ageRating!),
        ),
      if (imdbRating != null)
        _Reveal(
          key: const ValueKey('ov-imdb'),
          animate: animate,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                'IMDb',
                style: AppText.caption.copyWith(
                  color: _imdb,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 5),
              Text(imdbRating!, style: strong.copyWith(color: _imdb)),
            ],
          ),
        )
      else if (score != null && score! > 0)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Rating star is the gold token, never the red accent.
            Icon(Icons.star_rounded, size: 17, color: AppColors.star),
            const SizedBox(width: 3),
            Text((score! / 10).toStringAsFixed(1), style: strong),
          ],
        ),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    // One spoken line ("2026, 24 min, TV-14, Rating 7.4") instead of a
    // bare year, a bare runtime and a star with a number.
    final spoken = [
      if ((year ?? '').isNotEmpty) year!,
      ?runtime,
      ?ageRating,
      if (imdbRating != null)
        'IMDb ${context.l10n.detailRating(imdbRating!)}'
      else if (score != null && score! > 0)
        context.l10n.detailRating((score! / 10).toStringAsFixed(1)),
    ].join(', ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Semantics(
        label: spoken,
        child: ExcludeSemantics(
          child: AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            alignment: Alignment.topLeft,
            child: Wrap(
              spacing: 14,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: items,
            ),
          ),
        ),
      ),
    );
  }
}

/// Invisible. A moment after it appears it calls [onRetry] once; if the page goes
/// away first, the call is cancelled with it.
class RetryOnce extends StatefulWidget {
  const RetryOnce({super.key, required this.onRetry});
  final VoidCallback onRetry;

  @override
  State<RetryOnce> createState() => _RetryOnceState();
}

class _RetryOnceState extends State<RetryOnce> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 1500), widget.onRetry);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// A genre on the Overview: neutral chip (surface + hairline border, white
/// text). Accent is reserved for a *selected* chip — these read as selected
/// otherwise, since every genre on the page would carry it.
class _GenreChip extends StatelessWidget {
  const _GenreChip({required this.text, required this.onTap});

  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Text(
        text,
        style: AppText.caption.copyWith(
          color: AppColors.textPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    if (onTap == null) return chip;
    // 48dp hit area around the visual chip, one button announcement.
    return Semantics(
      button: true,
      label: text,
      onTap: onTap,
      child: ExcludeSemantics(
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(widthFactor: 1, heightFactor: 1, child: chip),
          ),
        ),
      ),
    );
  }
}

/// "Director: …", "Writer: …" and, for a series, "Creators: …" — one muted line
/// each, only for what was found. Not drawn at all when there is none.
class _OverviewCredits extends StatelessWidget {
  const _OverviewCredits({required this.badges, required this.animate});

  final TitleBadges? badges;

  /// They arrive after the page opens; they fade in then, not on a page that
  /// comes back with them already there.
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final b = badges;
    if (b == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final lines = <(String, List<String>)>[
      (l10n.director, b.directors),
      (l10n.writer, b.writers),
      (l10n.creators, b.creators),
    ].where((e) => e.$2.isNotEmpty).toList();
    if (lines.isEmpty) return const SizedBox.shrink();
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      alignment: Alignment.topLeft,
      child: _Reveal(
        key: const ValueKey('ov-credits'),
        animate: animate,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (label, names) in lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '$label:  ',
                          style: AppText.body.copyWith(
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextSpan(
                          text: names.join(', '),
                          style: AppText.body.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
