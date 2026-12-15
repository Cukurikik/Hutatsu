import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'discord_config.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'discord_presence.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';

/// Minimal Discord Gateway (v10) client for setting a user's Rich Presence.
/// Connects, IDENTIFYs with the OAuth Bearer token, heartbeats and pushes
/// presence (op 3). Auto-reconnects on drop / zombie connection. This is a
/// "self presence" client — it does not read events beyond what's needed.
///
/// The token is the OAuth access token prefixed with `Bearer` (the Social
/// Layer path — never a user token). When the gateway rejects the session
/// (op 9) it calls [onAuthFailure] so the owner can refresh and rotate the
/// token on the live socket via [updateToken] instead of reconnecting blind.
class DiscordGateway {
  DiscordGateway(this._token, {this.onAuthFailure, AppId? applicationId})
      : applicationId = applicationId ?? DiscordConfig.applicationId;
  String _token;
  final AppId applicationId;
  final Future<void> Function()? onAuthFailure;

  WebSocketChannel? _ch;
  StreamSubscription<dynamic>? _sub;
  Timer? _heartbeat;
  int? _seq;
  bool _acked = true;
  bool _ready = false;
  bool _closed = false;

  /// Latest presence to (re)apply once READY / after a reconnect. null = clear.
  DiscordActivity? _pending;
  String _pendingStatus = 'online';

  void connect() {
    _closed = false;
    _open();
  }

  void _open() {
    _cleanupSocket();
    _ready = false;
    ErrorReporting.debug('gateway opening ${DiscordConfig.gatewayUrl}', context: 'discord');
    try {
      _ch = WebSocketChannel.connect(Uri.parse(DiscordConfig.gatewayUrl));
      _sub = _ch!.stream.listen(
        _onMessage,
        onDone: _onDone,
        onError: (e, st) {
          ErrorReporting.debug('gateway socket error: $e', context: 'discord');
          _onDone();
        },
        cancelOnError: true,
      );
    } catch (e) {
      ErrorReporting.debug('gateway connect failed: $e', context: 'discord');
      _scheduleReconnect();
    }
  }

  void _onMessage(dynamic raw) {
    Map<String, dynamic> msg;
    try {
      msg = jsonDecode(raw as String) as Map<String, dynamic>;
    } catch (e) {
      ErrorReporting.debug('gateway bad json: $e', context: 'discord');
      return;
    }
    if (msg['s'] != null) _seq = (msg['s'] as num).toInt();
    switch (msg['op'] as int?) {
      case 10: // HELLO
        final interval =
            ((msg['d'] as Map)['heartbeat_interval'] as num).toInt();
        ErrorReporting.debug('gateway HELLO heartbeat=${interval}ms — identifying', context: 'discord');
        _startHeartbeat(interval);
        _identify();
      case 11: // heartbeat ACK
        _acked = true;
      case 1: // server requested a heartbeat
        _sendHeartbeat();
      case 7: // must reconnect
        ErrorReporting.debug('gateway requested reconnect (op 7)', context: 'discord');
        _reconnect();
      case 9: // invalid session
        ErrorReporting.debug('gateway invalid session (op 9) — token/identify rejected', context: 'discord');
        unawaited(_onInvalidSession());
        return;
      case 0: // dispatch
        final t = msg['t'] as String?;
        if (t == 'READY') {
          _ready = true;
          final user = (msg['d'] as Map?)?['user'] as Map?;
          final name = user?['username'] ?? user?['global_name'] ?? '?';
          ErrorReporting.debug('gateway READY as $name — pushing presence', context: 'discord');
          _sendPresence(_pending, _pendingStatus);
        }
    }
  }

  void _identify() {
    ErrorReporting.debug('gateway IDENTIFY', context: 'discord');
    _send({
      'op': 2,
      'd': {
        'token': _token,
        'capabilities': 0,
        'properties': {
          'os': 'Android',
          'browser': 'Discord Android',
          'device': DiscordConfig.appName,
        },
        'presence': {
          'status': 'online',
          'since': 0,
          'activities': [],
          'afk': false,
        },
        'compress': false,
      },
    });
  }

  /// Set (or clear, with null) the presence. Buffered until READY.
  void setPresence(DiscordActivity? activity, {String status = 'online'}) {
    _pending = activity;
    _pendingStatus = status;
    if (_ready) {
      _sendPresence(activity, status);
    } else {
      ErrorReporting.debug(
        'presence queued until READY: ${activity == null ? "clear" : "type=${activity.type} ${activity.name}"}', context: 'discord',
      );
    }
  }

  /// Push an empty activity list, wait for the frame to flush, then drop the
  /// socket. Closing without this leaves the last Rich Presence on the profile.
  Future<void> clearThenClose() async {
    if (_closed) return;
    setPresence(null, status: _pendingStatus);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await close();
  }

  void _sendPresence(DiscordActivity? a, String status) {
    ErrorReporting.debug(
      a == null
          ? '[discord] sending presence clear'
          : '[discord] sending presence type=${a.type} name="${a.name}" '
              'details=${a.details} start=${a.startMs} end=${a.endMs}',
    );
    _send({
      'op': 3,
      'd': discordPresenceUpdate(a, applicationId, status: status),
    });
  }

  void _startHeartbeat(int intervalMs) {
    _heartbeat?.cancel();
    _acked = true;
    _heartbeat = Timer.periodic(Duration(milliseconds: intervalMs), (_) {
      if (!_acked) {
        ErrorReporting.debug('gateway heartbeat missed — reconnecting', context: 'discord');
        _reconnect();
        return;
      }
      _sendHeartbeat();
    });
  }

  /// Session rejected: let the owner refresh first (it rotates the token on
  /// this socket); a blind reconnect with a dead token just loops op 9.
  Future<void> _onInvalidSession() async {
    if (onAuthFailure != null) {
      await onAuthFailure!();
      if (_closed) return;
      // Owner logged out (gateway dropped) or rotated the token (socket
      // resumed) — either way nothing more to do here.
      if (_gatewayDropped()) return;
    }
    _reconnect();
  }

  bool _gatewayDropped() => _closed || _ch == null;

  /// Swap the credential on the live connection (post-refresh) without the
  /// reconnect storm.
  void updateToken(String token) {
    _token = token;
    ErrorReporting.debug('gateway token rotated — re-identifying', context: 'discord');
    _reconnect();
  }

  void _sendHeartbeat() {
    _acked = false;
    _send({'op': 1, 'd': _seq});
  }

  void _send(Map<String, dynamic> data) {
    try {
      _ch?.sink.add(jsonEncode(data));
    } catch (e) {
      ErrorReporting.debug('gateway send failed: $e', context: 'discord');
    }
  }

  void _onDone() {
    ErrorReporting.debug(
      '[discord] gateway socket closed code=${_ch?.closeCode} '
      'ready=$_ready closed=$_closed',
    );
    if (!_closed) _scheduleReconnect();
  }

  void _scheduleReconnect() {
    _cleanupSocket();
    if (_closed) return;
    ErrorReporting.debug('gateway reconnect in 5s', context: 'discord');
    Future<void>.delayed(const Duration(seconds: 5), () {
      if (!_closed) _open();
    });
  }

  void _reconnect() {
    if (_closed) return;
    _open();
  }

  void _cleanupSocket() {
    _heartbeat?.cancel();
    _heartbeat = null;
    _sub?.cancel();
    _sub = null;
    try {
      _ch?.sink.close();
    } catch (_) {}
    _ch = null;
    _ready = false;
  }

  Future<void> close() async {
    _closed = true;
    _cleanupSocket();
    _pending = null;
  }
}
