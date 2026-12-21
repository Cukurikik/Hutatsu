import '../network/public_https_url.dart';
import 'echo_index.dart';
import 'echo_track.dart';

/// Catalog + Radio surface for Echo music extensions
/// (pilihan 18, ronde 78). The bridge returns the FIRST page
/// of an extension's home feed / detail / radio as shelves of
/// entities; Dart re-validates everything before it can be
/// shown or acted on:
///
///  * caps: 20 shelves, 50 entities per shelf, 200 entities
///    (or detail/radio tracks) in total, first page only;
///  * every entity's opaque payload is capped at 64 KiB of
///    JSON, deep-sanitised, and bound to its extension key,
///    its id and its explicit state — a payload that claims a
///    different id, or explicit content under a clean label,
///    is dropped, never repaired;
///  * explicit state is three-valued. Album and Track carry
///    a real flag; Artist, Playlist and Radio carry none in
///    the Echo model, so they are `unknown` — and unknown
///    fails closed for Kids (hidden and unopenable), while
///    explicit fails closed whenever the combined 18+ gate
///    is shut. An explicit album (or an explicit radio seed)
///    propagates explicit to every track under it;
///  * a shelf whose title/subtitle signals an adult genre is
///    dropped whole while the 18+ gate is shut, and an
///    entity/track whose own visible text signals an adult
///    genre is gated the same way, clean label or not;
///  * duplicates (same kind + id) keep the first occurrence,
///    across shelves as well as within one.
///
/// Nothing here is persisted or logged: payloads live in
/// memory for the screen that fetched them and are handed
/// back verbatim to the owning extension on tap.
enum EchoCatalogKind { track, album, artist, playlist, radio }

enum EchoExplicitState { explicit, clean, unknown }

const int echoMaxCatalogShelves = 20;
const int echoMaxCatalogPerShelf = 50;
const int echoMaxCatalogEntities = 200;
const int echoMaxCatalogTracks = 200;

/// The gate a catalog mapping is filtered by. [nsfwAllowed]
/// is the manager's combined gate (toggle on, identity
/// loaded). No age gate (owner removed it 20 Dec):
/// unknown-explicit kinds are not closed by profile age.
typedef EchoCatalogGate = ({bool nsfwAllowed, bool identityLoaded});

class EchoCatalogEntity {
  const EchoCatalogEntity({
    required this.extensionKey,
    required this.kind,
    required this.id,
    required this.title,
    required this.explicitState,
    required this.payload,
    this.subtitle,
    this.artists = const [],
    this.coverUrl,
    this.isRadioSupported = false,
    this.trackCount,
    this.durationMs,
    this.track,
  });

  /// `<repoTag>@<extensionId>` of the owning extension. An
  /// entity may only ever be handed back to this extension.
  final String extensionKey;
  final EchoCatalogKind kind;
  final String id;
  final String title;
  final String? subtitle;
  final List<String> artists;
  final String? coverUrl;
  final EchoExplicitState explicitState;
  final bool isRadioSupported;
  final int? trackCount;
  final int? durationMs;

  /// Opaque extension payload (JSON-shaped, capped, bound).
  /// Never persisted, never logged.
  final Map<String, dynamic> payload;

  /// The playable track, when [kind] is track.
  final EchoTrack? track;

  bool get isExplicit => explicitState == EchoExplicitState.explicit;

  /// Adult-genre signal in the entity's own visible text,
  /// including a track entity's album: a clean-looking
  /// track on an adult-signalled album is gated like the
  /// album itself (R78 review LOW).
  bool get hasAdultSignal => echoAdultSignal(
    '$title ${subtitle ?? ''} ${artists.join(' ')} '
    '${track?.album ?? ''}',
  );

  String get artistLine => artists.join(', ');

  /// Whether this entity may be shown/opened under [gate].
  bool allowedUnder(EchoCatalogGate gate) {
    if (isExplicit && !gate.nsfwAllowed) return false;
    if (hasAdultSignal && !gate.nsfwAllowed) return false;
    if (explicitState == EchoExplicitState.unknown &&
        !gate.identityLoaded) {
      return false;
    }
    return true;
  }

  EchoCatalogEntity withExplicitState(EchoExplicitState state) =>
      EchoCatalogEntity(
        extensionKey: extensionKey,
        kind: kind,
        id: id,
        title: title,
        subtitle: subtitle,
        artists: artists,
        coverUrl: coverUrl,
        explicitState: state,
        isRadioSupported: isRadioSupported,
        trackCount: trackCount,
        durationMs: durationMs,
        payload: payload,
        track: track,
      );
}

class EchoCatalogShelf {
  const EchoCatalogShelf({
    required this.id,
    required this.title,
    required this.entities,
    this.subtitle,
  });

  final String id;
  final String title;
  final String? subtitle;
  final List<EchoCatalogEntity> entities;
}

class EchoCatalogFeed {
  const EchoCatalogFeed({required this.extensionKey, required this.shelves});

  final String extensionKey;
  final List<EchoCatalogShelf> shelves;

  bool get isEmpty => shelves.every((s) => s.entities.isEmpty);
}

/// One opened entity: refreshed header, its tracks (album /
/// playlist / radio) and/or its shelves (artist, and the
/// extra feed album/playlist may carry).
class EchoCatalogDetail {
  const EchoCatalogDetail({
    required this.entity,
    this.tracks = const [],
    this.shelves = const [],
  });

  final EchoCatalogEntity entity;
  final List<EchoTrack> tracks;
  final List<EchoCatalogShelf> shelves;
}

String _cap(Object? raw, int max) {
  final s = raw is String ? raw.trim() : '';
  return s.length > max ? s.substring(0, max) : s;
}

EchoCatalogKind? _kindOf(Object? raw) => switch (_cap(raw, 32)) {
  'track' => EchoCatalogKind.track,
  'album' => EchoCatalogKind.album,
  'artist' => EchoCatalogKind.artist,
  'playlist' => EchoCatalogKind.playlist,
  'radio' => EchoCatalogKind.radio,
  _ => null,
};

Map<String, dynamic>? _bind(
  Object? raw, {
  required String id,
  required EchoExplicitState state,
}) => bindEchoPayload(
  raw,
  id: id,
  explicit: switch (state) {
    EchoExplicitState.explicit => true,
    EchoExplicitState.clean => false,
    EchoExplicitState.unknown => null,
  },
);

/// Explicit state from the bridge's fields. Album/Track send
/// a real bool; Artist/Playlist/Radio send nothing (the Echo
/// model has no flag for them), which is `unknown`, never
/// silently clean. A payload flagging itself explicit wins
/// over a clean label.
EchoExplicitState _explicitStateOf(Map<dynamic, dynamic> entry) {
  final payload = entry['payload'];
  if (entry['isExplicit'] == true ||
      (payload is Map && payload['isExplicit'] == true)) {
    return EchoExplicitState.explicit;
  }
  if (entry['isExplicit'] == false) return EchoExplicitState.clean;
  return EchoExplicitState.unknown;
}

EchoCatalogEntity? _mapEntity(
  Object? raw, {
  required String extensionKey,
  required EchoCatalogGate gate,
}) {
  if (raw is! Map) return null;
  final kind = _kindOf(raw['kind']);
  final id = _cap(raw['id'], 512);
  final title = _cap(raw['title'], 300);
  if (kind == null || id.isEmpty || title.isEmpty) return null;
  final state = _explicitStateOf(raw);
  final payload = _bind(raw['payload'], id: id, state: state);
  if (payload == null) return null;
  final coverRaw = _cap(raw['coverUrl'], 2048);
  final coverUri = Uri.tryParse(coverRaw);
  final rawArtists = raw['artists'];
  final artists = <String>[
    if (rawArtists is List)
      for (final a in rawArtists.take(32))
        if (_cap(a, 200).isNotEmpty) _cap(a, 200),
  ].take(8).toList();
  final subtitle = _cap(raw['subtitle'], 300);
  final trackCount = raw['trackCount'];
  final duration = raw['durationMs'];
  EchoTrack? track;
  if (kind == EchoCatalogKind.track) {
    final mapped = mapEchoTracks(
      [raw],
      extensionKey: extensionKey,
      fromCatalog: true,
    );
    if (mapped.isEmpty) return null;
    track = mapped.single;
    // The track mapper and the entity must agree on explicit:
    // either side flagging explicit makes the entity explicit.
    if (track.isExplicit && state != EchoExplicitState.explicit) {
      return null;
    }
  }
  final entity = EchoCatalogEntity(
    extensionKey: extensionKey,
    kind: kind,
    id: id,
    title: title,
    subtitle: subtitle.isEmpty ? null : subtitle,
    artists: artists,
    coverUrl: coverUri != null && isPublicHttpsUrl(coverUri)
        ? coverRaw
        : null,
    explicitState: state,
    isRadioSupported: raw['isRadioSupported'] == true,
    trackCount: trackCount is num && trackCount >= 0 && trackCount.isFinite
        ? trackCount.toInt()
        : null,
    durationMs:
        duration is num &&
            duration > 0 &&
            duration.isFinite &&
            duration <= 7 * 24 * 60 * 60 * 1000
        ? duration.toInt()
        : null,
    payload: payload,
    track: track,
  );
  return entity.allowedUnder(gate) ? entity : null;
}

/// Maps a bridge shelf list into validated shelves: adult
/// genre shelves dropped whole while the gate is shut, caps
/// and dedupe applied, empty shelves removed.
List<EchoCatalogShelf> mapEchoCatalogShelves(
  Object? raw, {
  required String extensionKey,
  required EchoCatalogGate gate,

  /// `kind:id` keys already shown elsewhere (a detail's
  /// header and tracks): shelf copies of those are deduped
  /// away instead of repeating on the same screen.
  Set<String> excludeKeys = const {},
}) {
  if (raw is! List) return const [];
  final shelves = <EchoCatalogShelf>[];
  // Dedupe is across the whole feed, not per shelf: the
  // same entity repeated on every shelf is one entity.
  final seen = <String>{...excludeKeys};
  var total = 0;
  var examinedShelves = 0;
  var examinedEntities = 0;
  for (final entry in raw) {
    if (shelves.length >= echoMaxCatalogShelves) break;
    if (total >= echoMaxCatalogEntities) break;
    if (++examinedShelves > 200) break;
    if (entry is! Map) continue;
    final title = _cap(entry['title'], 300);
    final subtitle = _cap(entry['subtitle'], 300);
    if (title.isEmpty) continue;
    // Adult genre shelf: the shelf itself is the signal, so
    // the whole shelf goes while the 18+ gate is shut — its
    // individually-clean-looking entities do not leak.
    if (!gate.nsfwAllowed && echoAdultSignal('$title $subtitle')) {
      continue;
    }
    final rawEntities = entry['entities'];
    if (rawEntities is! List) continue;
    final entities = <EchoCatalogEntity>[];
    for (final rawEntity in rawEntities) {
      if (entities.length >= echoMaxCatalogPerShelf) break;
      if (total >= echoMaxCatalogEntities) break;
      if (++examinedEntities > 2000) break;
      final entity = _mapEntity(
        rawEntity,
        extensionKey: extensionKey,
        gate: gate,
      );
      if (entity == null) continue;
      if (!seen.add('${entity.kind.name}:${entity.id}')) continue;
      entities.add(entity);
      total++;
    }
    if (entities.isEmpty) continue;
    shelves.add(
      EchoCatalogShelf(
        id: _cap(entry['id'], 512).isEmpty
            ? 'shelf-${shelves.length}'
            : _cap(entry['id'], 512),
        title: title,
        subtitle: subtitle.isEmpty ? null : subtitle,
        entities: entities,
      ),
    );
  }
  return shelves;
}

/// Maps a detail/radio bridge payload. [requested] is the
/// entity the user tapped: the refreshed header must be the
/// same kind + id from the same extension, and explicit
/// propagates from the requested entity (album, radio seed)
/// to the header and to every track. Tracks are filtered by
/// the gate after propagation, capped and deduped.
EchoCatalogDetail? mapEchoCatalogDetail(
  Object? raw, {
  required EchoCatalogEntity requested,
  required EchoCatalogGate gate,

  /// Radio: [requested] is the seed the user tapped and the
  /// header is the generated Radio entity (different kind +
  /// id). The seed's explicit state propagates to the radio
  /// and its tracks; a radio with no explicit seed stays
  /// unknown, so Kids fail closed on it.
  bool radioSeed = false,
}) {
  if (raw is! Map) return null;
  final header = _mapEntity(
    raw['entity'],
    extensionKey: requested.extensionKey,
    // Map unfiltered first: propagation below decides the
    // final state, then the gate is applied to the result.
    gate: (nsfwAllowed: true, identityLoaded: true),
  );
  if (header == null) return null;
  if (radioSeed) {
    if (header.kind != EchoCatalogKind.radio) return null;
  } else if (header.kind != requested.kind || header.id != requested.id) {
    return null;
  }
  final propagated = requested.isExplicit || header.isExplicit
      ? EchoExplicitState.explicit
      : header.explicitState;
  final entity = header.withExplicitState(propagated);
  if (!entity.allowedUnder(gate)) return null;
  // An adult-signalled container (album, radio seed) gates
  // everything under it like an explicit one: while the
  // 18+ gate is shut the whole detail is refused even if
  // the refreshed header looks clean, and while it is open
  // the tracks inherit explicit so a later gate closing
  // stops them (R78 review LOW).
  final adultContainer =
      requested.hasAdultSignal || header.hasAdultSignal;
  if (adultContainer && !gate.nsfwAllowed) return null;
  final tracks = mapEchoTracks(
    raw['tracks'],
    extensionKey: requested.extensionKey,
    maxTracks: echoMaxCatalogTracks,
    inheritedExplicit:
        propagated == EchoExplicitState.explicit ||
        adultContainer,
    fromCatalog: true,
  ).where((t) => echoTrackAllowed(t, gate)).toList();
  return EchoCatalogDetail(
    entity: entity,
    tracks: tracks,
    shelves: mapEchoCatalogShelves(
      raw['shelves'],
      extensionKey: requested.extensionKey,
      gate: gate,
      excludeKeys: {
        '${entity.kind.name}:${entity.id}',
        for (final t in tracks) 'track:${t.id}',
      },
    ),
  );
}

/// Whether a mapped track may be shown/played under [gate]:
/// explicit needs the combined 18+ gate; unknown-explicit
/// is not age-gated.
bool echoTrackAllowed(EchoTrack track, EchoCatalogGate gate) {
  if (track.isExplicit && !gate.nsfwAllowed) return false;
  if (track.hasAdultSignal && !gate.nsfwAllowed) return false;
  if (track.explicitUnknown && !gate.identityLoaded) return false;
  return true;
}

/// Builds the radio seed entity for a track row (search or
/// catalog), binding the track's own payload.
EchoCatalogEntity? echoTrackSeedEntity(EchoTrack track) {
  final state = track.isExplicit
      ? EchoExplicitState.explicit
      : track.explicitUnknown
      ? EchoExplicitState.unknown
      : EchoExplicitState.clean;
  final payload = _bind(track.trackJson, id: track.id, state: state);
  if (payload == null) return null;
  return EchoCatalogEntity(
    extensionKey: track.extensionKey,
    kind: EchoCatalogKind.track,
    id: track.id,
    title: track.title,
    // The album rides along as the subtitle so the seed's
    // adult signal sees it: a radio seeded from an
    // adult-signalled album is gated like the album.
    subtitle: track.album,
    artists: track.artists,
    coverUrl: track.coverUrl,
    explicitState: state,
    isRadioSupported: true,
    durationMs: track.durationMs,
    payload: payload,
    track: track,
  );
}
