import 'echo_library.dart';
import 'echo_track.dart';

/// Smart queue ordering (local, deterministic).
///
/// Reorders only the upcoming entries the listener already
/// queued: favorites and often-played tracks rise, while a
/// duplicate of the track now playing, back-to-back tracks
/// by the same artist/album, and repeats of an identity
/// already placed are pushed later. No randomness, no
/// network, no new persistence and no invented tracks: the
/// result is always a permutation of [upcoming] indices,
/// ties keep the listener's original order, and unshuffle
/// restores the source order because the player keeps it.
///
/// Signals are supplied by the caller from the existing
/// per-profile library (favorites + listening history),
/// already gate-filtered there; under incognito the caller
/// passes no signals at all, so ordering falls back to
/// artist/album diversity over the visible queue alone.
List<int> echoSmartQueueOrder(
  List<EchoTrack> upcoming, {
  EchoTrack? current,
  Set<String> favoriteIdentities = const {},
  Map<String, int> playCounts = const {},
}) {
  // Every credited artist counts for diversity, not only
  // the first: a co-artist repeat is still a same-artist
  // run. Normalized and deduplicated, so a track listing
  // the same artist twice is not penalised twice.
  Set<String> artistKeys(EchoTrack track) => {
    for (final artist in track.artists)
      if (artist.trim().isNotEmpty) artist.trim().toLowerCase(),
  };
  String albumKey(EchoTrack track) =>
      (track.album ?? '').trim().toLowerCase();

  final remaining = [for (var i = 0; i < upcoming.length; i++) i];
  final chosen = <int>[];
  final chosenIdentities = <String>{};
  final chosenArtists = <String, int>{};
  var previous = current;

  double score(int index) {
    final track = upcoming[index];
    final identity = echoTrackIdentity(track);
    var value = 0.0;
    if (favoriteIdentities.contains(identity)) value += 40;
    final plays = playCounts[identity] ?? 0;
    if (plays > 0) value += (plays > 20 ? 20 : plays) * 1.5;
    if (current != null && identity == echoTrackIdentity(current)) {
      value -= 60;
    }
    if (chosenIdentities.contains(identity)) value -= 25;
    final artists = artistKeys(track);
    if (artists.isNotEmpty) {
      if (previous != null &&
          artists.intersection(artistKeys(previous)).isNotEmpty) {
        value -= 35;
      }
      for (final artist in artists) {
        value -= (chosenArtists[artist] ?? 0) * 8;
      }
    }
    final album = albumKey(track);
    if (album.isNotEmpty &&
        previous != null &&
        album == albumKey(previous)) {
      value -= 15;
    }
    return value;
  }

  while (remaining.isNotEmpty) {
    var best = remaining.first;
    var bestScore = score(best);
    for (final index in remaining.skip(1)) {
      final value = score(index);
      // Strictly greater wins, so equal scores keep the
      // listener's original order (remaining is ascending).
      if (value > bestScore) {
        best = index;
        bestScore = value;
      }
    }
    remaining.remove(best);
    chosen.add(best);
    final track = upcoming[best];
    chosenIdentities.add(echoTrackIdentity(track));
    for (final artist in artistKeys(track)) {
      chosenArtists[artist] = (chosenArtists[artist] ?? 0) + 1;
    }
    previous = track;
  }
  return chosen;
}
