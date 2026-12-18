// Detail metadata provenance: which source each field came from,
// where sources materially disagree, and what is honestly unknown.
//
// The merge itself lives in core/metadata/detail_metadata_merge.dart;
// this file is the Detail seam: reading the live viewer gate (the
// same fail-closed pattern as detail_source_transparency.dart),
// projecting the merge for that viewer, and rendering the result
// without disturbing the phone or TV layout (plain rows inside the
// existing Details card on phone, extra facts inside the existing
// D-pad focusable info section on TV).
import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/metadata/detail_metadata_merge.dart';
import '../../core/metadata/synopsis.dart';
import '../../core/models/media_detail.dart';
import '../../core/models/media_item.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/adult_genre.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/profile_scope.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';

/// The live viewer gate for metadata projection. Unknown context
/// (stores not registered / identity not loaded) is restricted,
/// never a guess — mirroring the source-transparency gate.
DetailMetaGate readDetailMetaGate() {
  final profiles = sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
  final prefs = sl.isRegistered<PlaybackPrefs>() ? sl<PlaybackPrefs>() : null;
  if (profiles == null || prefs == null) return DetailMetaGate.restricted;
  return DetailMetaGate(
    identityLoaded: profiles.isLoadedForCurrentUser,
    isKids: profiles.activeProfile.isKids,
    isGuest: profiles.dataProfileId == kGuestProfileId,
    isIncognito: IncognitoMode.on,
    adultToggle18: prefs.nsfwSources,
  );
}

/// Adult marking from every metadata surface the title carries —
/// the same evidence set the source-transparency gate reads, so the
/// two sections can never disagree about whether a title is adult.
bool detailTitleAdult(MediaItem item, MediaDetail detail) {
  bool adultName(String? name) =>
      name != null && name.isNotEmpty && isAdultGenreName(name);
  return detail.isAdult ||
      item.isAdult ||
      detail.genres.any(isAdultGenreName) ||
      item.genres.any(isAdultGenreName) ||
      detail.tags.any((t) => isAdultGenreName(t.name)) ||
      adultName(item.title) ||
      adultName(item.englishTitle) ||
      adultName(detail.title) ||
      adultName(detail.englishTitle) ||
      adultName(detail.nativeTitle) ||
      detail.synonyms.any(adultName);
}

/// [detail]'s merge projected for the current viewer, or null when
/// no merge is attached (a path that predates the merge).
DetailMetadataMerge? gatedDetailMerge(
  MediaItem item,
  MediaDetail detail, {
  DetailMetaGate? gateOverride,
}) {
  final merge = detail.metadataMerge;
  if (merge == null) return null;
  return merge.project(
    gateOverride ?? readDetailMetaGate(),
    titleAdult: detailTitleAdult(item, detail),
  );
}

/// The synopsis Detail may show this viewer. When a merge is
/// attached its gated projection is the only source — falling back
/// to `detail.description` would re-show exactly the weak-source or
/// adult text the gate just removed. Without a merge the record's
/// own description stands, as before.
String gatedDetailSynopsis(
  MediaItem item,
  MediaDetail detail, {
  DetailMetaGate? gateOverride,
}) {
  final merge = gatedDetailMerge(item, detail, gateOverride: gateOverride);
  if (merge == null) return cleanSynopsis(detail.description) ?? '';
  return cleanSynopsis(merge.synopsis) ?? '';
}

String _fieldLabel(BuildContext context, DetailMetaField field,
    {required bool reading}) {
  final l10n = context.l10n;
  return switch (field) {
    DetailMetaField.synopsis => l10n.synopsis,
    DetailMetaField.score => l10n.score,
    DetailMetaField.year => l10n.year,
    DetailMetaField.genres => l10n.genres,
    DetailMetaField.status => l10n.status,
    DetailMetaField.episodeCount => reading ? l10n.chapters : l10n.episodes,
    DetailMetaField.cast => l10n.cast,
    DetailMetaField.cover => l10n.metadataCover,
  };
}

/// Provenance/conflict/unknown rows as (label, value) facts, shared
/// by the phone section and the TV info facts so both tell the same
/// story. Empty when there is no merge or nothing to credit.
List<(String, String)> detailMetadataFacts(
  BuildContext context,
  MediaItem item,
  MediaDetail detail, {
  bool reading = false,
  DetailMetaGate? gateOverride,
}) {
  final merge = gatedDetailMerge(item, detail, gateOverride: gateOverride);
  if (merge == null || !merge.hasProvenance) return const [];
  final l10n = context.l10n;
  return [
    for (final field in DetailMetaField.values)
      if (merge.provenance[field] != null)
        (
          _fieldLabel(context, field, reading: reading),
          merge.provenance[field]!.join(' · '),
        ),
    for (final conflict in merge.conflicts)
      (
        l10n.metadataConflict(
          _fieldLabel(context, conflict.field, reading: reading),
        ),
        conflict.entries.map((e) => '${e.value} (${e.label})').join(' / '),
      ),
    if (merge.unknownFields.isNotEmpty)
      (
        l10n.metadataSources,
        l10n.metadataUnknown(
          merge.unknownFields
              .map((f) => _fieldLabel(context, f, reading: reading))
              .join(', '),
        ),
      ),
  ];
}

/// The phone provenance section: a heading plus the shared facts as
/// quiet rows. Renders nothing when there is nothing to credit.
class DetailMetadataProvenance extends StatelessWidget {
  const DetailMetadataProvenance({
    super.key,
    required this.item,
    required this.detail,
    this.reading = false,
    this.gateOverride,
  });

  final MediaItem item;
  final MediaDetail detail;
  final bool reading;

  /// Test seam; production reads the live stores.
  final DetailMetaGate? gateOverride;

  @override
  Widget build(BuildContext context) {
    final facts = detailMetadataFacts(
      context,
      item,
      detail,
      reading: reading,
      gateOverride: gateOverride,
    );
    if (facts.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text(
          context.l10n.metadataSources,
          style: AppText.caption.copyWith(color: AppColors.textTertiary),
        ),
        const SizedBox(height: 8),
        for (final (label, value) in facts)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 2,
                  child: Text(
                    label,
                    style: AppText.body.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    style: AppText.body,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
