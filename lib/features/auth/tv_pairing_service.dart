import 'dart:convert';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase/supabase_service.dart';
import '../../core/tracker/relay/tracker_relay_crypto.dart';

/// Result of a TV-side poll.
class PairPoll {
  const PairPoll.pending()
      : approved = false,
        expired = false,
        appSecret = null,
        trackerBlob = null;
  const PairPoll.expired()
      : approved = false,
        expired = true,
        appSecret = null,
        trackerBlob = null;
  const PairPoll.approved(this.appSecret, this.trackerBlob)
      : approved = true,
        expired = false;
  final bool approved;

  /// The server considers the code lapsed (can fire before the TV's own timer
  /// when the device clock is off). Flip the screen to "timed out".
  final bool expired;
  final String? appSecret;
  final String? trackerBlob;
}

/// S115 jarum115: one fail-closed definition for text fields in
/// `pair-tv` payloads. Only a trimmed non-empty String survives;
/// anything else (num/bool/Map/List/blank) is null. The raw
/// `as String?` casts threw TypeError on a malformed optional
/// trackerBlob and destroyed delivery of a valid appSecret (and
/// vice versa for trackers-only pairing) after the server had
/// already consumed the pairing row, so the TV kept polling a
/// dead code until expiry.
String? pairTextOrNull(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

/// Parse one `pair-tv` poll payload into a [PairPoll].
PairPoll pairPollFromData(Map<String, dynamic> data) {
  if (data['error'] == 'expired') return const PairPoll.expired();
  if (data['ok'] != true || data['status'] != 'approved') {
    return const PairPoll.pending();
  }
  return PairPoll.approved(
    pairTextOrNull(data['appSecret']),
    pairTextOrNull(data['trackerBlob']),
  );
}

/// S118 jarum118: one fail-closed definition for the raw
/// `pair-tv` invoke payload. A Map keeps only String keys;
/// a String must decode to a JSON object. Anything else
/// (JSON array/num/null, invalid JSON, other types) is an
/// empty map — the old `(jsonDecode(d) as Map)` cast threw
/// TypeError/FormatException, leaving approve's _busy stuck
/// (no catch in pair_tv_screen) and poll rethrowing a
/// non-FunctionException. Empty reads as not-ok/pending,
/// the same fail-closed shape as a missing payload.
Map<String, dynamic> pairInvokeDataOrEmpty(Object? data) {
  final Object? decoded;
  if (data is Map) {
    decoded = data;
  } else if (data is String && data.trim().isNotEmpty) {
    try {
      decoded = jsonDecode(data);
    } catch (_) {
      return const {};
    }
  } else {
    return const {};
  }
  if (decoded is! Map) return const {};
  return {
    for (final e in decoded.entries)
      if (e.key is String) e.key as String: e.value,
  };
}

/// TV ↔ phone device pairing over Supabase (Netflix/Hotstar "activate" pattern).
///
/// The signed-OUT TV registers a `pending` `tv_pairings` row (RLS permits a
/// pending insert and nothing else), shows a QR + short code, and polls the
/// `pair-tv` Edge Function until the signed-in phone approves — then trades the
/// minted one-time token for a real session via [completeSignIn]. Reads of the
/// login secret are gated by the TV-generated `tv_secret`, so seeing the code
/// alone can't steal the session.
class TvPairingService {
  TvPairingService(this._sb);
  final SupabaseService _sb;

  SupabaseClient get _c => _sb.client;
  static const _pairTtlMs = 5 * 60 * 1000; // 5 minutes

  // ── TV side ────────────────────────────────────────────────────────────────

  /// Register a pending pairing. Returns the human code (also embedded in the
  /// QR) and the TV-only secret that gates collecting the login token in [poll].
  Future<({String code, String tvSecret, String nonce})> startPairing(
      String deviceName) async {
    final code = _randomCode(8);
    final tvSecret = _randomToken(32);
    final nonce = TrackerRelayCrypto.newNonce();
    await _c.from('tv_pairings').insert({
      'code': code,
      'tv_secret': tvSecret,
      'status': 'pending',
      'device_name': deviceName,
      'expires_at': DateTime.now().millisecondsSinceEpoch + _pairTtlMs,
    });
    return (code: code, tvSecret: tvSecret, nonce: nonce);
  }

  /// Poll for approval. Pending until the phone approves; then the minted
  /// one-time `appSecret` (a token hash) + optional tracker blob.
  Future<PairPoll> poll(String code, String tvSecret) async {
    final Map<String, dynamic> data;
    try {
      data = await _invoke({'action': 'poll', 'code': code, 'tvSecret': tvSecret});
    } on FunctionException catch (e) {
      // The Edge Function answers 410 once the code lapses — surface it so the
      // screen flips to "expired" instead of polling a dead code forever. Other
      // errors are transient (network / not-yet-approved) — keep polling.
      final details = e.details;
      if (e.status == 410 ||
          (details is Map && details['error'] == 'expired')) {
        return const PairPoll.expired();
      }
      rethrow;
    }
    return pairPollFromData(data);
  }

  /// Exchange the minted token hash for a real session — no email needed, the
  /// token hash carries the identity. Returns null on success, else a short
  /// message to surface on-screen.
  Future<String?> completeSignIn(String appSecret) async {
    try {
      final res = await _c.auth.verifyOTP(tokenHash: appSecret, type: OtpType.magiclink);
      if (res.session != null && _c.auth.currentUser != null) return null;
      return "Couldn't complete sign-in. Get a new code and try again.";
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return "Couldn't complete sign-in. Get a new code and try again.";
    }
  }

  // ── Phone side ───────────────────────────────────────────────────────────────

  /// The TV's device name for a pending code, so the user sees what they approve.
  /// null if not found / expired.
  Future<String?> lookup(String code) async {
    try {
      final data = await _invoke({'action': 'info', 'code': _norm(code)});
      return data['ok'] == true ? pairTextOrNull(data['deviceName']) : null;
    } catch (_) {
      return null;
    }
  }

  /// Approve the pairing (signed-in phone). The Edge Function reads the phone's
  /// identity from the auth header the client attaches automatically.
  Future<bool> approve(String code,
      {String? trackerBlob, bool trackersOnly = false}) async {
    final data = await _invoke({
      'action': 'approve',
      'code': _norm(code),
      'trackerBlob': ?trackerBlob,
      if (trackersOnly) 'trackersOnly': true,
    });
    return data['ok'] == true;
  }

  // ── helpers ──────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    final res = await _c.functions.invoke('pair-tv', body: body);
    return pairInvokeDataOrEmpty(res.data);
  }

  static String _norm(String code) => code.trim().toUpperCase();

  static final _rng = Random.secure();
  // No 0/O/1/I — a code the user may read off the screen and type on a phone.
  static const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  String _randomCode(int n) => String.fromCharCodes(
        List.generate(n, (_) => _alphabet.codeUnitAt(_rng.nextInt(_alphabet.length))),
      );
  String _randomToken(int n) =>
      base64Url.encode(List<int>.generate(n, (_) => _rng.nextInt(256))).substring(0, n);
}
