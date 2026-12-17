import '../models/episode.dart';
import '../repository/catalogue_repository.dart';
import 'episode_alert_log.dart';
import 'notification_service.dart';
import 'subscription_store.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Re-checks each subscribed show's source for new episodes or chapters
/// (CloudStream-style) and fires a notification when the count has grown. Uses
/// the SAME [SourceRepository.episodes] call the detail page uses, so it works
/// for JS, CS, and the reading sources — Mihon and LNReader return a chapter
/// list from the same method. Best-effort — a per-show failure is swallowed so one dead
/// source can't block the rest.
class SubscriptionChecker {
  SubscriptionChecker(
    this._repo,
    this._store, [
    this._log,
    this.includeSubscription,
    this.redactTitles,
  ]);

  /// Optional per-subscription filter (ronde 74): the iOS
  /// background/foreground path excludes NSFW-source and `cs:`
  /// subscriptions; null (Android) checks everything as before.
  final bool Function(Subscription sub)? includeSubscription;

  /// Optional Lock Screen redaction (ronde 74): while any NSFW
  /// switch is on, the notification title is generic. The in-app
  /// alert log still records the real title behind the profile.
  final bool Function()? redactTitles;

  /// Where alerts are also written so they outlive the tray notification.
  final EpisodeAlertLog? _log;

  /// The ROUTER, not the source repository.
  ///
  /// It dispatches on the url, so a `zm://` subscription reaches the metadata
  /// catalogue, which resolves the matched source itself. Asking
  /// [SourceRepository] directly threw `Provider not loaded: zm` for every
  /// metadata title — swallowed below, so the bell stored state and was then
  /// never checked again.
  final CatalogueRepository _repo;
  final SubscriptionStore _store;

  /// Smart-download hook (ronde 68): called with every successfully
  /// fetched episode/chapter list, so the planner can work from the same
  /// list instead of fetching again. Set by the injector after the
  /// download engines exist; null (default) keeps the checker standalone.
  /// `cs:` subscriptions never reach here — the native worker owns them —
  /// so smart downloads for those titles only run while the app is open.
  void Function(Subscription sub, List<Episode> episodes)? onEpisodes;

  bool _running = false;

  Future<void> checkAll() async {
    if (_running) return; // never overlap two sweeps
    _running = true;
    try {
      for (final sub in _store.all()) {
        // CS sources are handled by the native background worker (it can run
        // while the app is closed); skip them here to avoid double alerts.
        if (sub.sourceId.startsWith('cs:')) continue;
        if (includeSubscription != null && !includeSubscription!(sub)) {
          continue;
        }
        try {
          final eps = await _repo
              .episodes(sub.url, sourceId: sub.sourceId)
              .timeout(const Duration(seconds: 25));
          final count = eps.length;
          if (count <= 0) continue;
          onEpisodes?.call(sub, eps);
          if (count > sub.lastCount) {
            // Don't alert on the very first sweep after a fresh subscribe
            // (lastCount seeded to 0) — only announce a genuine increase.
            if (sub.lastCount > 0) {
              await NotificationService.instance.showNewEpisode(
                id: EntityNumericId(sub.key.hashCode & 0x7fffffff),
                title: (redactTitles?.call() ?? false) ? 'Hutatsu' : sub.title,
                episode: count,
                payload: '${sub.sourceId}|${sub.url}',
                reading: sub.isReading,
              );
              await _log?.record(
                sourceId: sub.sourceId,
                url: sub.url,
                title: sub.title,
                number: count,
                mode: sub.mode,
                cover: sub.cover,
                coverHeaders: sub.coverHeaders,
              );
            }
            await _store.setCount(sub.sourceId, sub.url, count);
          }
        } catch (e) {
          // Dead/slow source — skip; retried next sweep. Logged because a
          // subscription that silently never fires is undiagnosable: the
          // `zm` breakage above sat behind this exact catch.
          ErrorReporting.info(
            'check failed · ${sub.sourceId} · ${sub.title} · $e', context: 'notify',
          );
        }
      }
    } finally {
      _running = false;
    }
  }
}
