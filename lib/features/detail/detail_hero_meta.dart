import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/privacy/adult_genre.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import 'detail_tab_widgets.dart';

/// Whether the Kids gate applies right now.
///
/// Production registers [ViewerProfileStore] in the injector before any
/// route can open, and the profile launch gate defers content until the
/// identity loads. A registered store whose identity has NOT loaded for
/// the current user is treated as Kids (fail-closed): the default
/// profile it reports in that window is not proof of who is looking.
/// A missing store only happens in narrow widget harnesses that never
/// boot the injector, so it cannot occur for a real viewer.
bool detailIsKidsProfile() {
  if (!sl.isRegistered<ViewerProfileStore>()) return false;
  final store = sl<ViewerProfileStore>();
  return !store.isLoadedForCurrentUser || store.activeProfile.isKids;
}

/// Rebuilds [builder] when the active profile changes, so switching into a
/// Kids profile while Detail is open re-evaluates the adult gate at once
/// instead of leaving the previous profile's hero and actions on screen.
Widget detailProfileAware(WidgetBuilder builder) {
  if (!sl.isRegistered<ViewerProfileStore>()) {
    return Builder(builder: builder);
  }
  final store = sl<ViewerProfileStore>();
  // Active profile, identity load and profile-context changes all
  // re-evaluate the gate: an auth-owner switch makes the identity
  // unloaded (Kids, fail-closed) before any new active profile lands.
  return AnimatedBuilder(
    animation: Listenable.merge([
      store.active,
      store.identityRevision,
      store.contextRevision,
    ]),
    builder: (context, _) => builder(context),
  );
}

/// Whether an age certification names adult/older-teen content, across
/// the spellings sources really emit: US (R, NC-17, TV-MA, AO, X),
/// numeric (15, 16, 17, 18, 21, with or without a plus), and prefixed
/// forms (FSK 18, R18+, MA15+). PG-13 / TV-14 and below stay allowed.
bool detailAgeRatingIsAdult(String? ageRating) {
  final raw = ageRating?.trim().toUpperCase() ?? '';
  if (raw.isEmpty) return false;
  final compact = raw.replaceAll(RegExp(r'[^A-Z0-9]'), '');
  // Letter-only adult certifications: R/NC-17/TV-MA/AO/X (US),
  // A (India, adults only), III (Hong Kong), C/D (Mexico).
  if (const {'R', 'NC17', 'TVMA', 'AO', 'X', 'A', 'III', 'C', 'D'}
      .contains(compact)) {
    return true;
  }
  if (compact.length > 8) return false;
  // Any two-digit age from 15 to 21, bare or prefixed/suffixed:
  // 15, 16, 17, 18, 19 (Korea), 20 (Thailand), 21, FSK18, R18, MA15.
  for (final match in RegExp(r'\d+').allMatches(compact)) {
    final value = int.tryParse(match.group(0)!);
    if (value != null && value >= 15 && value <= 21) return true;
  }
  return false;
}

/// Whether an age certification is positively known to be safe for a
/// Kids profile. An unrecognised rating (NR, Unrated, a local scheme
/// we do not know) is NOT safe evidence: unknown stays unknown.
bool detailAgeRatingIsKnownSafe(String? ageRating) {
  final raw = ageRating?.trim().toUpperCase() ?? '';
  if (raw.isEmpty || detailAgeRatingIsAdult(raw)) return false;
  final compact = raw.replaceAll(RegExp(r'[^A-Z0-9]'), '');
  if (const {
    'G', 'PG', 'PG13', 'TVY', 'TVY7', 'TVG', 'TVPG', 'TV14',
    'U', 'UA', 'ALL', '0', '6', '7', '12', '12A',
  }.contains(compact)) {
    return true;
  }
  // Bare/prefixed numeric ages below 15 (FSK 12, 7, 6...).
  if (compact.length > 8) return false;
  final numbers = RegExp(r'\d+').allMatches(compact).toList();
  return numbers.isNotEmpty &&
      numbers.every((m) {
        final value = int.tryParse(m.group(0)!);
        return value != null && value < 15;
      });
}

bool _isEcchiGenre(String genre) =>
    genre.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '').contains('ecchi');

/// Kids classification of a Detail title.
///
/// [blocked] is any adult evidence: an explicit flag on the item or the
/// detail, an adult (or Ecchi) genre from either, or an adult age
/// rating. [allowed] needs positive safe evidence: at least one genre
/// and every genre non-adult, or a present non-adult age rating.
/// Anything else is [unknown] — no classification at all — which the
/// caller treats as blocked once the detail has loaded, and as a
/// neutral loading screen (no art, no title) while it is still coming.
/// Unknown is never silently allowed in a Kids profile.
enum DetailKidsClassification { allowed, blocked, unknown }

DetailKidsClassification detailKidsClassification({
  required bool isKids,
  required bool itemIsAdult,
  required bool detailIsAdult,
  Iterable<String> genres = const [],
  String? ageRating,
}) {
  if (!isKids) return DetailKidsClassification.allowed;
  if (itemIsAdult || detailIsAdult) return DetailKidsClassification.blocked;
  const junkGenres = {'unknown', 'n/a', 'na', 'none', '-'};
  final clean = [
    for (final g in genres)
      if (g.trim().isNotEmpty && !junkGenres.contains(g.trim().toLowerCase()))
        g.trim(),
  ];
  if (clean.any((g) => isAdultGenreName(g) || _isEcchiGenre(g))) {
    return DetailKidsClassification.blocked;
  }
  if (detailAgeRatingIsAdult(ageRating)) {
    return DetailKidsClassification.blocked;
  }
  if (clean.isNotEmpty) return DetailKidsClassification.allowed;
  if (detailAgeRatingIsKnownSafe(ageRating)) {
    return DetailKidsClassification.allowed;
  }
  return DetailKidsClassification.unknown;
}

/// Convenience for loaded details: unknown blocks, exactly like adult.
bool detailBlockedForKids({
  required bool isKids,
  required bool itemIsAdult,
  required bool detailIsAdult,
  Iterable<String> genres = const [],
  String? ageRating,
}) =>
    detailKidsClassification(
      isKids: isKids,
      itemIsAdult: itemIsAdult,
      detailIsAdult: detailIsAdult,
      genres: genres,
      ageRating: ageRating,
    ) !=
    DetailKidsClassification.allowed;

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
  // Sources emit 0 / 0000 / N/A for "no year"; only a plausible
  // four-digit year is shown, extracted from spellings like
  // "Spring 2026" or "2026-2027" as the first year.
  final match = RegExp(r'(?<![0-9])(18|19|20|21)\d\d(?![0-9])')
      .firstMatch(value);
  return match?.group(0);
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
