import 'dart:convert';

import 'package:hutatsu/core/sync/sync_transport.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

/// In-memory imitation of the C3 `sync_push` / `sync_pull` contract
/// behind the C2 Worker: per-user `server_seq`, idempotent
/// `client_mutation_id` ledger, optimistic `base_version` conflicts,
/// tombstones. Fixture only — no network, no real account.
class FakeSyncServer implements SyncTransport {
  final Map<String, SyncMirrorItem> items = {};
  final Map<String, ({String hash, SyncPushResult result})> _ledger = {};
  int seq = 0;

  /// Every chunk the client sent, in order (wire copies).
  final List<List<Map<String, dynamic>>> pushChunks = [];
  final List<int> pullCursors = [];

  /// Failure injection: the next N pushes/pulls throw [failCode].
  int failNextPushes = 0;
  int failNextPulls = 0;
  String failCode = 'online_required';

  /// When true, push answers omit the last result (unknown outcome).
  bool dropLastResult = false;

  String _hash(SyncMutation m) => jsonEncode(m.toWire());

  @override
  Future<SyncPushResponse> push(List<SyncMutation> chunk) async {
    pushChunks.add([for (final m in chunk) m.toWire()]);
    if (failNextPushes > 0) {
      failNextPushes--;
      throw SyncException(failCode);
    }
    if (chunk.isEmpty || chunk.length > SyncLimits.maxMutationsPerChunk) {
      throw const SyncException('invalid_request');
    }
    final seen = <String>{};
    for (final m in chunk) {
      if (!seen.add(m.key)) throw const SyncException('invalid_request');
      if (m.wireBytes > SyncLimits.maxMutationBytes) {
        throw const SyncException('payload_too_large');
      }
    }
    final results = <SyncPushResult>[];
    for (final m in chunk) {
      final prior = _ledger[m.clientMutationId];
      if (prior != null) {
        if (prior.hash != _hash(m)) {
          results.add(
            SyncPushResult(
              clientMutationId: m.clientMutationId,
              applied: false,
              error: 'mutation_id_reused',
              serverVersion: items[m.key]?.version ?? 0,
              serverSeq: items[m.key]?.serverSeq,
              serverPayload: items[m.key]?.payload,
              serverDeleted: items[m.key]?.deleted ?? false,
            ),
          );
        } else {
          final r = prior.result;
          results.add(
            SyncPushResult(
              clientMutationId: r.clientMutationId,
              applied: r.applied,
              version: r.version,
              serverSeq: r.serverSeq,
              replayed: true,
              error: r.error,
              serverVersion: r.serverVersion,
              serverPayload: r.serverPayload,
              serverDeleted: r.serverDeleted,
            ),
          );
        }
        continue;
      }
      final current = items[m.key];
      final currentVersion = current?.version ?? 0;
      final SyncPushResult result;
      if (m.baseVersion != currentVersion) {
        result = SyncPushResult(
          clientMutationId: m.clientMutationId,
          applied: false,
          error: 'base_version_conflict',
          serverVersion: currentVersion,
          serverSeq: current?.serverSeq,
          serverPayload: current?.payload,
          serverDeleted: current?.deleted ?? false,
        );
      } else {
        seq++;
        final item = SyncMirrorItem(
          collection: m.collection,
          itemId: m.itemId,
          payload: m.deleted ? null : m.payload,
          version: currentVersion + 1,
          serverSeq: seq,
          deleted: m.deleted,
        );
        items[m.key] = item;
        result = SyncPushResult(
          clientMutationId: m.clientMutationId,
          applied: true,
          version: item.version,
          serverSeq: item.serverSeq,
        );
      }
      _ledger[m.clientMutationId] = (hash: _hash(m), result: result);
      results.add(result);
    }
    return SyncPushResponse(
      results: dropLastResult && results.isNotEmpty
          ? results.sublist(0, results.length - 1)
          : results,
      latestSeq: seq,
    );
  }

  @override
  Future<SyncPullResponse> pull({
    required int sinceSeq,
    required int limit,
  }) async {
    pullCursors.add(sinceSeq);
    if (failNextPulls > 0) {
      failNextPulls--;
      throw SyncException(failCode);
    }
    final all = [
      for (final item in items.values)
        if (item.serverSeq > sinceSeq) item,
    ]..sort((a, b) => a.serverSeq.compareTo(b.serverSeq));
    final page = all.take(limit).toList();
    return SyncPullResponse(
      items: page,
      nextCursor: page.isEmpty ? sinceSeq : page.last.serverSeq,
      hasMore: all.length > page.length,
    );
  }

  /// Simulates another device writing directly to the server.
  void otherDeviceUpsert(
    String collection,
    String itemId,
    Map<String, dynamic> payload,
  ) {
    seq++;
    final key = '$collection/$itemId';
    items[key] = SyncMirrorItem(
      collection: collection,
      itemId: itemId,
      payload: payload,
      version: (items[key]?.version ?? 0) + 1,
      serverSeq: seq,
      deleted: false,
    );
  }

  void otherDeviceDelete(String collection, String itemId) {
    seq++;
    final key = '$collection/$itemId';
    items[key] = SyncMirrorItem(
      collection: collection,
      itemId: itemId,
      payload: null,
      version: (items[key]?.version ?? 0) + 1,
      serverSeq: seq,
      deleted: true,
    );
  }
}
