import '../subscriptions/subscription_store.dart';
import '../types/id_url_types.dart';

/// Pub.dev round (background_fetch): the package was evaluated and
/// REJECTED as a duplicate scheduler — iOS already runs a gated
/// BGAppRefreshTask + BGProcessingTask (ronde 74,
/// ios_background_tasks.dart) and Android already runs a native
/// WorkManager periodic worker for CloudStream subscriptions plus
/// the foreground-service download host. Installing
/// background_fetch 2.0.2 would add a second periodic scheduler on
/// both platforms (a second BGAppRefresh identifier competing for
/// the same ~30s iOS windows, a JobScheduler job beside
/// WorkManager on Android, and a headless Dart engine that would
/// have to rebuild identity/Kids/incognito gates outside the boot
/// flow) for no capability the app lacks.
///
/// The audit did find a real gap in the EXISTING Android refresh
/// path, which this file closes: the CloudStream subscription
/// mirror that arms the native WorkManager worker
/// (`CsNotify.sync`) carried no privacy gate at all. Every `cs:`
/// subscription — title included — was mirrored to native prefs
/// and fetched/notified in the background regardless of the
/// active profile: Kids, incognito, an unloaded/switched
/// identity, or an NSFW-flagged source with the adult toggle off
/// all kept the worker armed, and switching profile never
/// disarmed it. iOS has been fail-closed since ronde 74; Android
/// now decides through the same shape of pure policy.
///
/// Honest OS limits (unchanged by this gate): Android WorkManager
/// periodic work is opportunistic — Doze, app-standby buckets,
/// OEM battery managers and a force-stop can delay or drop runs,
/// the 6-hour period is a floor not a promise, and a run that
/// cannot reach the network simply finds nothing. This gate only
/// decides WHOSE subscriptions may be mirrored and fetched; it
/// never promises the fetch happens. Server-green is not
/// device-green: scheduling behaviour still needs a device.

/// Snapshot of every profile/privacy fact the Android background
/// refresh mirror is allowed to depend on, read live by the
/// injector each time a sync is requested. Unknown is represented
/// by the caller failing closed (identity not loaded, empty
/// allowlist), never by a guessed "fine".
class BackgroundRefreshGate {
  const BackgroundRefreshGate({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    required this.adultSourcesEnabled,
    required this.knownSafeSourceIds,
    required this.nsfwSourceIds,
  });

  /// Profile identity resolved for the current account. During a
  /// logout/account transition the active profile may still be
  /// the previous identity's — never mirror its subscriptions
  /// into a background worker then.
  final bool identityLoaded;

  /// Active profile is a Kids profile: no background refresh
  /// mirror at all, whatever was subscribed under another
  /// profile.
  final bool isKids;

  /// Incognito on: background fetching would leak exactly the
  /// activity incognito exists to hide.
  final bool incognito;

  /// The user's adult/NSFW sources toggle. Adult-flagged sources
  /// are mirrored only while it is on (and never under
  /// Kids/incognito/unloaded identity, which hold first).
  final bool adultSourcesEnabled;

  /// Source ids proven installed and not NSFW-flagged (the
  /// CloudStream manager's installed providers minus its NSFW
  /// set). FAIL-CLOSED allowlist, same pattern as ronde 74: a
  /// subscription whose source is unknown here — plugin removed,
  /// providers not loaded yet, id spelling nobody recognises —
  /// is not mirrored. The native worker could not load such a
  /// source anyway; mirroring it would only park its title in
  /// native prefs.
  final Set<SourceId> knownSafeSourceIds;

  /// Source ids flagged NSFW by any evidence the injector can
  /// see. A flag here vetoes a safe claim elsewhere (conflicting
  /// evidence fails closed) unless [adultSourcesEnabled].
  final Set<SourceId> nsfwSourceIds;
}

/// Why the background refresh mirror is held. [none] means
/// subscriptions may be mirrored (subject to the per-source
/// allowlist).
enum BackgroundRefreshHold {
  none,
  identityNotLoaded,
  kids,
  incognito,
}

/// The pure hold decision. Order matters only for which reason
/// is reported; every hold mirrors nothing, which disarms the
/// native periodic worker and clears the mirrored titles.
BackgroundRefreshHold backgroundRefreshHold(BackgroundRefreshGate gate) {
  if (!gate.identityLoaded) {
    return BackgroundRefreshHold.identityNotLoaded;
  }
  if (gate.isKids) return BackgroundRefreshHold.kids;
  if (gate.incognito) return BackgroundRefreshHold.incognito;
  return BackgroundRefreshHold.none;
}

/// Whether one subscription may be mirrored to the native
/// background worker under [gate]. Only `cs:` sources run in
/// that worker; anything else is refused here so a caller bug
/// can never mirror a source the worker would misread.
bool backgroundRefreshSubscriptionAllowed(
  Subscription sub,
  BackgroundRefreshGate gate,
) {
  if (backgroundRefreshHold(gate) != BackgroundRefreshHold.none) {
    return false;
  }
  if (!sub.sourceId.startsWith('cs:')) return false;
  if (gate.nsfwSourceIds.contains(sub.sourceId)) {
    // Adult-flagged: only behind the explicit toggle. Kids and
    // incognito already held above, so the toggle alone decides.
    return gate.adultSourcesEnabled;
  }
  return gate.knownSafeSourceIds.contains(sub.sourceId);
}

/// The subscriptions that may be mirrored right now, in input
/// order. An empty result is a real instruction, not a no-op:
/// the native side replaces its mirror with this list and
/// cancels the periodic worker when it is empty.
List<Subscription> backgroundRefreshMirror(
  List<Subscription> all,
  BackgroundRefreshGate gate,
) => [
  for (final sub in all)
    if (backgroundRefreshSubscriptionAllowed(sub, gate)) sub,
];
