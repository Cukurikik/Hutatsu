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

  /// Digest display seam, set by tests exactly like
  /// [digestPolicy]; null (default) uses the shared
  /// [NotificationService.instance] as before.
  NotificationService? notificationService;

  bool _running = false;

  /// Counts already alerted whose setCount write failed
  /// (broken box), by subscription key. The checker is a
  /// singleton, so this in-process memory is what stops the
  /// next sweep re-alerting an episode the user already saw
  /// while lastCount is still stale. An entry is cleared
  /// once the count write lands; a count above the entry is
  /// a genuine new episode and alerts again.
  final _alertedUnpersisted = <String, int>{};

  /// The subscription list, fail-closed: the store read sits
  /// outside the per-show try (the outer block is try/finally
  /// with no catch), so a Hive box that is not open yet or a
  /// corrupt row [Subscription.fromMap] cannot parse escaped
  /// checkAll to the launch/resume caller and killed the
  /// sweep. A broken store read means sweep nothing this
  /// time; a valid list is used exactly as before.
  List<Subscription> _subscriptions() {
    try {
      return _store.all();
    } catch (e) {
      ErrorReporting.info(
        'subscription list failed · $e',
        context: 'notify',
      );
      return const [];
    }
  }

  /// The include gate, fail-closed: the injector closure reads the
  /// profile store, which can throw before it is ready, and the
  /// first read sits outside the per-show try — one gate error
  /// must skip that show, never kill the sweep or escape to the
  /// launch/resume caller. No gate means check, as before.
  bool _included(Subscription sub) {
    try {
      return includeSubscription?.call(sub) ?? true;
    } catch (e) {
      ErrorReporting.info(
        'include gate failed · ${sub.sourceId} · $e',
        context: 'notify',
      );
      return false;
    }
  }

  /// The redact verdict, fail-closed: the injector closure reads
  /// the profile store, which can throw before it is ready, and
  /// an unguarded throw cancelled that show's alert, log and
  /// count write inside the per-show try. A redact error means
  /// show the generic title, never leak the real one and never
  /// lose the alert. No callback means no redaction, as before.
  bool _redacted(Subscription sub) {
    try {
      return redactTitles?.call(sub) ?? false;
    } catch (e) {
      ErrorReporting.info(
        'redact check failed · ${sub.sourceId} · $e',
        context: 'notify',
      );
      return true;
    }
  }

  /// The digest policy, best-effort: the injector closure reads
  /// the profile store, which can throw before it is ready. At
  /// collect time an unguarded throw cancelled that show's alert,
  /// log and count write inside the per-show try; at emit time it
  /// escaped checkAll to the launch/resume caller and the digest
  /// was lost for good, the counts already written. A policy
  /// error means no digest: collect falls back to the redacted
  /// per-show alert, emit skips the digest fail-closed rather
  /// than naming titles under an unreadable identity. No
  /// callback means no digest, as before.
  DigestPolicy? _digestPolicy() {
    try {
      return digestPolicy?.call();
    } catch (e) {
      ErrorReporting.info(
        'digest policy failed · $e',
        context: 'notify',
      );
      return null;
    }
  }

  /// The smart-download hook, best-effort: it runs inside the
  /// per-show try before the alert, log and count write, so an
  /// unguarded throw cancelled that show's notification and
  /// count and retried forever. A smart-download failure must
  /// never hold the alert hostage; it is logged and the sweep
  /// carries on. No hook means no trigger, as before.
  void _notifySmart(Subscription sub, List<Episode> episodes) {
    try {
      onEpisodes?.call(sub, episodes);
    } catch (e) {
      ErrorReporting.info(
        'smart hook failed · ${sub.sourceId} · $e',
        context: 'notify',
      );
    }
  }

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
    // The cancel signal, fail-closed: the loop-head and digest
    // emit reads sit outside the per-show try, so a throwing
    // callback escaped checkAll to the launch/resume caller
    // and killed the sweep; inside the try it cancelled that
    // show's alert, log and count. A broken cancel signal
    // means stop: no side effects outside the budget window.
    // A valid true/false, no callback and the deadline read
    // behave exactly as before.
    bool expired() {
      bool cancelled;
      try {
        cancelled = isCancelled?.call() ?? false;
      } catch (e) {
        ErrorReporting.info(
          'cancel signal failed · $e',
          context: 'notify',
        );
        return true;
      }
      return cancelled ||
          (deadline != null && !DateTime.now().isBefore(deadline));
    }
    final digestAlerts = <DigestAlert>[];
    // Which subscription each collected digest alert belongs
    // to, so a suppressed emit can release exactly its
    // unpersisted-alert memory below.
    final digestCollected = <({String key, int count, ProfileId profileId})>[];
    try {
      for (final sub in _subscriptions()) {
        if (expired()) return;
        // CS sources are handled by the native background worker (it can run
        // while the app is closed); skip them here to avoid double alerts.
        if (sub.sourceId.startsWith('cs:')) continue;
        if (!_included(sub)) continue;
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
          if (!_included(sub)) continue;
          final count = eps.length;
          if (count <= 0) continue;
          if (notifySmart) _notifySmart(sub, eps);
          // The persisted count caught up (another path wrote
          // it): the unpersisted-alert memory is moot.
          if (count <= sub.lastCount) {
            _alertedUnpersisted.remove(sub.key);
          }
          if (count > sub.lastCount) {
            var alerted = false;
            var alertFailed = false;
            // Already alerted at this count (or higher) but
            // the count write failed last sweep: retry only
            // the bookkeeping below, never the alert/log.
            final alreadyAlerted =
                (_alertedUnpersisted[sub.key] ?? 0) >= count;
            // Don't alert on the very first sweep after a fresh subscribe
            // (lastCount seeded to 0) — only announce a genuine increase.
            if (sub.lastCount > 0 && !alreadyAlerted) {
              if (expired()) return;
              final policy = _digestPolicy();
              if (policy != null) {
                digestCollected.add((
                  key: sub.key,
                  count: count,
                  profileId: policy.activeProfileId,
                ));
                digestAlerts.add(
                  DigestAlert(
                    profileId: policy.activeProfileId,
                    title: sub.title,
                    number: count,
                    atMs: DateTime.now().millisecondsSinceEpoch,
                    reading: sub.isReading,
                    redactTitle: _redacted(sub),
                    // The subscription identity, so a same-titled
                    // show on another source is its own digest
                    // line instead of deduping into this one.
                    sourceKey: sub.key,
                  ),
                );
              } else {
                // The honest per-show result, never assumed:
                // an internal init/plugin failure inside
                // showNewEpisode is swallowed there, so
                // assuming shown held the log/count writes
                // for an alert that never reached the tray
                // and the episode was lost for good. A false
                // result writes neither log nor count, so
                // the next sweep alerts again.
                alerted = await (notificationService ??
                        NotificationService.instance)
                    .showNewEpisode(
                  id: EntityNumericId(sub.key.hashCode & 0x7fffffff),
                  title: _redacted(sub)
                      ? 'Hutatsu'
                      : sub.title,
                  episode: count,
                  payload: '${sub.sourceId}|${sub.url}',
                  reading: sub.isReading,
                );
                alertFailed = !alerted;
              }
              // The alert is out (shown, or collected for the
              // digest): the log and count writes below are
              // completion bookkeeping, not new side effects.
              // Gating them on expired() again meant a deadline
              // landing during the notification await left the
              // count stale, so the next sweep re-alerted the
              // same episode and the log row was lost. A
              // collected digest alert is out by construction;
              // a per-show alert only when it showed.
              if (policy != null) alerted = true;
              if (alerted) {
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
            }
            // A fresh-subscribe seed (no alert fired) still
            // honours the deadline exactly as before. An
            // already-alerted retry is completion bookkeeping
            // for an alert already out, so it finishes too.
            if (!alerted && !alreadyAlerted && expired()) return;
            // A per-show alert that never showed must not
            // persist its count: the stale count is what
            // makes the next sweep alert again.
            if (alertFailed) continue;
            try {
              await _store.setCount(sub.sourceId, sub.url, count);
              _alertedUnpersisted.remove(sub.key);
            } catch (e) {
              // Only an alert that actually went out (now or
              // an earlier sweep) is remembered: a seed write
              // failure retries the seed next sweep exactly
              // as before, with no alert to duplicate.
              if (alerted || alreadyAlerted) {
                final prev = _alertedUnpersisted[sub.key] ?? 0;
                if (count > prev) _alertedUnpersisted[sub.key] = count;
              }
              ErrorReporting.info(
                'count write failed · ${sub.sourceId} · $e',
                context: 'notify',
              );
            }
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
      final emitPolicy =
          digestAlerts.isEmpty || expired() ? null : _digestPolicy();
      var digestShown = false;
      if (emitPolicy != null && !expired()) {
        // The honest emit result, never assumed: an internal
        // init/plugin failure inside showAlertDigest is
        // swallowed there, so assuming shown here held the
        // unpersisted-alert memory for a digest that never
        // reached the tray and the episode was lost for good
        // when setCount had also failed. A false result falls
        // into the release loop below exactly like a
        // suppressed emit.
        digestShown = await (notificationService ??
                NotificationService.instance)
            .showAlertDigest(
          planAlertDigest(digestAlerts, emitPolicy),
        );
      }
      // A collected alert the emit never showed — suppressed
      // by the identity gate (profile switch, incognito), an
      // unreadable emit policy, or an expired window — was
      // not alerted at all, so the siklus161 memory must not
      // hold it: when its count write also failed, the next
      // sweep re-collects it under the right identity instead
      // of losing the episode from the tray for good. Only
      // the exact collected count is released; a digest that
      // showed, and a count that persisted, keep the memory
      // semantics exactly as before. The log row dedupes by
      // id, so re-collecting adds no duplicate row.
      for (final collected in digestCollected) {
        final shown = digestShown && emitPolicy != null &&
            !emitPolicy.incognito &&
            collected.profileId == emitPolicy.activeProfileId;
        if (!shown &&
            _alertedUnpersisted[collected.key] == collected.count) {
          _alertedUnpersisted.remove(collected.key);
        }
      }
    } finally {
      _running = false;
    }
  }
}
