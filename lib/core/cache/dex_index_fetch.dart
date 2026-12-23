import 'dart:convert';

import 'package:dio/dio.dart';

import '../locator/service_locator.dart' show sl;
import 'index_cache.dart';

/// Ronde 55: one cached fetch chain for the DEX index family
/// (Aniyomi, Mihon, Tsundoku, IReader).
///
/// Candidates arrive grouped by file (`index.pb`, then
/// `index.json`, then `index.min.json`), each group direct-first
/// then mirrors — exactly the pre-ronde-55 walk. Every candidate
/// URL is its own [IndexCache] entry (12h TTL, ETag/304,
/// stale-on-error), so a fresh index makes zero requests and an
/// offline refresh serves the saved body instead of failing.
///
/// Fallthrough rules preserve the old semantics:
/// * unreachable / 404 / non-2xx candidate → next candidate;
/// * `index.pb` that will not decode or holds nothing → next
///   file group (it is only a mirror of `index.json`);
/// * reachable JSON that will not parse → the parse error
///   propagates (a schema change must be seen), unless a good
///   cached body exists, which the cache serves stale instead;
/// * a stale body whose refresh failed for any reason other
///   than 404/410 is served immediately — walking every mirror
///   of a dead host is the network flood ronde 55 removes. A
///   404/410 stale body is kept as the last-resort fallback
///   while the remaining candidates get their chance.
class DexIndexFetchException implements Exception {
  const DexIndexFetchException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => message;
}

typedef DexIndexCandidate = ({String url, bool isPb});

Future<List<T>> fetchDexIndex<T>({
  required String ecosystem,
  required String repoBaseUrl,
  required List<List<DexIndexCandidate>> candidateGroups,
  required List<T> Function(List<int> bytes, bool isPb) parse,
  bool force = false,
  IndexCache? indexCache,
  IndexFetcher? fetcher,
}) async {
  final cache = indexCache ?? IndexCache.shared;
  final transport = fetcher ?? dioIndexFetcher(dio: sl<Dio>(), blockPrivateHosts: true, extra: const {'hutatsu.indexCache': true});
  Object? lastError;
  List<T>? staleFallback;

  for (final group in candidateGroups) {
    var groupExhausted = false;
    for (final candidate in group) {
      if (groupExhausted) break;
      final uri = Uri.tryParse(candidate.url);
      if (uri == null || uri.host.isEmpty) continue;
      // A cached body the current parser rejects (schema moved
      // under it) is evicted and re-fetched once, forced.
      for (var attempt = 0; attempt < 2; attempt++) {
        List<T>? validated;
        List<int>? validatedBytes;
        IndexCacheResult result;
        try {
          result = await cache.getOrFetch(
            ecosystem: ecosystem,
            url: uri,
            ttl: IndexCacheTtl.dexIndex,
            force: force || attempt == 1,
            fetcher: transport,
            validate: (bytes) {
              final entries = parse(bytes, candidate.isPb);
              if (entries.isEmpty) return false;
              validated = entries;
              validatedBytes = bytes;
              return true;
            },
          );
        } catch (e) {
          lastError = e;
          if (candidate.isPb && e is! IndexCacheException) {
            // Undecodable pb: give up on this file, try the JSON.
            groupExhausted = true;
          } else if (!candidate.isPb &&
              e is! IndexCacheException &&
              e is! DioException) {
            // Reachable JSON that will not parse is a schema
            // change; surface it instead of hiding behind a stub.
            // (With a good cached body the cache returns stale
            // above and never reaches here.)
            if (staleFallback == null) rethrow;
          }
          break;
        }
        List<T> entries;
        try {
          entries = identical(result.bytes, validatedBytes) && validated != null
              ? validated!
              : parse(result.bytes, candidate.isPb);
        } catch (e) {
          lastError = e;
          if (attempt == 0 && result.fromCache) {
            await cache.evict(ecosystem, uri);
            continue;
          }
          if (candidate.isPb) {
            groupExhausted = true;
            break;
          }
          if (staleFallback == null) rethrow;
          break;
        }
        if (entries.isEmpty) {
          lastError = 'index held no extensions';
          if (attempt == 0 && result.fromCache) {
            await cache.evict(ecosystem, uri);
            continue;
          }
          if (candidate.isPb) groupExhausted = true;
          break;
        }
        if (result.isStale &&
            (result.errorStatus == 404 || result.errorStatus == 410)) {
          // This file is gone; a later candidate may still be
          // alive. Keep the stale body as the honest fallback.
          staleFallback ??= entries;
          break;
        }
        cache.recordRepoStatus(ecosystem, repoBaseUrl, result.freshness);
        return entries;
      }
    }
  }

  if (staleFallback != null) {
    cache.recordRepoStatus(
      ecosystem,
      repoBaseUrl,
      IndexCacheFreshness.stale,
    );
    return staleFallback;
  }
  throw DexIndexFetchException(
    "couldn't read this repo's index",
    lastError,
  );
}

/// Decodes a JSON index body for the DEX parsers, which take text.
String dexIndexText(List<int> bytes) => utf8.decode(bytes);
