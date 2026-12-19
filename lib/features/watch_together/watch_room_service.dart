import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase/supabase_service.dart';
import '../../core/sync/sync_types.dart';
import 'model/room_state.dart';
import 'watch_broadcast_policy.dart';
import 'sync_math.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Supabase data layer for Watch Together rooms.
///
/// Transport is Realtime Broadcast + Presence on one channel per room
/// (`party:<code>`) — the 4s host beat, the participant roster, and chat are
/// ALL channel messages with zero database writes. The `watch_rooms` row is
/// written only on create / episode-change / pause-stop anchor / host
/// transfer / end (see [updateRoom]). No UI or player knowledge lives here.
class WatchRoomService {
  WatchRoomService(this._sb, {SyncGateState Function()? gate})
    : _gate = gate ?? _closedGate {
    // Subscribing a channel before the websocket is connected leaves its join
    // stuck (this SDK doesn't re-send it on open). So we queue subscribes made
    // while disconnected and flush them here, once the socket is actually up.
    _c.realtime.onOpen(() {
      final pending = List<String>.from(_pendingSubscribe);
      _pendingSubscribe.clear();
      for (final code in pending) {
        _doSubscribe(code);
      }
    });
  }
  final SupabaseService _sb;

  /// BE11: fail-closed privacy gate re-read before every broadcast
  /// send / presence track and on every received chat message.
  /// Defaults closed when unwired: Kids, incognito, guest,
  /// signed-out and unloaded-identity states can neither send nor
  /// receive room broadcast through this service, even if a caller
  /// forgets to gate. The injector wires the shared sync gate.
  final SyncGateState Function() _gate;

  static SyncGateState _closedGate() => const SyncGateState(
    userId: null,
    hasAccessToken: false,
    identityLoaded: false,
    isKids: true,
    incognito: true,
    isGuest: true,
  );

  /// Live gate user id, or null when broadcast is blocked.
  String? get _gateUserId {
    final gate = _gate();
    if (!gate.allowed) return null;
    final userId = gate.userId;
    return (userId == null || userId.isEmpty) ? null : userId;
  }

  SupabaseClient get _c => _sb.client;

  static const _table = 'watch_rooms';

  // ── Channel bookkeeping ──────────────────────────────────────────────────

  final Map<String, RealtimeChannel> _channels = {};
  final Map<String, RoomState> _lastRoom = {};
  final Set<String> _subscribed = {};
  // Channels that have reached SUBSCRIBED, and the presence we want tracked
  // once they do. track() sent before SUBSCRIBED is silently dropped, so the
  // one-shot join track never registered → empty roster ("0 watching").
  final Set<String> _joined = {};
  final Map<String, Map<String, dynamic>> _pendingPresence = {};
  // Channels asked to subscribe while the socket was still connecting — flushed
  // on socket open (see constructor). Avoids the stuck-join described there.
  final List<String> _pendingSubscribe = [];

  /// Returns the shared channel for [code] (creating it on first use). Does
  /// NOT subscribe — callers attach handlers first, then call [_ensureJoined].
  // Private channel: Realtime authorization (RLS on
  // realtime.messages, C2 privacy migration + BE11 delta) restricts
  // broadcast + presence to the room host and joined members. A
  // public channel let anyone who learned a code listen in.
  RealtimeChannel _channelFor(String code) => _channels.putIfAbsent(
    code,
    () => _c.channel(
      'party:$code',
      opts: const RealtimeChannelConfig(private: true),
    ),
  );

  /// Joins the channel exactly once. Subscribes with a status callback so we
  /// track presence only AFTER the channel is SUBSCRIBED (and re-track on
  /// reconnect); tracking earlier is dropped. Primes the socket with the
  /// signed-in user's JWT first so RLS-filtered postgres_changes reach us.
  void _ensureJoined(String code) {
    if (!_subscribed.add(code)) return;
    final ch = _channels[code];
    if (ch == null) return;
    final token = _c.auth.currentSession?.accessToken;
    if (token != null && token.isNotEmpty) {
      unawaited(_c.realtime.setAuth(token));
    }
    if (_c.realtime.isConnected) {
      _doSubscribe(code);
    } else {
      // Socket still connecting → queue; the onOpen flush (constructor) will
      // subscribe once it's actually up, so the join isn't sent into the void.
      _pendingSubscribe.add(code);
      // ignore: invalid_use_of_internal_member
      _c.realtime.connect();
    }
  }

  void _doSubscribe(String code) {
    final ch = _channels[code];
    if (ch == null) return;
    ch.subscribe((status, _) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        _joined.add(code);
        final pending = _pendingPresence[code];
        if (pending != null) ch.track(pending); // flush the join track
      } else {
        _joined.remove(code);
      }
    });
  }

  /// Removes and unsubscribes the channel for [code] (idempotent).
  void closeChannel(String code) {
    final ch = _channels.remove(code);
    _lastRoom.remove(code);
    _subscribed.remove(code);
    _joined.remove(code);
    _pendingPresence.remove(code);
    _pendingSubscribe.remove(code);
    if (ch != null) _c.removeChannel(ch);
  }

  // ── Room mapping ─────────────────────────────────────────────────────────

  Map<String, dynamic> _toRow(RoomState s) => {
    'code': s.code,
    'host_key': s.hostId,
    'status': s.status,
    'content': s.toMap(),
    'host_pos_ms': s.positionMs,
    'host_rate': s.rate,
    'host_playing': s.playing,
  };

  RoomState _fromRow(Map<String, dynamic> row) {
    final content = row['content'];
    final base = RoomState.fromMap({
      if (content is Map) ...content.cast<String, dynamic>(),
      'code': '${row['code'] ?? ''}',
    });
    return base.copyWith(
      status: '${row['status'] ?? base.status}',
      positionMs: (row['host_pos_ms'] as num?)?.toInt() ?? base.positionMs,
      rate: (row['host_rate'] as num?)?.toDouble() ?? base.rate,
      playing: row['host_playing'] as bool? ?? base.playing,
      hostId: HostId('${row['host_key'] ?? base.hostId}'),
    );
  }

  // ── Room CRUD ────────────────────────────────────────────────────────────

  /// Creates a room, retrying with a new code on PK collisions (up to 5x).
  Future<RoomState> createRoom(RoomState initial) async {
    for (var attempt = 0; attempt < 5; attempt++) {
      final code = generateRoomCode(
        DateTime.now().millisecondsSinceEpoch + attempt * 7919,
      );
      final state = RoomState.fromMap({...initial.toMap(), 'code': code});
      try {
        await _c.from(_table).insert(_toRow(state));
        _lastRoom[code] = state;
        return state;
      } on PostgrestException catch (e) {
        if (e.code == '23505') continue; // unique_violation on code — retry
        rethrow;
      }
    }
    throw StateError('could not allocate a room code after 5 attempts');
  }

  /// Returns the room for [code], or null if it does not exist.
  Future<RoomState?> getRoom(String code) async {
    final row = await _c.from(_table).select().eq('code', code).maybeSingle();
    if (row == null) return null;
    final state = _fromRow(row);
    _lastRoom[code] = state;
    return state;
  }

  /// Applies a partial [patch] to the room row (best-effort; errors swallowed
  /// because the next heartbeat/action will retry). Used ONLY for episode
  /// change / pause-stop anchor / host transfer / end — NOT the 4s beat.
  Future<void> updateRoom(String code, Map<String, dynamic> patch) async {
    try {
      await _c.from(_table).update(patch).eq('code', code);
    } catch (_) {
      /* best-effort; next write retries */
    }
  }

  /// The 4s host beat: broadcasts {pos, rate, playing} to room [code] with
  /// ZERO database write. Not part of the original CRUD surface, but needed
  /// so the controller's heartbeat never has to reach into channel internals.
  Future<void> broadcastHostState(
    String code, {
    required int posMs,
    required double rate,
    required bool playing,
  }) async {
    if (_gateUserId == null) return;
    final payload = <String, dynamic>{
      'pos': posMs,
      'rate': rate,
      'playing': playing,
      'at': DateTime.now().millisecondsSinceEpoch,
    };
    if (!WatchBroadcastPolicy.payloadAllowed('host_state', payload)) {
      return;
    }
    final ch = _channelFor(code);
    _ensureJoined(code);
    try {
      await ch.sendBroadcastMessage(event: 'host_state', payload: payload);
    } catch (_) {
      /* best-effort; next beat retries */
    }
  }

  /// Emits a new [RoomState] whenever the host broadcasts a `host_state`
  /// tick or the `watch_rooms` row changes (episode/anchor/status updates).
  /// Seeds with the current row via [getRoom] first.
  Stream<RoomState> watchRoom(String code) {
    late final StreamController<RoomState> controller;

    void emit(RoomState s) {
      _lastRoom[code] = s;
      if (!controller.isClosed) controller.add(s);
    }

    controller = StreamController<RoomState>.broadcast(
      onListen: () async {
        final seed = _lastRoom[code] ?? await getRoom(code);
        if (seed != null) emit(seed);

        _channelFor(code)
          ..onBroadcast(
            event: 'host_state',
            callback: (payload) {
              final cur = _lastRoom[code];
              if (cur == null) return;
              // BE11: strict receiver validation. Wrong-typed or
              // out-of-range host beats are dropped, never cast
              // (a string pos used to throw inside this callback).
              if (!WatchBroadcastPolicy.payloadAllowed(
                'host_state',
                payload,
              )) {
                return;
              }
              final pos = payload['pos'];
              final rate = payload['rate'];
              final playing = payload['playing'];
              final at = payload['at'];
              if (pos is! int || pos < 0 || pos > 24 * 60 * 60 * 1000) {
                return;
              }
              if (rate is! num ||
                  !rate.isFinite ||
                  rate < 0.25 ||
                  rate > 4.0) {
                return;
              }
              if (playing is! bool || at is! int || at <= 0) return;
              emit(
                cur.copyWith(
                  positionMs: pos,
                  playing: playing,
                  rate: rate.toDouble(),
                  updatedAt: at,
                ),
              );
            },
          )
          ..onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: _table,
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'code',
              value: code,
            ),
            callback: (payload) {
              if (payload.newRecord.isEmpty) return;
              emit(_fromRow(payload.newRecord));
            },
          );
        _ensureJoined(code);
      },
    );
    return controller.stream;
  }

  // ── Participants (Presence — no table) ──────────────────────────────────

  /// Tracks [p] in room [code]'s Presence state (create-or-update).
  Future<void> upsertParticipant(String code, RoomParticipant p) async {
    final gateUserId = _gateUserId;
    if (gateUserId == null || p.userId != gateUserId) return;
    if (!WatchBroadcastPolicy.presencePayloadAllowed(p.toMap())) return;
    final ch = _channelFor(code);
    _pendingPresence[code] = p
        .toMap(); // flushed on SUBSCRIBED (see _ensureJoined)
    _ensureJoined(code);
    if (_joined.contains(code)) {
      try {
        await ch.track(p.toMap());
      } catch (_) {
        /* best-effort; next beat/track retries */
      }
    }
  }

  /// Untracks [userId] from room [code]'s Presence state (self-removal only —
  /// Presence has no notion of removing a peer).
  Future<void> removeParticipant(String code, UserId userId) async {
    _pendingPresence.remove(code);
    final ch = _channels[code];
    if (ch == null) return;
    try {
      await ch.untrack();
    } catch (_) {}
  }

  /// Returns the current Presence roster for room [code].
  Future<List<RoomParticipant>> listParticipants(String code) async {
    final ch = _channels[code];
    if (ch == null) return const [];
    try {
      return ch
          .presenceState()
          .expand((s) => s.presences)
          .map((p) => RoomParticipant.fromMap(p.payload))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Emits a void tick whenever the Presence roster for room [code] changes
  /// (sync/join/leave). Caller should re-call [listParticipants] on each tick.
  Stream<void> watchParticipants(String code) {
    late final StreamController<void> controller;
    controller = StreamController<void>.broadcast(
      onListen: () {
        final ch = _channelFor(code);
        void tick() {
          if (!controller.isClosed) controller.add(null);
        }

        ch
          ..onPresenceSync((_) => tick())
          ..onPresenceJoin((_) => tick())
          ..onPresenceLeave((_) => tick());
        _ensureJoined(code);
      },
    );
    return controller.stream;
  }

  // ── Messages (Broadcast — no table, live-only) ──────────────────────────

  /// Broadcasts a chat message [m] to room [code]. No history is persisted.
  Future<void> sendMessage(String code, RoomMessage m) async {
    final ch = _channelFor(code);
    _ensureJoined(code);
    try {
      final gateUserId = _gateUserId;
      if (gateUserId == null ||
          !WatchBroadcastPolicy.chatStampValid(m, gateUserId)) {
        throw StateError('broadcast gate closed');
      }
      await ch.sendBroadcastMessage(event: 'chat', payload: m.toMap());
    } catch (_) {
      // Chat keeps no history, so a dropped send leaves nothing behind at all
      // and the sender assumes the room saw it.
      ErrorReporting.showError('Message not sent');
    }
  }

  /// Chat is live-only by design (Broadcast has no history) — always empty.
  Future<List<RoomMessage>> recentMessages(String code, {int limit = 50}) =>
      Future.value(const []);

  /// Emits each chat message broadcast to room [code] in real time.
  Stream<RoomMessage> watchMessages(String code) {
    late final StreamController<RoomMessage> controller;
    controller = StreamController<RoomMessage>.broadcast(
      onListen: () {
        final ch = _channelFor(code);
        final limiter = WatchChatRateLimiter();
        ch.onBroadcast(
          event: 'chat',
          callback: (payload) {
            if (controller.isClosed) return;
            // Kids/incognito/guest/unloaded identity receive no
            // room chat either; re-checked per message so a mode
            // switch mid-room stops delivery immediately.
            if (_gateUserId == null) return;
            final nowMs = DateTime.now().millisecondsSinceEpoch;
            final message = WatchBroadcastPolicy.parseChat(
              payload,
              nowMs: nowMs,
            );
            if (message == null) return;
            if (!limiter.accept(message, nowMs: nowMs)) return;
            controller.add(message);
          },
        );
        _ensureJoined(code);
      },
    );
    return controller.stream;
  }
}
