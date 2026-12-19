/// BE11: privacy policy for Supabase Realtime Broadcast.
///
/// Anti-duplication audit (19 Dec 2026): Broadcast already exists
/// for Watch Party only (`watch_room_service.dart`, private channel
/// `party:<code>`, member-scoped realtime RLS from the C2 privacy
/// migration) and Presence already carries identity + generic state
/// only. What was missing is a broadcast payload policy: chat was
/// sender-asserted with only an empty/500-char check, any member
/// could spoof another user's id/name/avatar, there was no rate
/// limit or dedupe, no payload size cap, no forbidden-key guard,
/// and the service layer itself never re-checked the Kids /
/// incognito / identity gate before sending (only the controller
/// did). This module is the pure, tested policy the service now
/// enforces on every send and receive.
///
/// Rules:
/// - Event allowlist: `host_state` and `chat` only.
/// - Serialized payload caps: host_state 1 KiB, chat 4 KiB.
/// - Forbidden keys anywhere in the payload (credentials, contact
///   data, tokens) — broadcast is a room bus, never a secret channel.
/// - Chat strict schema: exact key set, bounded fields, avatar must
///   be empty or https, no control characters, timestamp inside a
///   live window (chat has no history, so stale = replay/spam).
/// - Receiver rate limit + dedupe per sender, bounded memory.
/// True server-side sender stamping still needs a server broadcast
/// path; client-side, outgoing messages are stamped with the gate
/// user id by the service, and receivers drop schema violations.
library;

import 'dart:convert';

import 'model/room_state.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

abstract final class WatchBroadcastPolicy {
  static const Set<String> allowedEvents = {'host_state', 'chat'};
  static const int maxHostStateBytes = 1024;
  static const int maxChatBytes = 4 * 1024;
  static const int maxChatTextLength = 500;
  static const int maxNameLength = 80;
  static const int maxAvatarLength = 512;
  static const int maxUserIdLength = 128;

  /// Chat is live-only: accept timestamps from 10 minutes ago to
  /// 5 minutes ahead (clock skew), drop everything else.
  static const int chatMaxAgeMs = 10 * 60 * 1000;
  static const int chatMaxFutureMs = 5 * 60 * 1000;

  static const Set<String> forbiddenKeys = {
    'token',
    'accesstoken',
    'refreshtoken',
    'password',
    'secret',
    'apikey',
    'authorization',
    'cookie',
    'email',
    'phone',
    'servicerole',
    'anonkey',
  };

  static const int maxPresenceBytes = 2 * 1024;
  static const Set<String> presenceKeys = {
    'userId',
    'name',
    'avatar',
    'state',
    'joinedAt',
    'lastSeenAt',
    'wantsControl',
  };

  static const Set<String> chatKeys = {
    'userId',
    'name',
    'avatar',
    'text',
    'createdAt',
  };

  static int _serializedBytes(Map<String, dynamic> payload) {
    try {
      return utf8.encode(jsonEncode(payload)).length;
    } catch (_) {
      return 1 << 30; // unserializable = oversized = drop
    }
  }

  static bool _hasForbiddenKey(Object? value) {
    if (value is Map) {
      for (final entry in value.entries) {
        if (forbiddenKeys.contains('${entry.key}'.toLowerCase())) return true;
        if (_hasForbiddenKey(entry.value)) return true;
      }
    } else if (value is List) {
      return value.any(_hasForbiddenKey);
    }
    return false;
  }

  /// Generic broadcast gate for any event: allowlisted event name,
  /// size cap, no forbidden keys at any depth.
  static bool payloadAllowed(String event, Map<String, dynamic> payload) {
    if (!allowedEvents.contains(event)) return false;
    final cap = event == 'chat' ? maxChatBytes : maxHostStateBytes;
    if (_serializedBytes(payload) > cap) return false;
    if (_hasForbiddenKey(payload)) return false;
    return true;
  }

  /// Presence payloads: identity + generic state only. Exact key
  /// subset, size cap, no forbidden keys, no title/episode/position
  /// keys ever (they are not in [presenceKeys]).
  static bool presencePayloadAllowed(Map<String, dynamic> payload) {
    if (_serializedBytes(payload) > maxPresenceBytes) return false;
    if (_hasForbiddenKey(payload)) return false;
    return payload.keys.every(presenceKeys.contains);
  }

  static bool _hasControlChars(String s) =>
      s.codeUnits.any((c) => c < 0x20 && c != 0x0A);

  /// Strict chat parse. Returns null for anything malformed,
  /// oversized, stale, or carrying extra/forbidden keys. Unlike
  /// [RoomMessage.fromMap] (lenient, stringifies anything), this
  /// never invents values from wrong-typed fields.
  static RoomMessage? parseChat(
    Map<String, dynamic> payload, {
    required int nowMs,
  }) {
    if (!payloadAllowed('chat', payload)) return null;
    if (!payload.keys.toSet().containsAll(chatKeys) ||
        payload.length != chatKeys.length) {
      return null;
    }
    final userId = payload['userId'];
    final name = payload['name'];
    final avatar = payload['avatar'];
    final text = payload['text'];
    final createdAt = payload['createdAt'];
    if (userId is! String ||
        userId.isEmpty ||
        userId.length > maxUserIdLength) {
      return null;
    }
    if (name is! String || name.length > maxNameLength) return null;
    if (avatar is! String || avatar.length > maxAvatarLength) return null;
    if (avatar.isNotEmpty) {
      final uri = Uri.tryParse(avatar);
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
        return null;
      }
    }
    if (text is! String ||
        text.trim().isEmpty ||
        text.length > maxChatTextLength ||
        _hasControlChars(text)) {
      return null;
    }
    if (createdAt is! int) return null;
    if (createdAt < nowMs - chatMaxAgeMs ||
        createdAt > nowMs + chatMaxFutureMs) {
      return null;
    }
    return RoomMessage(
      userId: UserId(userId),
      name: name,
      avatar: ImageUrl(avatar),
      text: text,
      createdAt: createdAt,
    );
  }

  /// Outgoing chat must be stamped with the sender's own gate id;
  /// the service checks this before broadcast so a client can never
  /// emit chat as somebody else through the app's own code path.
  static bool chatStampValid(RoomMessage m, String gateUserId) =>
      gateUserId.isNotEmpty &&
      m.userId == gateUserId &&
      parseChat(m.toMap(), nowMs: m.createdAt) != null;
}

/// Receiver-side chat flood guard: per-sender sliding window plus
/// exact-duplicate suppression, both with bounded memory so a
/// hostile room member cannot grow local state without limit.
class WatchChatRateLimiter {
  WatchChatRateLimiter({
    this.maxPerWindow = 10,
    this.windowMs = 10000,
    this.maxTrackedSenders = 64,
    this.maxSeenKeys = 512,
  });

  final int maxPerWindow;
  final int windowMs;
  final int maxTrackedSenders;
  final int maxSeenKeys;

  final Map<String, List<int>> _hits = {};
  final Set<String> _seen = {};
  final List<String> _seenOrder = [];

  /// True iff [m] may be shown at [nowMs]: not a duplicate and the
  /// sender is inside the rate window.
  bool accept(RoomMessage m, {required int nowMs}) {
    final key = '${m.userId}|${m.createdAt}|${m.text}';
    if (_seen.contains(key)) return false;
    final hits = _hits.putIfAbsent(m.userId, () => []);
    hits.removeWhere((t) => nowMs - t >= windowMs);
    if (hits.length >= maxPerWindow) return false;
    hits.add(nowMs);
    if (_hits.length > maxTrackedSenders) {
      // Evict the sender with the oldest last hit.
      var oldestKey = _hits.keys.first;
      var oldestAt = 1 << 62;
      _hits.forEach((k, v) {
        final last = v.isEmpty ? 0 : v.last;
        if (last < oldestAt) {
          oldestAt = last;
          oldestKey = k;
        }
      });
      if (oldestKey != m.userId) _hits.remove(oldestKey);
    }
    _seen.add(key);
    _seenOrder.add(key);
    while (_seenOrder.length > maxSeenKeys) {
      _seen.remove(_seenOrder.removeAt(0));
    }
    return true;
  }

  void reset() {
    _hits.clear();
    _seen.clear();
    _seenOrder.clear();
  }
}
