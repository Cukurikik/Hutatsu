import 'package:flutter/widgets.dart' show WidgetsBinding;

import '../../l10n/app_localizations.dart';
import '../../l10n/app_localizations_en.dart';
import '../locale/locale_controller.dart';
import '../playback/watch_history.dart';
import '../privacy/adult_genre.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Continue-watching home/lock-screen widget snapshot (ronde 75):
/// iOS WidgetKit (in the existing RemoteActivity appex) and the
/// Android widget share this one gate, so the two surfaces can
/// never drift apart on privacy.
///
/// A widget is readable by anyone holding the phone, so the real
/// title and cover appear only when ALL of these hold: the user
/// opted in (default off), the profile is not Kids, the source is
/// PROVEN non-NSFW (allowlist, ronde 75 fix H2 — the ronde 74
/// pattern across every ecosystem; a source merely absent from an
/// NSFW denylist, an ecosystem without a per-source flag, or an
/// unknown id never qualifies), and the title itself carries no adult
/// marker ([isAdultGenreName], the ronde 71/72/73 shared rule —
/// innocent-but-marked titles like "Sex Education" stay generic,
/// fail-closed). Anything else with an entry is a generic
/// snapshot: localized "Continue watching", progress only, no
/// title, no cover, no source/show identity. Incognito or an
/// identity that has not finished loading for the current account
/// (boot, profile switch, logout transition) clears the widget
/// totally instead of leaving the previous identity's entry up.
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

/// What the widget may render. [clear] removes every trace;
/// [empty] is the honest nothing-to-continue state.
enum ContinueWidgetKind { clear, empty, generic, titled }

class ContinueWidgetSnapshot {
  const ContinueWidgetSnapshot({
    required this.kind,
    required this.title,
    required this.sub,
    this.progress = 0,
    this.coverUrl,
    this.coverHeaders,
    this.sourceId,
    this.showId,
  });

  final ContinueWidgetKind kind;

  /// Real title only for [ContinueWidgetKind.titled]; otherwise a
  /// localized generic label. Capped and control-stripped.
  final String title;
  final String sub;

  /// 0..100.
  final int progress;

  /// Cover to fetch/downscale; titled snapshots only.
  final ImageUrl? coverUrl;
  final Map<String, String>? coverHeaders;

  /// Android tap identity; titled snapshots only. Generic/empty
  /// taps just open the app, where Dart re-gates continue.
  final SourceId? sourceId;
  final ShowId? showId;

  bool get isClear => kind == ContinueWidgetKind.clear;

  /// Stable signature for throttle/dedupe: identical snapshots do
  /// not reload the widget timeline.
  String get signature => [
    kind.name,
    title,
    sub,
    progress,
    coverUrl ?? '',
    sourceId ?? '',
    showId ?? '',
  ].join('|');
}

/// Longest title a widget may print; native re-caps at the bridge.
const int continueWidgetTitleCap = 120;

String _cleanTitle(String raw) {
  final stripped = raw
      .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return stripped.length <= continueWidgetTitleCap
      ? stripped
      : stripped.substring(0, continueWidgetTitleCap).trimRight();
}

/// Builds the one-entry snapshot for [entry] (most recent
/// unfinished, or null) under [gate] with localized [labels].
ContinueWidgetSnapshot buildContinueWidgetSnapshot(
  HistoryEntry? entry, {
  required ContinueWidgetGate gate,
  required ContinueWidgetLabels labels,
}) {
  if (gate.mustClear) {
    return const ContinueWidgetSnapshot(
      kind: ContinueWidgetKind.clear,
      title: '',
      sub: '',
    );
  }
  if (entry == null) {
    return ContinueWidgetSnapshot(
      kind: ContinueWidgetKind.empty,
      title: labels.continueWatching,
      sub: labels.nothingToContinue,
    );
  }
  final title = _cleanTitle(entry.showTitle);
  final titled =
      gate.showTitlesOptIn &&
      !gate.isKids &&
      title.isNotEmpty &&
      gate.sourceProvenSafe(entry.sourceId) &&
      !isAdultGenreName(entry.showTitle);
  if (!titled) {
    return ContinueWidgetSnapshot(
      kind: ContinueWidgetKind.generic,
      title: labels.continueWatching,
      sub: labels.openToContinue,
      progress: (entry.progress * 100).round().clamp(0, 100),
    );
  }
  return ContinueWidgetSnapshot(
    kind: ContinueWidgetKind.titled,
    title: title,
    sub: continueEpisodeLine(
      number: entry.episodeNumber,
      duration: entry.duration,
      position: entry.position,
      labels: labels,
    ),
    progress: (entry.progress * 100).round().clamp(0, 100),
    coverUrl: entry.cover,
    coverHeaders: entry.coverHeaders,
    sourceId: entry.sourceId,
    showId: entry.showId,
  );
}

/// "Episode 12 · 9 min left", localized. Without a known duration
/// there is no time left to show, so it is just the episode.
String continueEpisodeLine({
  double? number,
  required Duration duration,
  required Duration position,
  required ContinueWidgetLabels labels,
}) {
  final label = number == null
      ? labels.episode
      : labels.episodeNumber(
          number == number.truncate() ? '${number.toInt()}' : '$number',
        );
  if (duration <= Duration.zero) return label;
  final left = duration - position;
  final time = left.inMinutes < 1
      ? labels.underMinuteLeft
      : labels.minutesLeft(left.inMinutes);
  return '$label · $time';
}

/// Localized widget strings, resolved in Dart from the 12 ARB
/// files (ronde 72/73 pattern): the extension carries no string
/// copy that could drift, it renders what the snapshot says.
class ContinueWidgetLabels {
  const ContinueWidgetLabels({
    required this.continueWatching,
    required this.openToContinue,
    required this.nothingToContinue,
    required this.episode,
    required this.episodeNumber,
    required this.minutesLeft,
    required this.underMinuteLeft,
  });

  final String continueWatching;
  final String openToContinue;
  final String nothingToContinue;
  final String episode;
  final String Function(String number) episodeNumber;
  final String Function(int minutes) minutesLeft;
  final String underMinuteLeft;

  factory ContinueWidgetLabels.current() {
    try {
      final locale =
          LocaleController.locale ??
          WidgetsBinding.instance.platformDispatcher.locale;
      return ContinueWidgetLabels.fromL10n(lookupAppLocalizations(locale));
    } catch (_) {
      return ContinueWidgetLabels.fromL10n(AppLocalizationsEn());
    }
  }

  factory ContinueWidgetLabels.fromL10n(AppLocalizations l10n) =>
      ContinueWidgetLabels(
        continueWatching: l10n.continueWatching,
        openToContinue: l10n.widgetOpenToContinue,
        nothingToContinue: l10n.siriNothingToContinue,
        episode: l10n.widgetEpisode,
        episodeNumber: l10n.widgetEpisodeNumber,
        minutesLeft: l10n.widgetMinutesLeft,
        underMinuteLeft: l10n.widgetUnderMinuteLeft,
      );

  static final english = ContinueWidgetLabels(
    continueWatching: 'Continue Watching',
    openToContinue: 'Open Hutatsu to continue',
    nothingToContinue: 'Nothing to continue yet',
    episode: 'Episode',
    episodeNumber: (n) => 'Episode $n',
    minutesLeft: (m) => '$m min left',
    underMinuteLeft: 'under a minute left',
  );
}
