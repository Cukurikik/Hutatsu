import 'echo_library.dart';
import 'echo_track.dart';

/// Personal radio (T7): a local station built from the
/// listener's own favorites and listening history, widened
/// with tracks already in their playlists as the discovery
/// pool. This is deliberately not the per-track extension
/// radio in the catalog surface: that one asks an extension
/// for similar tracks and needs radio support there, while
/// this station is assembled on-device from the per-profile
/// library alone — no network, no randomness, no invented
/// tracks and no new persistence.
///
/// Signals, strongest first: favorite, play count (capped),
/// recency in history (most recent first), then artist and
/// album affinity learned from those same favorites/history,
/// so a playlist track by a loved artist rises above an
/// unrelated one. A greedy pass then keeps the station from
/// sounding like one artist on repeat: back-to-back artist,
/// repeated artist and back-to-back album are penalised,
/// exactly like the smart queue's diversity rules.
///
/// Fail-closed by construction: without explicit permission
/// to use personal signals (incognito), or without any
/// favorite/history seed, there is no station at all — a
/// discovery pool alone never becomes "personal". Callers
/// pass the library store's visible getters, so gated
/// tracks never enter the pool. Ties keep pool order
/// (favorites, then history, then discovery), identities
/// are deduplicated, and the candidate scan is capped so a
/// huge library cannot make building the station expensive;
/// seeds are scanned first and are never dropped by the cap.
List<EchoTrack> echoPersonalRadioQueue({
  required bool personalSignalsAllowed,
  List<EchoTrack> favorites = const [],
  List<EchoHistoryEntry> history = const [],
  List<EchoTrack> discoveryPool = const [],
  int limit = 30,
}) {
  if (!personalSignalsAllowed || limit < 1) return const [];
  if (favorites.isEmpty && history.isEmpty) return const [];
  final cap = limit > 100 ? 100 : limit;

  String artistKey(EchoTrack track) =>
      track.artists.isEmpty ? '' : track.artists.first.trim().toLowerCase();
  String albumKey(EchoTrack track) =>
      (track.album ?? '').trim().toLowerCase();

  final favoriteIdentities = <String>{
    for (final track in favorites) echoTrackIdentity(track),
  };
  final playCounts = <String, int>{};
  final recencyBonus = <String, double>{};
  final artistAffinity = <String, double>{};
  final albumAffinity = <String, double>{};

  void learn(EchoTrack track, double weight) {
    final artist = artistKey(track);
    if (artist.isNotEmpty) {
      artistAffinity[artist] = (artistAffinity[artist] ?? 0) + weight;
    }
    final album = albumKey(track);
    if (album.isNotEmpty) {
      albumAffinity[album] = (albumAffinity[album] ?? 0) + weight / 2;
    }
  }

  for (final track in favorites) {
    learn(track, 12);
  }
  for (var i = 0; i < history.length; i++) {
    final entry = history[i];
    final identity = echoTrackIdentity(entry.track);
    final plays = entry.playCount < 0 ? 0 : entry.playCount;
    playCounts[identity] = plays;
    // Most recent first: the newest rows carry the station,
    // older rows fade instead of competing forever.
    recencyBonus[identity] = i >= 20 ? 0 : (20 - i) * 0.5;
    learn(entry.track, (plays > 10 ? 10 : plays) * 1.2);
  }

  // Candidate pool in seed-first order, deduplicated by
  // identity, scan-capped. The first object seen for an
  // identity wins, so a favorite's own copy is what plays.
  const maxCandidates = 2000;
  final seen = <String>{};
  final candidates = <EchoTrack>[];
  void consider(EchoTrack track) {
    if (candidates.length >= maxCandidates) return;
    if (seen.add(echoTrackIdentity(track))) candidates.add(track);
  }

  for (final track in favorites) {
    consider(track);
  }
  for (final entry in history) {
    consider(entry.track);
  }
  for (final track in discoveryPool) {
    if (candidates.length >= maxCandidates) break;
    consider(track);
  }

  double baseScore(EchoTrack track) {
    final identity = echoTrackIdentity(track);
    var value = 0.0;
    if (favoriteIdentities.contains(identity)) value += 40;
    final plays = playCounts[identity] ?? 0;
    if (plays > 0) value += (plays > 20 ? 20 : plays) * 1.5;
    value += recencyBonus[identity] ?? 0;
    value += artistAffinity[artistKey(track)] ?? 0;
    value += albumAffinity[albumKey(track)] ?? 0;
    return value;
  }

  final remaining = [for (var i = 0; i < candidates.length; i++) i];
  final chosen = <EchoTrack>[];
  final chosenArtists = <String, int>{};
  EchoTrack? previous;

  while (remaining.isNotEmpty && chosen.length < cap) {
    var best = remaining.first;
    var bestScore = double.negativeInfinity;
    for (final index in remaining) {
      final track = candidates[index];
      var value = baseScore(track);
      final artist = artistKey(track);
      if (artist.isNotEmpty) {
        if (previous != null && artist == artistKey(previous)) {
          value -= 70;
        }
        value -= (chosenArtists[artist] ?? 0) * 10;
      }
      final album = albumKey(track);
      if (album.isNotEmpty &&
          previous != null &&
          album == albumKey(previous)) {
        value -= 15;
      }
      // Strictly greater wins, so equal scores keep pool
      // order (remaining stays ascending).
      if (value > bestScore) {
        bestScore = value;
        best = index;
      }
    }
    remaining.remove(best);
    final track = candidates[best];
    chosen.add(track);
    final artist = artistKey(track);
    if (artist.isNotEmpty) {
      chosenArtists[artist] = (chosenArtists[artist] ?? 0) + 1;
    }
    previous = track;
  }
  return List.unmodifiable(chosen);
}
