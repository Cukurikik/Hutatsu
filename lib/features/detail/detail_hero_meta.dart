import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/privacy/adult_genre.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import 'detail_tab_widgets.dart';

/// Whether the active viewer profile is a Kids profile.
///
/// Production registers [ViewerProfileStore] before any Detail route can
/// open. A missing store only happens in narrow widget harnesses; it is not
/// evidence of a Kids profile, so the gate below stays inert there while
/// remaining fail-closed for every real Kids profile.
bool detailIsKidsProfile() =>
    sl.isRegistered<ViewerProfileStore>() &&
    sl<ViewerProfileStore>().activeProfile.isKids;

/// Rebuilds [builder] when the active profile changes, so switching into a
/// Kids profile while Detail is open re-evaluates the adult gate at once
/// instead of leaving the previous profile's hero and actions on screen.
Widget detailProfileAware(WidgetBuilder builder) {
  if (!sl.isRegistered<ViewerProfileStore>()) {
    return Builder(builder: builder);
  }
  return ValueListenableBuilder<ViewerProfile?>(
    valueListenable: sl<ViewerProfileStore>().active,
    builder: (context, _, _) => builder(context),
  );
}

const Set<String> _adultAgeRatings = {
  '18+',
  '21+',
  'AO',
  'NC-17',
  'R',
  'TV-MA',
  'X',
};

/// Fail-closed Kids gate for a Detail title.
///
/// Any explicit adult flag, an adult genre name, or an adult age rating is
/// enough to hide the whole title from a Kids profile. Missing metadata is
/// not treated as adult by itself: ordinary source titles often carry no
/// rating or genre, and inventing an adult classification for them would
/// hide most of a Kids catalogue. The upstream catalogue/source gates are
/// what keep unclassified adult sources out in the first place.
bool detailBlockedForKids({
  required bool isKids,
  required bool itemIsAdult,
  required bool detailIsAdult,
  Iterable<String> genres = const [],
  String? ageRating,
}) {
  if (!isKids) return false;
  if (itemIsAdult || detailIsAdult) return true;
  if (genres.any(isAdultGenreName)) return true;
  final rating = ageRating?.trim().toUpperCase();
  return rating != null && _adultAgeRatings.contains(rating);
}

/// The hero rating on a 0-10 scale, or null when it is honestly unknown.
///
/// IMDb wins when it is a plausible score; otherwise the tracker score
/// (0-100) is shown as one decimal. Zero, negative, non-numeric and
/// out-of-range values are unknown, never a fabricated rating.
String? detailHeroRating({String? imdbRating, int? score}) {
  final imdb = double.tryParse(imdbRating?.trim() ?? '');
  if (imdb != null && imdb > 0 && imdb <= 10) {
    return imdb.toStringAsFixed(1);
  }
  if (score != null && score > 0 && score <= 100) {
    return (score / 10).toStringAsFixed(1);
  }
  return null;
}

/// The hero year, or null when the source did not provide a usable one.
String? detailHeroYear(String? year) {
  final value = year?.trim() ?? '';
  if (value.isEmpty || value.toLowerCase() == 'unknown') return null;
  return value;
}

/// Up to three distinct, non-empty genres for the hero line.
List<String> detailHeroGenres(Iterable<String> genres) {
  final seen = <String>{};
  final out = <String>[];
  for (final genre in genres) {
    final value = genre.trim();
    if (value.isEmpty || !seen.add(value.toLowerCase())) continue;
    out.add(value);
    if (out.length == 3) break;
  }
  return out;
}

/// Rating, year and genres on the Detail hero itself, so the first screen
/// answers "how good, from when, what kind" without scrolling into the
/// Overview tab. Missing facts say so in words instead of disappearing or
/// being invented. Age/quality/adult badges and caller-supplied facts
/// (season/episode counts on TV) ride on the same wrapping line, so a
/// narrow phone or a large text scale wraps instead of overflowing.
class DetailHeroMeta extends StatelessWidget {
  const DetailHeroMeta({
    super.key,
    this.imdbRating,
    this.score,
    this.year,
    this.genres = const [],
    this.ageRating,
    this.quality,
    this.isAdult = false,
    this.extraFacts = const [],
    this.centered = false,
  });

  final String? imdbRating;
  final int? score;
  final String? year;
  final List<String> genres;
  final String? ageRating;
  final String? quality;
  final bool isAdult;
  final List<String> extraFacts;

  /// Phone hero centres its title block; wide/TV layouts left-align it.
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final rating = detailHeroRating(imdbRating: imdbRating, score: score);
    final cleanYear = detailHeroYear(year);
    final cleanGenres = detailHeroGenres(genres);
    final cleanAge = ageRating?.trim();
    final cleanQuality = quality?.trim();
    final facts = [
      for (final fact in extraFacts)
        if (fact.trim().isNotEmpty) fact.trim(),
    ];

    final semanticParts = <String>[
      rating == null
          ? l10n.detailRatingUnknown
          : l10n.detailRatingValue(rating),
      cleanYear == null
          ? l10n.detailYearUnknown
          : l10n.detailYearValue(cleanYear),
      cleanGenres.isEmpty
          ? l10n.detailGenreUnknown
          : l10n.detailGenresValue(cleanGenres.join(', ')),
      if (cleanAge != null && cleanAge.isNotEmpty) cleanAge,
      if (cleanQuality != null && cleanQuality.isNotEmpty)
        cleanQuality.toUpperCase(),
      if (isAdult) '18+',
      ...facts,
    ];

    final style = AppText.heroMeta.copyWith(letterSpacing: 0.8);
    Widget dot() => Text(
      '•',
      style: style.copyWith(color: Colors.white.withValues(alpha: 0.55)),
    );

    return Semantics(
      container: true,
      label: semanticParts.join(', '),
      child: ExcludeSemantics(
        child: Wrap(
          key: const ValueKey('detail-hero-meta'),
          alignment: centered ? WrapAlignment.center : WrapAlignment.start,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.star_rounded,
                  size: 16,
                  color: AppColors.star,
                ),
                const SizedBox(width: 4),
                Text(
                  rating ?? l10n.detailRatingUnknown,
                  key: const ValueKey('detail-hero-rating'),
                  style: style,
                ),
              ],
            ),
            dot(),
            Text(
              cleanYear ?? l10n.detailYearUnknown,
              key: const ValueKey('detail-hero-year'),
              style: style,
            ),
            dot(),
            Text(
              cleanGenres.isEmpty
                  ? l10n.detailGenreUnknown
                  : cleanGenres.map((g) => g.toUpperCase()).join(' • '),
              key: const ValueKey('detail-hero-genres'),
              style: style,
            ),
            for (final fact in facts) ...[dot(), Text(fact, style: style)],
            if (cleanAge != null && cleanAge.isNotEmpty)
              MetaBadge(cleanAge),
            if (cleanQuality != null && cleanQuality.isNotEmpty)
              MetaBadge(cleanQuality.toUpperCase()),
            if (isAdult) const MetaBadge('18+'),
          ],
        ),
      ),
    );
  }
}

/// The whole Detail page for an adult title opened in a Kids profile:
/// no backdrop, title, synopsis or actions, just an honest explanation
/// and a way back. The back button autofocuses so TV D-pad users land on
/// the one control that exists.
class DetailKidsBlocked extends StatelessWidget {
  const DetailKidsBlocked({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.shield_outlined,
                    size: 48,
                    color: AppColors.textTertiary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.detailKidsBlockedTitle,
                    key: const ValueKey('detail-kids-blocked'),
                    textAlign: TextAlign.center,
                    style: AppText.title,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.detailKidsBlockedBody,
                    textAlign: TextAlign.center,
                    style: AppText.body,
                  ),
                  const SizedBox(height: 20),
                  OutlinedButton(
                    autofocus: true,
                    onPressed: () => Navigator.of(context).maybePop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.hairline),
                      minimumSize: const Size(120, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(l10n.back),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
