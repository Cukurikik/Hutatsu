import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// BE7: FCM background handler + cross-isolate queue.
///
/// Before this, no `onBackgroundMessage` handler was registered at all:
/// a data-only message arriving while the app was backgrounded/killed
/// was silently dropped, and a notification message the user never
/// tapped never reached the in-app Notifications list.
///
/// The handler runs in a background isolate that must not touch the
/// Hive boxes the main isolate holds open (the reason push recording
/// used to skip background messages entirely). Instead it appends a
/// small JSON payload to a SharedPreferences queue; the main isolate
/// drains that queue in `PushService.init` and records each entry into
/// the AnnouncementStore through the same idempotent path as a
/// foreground message. This file therefore imports as little as
/// possible: no injector, no Hive, no UI.
///
/// Only broadcast content is queued (title/body/link/image the sender
/// already put in the notification). No device token is read, stored
/// or logged here.
class PushPayload {
  const PushPayload({
    required this.id,
    required this.title,
    required this.body,
    required this.sentAtMs,
    this.link,
    this.imageUrl,
  });

  /// Stable announcement id (`push_<messageId>`, or a content hash when
  /// FCM gave no id) so recording the same message twice is a no-op.
  final String id;
  final String title;
  final String body;

  /// http(s) action link only; anything else was dropped at parse time.
  final String? link;

  /// http(s) image URL only.
  final String? imageUrl;
  final int sentAtMs;

  static const int maxTitleLength = 200;
  static const int maxBodyLength = 2000;

  /// Parse the visible content of a message. Notification fields win;
  /// a data-only message may carry `title`/`body` in its data map
  /// (that is the case the background handler exists for). Returns
  /// null when there is nothing to show or record.
  static PushPayload? parse({
    String? messageId,
    String? notificationTitle,
    String? notificationBody,
    String? imageUrl,
    Map<String, dynamic> data = const {},
    int? sentAtMs,
  }) {
    final title = _clean(notificationTitle ?? _dataString(data, 'title'));
    final body = _clean(notificationBody ?? _dataString(data, 'body'));
    if ((title == null || title.isEmpty) &&
        (body == null || body.isEmpty)) {
      return null;
    }
    final sent = sentAtMs ?? DateTime.now().millisecondsSinceEpoch;
    final rawLink = _dataString(data, 'url') ?? _dataString(data, 'link');
    return PushPayload(
      id: 'push_${(messageId != null && messageId.isNotEmpty) ? messageId : _contentHash(title ?? '', body ?? '', sent)}',
      title: _truncate(title ?? 'Hutatsu', maxTitleLength),
      body: _truncate(body ?? '', maxBodyLength),
      link: _httpUrl(rawLink),
      imageUrl: _httpUrl(imageUrl ?? _dataString(data, 'image')),
      sentAtMs: sent,
    );
  }

  static PushPayload? fromRemoteMessage(RemoteMessage message) {
    final n = message.notification;
    return parse(
      messageId: message.messageId,
      notificationTitle: n?.title,
      notificationBody: n?.body,
      imageUrl: n?.android?.imageUrl ?? n?.apple?.imageUrl,
      data: message.data,
      sentAtMs: message.sentTime?.millisecondsSinceEpoch,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'link': link,
    'imageUrl': imageUrl,
    'sentAtMs': sentAtMs,
  };

  static PushPayload? fromJson(Map<dynamic, dynamic> json) {
    final id = json['id'];
    final title = json['title'];
    final body = json['body'];
    final sentAtMs = json['sentAtMs'];
    if (id is! String || id.isEmpty) return null;
    if (title is! String || body is! String) return null;
    if (title.isEmpty && body.isEmpty) return null;
    return PushPayload(
      id: id,
      title: _truncate(title, maxTitleLength),
      body: _truncate(body, maxBodyLength),
      // Re-validate on the way out of storage: a tampered or stale
      // queue entry must not smuggle a non-http(s) link into the UI.
      link: _httpUrl(json['link'] is String ? json['link'] as String : null),
      imageUrl: _httpUrl(
        json['imageUrl'] is String ? json['imageUrl'] as String : null,
      ),
      sentAtMs: sentAtMs is int ? sentAtMs : 0,
    );
  }

  static String? _dataString(Map<String, dynamic> data, String key) {
    final value = data[key];
    return value is String ? value : null;
  }

  static String? _clean(String? value) => value?.trim();

  static String _truncate(String value, int max) =>
      value.length <= max ? value : value.substring(0, max);

  static String? _httpUrl(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return (trimmed.startsWith('http://') || trimmed.startsWith('https://'))
        ? trimmed
        : null;
  }

  /// FNV-1a over the visible content, for messages without an id.
  static String _contentHash(String title, String body, int sentAtMs) {
    var hash = 0x811c9dc5;
    for (final unit in '$title|$body|$sentAtMs'.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16);
  }
}

/// SharedPreferences-backed queue between the background isolate
/// (writer) and the main isolate (reader). Bounded and deduplicated
/// by payload id; malformed entries are skipped, never fatal.
class PushBackgroundQueue {
  const PushBackgroundQueue();

  static const String prefsKey = 'hutatsu.push.background_queue.v1';
  static const int maxEntries = 20;

  Future<void> enqueue(PushPayload payload) async {
    final prefs = await SharedPreferences.getInstance();
    // The other isolate may have written since this instance cached.
    await prefs.reload();
    final entries = _read(prefs);
    if (entries.any((e) => e.id == payload.id)) return;
    entries.add(payload);
    final kept = entries.length <= maxEntries
        ? entries
        : entries.sublist(entries.length - maxEntries);
    await prefs.setStringList(
      prefsKey,
      kept.map((e) => jsonEncode(e.toJson())).toList(),
    );
  }

  /// Read and remove every queued payload. Removal is by id against a
  /// freshly reloaded list, so an entry enqueued by the background
  /// isolate while the drain was running survives for the next drain
  /// instead of being cleared unseen.
  Future<List<PushPayload>> drain() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final drained = _read(prefs);
    if (drained.isEmpty) {
      // Still clear a list of pure garbage so it cannot grow forever.
      if ((prefs.getStringList(prefsKey) ?? const []).isNotEmpty) {
        await prefs.remove(prefsKey);
      }
      return const [];
    }
    final drainedIds = drained.map((e) => e.id).toSet();
    await prefs.reload();
    final remaining = _read(
      prefs,
    ).where((e) => !drainedIds.contains(e.id)).toList();
    if (remaining.isEmpty) {
      await prefs.remove(prefsKey);
    } else {
      await prefs.setStringList(
        prefsKey,
        remaining.map((e) => jsonEncode(e.toJson())).toList(),
      );
    }
    return drained;
  }

  List<PushPayload> _read(SharedPreferences prefs) {
    final raw = prefs.getStringList(prefsKey) ?? const <String>[];
    final payloads = <PushPayload>[];
    for (final entry in raw) {
      try {
        final decoded = jsonDecode(entry);
        if (decoded is Map) {
          final payload = PushPayload.fromJson(decoded);
          if (payload != null) payloads.add(payload);
        }
      } catch (_) {
        // Skip malformed entries; one bad write must not poison the queue.
      }
    }
    return payloads;
  }
}

/// Top-level FCM background handler. Registered by `PushService.init`
/// via `FirebaseMessaging.onBackgroundMessage`; the plugin persists
/// the callback handle, so after the first registration this also runs
/// when a message wakes a killed app.
///
/// Never throws: a background isolate has no UI to report to, and a
/// throw here would only lose the message. Without a Firebase app
/// (build without google-services.json / plist) it is a no-op.
@pragma('vm:entry-point')
Future<void> hutatsuPushBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
    if (Firebase.apps.isEmpty) return;
    final payload = PushPayload.fromRemoteMessage(message);
    if (payload == null) return;
    await const PushBackgroundQueue().enqueue(payload);
  } catch (_) {
    // Best effort only; the system tray still shows notification
    // messages, and the next foreground/opened delivery re-records.
  }
}
