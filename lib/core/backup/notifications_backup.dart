import '../announce/announcement.dart';
import '../notify/subscription_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// The "Notifications & subscribed shows" backup bundle: the shows you get
/// new-episode alerts for, and your Notifications list.
///
/// Restore only adds, with one exception that is deliberate: a notification the
/// backup says you DELETED is deleted here too. The announcements feed is
/// fetched on first launch, before any restore, so without this a reinstall
/// would put back what you had cleared.
class NotificationsBackup {
  NotificationsBackup({
    required SubscriptionStore Function() subscriptions,
    required AnnouncementStore Function() announcements,
    this.onSubscriptionsChanged,
  }) : _subscriptions = subscriptions,
       _announcements = announcements;

  final SubscriptionStore Function() _subscriptions;
  final AnnouncementStore Function() _announcements;

  /// Called after a restore added or changed subscriptions, with the full list,
  /// so the CloudStream background job (native) learns about them too.
  final Future<void> Function(List<Subscription> all)? onSubscriptionsChanged;

  /// Keys:
  /// - `subscriptions` — each as `Subscription.toMap`.
  /// - `notifications` — each as stored, including `seen` and `receivedAt`.
  /// - `deleted` — ids of notifications the user deleted.
  Map<String, dynamic> build() => {
    // AY18: extension coverHeaders can carry Cookie/API keys and
    // never ride a backup; they stay on this device.
    'subscriptions': [
      for (final s in _subscriptions().all())
        s.toMap()..remove('coverHeaders'),
    ],
    // UX4 device-local rows stay on the device that made them.
    'notifications': [
      for (final r in _announcements().rows())
        if (r['localOnly'] != true) r,
    ],
    'deleted': _announcements().deletedIds(),
  };

  /// Merges [data] in. Bad entries are skipped; returns what could not be
  /// restored, for the result dialog.
  Future<List<String>> merge(Map<String, dynamic> data) async {
    final failures = <String>[];
    final subs = _subscriptions();
    final feed = _announcements();

    // Subscribed shows: add the missing ones; where both sides have it, the
    // larger episode count wins so a restore can't re-announce old episodes.
    var changed = false;
    final rawSubs = data['subscriptions'];
    if (rawSubs is List) {
      for (final raw in rawSubs) {
        if (raw is! Map) continue;
        try {
          final parsed = Subscription.fromMap(raw);
          // AY18: coverHeaders in a backup are never adopted.
          final incoming = parsed.coverHeaders == null
              ? parsed
              : Subscription(
                  sourceId: parsed.sourceId,
                  url: parsed.url,
                  title: parsed.title,
                  cover: parsed.cover,
                  lastCount: parsed.lastCount,
                  mode: parsed.mode,
                  updatedAt: parsed.updatedAt,
                  sourceName: parsed.sourceName,
                );
          if (incoming.sourceId.isEmpty || incoming.url.isEmpty) continue;
          Subscription? local;
          for (final s in subs.all()) {
            if (s.sourceId == incoming.sourceId && s.url == incoming.url) {
              local = s;
              break;
            }
          }
          if (local == null) {
            // Exactly as backed up (keeps its subscribe time), and a removal
            // made here earlier is undone: the backup is the later word.
            await subs.put(incoming);
            await subs.clearRemoval(incoming.sourceId, incoming.url);
            changed = true;
          } else if (incoming.lastCount > local.lastCount) {
            await subs.setCount(local.sourceId, local.url, incoming.lastCount);
            changed = true;
          }
        } catch (_) {
          failures.add('A subscribed show');
        }
      }
    }
    if (changed) {
      try {
        await onSubscriptionsChanged?.call(subs.all());
      } catch (_) {}
    }

    // Deletions first, so a notification that is both listed and deleted in the
    // backup ends up deleted.
    final deleted = data['deleted'];
    if (deleted is List) {
      for (final id in deleted) {
        if (id is! String) continue;
        try {
          await feed.applyDeleted(EntityId(id));
        } catch (_) {
          failures.add('A deleted notification');
        }
      }
    }
    final rows = data['notifications'];
    if (rows is List) {
      for (final raw in rows) {
        if (raw is! Map) continue;
        // Download/extension rows are minted on-device only; a
        // backup claiming one is not restored (UX4).
        final type = (raw['type'] ?? '').toString();
        if (type == 'download' || type == 'extension') continue;
        try {
          await feed.restoreRow(raw);
        } catch (_) {
          failures.add('A notification');
        }
      }
    }
    return failures;
  }
}
