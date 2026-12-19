/// Watch-party foundation (Audit Skills C2): explicit per-session opt-in,
/// fail-closed identity gate, redacted Presence payload, and a host-only
/// play/pause/seek sync contract.
///
/// This sits IN FRONT of the existing watch_rooms / Realtime transport
/// (WatchRoomService: Broadcast + Presence on `party:<code>`, row anchor in
/// `watch_rooms`). It performs no network I/O itself and does not enable
/// the feature: WatchTogetherController.isEnabled stays false and live
/// rollout remains an owner privacy gate. What this layer guarantees, so
/// that a future enable cannot leak by default:
///
/// * Nothing is shared without an explicit opt-in granted for THIS
///   session, account, and profile. Consent is never persisted here and
///   dies on revoke, session end, or profile/account switch.
/// * Kids profiles, incognito, and unloaded identity are fail-closed:
///   no room entry, no Presence track, no sync event in or out.
/// * Presence ("sedang menonton") carries title and/or position ONLY
///   when those exact scopes were opted into; otherwise the keys are
///   absent entirely, not blanked. Episode/show URLs and covers are
///   never part of a Presence payload.
/// * Playback control is host-only by default: an outbound sync event
///   can only be built by the host, and an inbound event from anyone
///   other than the named host is rejected. Sequence numbers make
///   replayed/stale events inert.
library;

/// Why watch party is closed, in check order. Identity/Kids/incognito
/// are decided before consent so a blocked profile is never even asked
/// to opt in.
enum WatchPartyBlock {
  identityNotLoaded,
  kids,
  incognito,
  noExplicitOptIn,
  consentRevoked,
  consentSessionMismatch,
  consentContextMismatch,
  scopeNotGranted,
  notHost,
  staleSequence,
  invalidEvent,
  clockSkew,
}

/// Identity facts captured at one instant. [accountId]/[profileId]/
/// [userId] must be non-empty once [identityLoaded] is true; an empty
/// id with identityLoaded=true is treated as not loaded (fail-closed).
class WatchPartyIdentity {
  const WatchPartyIdentity({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    required this.accountId,
    required this.profileId,
    required this.userId,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool incognito;
  final String accountId;
  final String profileId;
  final String userId;

  bool get _idsPresent =>
      accountId.isNotEmpty && profileId.isNotEmpty && userId.isNotEmpty;

  /// First identity-level block, or null when identity may proceed to
  /// the consent check.
  WatchPartyBlock? get identityBlock {
    if (!identityLoaded || !_idsPresent) {
      return WatchPartyBlock.identityNotLoaded;
    }
    if (isKids) return WatchPartyBlock.kids;
    if (incognito) return WatchPartyBlock.incognito;
    return null;
  }
}

/// Explicit opt-in for ONE session. Every scope defaults to granted
/// only when the caller passes true explicitly — there is no
/// "accept all" constructor and no persistence. [shareTitle] and
/// [sharePosition] are meaningless without [sharePresence]/[sync]
/// respectively and are enforced as such by the builders below.
class WatchPartyConsent {
  const WatchPartyConsent({
    required this.sessionId,
    required this.accountId,
    required this.profileId,
    required this.userId,
    required this.grantedAtMs,
    required this.sync,
    required this.sharePresence,
    required this.shareTitle,
    required this.sharePosition,
    this.revoked = false,
  });

  final String sessionId;
  final String accountId;
  final String profileId;
  final String userId;
  final int grantedAtMs;

  /// Play/pause/seek synchronisation (position travels inside sync
  /// events to room members only).
  final bool sync;

  /// Presence roster visibility ("sedang menonton") in the room.
  final bool sharePresence;

  /// Title inside the Presence payload. Requires [sharePresence].
  final bool shareTitle;

  /// Position/playing inside the Presence payload. Requires
  /// [sharePresence]. (Sync events carry position under [sync].)
  final bool sharePosition;

  final bool revoked;

  WatchPartyConsent revoke() => WatchPartyConsent(
        sessionId: sessionId,
        accountId: accountId,
        profileId: profileId,
        userId: userId,
        grantedAtMs: grantedAtMs,
        sync: sync,
        sharePresence: sharePresence,
        shareTitle: shareTitle,
        sharePosition: sharePosition,
        revoked: true,
      );
}

/// The gate every watch-party surface must pass. Returns null when
/// [identity] + [consent] may proceed for [sessionId].
WatchPartyBlock? watchPartyBlock({
  required WatchPartyIdentity identity,
  required WatchPartyConsent? consent,
  required String sessionId,
}) {
  final idBlock = identity.identityBlock;
  if (idBlock != null) return idBlock;
  if (sessionId.isEmpty) return WatchPartyBlock.consentSessionMismatch;
  if (consent == null) return WatchPartyBlock.noExplicitOptIn;
  if (consent.revoked) return WatchPartyBlock.consentRevoked;
  if (consent.sessionId != sessionId) {
    return WatchPartyBlock.consentSessionMismatch;
  }
  if (consent.accountId != identity.accountId ||
      consent.profileId != identity.profileId ||
      consent.userId != identity.userId) {
    return WatchPartyBlock.consentContextMismatch;
  }
  return null;
}

const int kWatchPartyMaxNameLength = 64;
const int kWatchPartyMaxTitleLength = 160;

String _sanitize(String raw, int maxLength) {
  final cleaned = raw
      .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (cleaned.length <= maxLength) return cleaned;
  return cleaned.substring(0, maxLength).trimRight();
}

/// Builds the Presence payload, or null when Presence must not be
/// tracked at all (blocked identity, no/revoked/mismatched consent, or
/// presence scope not granted). Title/position keys are ABSENT unless
/// their scope was granted — a peer cannot distinguish "not shared"
/// from "nothing playing", and nothing leaks by blanking.
Map<String, dynamic>? buildWatchPartyPresence({
  required WatchPartyIdentity identity,
  required WatchPartyConsent? consent,
  required String sessionId,
  required String roomCode,
  required String displayName,
  required int joinedAtMs,
  String? title,
  int? positionMs,
  bool? playing,
}) {
  if (roomCode.isEmpty) return null;
  if (watchPartyBlock(
        identity: identity,
        consent: consent,
        sessionId: sessionId,
      ) !=
      null) {
    return null;
  }
  final c = consent!;
  if (!c.sharePresence) return null;
  final payload = <String, dynamic>{
    'userId': identity.userId,
    'name': _sanitize(displayName, kWatchPartyMaxNameLength),
    'state': 'watching',
    'joinedAt': joinedAtMs,
  };
  if (c.shareTitle && title != null) {
    final t = _sanitize(title, kWatchPartyMaxTitleLength);
    if (t.isNotEmpty) payload['title'] = t;
  }
  if (c.sharePosition && positionMs != null && positionMs >= 0) {
    payload['positionMs'] = positionMs;
    if (playing != null) payload['playing'] = playing;
  }
  return payload;
}

enum WatchPartySyncKind { play, pause, seek }

/// One host-issued playback command. [seq] is strictly increasing per
/// room session; [issuedAtMs] is the host wall clock at issue time.
class WatchPartySyncEvent {
  const WatchPartySyncEvent({
    required this.kind,
    required this.roomCode,
    required this.sessionId,
    required this.actorId,
    required this.hostId,
    required this.seq,
    required this.positionMs,
    required this.playing,
    required this.rate,
    required this.issuedAtMs,
  });

  final WatchPartySyncKind kind;
  final String roomCode;
  final String sessionId;
  final String actorId;
  final String hostId;
  final int seq;
  final int positionMs;
  final bool playing;
  final double rate;
  final int issuedAtMs;

  bool get _fieldsValid =>
      roomCode.isNotEmpty &&
      sessionId.isNotEmpty &&
      actorId.isNotEmpty &&
      hostId.isNotEmpty &&
      seq > 0 &&
      positionMs >= 0 &&
      positionMs <= 7 * 24 * 60 * 60 * 1000 &&
      rate >= 0.25 &&
      rate <= 4.0 &&
      issuedAtMs > 0 &&
      // Kind/playing coherence: play means playing, pause means paused.
      // Seek may land in either state.
      (kind != WatchPartySyncKind.play || playing) &&
      (kind != WatchPartySyncKind.pause || !playing);

  Map<String, dynamic> toMap() => {
        'kind': kind.name,
        'roomCode': roomCode,
        'sessionId': sessionId,
        'actorId': actorId,
        'hostId': hostId,
        'seq': seq,
        'positionMs': positionMs,
        'playing': playing,
        'rate': rate,
        'issuedAtMs': issuedAtMs,
      };

  /// Strict parse: any missing/mistyped/out-of-range field yields null
  /// rather than a defaulted event a peer could smuggle through.
  static WatchPartySyncEvent? fromMap(Map<dynamic, dynamic> m) {
    final kind = switch (m['kind']) {
      'play' => WatchPartySyncKind.play,
      'pause' => WatchPartySyncKind.pause,
      'seek' => WatchPartySyncKind.seek,
      _ => null,
    };
    if (kind == null) return null;
    final roomCode = m['roomCode'];
    final sessionId = m['sessionId'];
    final actorId = m['actorId'];
    final hostId = m['hostId'];
    final seq = m['seq'];
    final positionMs = m['positionMs'];
    final playing = m['playing'];
    final rate = m['rate'];
    final issuedAtMs = m['issuedAtMs'];
    if (roomCode is! String ||
        sessionId is! String ||
        actorId is! String ||
        hostId is! String ||
        seq is! int ||
        positionMs is! int ||
        playing is! bool ||
        rate is! num ||
        issuedAtMs is! int) {
      return null;
    }
    final event = WatchPartySyncEvent(
      kind: kind,
      roomCode: roomCode,
      sessionId: sessionId,
      actorId: actorId,
      hostId: hostId,
      seq: seq,
      positionMs: positionMs,
      playing: playing,
      rate: rate.toDouble(),
      issuedAtMs: issuedAtMs,
    );
    return event._fieldsValid ? event : null;
  }
}

/// Builds an outbound sync event, or null when this device must not
/// emit one: blocked identity, no sync-scope opt-in for this session,
/// or the local user is not the host (host-only control by default —
/// a guest's play/pause/seek never leaves the device).
WatchPartySyncEvent? buildWatchPartySyncEvent({
  required WatchPartyIdentity identity,
  required WatchPartyConsent? consent,
  required String sessionId,
  required WatchPartySyncKind kind,
  required String roomCode,
  required String hostId,
  required int seq,
  required int positionMs,
  required bool playing,
  required double rate,
  required int issuedAtMs,
}) {
  if (watchPartyBlock(
        identity: identity,
        consent: consent,
        sessionId: sessionId,
      ) !=
      null) {
    return null;
  }
  if (!consent!.sync) return null;
  if (identity.userId != hostId) return null;
  final event = WatchPartySyncEvent(
    kind: kind,
    roomCode: roomCode,
    sessionId: sessionId,
    actorId: identity.userId,
    hostId: hostId,
    seq: seq,
    positionMs: positionMs,
    playing: playing,
    rate: rate,
    issuedAtMs: issuedAtMs,
  );
  return event._fieldsValid ? event : null;
}

/// How far a host clock may run ahead of ours before an event is
/// distrusted, and how old a live event may be before it is stale
/// (late joiners seed from the watch_rooms anchor instead).
const int kWatchPartyMaxFutureSkewMs = 5000;
const int kWatchPartyMaxEventAgeMs = 30000;

/// Drift beyond which a play event also seeks; mirrors sync_math's
/// needsCorrection threshold so both paths agree.
const int kWatchPartyCorrectionThresholdMs = 2500;

class WatchPartySyncDecision {
  const WatchPartySyncDecision._({
    required this.block,
    this.applyPlaying,
    this.seekToMs,
    this.rate,
  });

  const WatchPartySyncDecision.rejected(WatchPartyBlock block)
      : this._(block: block);

  const WatchPartySyncDecision.accepted({
    required bool applyPlaying,
    required int? seekToMs,
    required double rate,
  }) : this._(
          block: null,
          applyPlaying: applyPlaying,
          seekToMs: seekToMs,
          rate: rate,
        );

  final WatchPartyBlock? block;
  final bool? applyPlaying;

  /// Null means "keep local position" (drift within threshold on a
  /// play event); an explicit host seek always carries a target.
  final int? seekToMs;
  final double? rate;

  bool get accepted => block == null;
}

/// Decides an inbound sync event for a guest. Fail-closed order:
/// identity/consent first (a Kids/incognito/unconsented device does
/// not even evaluate peer commands), then host-only, sequence, clock.
WatchPartySyncDecision decideWatchPartySync({
  required WatchPartyIdentity identity,
  required WatchPartyConsent? consent,
  required String sessionId,
  required WatchPartySyncEvent event,

  /// Host id from the trusted room anchor (`watch_rooms.host_key`),
  /// never from the event itself: a guest claiming actorId == hostId
  /// in its own payload must not become host by assertion.
  required String expectedHostId,
  required int lastAppliedSeq,
  required int localPositionMs,
  required int nowMs,
  int? durationMs,
}) {
  final gate = watchPartyBlock(
    identity: identity,
    consent: consent,
    sessionId: sessionId,
  );
  if (gate != null) return WatchPartySyncDecision.rejected(gate);
  if (!consent!.sync) {
    return const WatchPartySyncDecision.rejected(
        WatchPartyBlock.scopeNotGranted);
  }
  if (!event._fieldsValid || event.sessionId != sessionId) {
    return const WatchPartySyncDecision.rejected(
        WatchPartyBlock.invalidEvent);
  }
  if (expectedHostId.isEmpty ||
      event.hostId != expectedHostId ||
      event.actorId != event.hostId) {
    return const WatchPartySyncDecision.rejected(WatchPartyBlock.notHost);
  }
  // The host does not apply its own event back to itself.
  if (identity.userId == event.hostId) {
    return const WatchPartySyncDecision.rejected(WatchPartyBlock.notHost);
  }
  if (event.seq <= lastAppliedSeq) {
    return const WatchPartySyncDecision.rejected(
        WatchPartyBlock.staleSequence);
  }
  final ageMs = nowMs - event.issuedAtMs;
  if (ageMs < -kWatchPartyMaxFutureSkewMs || ageMs > kWatchPartyMaxEventAgeMs) {
    return const WatchPartySyncDecision.rejected(WatchPartyBlock.clockSkew);
  }
  var targetMs = event.positionMs;
  if (event.playing && ageMs > 0) {
    targetMs += (ageMs * event.rate).round();
  }
  if (targetMs < 0) targetMs = 0;
  if (durationMs != null && durationMs >= 0 && targetMs > durationMs) {
    targetMs = durationMs;
  }
  final driftMs = (localPositionMs - targetMs).abs();
  final seekToMs = switch (event.kind) {
    // An explicit host seek always lands, however small the jump.
    WatchPartySyncKind.seek => targetMs,
    // Pause freezes at the host position exactly.
    WatchPartySyncKind.pause => targetMs,
    // Play only seeks when drift is audible; otherwise just resume.
    WatchPartySyncKind.play =>
      driftMs > kWatchPartyCorrectionThresholdMs ? targetMs : null,
  };
  return WatchPartySyncDecision.accepted(
    applyPlaying: event.playing,
    seekToMs: seekToMs,
    rate: event.rate,
  );
}

/// Stateful per-session guard the controller holds. Consent exists
/// only in memory, only for [sessionId], and is destroyed by revoke,
/// session end, or any identity-context switch — re-entry always
/// needs a fresh explicit opt-in.
/// [sessionId] identifies the party session (shared by participants,
/// e.g. room code + host epoch from the anchor), not a per-device
/// random: consent and sync events are bound to it, so a consent
/// granted for one party can never be replayed into another.
class WatchPartySessionGuard {
  WatchPartySessionGuard({required this.sessionId});

  final String sessionId;
  WatchPartyConsent? _consent;
  int _lastAppliedSeq = 0;
  String? _seqHostId;
  int _nextOutboundSeq = 1;

  WatchPartyConsent? get consent => _consent;
  int get lastAppliedSeq => _lastAppliedSeq;

  /// Records an explicit opt-in. Returns the block when the grant
  /// itself is refused (blocked identity or mismatched context), in
  /// which case nothing is stored.
  WatchPartyBlock? grant({
    required WatchPartyIdentity identity,
    required int grantedAtMs,
    required bool sync,
    required bool sharePresence,
    required bool shareTitle,
    required bool sharePosition,
  }) {
    final candidate = WatchPartyConsent(
      sessionId: sessionId,
      accountId: identity.accountId,
      profileId: identity.profileId,
      userId: identity.userId,
      grantedAtMs: grantedAtMs,
      sync: sync,
      sharePresence: sharePresence,
      shareTitle: shareTitle,
      sharePosition: sharePosition,
    );
    final block = watchPartyBlock(
      identity: identity,
      consent: candidate,
      sessionId: sessionId,
    );
    if (block != null) {
      _consent = null;
      return block;
    }
    _consent = candidate;
    return null;
  }

  void revoke() {
    _consent = _consent?.revoke();
  }

  /// Session end / profile or account switch / Kids or incognito
  /// turned on: consent and sequence state are destroyed, not parked.
  void endSession() {
    _consent = null;
    _lastAppliedSeq = 0;
    _seqHostId = null;
    _nextOutboundSeq = 1;
  }

  WatchPartyBlock? blockFor(WatchPartyIdentity identity) => watchPartyBlock(
        identity: identity,
        consent: _consent,
        sessionId: sessionId,
      );

  bool canEnterRoom(WatchPartyIdentity identity) =>
      blockFor(identity) == null &&
      (_consent?.sync ?? false) &&
      (_consent?.sharePresence ?? false);

  Map<String, dynamic>? presencePayload({
    required WatchPartyIdentity identity,
    required String roomCode,
    required String displayName,
    required int joinedAtMs,
    String? title,
    int? positionMs,
    bool? playing,
  }) =>
      buildWatchPartyPresence(
        identity: identity,
        consent: _consent,
        sessionId: sessionId,
        roomCode: roomCode,
        displayName: displayName,
        joinedAtMs: joinedAtMs,
        title: title,
        positionMs: positionMs,
        playing: playing,
      );

  /// Next outbound event for the host; consumes a sequence number
  /// only when an event is actually built.
  WatchPartySyncEvent? outboundEvent({
    required WatchPartyIdentity identity,
    required WatchPartySyncKind kind,
    required String roomCode,
    required String hostId,
    required int positionMs,
    required bool playing,
    required double rate,
    required int issuedAtMs,
  }) {
    final event = buildWatchPartySyncEvent(
      identity: identity,
      consent: _consent,
      sessionId: sessionId,
      kind: kind,
      roomCode: roomCode,
      hostId: hostId,
      seq: _nextOutboundSeq,
      positionMs: positionMs,
      playing: playing,
      rate: rate,
      issuedAtMs: issuedAtMs,
    );
    if (event != null) _nextOutboundSeq++;
    return event;
  }

  /// Applies the inbound decision bookkeeping: the sequence watermark
  /// advances only on acceptance, so a rejected replay cannot wedge
  /// later legitimate events.
  WatchPartySyncDecision decideInbound({
    required WatchPartyIdentity identity,
    required WatchPartySyncEvent event,
    required String expectedHostId,
    required int localPositionMs,
    required int nowMs,
    int? durationMs,
  }) {
    final decision = decideWatchPartySync(
      identity: identity,
      consent: _consent,
      sessionId: sessionId,
      event: event,
      expectedHostId: expectedHostId,
      // A legitimate host transfer (anchor host_key changed) starts a
      // fresh sequence epoch; the old host's watermark must not wedge
      // the new host's seq=1.
      lastAppliedSeq: expectedHostId == _seqHostId ? _lastAppliedSeq : 0,
      localPositionMs: localPositionMs,
      nowMs: nowMs,
      durationMs: durationMs,
    );
    if (decision.accepted) {
      _lastAppliedSeq = event.seq;
      _seqHostId = expectedHostId;
    }
    return decision;
  }
}
