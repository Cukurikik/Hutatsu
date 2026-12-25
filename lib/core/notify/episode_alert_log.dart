import 'dart:convert';

import '../announce/announcement.dart';
import '../mode/content_mode.dart';
import 'cs_notify.dart';
import 'inbox_gate.dart';
import 'inbox_log.dart';
import 'subscription_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../time/calendar_day.dart';
import '../time/clock.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';

/// Puts every "new episode / chapter" alert into the Notifications list as well
/// as the system tray, so it can be found again after the tray notification is
/// swiped away. The list is the user's: an alert stays until they delete it.
///
/// The id is one per show and episode number, so a re-check or a second device
/// can't add it twice, and an alert the user deleted is not added back
/// ([AnnouncementStore.has] also answers "deleted").
class EpisodeAlertLog {
  EpisodeAlertLog(
    this._store, {
    Clock? clock,
    InboxContext Function()? context,
  }) : _clock = clock ?? const SystemClock(),
       _context = context;

  final AnnouncementStore _store;
  final Clock _clock;

  /// UX4 inbox gate. When wired, an alert found under Kids,
  /// incognito or an unloaded identity is not recorded at all —
  /// its title must not wait in the store for a later session —
  /// and a recorded alert is stamped with the active profile.
  /// Null keeps the pre-UX4 behaviour for tests that build the
  /// log bare; production always wires it (injector).
  final InboxContext Function()? _context;

  // A '|' inside the sourceId or the url (a url may carry one;
  // the id/url wrappers validate nothing) used to make two
  // different subscriptions share one announcement id under
  // raw concatenation: the second alert was swallowed by
  // saveNew/has and deleting one tombstoned the other
  // (siklus191). Pipe-free identities keep the legacy id
  // exactly, so stored rows and tombstones still match;
  // pipe-carrying identities get a length-prefixed form in a
  // separate namespace no legacy id can spell (a legacy id
  // holds exactly two separators, this form at least three).
  static String idFor(SourceId sourceId, WebUrl url, int number) {
    if (!sourceId.contains('|') && !url.contains('|')) {
      return 'ep:$sourceId|$url|$number';
    }
    return 'ep2:${sourceId.length}:$sourceId|${url.length}:$url|$number';
  }

  /// Records one alert. Never throws: the list is a convenience and must not
  /// break the check that found the episode.
  Future<void> record({
    required SourceId sourceId,
    required WebUrl url,
    required String title,
    required int number,
    required ContentMode mode,
    ImageUrl? cover,
    Map<String, String>? coverHeaders,
    DateTime? at,
  }) async {
    try {
      final ctx = _context?.call();
      if (ctx != null && !inboxMayRecordPersonal(ctx)) return;
      final reading = mode != ContentMode.anime;
      // The title is untrusted source display text: sanitize it
      // like InboxLog does for download rows, so a whitespace or
      // control-only title falls back instead of storing blank,
      // and inner newline/control/bidi characters cannot
      // disguise the row.
      final cleanTitle = InboxLog.sanitize(title);
      final when = at ?? _clock.now();
      await _store.saveNew(
        Announcement(
          id: EntityId(idFor(sourceId, url, number)),
          title: cleanTitle.isEmpty
              ? (reading ? 'New chapter' : 'New episode')
              : cleanTitle,
          body: '${reading ? 'Chapter' : 'Episode'} $number is out',
          type: 'episode',
          date: localDateString(when),
          imageUrl: (cover == null || cover.isEmpty) ? null : cover,
          sourceId: sourceId,
          showUrl: ShowUrl(url),
          mode: mode.name,
          imageHeaders: coverHeaders,
          profileId: ctx?.profileId,
        ),
        when.millisecondsSinceEpoch,
      );
    } catch (_) {}
  }

  /// CloudStream shows are checked by a native background job that can run with
  /// the app closed, so it can't write here. It queues what it found; this reads
  /// the queue (and empties it) and records each one. Call on launch and resume.
  Future<void> recordPendingFromNative(SubscriptionStore subs) async {
    final raw = await CsNotify.takePendingAlerts();
    if (raw == null || raw.isEmpty) return;
    await recordFromJson(raw, subs);
  }

  /// The episode number of one native queue item, or null when
  /// the queue carried something else: not a number (a string,
  /// bool, list, map), not finite, fractional, or implausibly
  /// large. A cast or toInt() on a non-finite value would throw
  /// and abandon every alert queued after the malformed one;
  /// the queue is already drained by then, so those alerts
  /// would be lost for good. A fractional value truncated by
  /// toInt() would be recorded as a different episode and block
  /// the real one through the dedupe id, and a huge value would
  /// saturate to the maximum int. Null fails closed per item
  /// instead; a whole episode number is kept exactly.
  static int? _queueInt(Object? value) {
    if (value is! num || !value.isFinite) return null;
    if (value != value.truncate() || value > 1000000) return null;
    return value.toInt();
  }

  /// One text field of a native queue item, trimmed, or empty
  /// when the queue carried something else (a number, bool,
  /// list, map) or only whitespace. toString() would let a
  /// malformed apiName/url through the empty check as a
  /// source/showUrl no subscription matches, and a malformed
  /// title would land in the inbox as bracket text; a
  /// whitespace-only apiName/url likewise passes isEmpty as a
  /// blank source/showUrl, and a whitespace-only title as a
  /// visually empty one. Empty fails closed per item instead
  /// (a title then falls back to the default in [record]);
  /// edge padding is trimmed so a padded apiName/url still
  /// matches its subscription, inner spaces are kept.
  static String _queueString(Object? value) =>
      value is String ? value.trim() : '';

  /// The queue timestamp of one native item, or [nowMs] when the
  /// queue carried something unusable: not a number, not finite,
  /// zero or negative, further than a day ahead of now (a day of
  /// clock skew is tolerated), or more than 1826 days before now
  /// (an epoch-seconds value read as milliseconds lands in 1970).
  /// An out-of-range value would throw in
  /// [DateTime.fromMillisecondsSinceEpoch] while the record call
  /// is being built, abandoning every alert queued after it; a
  /// zero/negative, far-future or far-past value would be
  /// recorded with an absurd date pinning the inbox order.
  /// Falling back per item keeps the alert and the queue moving,
  /// and a sane timestamp is kept exactly.
  static int _queueAtMs(Object? value, int nowMs) {
    if (value is! num || !value.isFinite) return nowMs;
    if (value <= 0 || value > nowMs + 86400000) return nowMs;
    if (value < nowMs - 1826 * 86400000) return nowMs;
    return value.toInt();
  }

  /// Records the queue [raw] (`[{apiName, url, title, episode, at}]`). Anything
  /// malformed is skipped.
  Future<void> recordFromJson(String raw, SubscriptionStore subs) async {
    final List<dynamic> list;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      list = decoded;
    } catch (_) {
      return;
    }
    // The subscription list, best-effort: the native queue is
    // already drained by takePendingAlerts, so a store read
    // that throws (Hive box not open yet, corrupt row
    // [Subscription.fromMap] cannot parse) would lose every
    // queued alert for good. A broken lookup degrades to the
    // sub == null fallback below (queue title, anime mode);
    // a valid list is matched exactly as before.
    var subscriptions = const <Subscription>[];
    try {
      subscriptions = subs.all();
    } catch (e) {
      ErrorReporting.info(
        'pending alert lookup failed · $e',
        context: 'notify',
      );
    }
    for (final item in list) {
      if (item is! Map) continue;
      final api = _queueString(item['apiName']);
      final url = _queueString(item['url']);
      final number = _queueInt(item['episode']) ?? 0;
      if (api.isEmpty || url.isEmpty || number <= 0) continue;
      final sourceId = 'cs:$api';
      Subscription? sub;
      for (final s in subscriptions) {
        if (s.sourceId == sourceId && s.url == url) {
          sub = s;
          break;
        }
      }
      await record(
        sourceId: SourceId(sourceId),
        url: WebUrl(url),
        title: sub?.title ?? _queueString(item['title']),
        number: number,
        mode: sub?.mode ?? ContentMode.anime,
        cover: sub?.cover,
        coverHeaders: sub?.coverHeaders,
        at: DateTime.fromMillisecondsSinceEpoch(
          _queueAtMs(item['at'], _clock.now().millisecondsSinceEpoch),
        ),
      );
    }
  }
}
