import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'sync_types.dart';

/// How long a 429 asks the client to wait (audit R12): the
/// `Retry-After` header wins over the old hardcoded 30 s, in both
/// wire forms — delta-seconds (`Retry-After: 120`) and HTTP-date
/// (`Retry-After: Wed, 21 Oct 2015 07:28:00 GMT`). The value is
/// clamped to [1 s, 300 s]: a hostile or broken header must neither
/// hot-loop the queue nor stall the engine's bounded retry sleeper
/// for hours. Missing/unparseable keeps the previous 30 s default.
Duration parseRetryAfter(String? value, {DateTime? now}) {
  const fallback = Duration(seconds: 30);
  final raw = value?.trim();
  if (raw == null || raw.isEmpty) return fallback;
  final seconds = int.tryParse(raw);
  if (seconds != null) {
    return Duration(seconds: seconds.clamp(1, 300));
  }
  final date = _parseHttpDate(raw);
  if (date == null) return fallback;
  final wait = date.difference((now ?? DateTime.now()).toUtc());
  return Duration(seconds: wait.inSeconds.clamp(1, 300));
}

const _httpMonths = {
  'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5, 'Jun': 6,
  'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12,
};

/// IMF-fixdate only (the form servers must generate); anything else
/// is unparseable and falls back. Hand-parsed so this file stays
/// free of `dart:io` (web builds import the transport).
DateTime? _parseHttpDate(String raw) {
  final match = RegExp(
    r'^[A-Za-z]{3}, (\d{2}) ([A-Za-z]{3}) (\d{4}) '
    r'(\d{2}):(\d{2}):(\d{2}) GMT$',
  ).firstMatch(raw);
  if (match == null) return null;
  final month = _httpMonths[match.group(2)];
  if (month == null) return null;
  return DateTime.utc(
    int.parse(match.group(3)!),
    month,
    int.parse(match.group(1)!),
    int.parse(match.group(4)!),
    int.parse(match.group(5)!),
    int.parse(match.group(6)!),
  );
}

/// One applied/conflicted result from `sync_push`, keyed by the
/// mutation id the client sent.
class SyncPushResult {
  const SyncPushResult({
    required this.clientMutationId,
    required this.applied,
    this.version,
    this.serverSeq,
    this.replayed = false,
    this.error,
    this.serverVersion,
    this.serverPayload,
    this.serverDeleted = false,
  });

  final String clientMutationId;
  final bool applied;
  final int? version;
  final int? serverSeq;
  final bool replayed;

  /// Conflict error (`base_version_conflict` / `mutation_id_reused`).
  final String? error;
  final int? serverVersion;
  final Map<String, dynamic>? serverPayload;
  final bool serverDeleted;
}

class SyncPushResponse {
  const SyncPushResponse({required this.results, required this.latestSeq});

  final List<SyncPushResult> results;
  final int latestSeq;
}

class SyncPullResponse {
  const SyncPullResponse({
    required this.items,
    required this.nextCursor,
    required this.hasMore,
  });

  final List<SyncMirrorItem> items;
  final int nextCursor;
  final bool hasMore;
}

/// The wire to the C2 Worker. Implementations throw [SyncException]
/// with stable codes; response bodies and tokens never appear in
/// errors.
abstract interface class SyncTransport {
  Future<SyncPushResponse> push(List<SyncMutation> chunk);
  Future<SyncPullResponse> pull({required int sinceSeq, required int limit});
}

/// jarum137: a numeric wire field is absent/null, a finite num
/// (truncated as before), or malformed. Mistyped values used to
/// throw a raw TypeError from an `as num?` cast and non-finite
/// values (JSON 1e999) a raw UnsupportedError from toInt(); both
/// escaped the engine's SyncException-only handling instead of
/// the invalid_response a malformed success body must be.
int? _intOrNull(Object? value) {
  if (value == null) return null;
  if (value is num && value.isFinite) return value.toInt();
  throw const SyncException('invalid_response');
}

/// HTTP transport to `hutatsu-sync` (`POST /sync/push`,
/// `POST /sync/pull`) carrying the signed-in user's own Supabase
/// access token. The Worker verifies it against the project JWKS
/// and forwards it to the RPCs, so `auth.uid()` stays the identity
/// authority; this client never sends a user id the server trusts.
class HttpSyncTransport implements SyncTransport {
  HttpSyncTransport({
    required Uri baseUrl,
    required String? Function() accessToken,
    http.Client? client,
    Duration timeout = const Duration(seconds: 10),
  }) : _baseUrl = baseUrl,
       _accessToken = accessToken,
       _client = client ?? http.Client(),
       _timeout = timeout;

  final Uri _baseUrl;
  final String? Function() _accessToken;
  final http.Client _client;
  final Duration _timeout;

  @override
  Future<SyncPushResponse> push(List<SyncMutation> chunk) async {
    final body = await _post('/sync/push', {
      'mutations': [for (final m in chunk) m.toWire()],
    });
    final results = body['results'];
    if (body['ok'] != true || results is! List) {
      throw const SyncException('invalid_response');
    }
    return SyncPushResponse(
      latestSeq: _intOrNull(body['latest_seq']) ?? 0,
      // A non-Map entry is a contract break, not a row to drop:
      // silently dropping it would leave that mutation unacked
      // with no error anywhere. Fail closed instead.
      results: [
        for (final raw in results)
          if (raw is Map)
            _parseResult(raw)
          else
            throw const SyncException('invalid_response'),
      ],
    );
  }

  SyncPushResult _parseResult(Map raw) {
    final id = raw['client_mutation_id'];
    final status = raw['status'];
    if (id is! String || (status != 'applied' && status != 'conflict')) {
      throw const SyncException('invalid_response');
    }
    final serverPayload = raw['server_payload'];
    return SyncPushResult(
      clientMutationId: id,
      applied: status == 'applied',
      version: _intOrNull(raw['version']),
      serverSeq: _intOrNull(raw['server_seq']),
      replayed: raw['replayed'] == true,
      error: raw['error'] is String ? raw['error'] as String : null,
      serverVersion: _intOrNull(raw['server_version']),
      serverPayload: serverPayload is Map
          ? serverPayload.map((k, v) => MapEntry('$k', v))
          : null,
      serverDeleted: raw['server_deleted'] == true,
    );
  }

  @override
  Future<SyncPullResponse> pull({
    required int sinceSeq,
    required int limit,
  }) async {
    // Unfiltered on purpose: the cursor is a per-user server_seq, so
    // a collection-filtered pull must never advance it past items of
    // other collections that were not returned.
    final body = await _post('/sync/pull', {
      'since_seq': sinceSeq,
      'limit': limit,
    });
    final items = body['items'];
    final nextCursor = body['next_cursor'];
    if (body['ok'] != true ||
        items is! List ||
        nextCursor is! num ||
        !nextCursor.isFinite) {
      throw const SyncException('invalid_response');
    }
    return SyncPullResponse(
      nextCursor: nextCursor.toInt(),
      hasMore: body['has_more'] == true,
      // A non-Map entry is a contract break, not a row to drop:
      // dropping it while returning nextCursor would advance the
      // cursor past data that was never applied. Fail closed so
      // the cursor stays put and the pull retries.
      items: [
        for (final raw in items)
          if (raw is Map)
            _parseItem(raw)
          else
            throw const SyncException('invalid_response'),
      ],
    );
  }

  SyncMirrorItem _parseItem(Map raw) {
    final collection = raw['collection'];
    final itemId = raw['item_id'];
    final version = raw['version'];
    final seq = raw['server_seq'];
    if (collection is! String ||
        itemId is! String ||
        version is! num ||
        !version.isFinite ||
        seq is! num ||
        !seq.isFinite) {
      throw const SyncException('invalid_response');
    }
    final payload = raw['payload'];
    return SyncMirrorItem(
      collection: collection,
      itemId: itemId,
      payload: payload is Map
          ? payload.map((k, v) => MapEntry('$k', v))
          : null,
      version: version.toInt(),
      serverSeq: seq.toInt(),
      deleted: raw['deleted'] == true,
    );
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> payload,
  ) async {
    final token = _accessToken()?.trim();
    if (token == null || token.isEmpty) {
      throw const SyncException('sign_in_required');
    }
    final http.Response response;
    try {
      response = await _client
          .post(
            _baseUrl.resolve(path),
            headers: {
              'content-type': 'application/json',
              'authorization': 'Bearer $token',
            },
            body: jsonEncode(payload),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const SyncException('online_required');
    } catch (_) {
      // Socket/TLS/client errors: no detail is surfaced (it can
      // carry URLs or headers); the queue retries with backoff.
      throw const SyncException('online_required');
    }
    return switch (response.statusCode) {
      200 => _decodeOk(response.body),
      401 || 403 => throw const SyncException('sign_in_required'),
      400 => throw const SyncException('invalid_request'),
      413 => throw const SyncException('payload_too_large'),
      429 => throw SyncException(
        'sync_unavailable',
        retryAfter: parseRetryAfter(response.headers['retry-after']),
      ),
      502 || 503 || 504 => throw const SyncException('sync_unavailable'),
      _ => throw const SyncException('sync_unavailable'),
    };
  }

  Map<String, dynamic> _decodeOk(String body) {
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } catch (_) {
      throw const SyncException('invalid_response');
    }
    if (decoded is! Map) throw const SyncException('invalid_response');
    var map = decoded.map((k, v) => MapEntry('$k', v));
    // AY1: the canonical wire shape is the flat RPC object
    // ({ok, results|items, ...}). Workers deployed before the
    // flat-contract fix wrap it as {ok:true, data:{...}}; unwrap
    // that legacy envelope so a successful push still acks the
    // queue (and a refusal inside it still maps below) until
    // the Worker deploy lands. A non-Map data is malformed.
    if (map['ok'] == true &&
        map.containsKey('data') &&
        !map.containsKey('results') &&
        !map.containsKey('items')) {
      final data = map['data'];
      if (data is! Map) throw const SyncException('invalid_response');
      map = data.map((k, v) => MapEntry('$k', v));
    }
    if (map['ok'] == false) {
      // The RPC answered a structured refusal through the Worker.
      throw SyncException(switch (map['error']) {
        'sign_in_required' => 'sign_in_required',
        'invalid_request' => 'invalid_request',
        _ => 'sync_unavailable',
      });
    }
    return map;
  }
}
