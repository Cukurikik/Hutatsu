import '../announce/announcement.dart';
import '../profiles/profile_scope.dart';

/// Who is looking at the notification inbox right now (UX4).
///
/// Built fresh at every read/write from the live profile store and
/// incognito switch, never cached: a profile switch or an incognito
/// toggle must change what the bell counts and what the inbox shows
/// on the very next frame.
class InboxContext {
  const InboxContext({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    required this.profileId,
  });

  /// Profile identity for the active account has loaded. Until it
  /// has, nobody is proven to own the stored titles, so the inbox
  /// shows and counts nothing (fail-closed).
  final bool identityLoaded;

  /// The active profile is a Kids profile.
  final bool isKids;

  /// Incognito is on: personal activity must neither be recorded
  /// nor resurfaced.
  final bool incognito;

  /// Data profile id of the active profile. Personal items stamped
  /// with a different profile belong to someone else on this device
  /// and stay hidden until that profile is active again.
  final String profileId;

  /// The context used when no profile store is registered (tests,
  /// early boot): identity unproven, so everything is hidden.
  static const InboxContext unloaded = InboxContext(
    identityLoaded: false,
    isKids: true,
    incognito: true,
    profileId: '',
  );
}

/// What one inbox row is about. Derived from the stored type; an
/// unknown type reads as a plain announcement, never as personal.
enum InboxKind { announcement, episode, download, extension }

InboxKind inboxKindOf(Announcement a) => switch (a.type) {
  'episode' => InboxKind.episode,
  'download' => InboxKind.download,
  'extension' => InboxKind.extension,
  _ => InboxKind.announcement,
};

/// Personal rows carry a show/chapter title the user chose to
/// follow or fetch. Those titles are exactly what Kids, incognito
/// and a different profile must never see.
bool inboxKindIsPersonal(InboxKind kind) =>
    kind == InboxKind.episode || kind == InboxKind.download;

/// Whether [a] may be shown (and counted, and marked read) under
/// [ctx]. The one rule the bell badge, the phone inbox and the TV
/// inbox all share, so the three can never disagree.
///
/// * Identity not loaded: nothing shows. A title stored by the
///   previous account/profile must not flash before the new
///   identity lands.
/// * Stamped for another profile: hidden. Legacy rows with no
///   stamp keep their old behaviour (visible to a loaded adult),
///   because there is no honest owner to attribute them to.
/// * Kids: only plain announcements. Episode/download titles and
///   the extension surface are adult territory.
/// * Incognito: personal rows hide; announcements and extension
///   updates (not viewing activity) stay visible.
bool inboxVisible(Announcement a, InboxContext ctx) {
  if (!ctx.identityLoaded) return false;
  final owner = a.profileId;
  // Rows recorded as the device guest belong to whoever was
  // using this device before sign-in; they stay visible to the
  // loaded adult profile that signs in afterwards (Kids and
  // incognito rules below still apply to them).
  if (owner != null &&
      owner.isNotEmpty &&
      owner != ctx.profileId &&
      owner != kGuestProfileId.value) {
    return false;
  }
  final kind = inboxKindOf(a);
  if (ctx.isKids) return kind == InboxKind.announcement;
  if (ctx.incognito && inboxKindIsPersonal(kind)) return false;
  return true;
}

/// The rows [ctx] may see, in store order (newest first).
List<Announcement> inboxVisibleItems(
  Iterable<Announcement> items,
  InboxContext ctx,
) => [
  for (final a in items)
    if (inboxVisible(a, ctx)) a,
];

/// Unread rows [ctx] may see — the bell badge number. Hidden rows
/// never inflate it, so the badge itself leaks nothing.
int inboxUnreadCount(Iterable<Announcement> items, InboxContext ctx) =>
    items.where((a) => !a.seenFor(ctx.profileId) && inboxVisible(a, ctx)).length;

/// Whether a personal event may be recorded into the inbox at all
/// under [ctx]. Recording is stricter than showing: an incognito
/// or Kids download must not leave a title behind for a later
/// adult session to find, and an unloaded identity owns nothing.
bool inboxMayRecordPersonal(InboxContext ctx) =>
    ctx.identityLoaded && !ctx.isKids && !ctx.incognito;

/// Whether a device-level event (extension update) may be
/// recorded. It carries no viewing title, so incognito does not
/// block it, but Kids and an unloaded identity still do: the
/// extension surface is not a Kids surface, and an unproven
/// identity must not stamp rows for whoever loads next.
bool inboxMayRecordDevice(InboxContext ctx) =>
    ctx.identityLoaded && !ctx.isKids;
