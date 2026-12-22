import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/source_health_dashboard.dart';
import '../../core/playback/source_health_store.dart';
import '../../core/playback/source_transparency.dart'
    show SourceTransparencyBlock, SourceTransparencyContext;
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/profile_scope.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/provider/provider_registry.dart';
import '../../core/repository/source_repository.dart';
import '../../core/state/active_source_cubit.dart';
import '../../core/ui/source_switcher.dart' show categorizedSources;
import 'package:hutatsu/core/types/id_url_types.dart';

/// Shared wiring for the source surfaces that read recorded
/// health only: the UX5 health dashboard and the UX24 setup
/// wizard. One gate reading, one provenance reading, one
/// dashboard build — so the two screens cannot drift into
/// disagreeing about what may be named or switched to.

/// The fail-closed privacy context: Kids / guest / incognito /
/// an identity that has not loaded yet refuse the whole
/// surface. Missing registrations read as an unloaded
/// identity, never as permission. Read it fresh at build time
/// and again at tap time — a profile or incognito flip since a
/// row was built must not let an action through.
SourceTransparencyContext readSourceGateContext() {
  final profiles = sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
  final prefs = sl.isRegistered<PlaybackPrefs>()
      ? sl<PlaybackPrefs>()
      : null;
  if (profiles == null || prefs == null) {
    return SourceTransparencyContext(
      identityLoaded: false,
      isKids: false,
      isGuest: false,
      isIncognito: IncognitoMode.on,
      adultToggle18: false,
      titleAdult: false,
      profileId: null,
      identityKey: '',
    );
  }
  return SourceTransparencyContext(
    identityLoaded: profiles.isLoadedForCurrentUser,
    isKids: profiles.activeProfile.isKids,
    isGuest: profiles.dataProfileId == kGuestProfileId,
    isIncognito: IncognitoMode.on,
    adultToggle18: prefs.nsfwSources,
    titleAdult: false,
    profileId: profiles.dataProfileId,
    identityKey: profiles.torrentIdentity,
  );
}

/// Proven provenance only: a known origin repo means
/// community; a bare bundled provider id means official;
/// anything else is honestly unverified, never upgraded by
/// guessing. Walks every installed manager — resolve it once
/// per screen, not per rebuild.
Map<EntityId, SourceTrustLabel> sourceTrustById() {
  final trust = <EntityId, SourceTrustLabel>{};
  try {
    final b = categorizedSources();
    for (final r in [
      ...b.anime,
      ...b.movies,
      ...b.nsfw,
      ...b.manga,
      ...b.novel,
    ]) {
      if (r.repo != null && r.repo!.isNotEmpty) {
        trust[r.id] = SourceTrustLabel.community;
      } else if (!r.id.contains(':')) {
        trust.putIfAbsent(r.id, () => SourceTrustLabel.official);
      }
    }
  } catch (_) {
    // Provenance is best-effort; unknown stays unverified.
  }
  return trust;
}

/// NSFW-flagged source ids that must not be named while the
/// 18+ toggle is off. Null when the registry cannot be read —
/// callers fail closed and name nothing.
Set<EntityId>? nsfwHiddenSourceIds(SourceTransparencyContext ctx) {
  if (ctx.adultToggle18) return const {};
  try {
    return {
      for (final id in sl<ProviderRegistry>().nsfwSourceIds())
        EntityId(id),
    };
  } catch (_) {
    return null;
  }
}

/// The UX5 dashboard over the registered repository and health
/// records. Reads stored records only: probes nothing,
/// downloads nothing, installs nothing. An unreadable registry
/// (while NSFW sources must be filtered) fails closed.
SourceHealthDashboard buildRegisteredSourceDashboard(
  SourceTransparencyContext ctx, {
  required Map<EntityId, SourceTrustLabel> trust,
}) {
  final hidden = nsfwHiddenSourceIds(ctx);
  if (hidden == null) {
    return const SourceHealthDashboard(
      entries: [],
      block: SourceTransparencyBlock.unknownContext,
    );
  }
  final sources = [
    for (final s in sl<SourceRepository>().loadedSources)
      if (!hidden.contains(s.id)) s,
  ];
  return buildSourceHealthDashboard(
    sources: sources,
    recordOf: sl<SourceHealthStore>().recordOf,
    trustById: trust,
    activeId: sl.isRegistered<ActiveSourceCubit>()
        ? EntityId(sl<ActiveSourceCubit>().state)
        : null,
    block: ctx.block,
    // AY22 gelombang-22: production dashboard is freshness-aware.
    now: DateTime.now(),
  );
}
