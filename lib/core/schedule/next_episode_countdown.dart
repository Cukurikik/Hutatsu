import 'package:flutter/widgets.dart' show WidgetsBinding;

import '../../l10n/app_localizations.dart';
import '../../l10n/app_localizations_en.dart';
import '../locale/locale_controller.dart';
import '../privacy/adult_genre.dart';
import '../time/clock.dart';
import '../tracker/airing_countdown.dart';
import '../types/id_url_types.dart';
import '../widget/continue_widget_snapshot.dart'
    show ContinueWidgetGate, continueWidgetTitleCap;
import '../models/release_schedule.dart';
import 'release_subscription_store.dart';
import 'schedule_models.dart';

/// Next-episode countdown + calendar widget snapshot (D7).
///
/// The in-app surfaces already count down: Detail renders the
/// honest [ReleaseSchedule] line and the Schedule tab renders a
/// per-row countdown over the airing calendar. What did not
/// exist is the home-screen side — a widget that answers "what
/// airs next, and in how long" without opening the app. This
/// module is the shared Dart half of that widget: candidate
/// picking, the privacy gate, and the payload the Android
/// provider renders. It reuses the Continue widget's gate
/// ([ContinueWidgetGate]) so the two home-screen surfaces can
/// never drift apart on privacy.
///
/// A widget is readable by anyone holding the phone, so a real
/// title appears only under the same conditions as Continue:
/// user opt-in (default off), non-Kids profile, a source proven
/// non-NSFW, and no adult marker on the title or the candidate.
/// Release subscriptions deliberately store no title text, so a
/// subscription candidate can never be titled — it renders the
/// generic episode + countdown line, which is still the answer
/// the widget exists for. Incognito or an unloaded identity
/// clears the widget totally instead of leaving the previous
/// identity's next episode up.

/// One upcoming episode a countdown may point at.
///
/// [title] is null for candidates whose store keeps no title
/// (release subscriptions); [sourceId] is null for catalogue
/// candidates that carry no source identity (AniList airings).
/// Either null keeps the snapshot generic, fail-closed.
class NextReleaseCandidate {
  const NextReleaseCandidate({
    required this.identity,
    required this.episode,
    required this.airsAtUtc,
    this.title,
    this.sourceId,
    this.isAdult = false,
  });

  /// Stable tie-break identity (source+url, or catalogue id).
  /// Never rendered; it only makes picking deterministic.
  final String identity;

  /// Episode number, 1-based. Candidates below 1 are dropped.
  final int episode;

  /// The release instant, always UTC.
  final DateTime airsAtUtc;

  final String? title;
  final SourceId? sourceId;

  /// Adult titles are never named on the home screen.
  final bool isAdult;

  /// From a per-title release-notification opt-in. The store
  /// keeps no title, so the widget line stays generic.
  factory NextReleaseCandidate.fromSubscription(
    ReleaseSubscription sub,
  ) => NextReleaseCandidate(
    identity: '${sub.sourceId}|${sub.url}',
    episode: sub.episode,
    airsAtUtc: sub.airsAtUtc.toUtc(),
    sourceId: SourceId(sub.sourceId),
    isAdult: sub.isAdult,
  );

  /// From an AniList airing row. Episode 0 means the feed did
  /// not name one; such rows cannot anchor a countdown and are
  /// dropped by [pickNextRelease].
  factory NextReleaseCandidate.fromAiringEntry(AiringEntry entry) =>
      NextReleaseCandidate(
        identity: 'mal:${entry.malId ?? entry.title}',
        episode: entry.episode,
        airsAtUtc: entry.airsAtLocal.toUtc(),
        title: entry.title,
      );
}

/// The nearest still-upcoming candidate at [now], or null.
///
/// Already-released instants never anchor a countdown (the
/// schedule state at the exact instant is `released`, mirroring
/// [ReleaseSchedule.stateAt]), episode numbers below 1 are
/// unknown rather than real, and ties break deterministically
/// on episode then identity so two refreshes of the same data
/// pick the same episode.
NextReleaseCandidate? pickNextRelease(
  Iterable<NextReleaseCandidate> candidates,
  DateTime now,
) {
  final n = now.toUtc();
  NextReleaseCandidate? best;
  for (final c in candidates) {
    if (c.episode < 1) continue;
    if (!c.airsAtUtc.isAfter(n)) continue;
    if (best == null ||
        c.airsAtUtc.isBefore(best.airsAtUtc) ||
        (c.airsAtUtc.isAtSameMomentAs(best.airsAtUtc) &&
            (c.episode < best.episode ||
                (c.episode == best.episode &&
                    c.identity.compareTo(best.identity) < 0)))) {
      best = c;
    }
  }
  return best;
}

/// What the next-episode widget may render. [clear] removes
/// every trace; [empty] is the honest nothing-scheduled state.
enum NextEpisodeWidgetKind { clear, empty, generic, titled }

class NextEpisodeWidgetSnapshot {
  const NextEpisodeWidgetSnapshot({
    required this.kind,
    required this.title,
    required this.sub,
    this.episode = 0,
    this.airsAtMs = 0,
  });

  final NextEpisodeWidgetKind kind;

  /// Real title only for [NextEpisodeWidgetKind.titled];
  /// otherwise a localized generic label. Capped and
  /// control-stripped.
  final String title;

  /// Episode + countdown line, localized. The countdown text
  /// is recomputed natively from [airsAtMs] on every widget
  /// update, so this line is the Dart-rendered fallback, not
  /// the only source of truth.
  final String sub;

  /// Episode number the countdown points at; 0 when none.
  final int episode;

  /// Release instant as epoch milliseconds (UTC), so the
  /// native provider can tick the countdown on its periodic
  /// update without the app running. 0 when none.
  final int airsAtMs;

  bool get isClear => kind == NextEpisodeWidgetKind.clear;

  /// Stable signature for dedupe: identical snapshots do not
  /// reload the widget. The countdown text is deliberately
  /// excluded — it changes every minute while the underlying
  /// episode does not, and the native side recomputes it from
  /// [airsAtMs].
  String get signature =>
      [kind.name, title, episode, airsAtMs].join('|');

  /// The payload handed to the transport seam. [airsAtMs]
  /// rides as a string: epoch milliseconds overflow a 32-bit
  /// platform-channel int, and a string parses identically on
  /// every side instead of depending on codec width.
  Map<String, Object?> toPayload() => {
    'kind': kind.name,
    'title': title,
    'sub': sub,
    'episode': episode,
    'airsAtMs': airsAtMs == 0 ? null : '$airsAtMs',
  };
}

String _cleanTitle(String raw) {
  final stripped = raw
      .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return stripped.length <= continueWidgetTitleCap
      ? stripped
      : stripped.substring(0, continueWidgetTitleCap).trimRight();
}

/// Builds the next-episode snapshot from [candidates] under
/// [gate] with localized [labels], as of [clock].
NextEpisodeWidgetSnapshot buildNextEpisodeWidgetSnapshot(
  Iterable<NextReleaseCandidate> candidates, {
  required ContinueWidgetGate gate,
  required NextEpisodeWidgetLabels labels,
  Clock clock = const SystemClock(),
}) {
  if (gate.mustClear) {
    return const NextEpisodeWidgetSnapshot(
      kind: NextEpisodeWidgetKind.clear,
      title: '',
      sub: '',
    );
  }
  final now = clock.now();
  final next = pickNextRelease(candidates, now);
  if (next == null) {
    return NextEpisodeWidgetSnapshot(
      kind: NextEpisodeWidgetKind.empty,
      title: labels.releaseSchedule,
      sub: labels.nothingScheduled,
    );
  }
  final countdown = airsIn(
    next.airsAtUtc,
    clock: FakeClock(now),
  );
  final sub =
      '${labels.episodeNumber('${next.episode}')} · '
      '${labels.inCountdown(countdown)}';
  final title = _cleanTitle(next.title ?? '');
  final sourceId = next.sourceId;
  final titled =
      gate.showTitlesOptIn &&
      !gate.isKids &&
      title.isNotEmpty &&
      !next.isAdult &&
      !isAdultGenreName(title) &&
      sourceId != null &&
      gate.sourceProvenSafe(sourceId);
  return NextEpisodeWidgetSnapshot(
    kind: titled
        ? NextEpisodeWidgetKind.titled
        : NextEpisodeWidgetKind.generic,
    title: titled ? title : labels.releaseSchedule,
    sub: sub,
    episode: next.episode,
    airsAtMs: next.airsAtUtc.millisecondsSinceEpoch,
  );
}

/// Localized widget strings, resolved in Dart from the 12 ARB
/// files (the Continue widget pattern): the native provider
/// renders what the snapshot says and carries no string copy
/// that could drift, beyond its own empty-state fallback.
/// Every label reuses an existing localized key; the empty
/// line is the one new string and rides the injected seam
/// until its ARB keys land with the merge wiring.
class NextEpisodeWidgetLabels {
  const NextEpisodeWidgetLabels({
    required this.releaseSchedule,
    required this.nothingScheduled,
    required this.episodeNumber,
    required this.inCountdown,
  });

  final String releaseSchedule;
  final String nothingScheduled;
  final String Function(String number) episodeNumber;
  final String Function(String countdown) inCountdown;

  factory NextEpisodeWidgetLabels.current() {
    try {
      final locale =
          LocaleController.locale ??
          WidgetsBinding.instance.platformDispatcher.locale;
      return NextEpisodeWidgetLabels.fromL10n(
        lookupAppLocalizations(locale),
      );
    } catch (_) {
      return NextEpisodeWidgetLabels.fromL10n(AppLocalizationsEn());
    }
  }

  factory NextEpisodeWidgetLabels.fromL10n(AppLocalizations l10n) =>
      NextEpisodeWidgetLabels(
        releaseSchedule: l10n.releaseScheduleTitle,
        // No ARB key yet (merge wiring adds it in 12 languages);
        // the English line is honest rather than a wrong reuse
        // of a neighbouring string.
        nothingScheduled: 'No upcoming episode scheduled',
        episodeNumber: l10n.widgetEpisodeNumber,
        inCountdown: l10n.releaseScheduleIn,
      );

  static final english = NextEpisodeWidgetLabels(
    releaseSchedule: 'Release schedule',
    nothingScheduled: 'No upcoming episode scheduled',
    episodeNumber: (n) => 'Episode $n',
    inCountdown: (c) => 'in $c',
  );
}
