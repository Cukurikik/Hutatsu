import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:hutatsu/core/network/network_client.dart';
import 'package:flutter/foundation.dart';

import '../async/single_flight.dart';
import '../models/episode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// A provider flag stays usable when the metadata lookup is unavailable.
bool isFillerEpisode(
  Episode episode,
  Set<int> fillerEps, {
  int? fallbackNumber,
}) => episode.filler || fillerEps.contains(episode.number ?? fallbackNumber);

/// Next episode index when advancing. When [autoSkipFiller] is on and
/// the source or metadata marks an episode as filler, skips consecutive fillers, but
/// never strands the user (if everything left is filler, returns [currentIndex]
/// + 1). Returns null when there is no next episode.
///
/// Used for both autoplay and the Next control when the pref is on; pick a
/// specific episode from the list to still play filler.
int? nextAutoplayIndex({
  required int currentIndex,
  required List<Episode> episodes,
  required Set<int> fillerEps,
  required bool autoSkipFiller,
}) {
  final immediate = currentIndex + 1;
  if (immediate >= episodes.length) return null;
  // Listed by the catalogue, but nothing has it yet — an episode that has not
  // aired is not a next episode. Advancing to it hands the viewer a button
  // that can only fail, and autoplay would roll into a dead end at the end of
  // every season currently airing. See [Episode.unavailable].
  if (!episodes[immediate].available) return null;
  if (!autoSkipFiller) return immediate;
  var target = immediate;
  while (target < episodes.length &&
      isFillerEpisode(episodes[target], fillerEps)) {
    target++;
  }
  // Skipping filler must not skip INTO something unplayable either.
  if (target >= episodes.length || !episodes[target].available) {
    return immediate;
  }
  return target;
}

/// Fetches filler episode numbers by MyAnimeList ID from Tenrai.
class FillerService {
  FillerService._(this._dio);

  @visibleForTesting
  FillerService.withClient(this._dio);

  static final FillerService instance = FillerService._(
    NetworkClientProfile.filler.create(),
  );

  final Dio _dio;

  final Map<int, Set<int>> _cache = {};
  final _inflight = SingleFlight<int, Set<int>>();

  /// Returns known filler episode numbers. Only complete responses are cached.
  Future<Set<int>> fillerEpisodes(MalId malId) {
    final cached = _cache[malId];
    if (cached != null) return Future.value(cached);
    return _inflight.run(malId, () => _fetch(malId));
  }

  /// Warm the in-memory cache without a network call (tests).
  @visibleForTesting
  void debugSeedCache(MalId malId, Set<int> fillers) {
    _cache[malId] = fillers;
  }

  /// Drop the in-memory cache (tests).
  @visibleForTesting
  void debugClearCache() {
    _cache.clear();
    _inflight.clear();
  }

  /// Synchronous peek of a warm cache entry (null if not fetched yet).
  Set<int>? peekCache(MalId malId) => _cache[malId];

  Future<Set<int>> _fetch(MalId malId) async {
    final fillers = <int>{};
    try {
      var page = 1;
      while (page <= 20) {
        // hard cap: 20 pages (2000 eps) so a bad id can't loop
        final resp = await _dio.get<dynamic>(
          'https://api.tenrai.org/v1/anime/$malId/episodes',
          queryParameters: {'page': page, 'filler': true},
        );
        // Dio may hand back a parsed Map OR a raw JSON String — handle both.
        final raw = resp.data;
        final body = raw is Map
            ? raw
            : (raw is String ? jsonDecode(raw) as Map : const {});
        final data = body['data'];
        final pagination = body['pagination'];
        // last_visible_page is a page count, not a measurement: an
        // integral double (as JSON numbers may arrive) is the same
        // count, while a fractional or mistyped value must not be
        // truncated or parsed into a page count it never stated.
        // Rejecting the integral double here would break before the
        // rows are read, losing every valid row and page and leaving
        // the result uncached on every lookup.
        final rawLast =
            pagination is Map ? pagination['last_visible_page'] : null;
        final last = switch (rawLast) {
          int v => v,
          double v when v.isFinite && v == v.truncateToDouble() => v.toInt(),
          _ => null,
        };
        if (data is! List || last == null || last < 0) break;
        for (final e in data) {
          if (e is Map && e['filler'] == true) {
            // mal_id is an episode identity, not a measurement: a
            // mistyped row (string/bool/list from a raw remote row)
            // must drop alone instead of throwing a cast into the
            // outer catch and losing every valid row and page with
            // it, and a fractional value truncated with toInt()
            // would mark a different episode as filler. Only a
            // positive int (or an integral double, as JSON numbers
            // may arrive) is an identity.
            final rawId = e['mal_id'];
            final n = switch (rawId) {
              int v => v,
              double v when v.isFinite && v == v.truncateToDouble() =>
                v.toInt(),
              _ => null,
            };
            if (n != null && n > 0) fillers.add(n);
          }
        }
        if (page >= last) {
          return _cache[malId] = Set.unmodifiable(fillers);
        }
        page++;
        // Space pages to stay within Tenrai's public per-minute limit.
        await Future<void>.delayed(const Duration(milliseconds: 550));
      }
    } catch (_) {
      // Partial results help this view without hiding the failure in cache.
    }
    return fillers;
  }
}
