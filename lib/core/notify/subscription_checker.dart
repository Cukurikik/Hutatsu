import '../models/episode.dart';
import '../repository/catalogue_repository.dart';
import 'alert_digest.dart';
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
  /// switch is on — or the subscription's source is not proven
  /// safe — the notification title is generic. The in-app alert
  /// log still records the real title behind the profile.
  final bool Function(Subscription sub)? redactTitles;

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

  /// Alert-digest policy provider (audit B9), set by the injector.
  /// When non-null, a sweep collects its alerts and shows ONE
  /// digest at the end instead of one tray notification per show;
  /// the in-app alert log still records each alert. The policy is
  /// read at collect time (profile stamp) and again at emit time
  /// (gate), so a profile switch / Kids / incognito landing
  /// mid-sweep suppresses the digest instead of leaking titles
  /// under the new identity. Null (default) keeps the original
  /// per-show notifications exactly.
  DigestPolicy Function()? digestPolicy;

  bool _running = false;

  /// Per-subscription fetch cap for an unbounded (foreground)
  /// sweep. A bounded sweep caps each fetch by the time left.
  static const Duration perSubscriptionTimeout = Duration(seconds: 25);

  /// Sweep every included subscription.
  ///
  /// [deadline] bounds the whole sweep (iOS BGAppRefreshTask
  /// budget): each fetch is capped by the time remaining — a
  /// flat 25 s per subscription would blow a 20 s window on the
  /// first slow source — the sweep stops at the deadline, and
  /// no notification / smart trigger / count write happens
  /// after it. [isCancelled] is the cooperative cancel the
  /// background service flips on timeout.
  ///
  /// [notifySmart] false suppresses the smart-download trigger:
  /// a background refresh must never enqueue downloads outside
  /// the processing task's Wi-Fi/battery gates.
  Future<void> checkAll({
    DateTime? deadline,
    bool Function()? isCancelled,
    bool notifySmart = true,
  }) async {
    if (_running) return; // never overlap two sweeps
    _running = true;
    bool expired() =>
        (isCancelled?.call() ?? false) ||
        (deadline != null && !DateTime.now().isBefore(deadline));
    final digestAlerts = <DigestAlert>[];
    try {
      for (final sub in _store.all()) {
        if (expired()) return;
        // CS sources are handled by the native background worker (it can run
        // while the app is closed); skip them here to avoid double alerts.
        if (sub.sourceId.startsWith('cs:')) continue;
        if (includeSubscription != null && !includeSubscription!(sub)) {
          continue;
        }
        try {
          var cap = perSubscriptionTimeout;
          if (deadline != null) {
            final left = deadline.difference(DateTime.now());
            if (left <= Duration.zero) return;
            if (left < cap) cap = left;
          }
          final eps = await _repo
              .episodes(sub.url, sourceId: sub.sourceId)
              .timeout(cap);
          // The window may have closed while fetching: no side
          // effects (smart trigger, alert, count) after it.
          // The include filter is also re-read here: a profile
          // switch / Kids / incognito landing mid-fetch must
          // not let this subscription alert under the new
          // identity (fix2 F4/F5). Every awaited side effect
          // below re-checks expiry first, so a deadline that
          // passes during the notification itself cannot be
          // followed by the log/count writes.
          if (expired()) return;
          if (includeSubscription != null &&
              !includeSubscription!(sub)) {
            continue;
          }
          final count = eps.length;
          if (count <= 0) continue;
          if (notifySmart) onEpisodes?.call(sub, eps);
          if (count > sub.lastCount) {
            // Don't alert on the very first sweep after a fresh subscribe
            // (lastCount seeded to 0) — only announce a genuine increase.
            if (sub.lastCount > 0) {
              if (expired()) return;
              if (digestPolicy != null) {
                digestAlerts.add(
                  DigestAlert(
                    profileId: digestPolicy!().activeProfileId,
                    title: sub.title,
                    number: count,
                    atMs: DateTime.now().millisecondsSinceEpoch,
                    reading: sub.isReading,
                    redactTitle: redactTitles?.call(sub) ?? false,
                  ),
                );
              } else {
                await NotificationService.instance.showNewEpisode(
                  id: EntityNumericId(sub.key.hashCode & 0x7fffffff),
                  title: (redactTitles?.call(sub) ?? false)
                      ? 'Hutatsu'
                      : sub.title,
                  episode: count,
                  payload: '${sub.sourceId}|${sub.url}',
                  reading: sub.isReading,
                );
              }
              if (expired()) return;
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
            if (expired()) return;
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
      // One digest for the whole sweep, planned under the gate as
      // it stands NOW (emit time), never the collect-time gate.
      if (digestPolicy != null && digestAlerts.isNotEmpty && !expired()) {
        await NotificationService.instance.showAlertDigest(
          planAlertDigest(digestAlerts, digestPolicy!()),
        );
      }
    } finally {
      _running = false;
    }
  }
}
