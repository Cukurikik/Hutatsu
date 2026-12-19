/// Google TV / Android TV home-screen channel plan
/// (Audit Skills A4).
///
/// This is the app's own preview channel on the launcher home
/// screen — distinct from the Watch Next row (C8), with its own
/// per-profile opt-in: agreeing to a Continue Watching row is not
/// agreeing to a named channel, and vice versa. This is a
/// launcher surface only; it involves no account sign-in of any
/// kind.
///
/// The home screen is shared by everyone holding the remote, so
/// the gate is the same fail-closed shape as Watch Next:
/// identity not loaded, a Kids profile, incognito, a missing
/// opt-in, an unreported TV form factor, or unreported channel
/// support all publish nothing. A blocked plan is an explicit
/// *clear* instruction, never "keep whatever is already there" —
/// switching to a Kids profile must empty the channel, not leave
/// the previous profile's titles on the home screen. Adult and
/// adult-unknown titles never publish (enforced by the shared
/// entry sanitiser), whatever the in-app 18+ toggle says.
///
/// HONEST STATE: no native handler publishes a channel yet. This
/// plan plus the contract in `tv_native_contract.dart` define
/// what may be published once one exists and a physical TV
/// proves it; until then nothing reaches a launcher.
library;

import 'tv_capabilities.dart';
import 'watch_next_payload.dart';

/// Stable channel id. One channel per app; the id never carries
/// profile or account identity.
const String kLauncherChannelId = 'hutatsu-continue';

const int kLauncherChannelMaxTitleChars = 60;

class LauncherChannelGate {
  const LauncherChannelGate({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    required this.capabilities,
    required this.choices,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool incognito;
  final TvCapabilities capabilities;
  final TvPlaybackChoices choices;

  /// Null when publishing is allowed, else the blocking reason.
  /// Order mirrors the Watch Next gate: identity, Kids,
  /// incognito, the profile's own opt-in, then launcher support.
  String? get blockReason {
    if (!identityLoaded) return 'identity-not-loaded';
    if (isKids) return 'kids-profile';
    if (incognito) return 'incognito';
    if (!choices.launcherChannelOptIn) return 'not-opted-in';
    if (!capabilities.isKnownTv) return 'not-known-tv';
    if (capabilities.launcherChannelSupported != true) {
      return 'launcher-channel-unreported';
    }
    return null;
  }

  bool get allowed => blockReason == null;
}

enum LauncherChannelAction {
  /// Publish [LauncherChannelPlan.programs] as the channel row.
  publish,

  /// Remove every program from the channel (gate closed, or
  /// nothing left to show). Never a silent keep.
  clear,
}

class LauncherChannelPlan {
  const LauncherChannelPlan({
    required this.action,
    required this.title,
    required this.programs,
    required this.blockReason,
  });

  final LauncherChannelAction action;

  /// Sanitised channel display title (empty when clearing).
  final String title;

  /// Sanitised programs; empty unless [action] is publish.
  final List<WatchNextEntry> programs;

  /// Why publishing was blocked, null when it was allowed.
  final String? blockReason;

  Map<String, Object?> toNativeMap() => {
    'channelId': kLauncherChannelId,
    'action': action.name,
    'title': title,
    'programs': [for (final program in programs) program.toNativeMap()],
  };
}

String _sanitiseChannelTitle(String raw) {
  final collapsed = raw
      .replaceAll(
        RegExp('[\x00-\x1F\x7F-\x9F\u200E\u200F\u202A-\u202E\u2066-\u2069\uFEFF]'),
        ' ',
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final runes = collapsed.runes.toList();
  if (runes.length <= kLauncherChannelMaxTitleChars) return collapsed;
  return String.fromCharCodes(
    runes.take(kLauncherChannelMaxTitleChars),
  ).trimRight();
}

/// Builds the channel plan. [title] is the localised channel name
/// supplied by the caller; it is sanitised here because it lands
/// on a shared surface. An empty sanitised title clears instead
/// of publishing a nameless channel.
LauncherChannelPlan buildLauncherChannelPlan({
  required LauncherChannelGate gate,
  required String title,
  required List<WatchNextCandidate> candidates,
}) {
  final reason = gate.blockReason;
  if (reason != null) {
    return LauncherChannelPlan(
      action: LauncherChannelAction.clear,
      title: '',
      programs: const [],
      blockReason: reason,
    );
  }
  final cleanTitle = _sanitiseChannelTitle(title);
  final programs = buildSanitisedWatchEntries(candidates);
  if (cleanTitle.isEmpty || programs.isEmpty) {
    return LauncherChannelPlan(
      action: LauncherChannelAction.clear,
      title: '',
      programs: const [],
      blockReason: cleanTitle.isEmpty ? 'empty-title' : 'no-programs',
    );
  }
  return LauncherChannelPlan(
    action: LauncherChannelAction.publish,
    title: cleanTitle,
    programs: programs,
    blockReason: null,
  );
}
