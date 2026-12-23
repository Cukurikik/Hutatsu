import '../types/id_url_types.dart';

/// Privacy gate shared by every home-screen widget surface
/// (Continue-watching and next-episode countdown).
///
/// Lives in core/privacy, not core/widget: core/schedule builds
/// the countdown snapshot under this same gate, and schedule
/// importing widget while widget imports schedule was a module
/// cycle. Both now depend on privacy only.
///
/// A widget is readable by anyone holding the phone, so a real
/// title/cover appears only when ALL hold: user opt-in (default
/// off), non-Kids profile, a source PROVEN non-NSFW (allowlist;
/// a source merely absent from an NSFW denylist or an unknown
/// id never qualifies), and no adult marker on the title.
/// Anything else is generic; incognito or an identity that has
/// not finished loading clears the widget totally.
class ContinueWidgetGate {
  const ContinueWidgetGate({
    this.incognito = false,
    this.identityLoaded = false,
    this.isKids = false,
    this.showTitlesOptIn = false,
    this.provenSafeSourceIds = const {},
    this.nsfwSourceIds = const {},
  });

  /// Incognito on: clear totally, never rebuild while it lasts.
  final bool incognito;

  /// Profile store loaded for the CURRENT account. Before that the
  /// history bucket on disk may still be the previous identity's.
  final bool identityLoaded;

  /// Kids profile: generic snapshot only, opt-in or not.
  final bool isKids;

  /// User opt-in for real titles/covers (default off).
  final bool showTitlesOptIn;

  /// Source ids proven non-NSFW across every ecosystem that
  /// carries a per-source flag (fix H2). Titled requires
  /// membership here; empty (the default) means nothing is
  /// titled, fail-closed.
  final Set<SourceId> provenSafeSourceIds;

  /// Source ids flagged NSFW in ANY ecosystem. A conflicting
  /// flag wins over a safe claim elsewhere (fail-closed), so an
  /// id present in both sets is never titled.
  final Set<SourceId> nsfwSourceIds;

  /// Whether [sourceId] may carry a real title/cover.
  bool sourceProvenSafe(SourceId sourceId) =>
      provenSafeSourceIds.contains(sourceId) &&
      !nsfwSourceIds.contains(sourceId);

  bool get mustClear => incognito || !identityLoaded;
}

/// Longest title a widget may print; native re-caps at the bridge.
const int continueWidgetTitleCap = 120;
