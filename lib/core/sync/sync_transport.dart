import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'sync_types.dart';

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
      latestSeq: (body['latest_seq'] as num?)?.toInt() ?? 0,
      results: [
        for (final raw in results)
          if (raw is Map) _parseResult(raw),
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
      version: (raw['version'] as num?)?.toInt(),
      serverSeq: (raw['server_seq'] as num?)?.toInt(),
      replayed: raw['replayed'] == true,
      error: raw['error'] is String ? raw['error'] as String : null,
      serverVersion: (raw['server_version'] as num?)?.toInt(),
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
    if (body['ok'] != true || items is! List || nextCursor is! num) {
      throw const SyncException('invalid_response');
    }
    return SyncPullResponse(
      nextCursor: nextCursor.toInt(),
      hasMore: body['has_more'] == true,
      items: [
        for (final raw in items)
          if (raw is Map) _parseItem(raw),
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
        seq is! num) {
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
      429 => throw const SyncException(
        'sync_unavailable',
        retryAfter: Duration(seconds: 30),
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
    final map = decoded.map((k, v) => MapEntry('$k', v));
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
