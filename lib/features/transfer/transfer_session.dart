// ignore_for_file: close_sinks -- baseline F1: sink closed by owner/dispose path analyzer cannot see
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../companion/companion_wire.dart';
import 'transfer_payload.dart';
import 'transfer_protocol.dart';

/// Socket orchestration for one transfer session.
///
/// Roles: the host displays the QR (TV, or a phone receiving), the
/// guest scans it (phone). Direction is chosen before the QR exists
/// and bound into the handshake transcript: [TransferDirection
/// .pushToHost] is phone→TV, [TransferDirection.exportToGuest] is
/// TV→phone over the same connection (the phone requests the export),
/// so no server is needed on the phone for either direction.
///
/// Sequence: plaintext hello (keys, nonces, proofs, names only) →
/// sealed SAS confirmation from BOTH sides → sealed manifest →
/// sealed chunks → receiver preview/plan → atomic commit → sealed
/// result. Refusal, expiry, timeout, or any AEAD failure at any
/// point ends the session, burns the secret, and changes nothing.
typedef TransferSasConfirm =
    Future<bool> Function(
      String sas,
      String peerName,
      TransferDirection direction,
    );

/// Receiver decision: given the validated payload and a plan
/// computer (target profile + settings opt-in → plan), return the
/// chosen plan, or null to refuse before commit.
/// Receiver's existing state for the profile rows will land in.
/// Called with the chosen target profile id (which may be a profile
/// that does not exist here yet), never assumed to be the active
/// profile: existing-wins and keep-newer must compare against the
/// target's rows, not whichever profile happens to be active.
typedef TransferCurrentSnapshot =
    TransferSnapshot Function(String targetProfileId);

typedef TransferPreviewDecision =
    Future<TransferMergePlan?> Function(
      ValidatedTransferPayload payload,
      TransferMergePlan Function(String targetProfileId, bool applySettings)
      planFor,
    );

/// Outcome of a finished session, for both screens.
class TransferResult {
  const TransferResult({
    required this.direction,
    required this.preview,
    required this.alreadyApplied,
    required this.planHash,
  });

  final TransferDirection direction;
  final TransferPreview preview;
  final bool alreadyApplied;
  final String planHash;
}

const int _maxFrameBytes = 512 * 1024;
const Duration _handshakeTimeout = Duration(seconds: 30);
const Duration _confirmTimeout = Duration(seconds: 120);
const Duration _chunkTimeout = Duration(seconds: 60);
const Duration _previewTimeout = Duration(minutes: 5);

/// Total wall-clock budget for manifest + all chunks. The
/// per-chunk timeout alone would let a slow-loris peer hold the
/// session for chunkCount x 60s; the phase as a whole is capped.
const Duration _chunkPhaseTimeout = Duration(minutes: 10);

/// Duplicate/spurious chunk frames tolerated beyond the manifest
/// chunk count before the session is aborted. The sender never
/// duplicates; identical duplicates are ignored by the assembler,
/// but an unbounded duplicate stream must not pin the receiver.
const int _maxExtraChunkFrames = 8;

/// How long an unauthenticated guest hello may take before that
/// connection is dropped and the host waits for the next one.
const Duration _helloTimeout = Duration(seconds: 10);

/// Failed unauthenticated attempts tolerated inside the QR TTL
/// before the secret is burned anyway (anti-DoS / guessing bound).
///
/// Design note (recorded, deliberate): 5 is a trade-off. Fewer
/// would let any LAN stranger burn a fresh QR with a handful of
/// junk hellos and DoS pairing at will; more would widen the
/// online guessing window against the 256-bit secret (still
/// negligible either way) and keep the listener busy longer.
/// Five failed attempts inside the 120s TTL burns the QR and the
/// user simply creates a new one; a legitimate guest's first
/// well-formed hello is never affected by earlier junk.
const int transferMaxFailedAttempts = 5;

/// NDJSON frame pump over one socket with a hard frame cap, so a
/// peer cannot make the receiver allocate without bound.
///
/// Backpressure: decoded frames queue for the consumer (which may
/// be busy for minutes at the preview). The socket subscription
/// pauses once a few frames are queued and resumes as they are
/// read, so a flooding peer fills its own send buffer, not our
/// memory. A hard queue cap (frames and bytes) still aborts the
/// session if one socket event delivers a burst past the pause.
class _FramePump {
  static const int _maxQueuedFrames = 16;
  static const int _maxQueuedBytes = 2 * 1024 * 1024;
  static const int _pauseAtFrames = 4;
  static const int _pauseAtBytes = 512 * 1024;
  _FramePump(this.socket) {
    socket.setOption(SocketOption.tcpNoDelay, true);
    _subscription = socket.listen(
      (bytes) {
        // Scan for frame boundaries in bulk instead of per byte:
        // chunks are up to 128 KiB and arrive in large segments.
        var start = 0;
        while (true) {
          final newline = bytes.indexOf(10, start);
          if (newline < 0) {
            _buffer.add(Uint8List.sublistView(bytes, start));
            if (_buffer.length > _maxFrameBytes) {
              _fail(
                const TransferException(
                  'frame_too_large',
                  'The transfer was interrupted. Nothing was changed.',
                ),
              );
            }
            return;
          }
          _buffer.add(Uint8List.sublistView(bytes, start, newline));
          start = newline + 1;
          if (_buffer.length > _maxFrameBytes) {
            _fail(
              const TransferException(
                'frame_too_large',
                'The transfer was interrupted. Nothing was changed.',
              ),
            );
            return;
          }
          final frameBytes = _buffer.takeBytes();
          try {
            final decoded = jsonDecode(utf8.decode(frameBytes));
            if (decoded is! Map) throw const FormatException('frame');
            _queuedSizes.add(frameBytes.length);
            _queuedBytes += frameBytes.length;
            if (_queuedSizes.length > _maxQueuedFrames ||
                _queuedBytes > _maxQueuedBytes) {
              _fail(
                const TransferException(
                  'frame_too_large',
                  'The transfer was interrupted. Nothing was changed.',
                ),
              );
              return;
            }
            _frames.add(Map<String, dynamic>.from(decoded));
            if (!_paused &&
                (_queuedSizes.length >= _pauseAtFrames ||
                    _queuedBytes >= _pauseAtBytes)) {
              _paused = true;
              _subscription.pause();
            }
          } catch (e) {
            _fail(
              const TransferException(
                'bad_frame',
                'The transfer was interrupted. Nothing was changed.',
              ),
            );
            return;
          }
          if (start >= bytes.length) return;
        }
      },
      onError: (Object e) {
        _peerGone = true;
        if (!_disconnected.isCompleted) _disconnected.complete();
        if (!_frames.isClosed) {
          _frames.addError(
            const TransferException(
              'disconnected',
              'The other device disconnected. Nothing was changed.',
            ),
          );
        }
      },
      onDone: () {
        _peerGone = true;
        if (!_disconnected.isCompleted) _disconnected.complete();
        if (!_frames.isClosed) unawaited(_frames.close());
      },
    );
    _reader = StreamIterator(_frames.stream);
  }

  void _fail(TransferException error) {
    _peerGone = true;
    if (!_disconnected.isCompleted) _disconnected.complete();
    if (!_frames.isClosed) _frames.addError(error);
    close();
  }

  /// Completes when the peer disconnects or the pump fails —
  /// detected even while nobody is reading frames (e.g. during
  /// the receiver preview), so a vanished sender aborts the
  /// session before commit instead of after it.
  Future<void> get disconnected => _disconnected.future;

  bool get peerGone => _peerGone;
  final Completer<void> _disconnected = Completer<void>();
  bool _peerGone = false;
  bool _paused = false;
  final List<int> _queuedSizes = [];
  int _queuedBytes = 0;

  final Socket socket;
  final _frames = StreamController<Map<String, dynamic>>();
  final _buffer = BytesBuilder(copy: false);
  late final StreamSubscription<List<int>> _subscription;
  late final StreamIterator<Map<String, dynamic>> _reader;
  bool _closed = false;

  Future<Map<String, dynamic>> read(Duration timeout) async {
    bool hasNext;
    try {
      hasNext = await _reader.moveNext().timeout(timeout);
    } on TimeoutException {
      close();
      throw const TransferException(
        'timeout',
        'The transfer timed out. Nothing was changed.',
      );
    }
    if (!hasNext) {
      throw const TransferException(
        'disconnected',
        'The other device disconnected. Nothing was changed.',
      );
    }
    if (_queuedSizes.isNotEmpty) {
      _queuedBytes -= _queuedSizes.removeAt(0);
    }
    if (_paused && _queuedSizes.length <= 1 && !_closed) {
      _paused = false;
      _subscription.resume();
    }
    return _reader.current;
  }

  void send(Map<String, dynamic> frame) {
    if (_closed) {
      throw const TransferException(
        'disconnected',
        'The other device disconnected. Nothing was changed.',
      );
    }
    final data = utf8.encode(jsonEncode(frame));
    if (data.length > _maxFrameBytes) {
      throw const TransferException(
        'frame_too_large',
        'The transfer was interrupted. Nothing was changed.',
      );
    }
    socket.add([...data, 10]);
  }

  /// Flushes queued frames to the OS, applying backpressure: the
  /// sender awaits this per chunk instead of piling a whole
  /// payload (tens of MiB base64) into the socket buffer.
  Future<void> flush() async {
    if (_closed) {
      throw const TransferException(
        'disconnected',
        'The other device disconnected. Nothing was changed.',
      );
    }
    await socket.flush();
  }

  void close() {
    if (_closed) return;
    _closed = true;
    unawaited(_subscription.cancel());
    socket.destroy();
    if (!_frames.isClosed) unawaited(_frames.close());
  }
}

/// Shared post-handshake flow once both sides hold session keys.
class _SealedSession {
  _SealedSession(this.pump, this.channel, this.direction, {this.cancelled});

  final _FramePump pump;
  final SealedChannel channel;
  final TransferDirection direction;

  /// Completes when the local user cancels; races every long wait
  /// (SAS, preview) that a socket close alone cannot interrupt.
  final Future<void>? cancelled;

  Future<T> raceCancel<T>(Future<T> future) {
    final signal = cancelled;
    if (signal == null) return future;
    return Future.any([
      future,
      signal.then<T>(
        (_) => throw const TransferException(
          'cancelled',
          'Transfer cancelled. Nothing was changed.',
        ),
      ),
    ]);
  }

  /// Races [future] against the peer vanishing. Used around the
  /// preview decision: a sender that disconnects while the
  /// receiver is still deciding must abort before commit, and
  /// the receiver reports that honestly instead of committing
  /// into a dead session.
  Future<T> raceDisconnect<T>(Future<T> future) {
    if (pump.peerGone) {
      return Future<T>.error(
        const TransferException(
          'disconnected',
          'The other device disconnected. Nothing was changed.',
        ),
      );
    }
    return Future.any([
      future,
      pump.disconnected.then<T>(
        (_) => throw const TransferException(
          'disconnected',
          'The other device disconnected. Nothing was changed.',
        ),
      ),
    ]);
  }

  void sendSealed(String type, List<int> plaintext) =>
      pump.send(channel.seal(type, plaintext));

  void sendJson(String type, Map<String, dynamic> json) =>
      sendSealed(type, utf8.encode(jsonEncode(json)));

  /// Reads one sealed frame; a peer `reject` becomes a refusal.
  Future<(String, Uint8List)> readSealed(Duration timeout) async {
    final frame = await pump.read(timeout);
    final plain = channel.open(frame);
    final type = frame['t'] as String;
    if (type == 'reject') {
      throw const TransferException(
        'refused',
        'The other device refused the transfer. Nothing was changed.',
      );
    }
    return (type, plain);
  }

  Future<Map<String, dynamic>> readJson(
    String expectedType,
    Duration timeout,
  ) async {
    final (type, plain) = await readSealed(timeout);
    if (type != expectedType) {
      throw const TransferException(
        'bad_frame',
        'The transfer was interrupted. Nothing was changed.',
      );
    }
    final decoded = jsonDecode(utf8.decode(plain));
    if (decoded is! Map) {
      throw const TransferException(
        'bad_frame',
        'The transfer was interrupted. Nothing was changed.',
      );
    }
    return Map<String, dynamic>.from(decoded);
  }
}

/// Runs the sender half: manifest, chunks, then waits for the
/// receiver's committed result.
Future<TransferResult> _runSender(
  _SealedSession session,
  List<int> Function(String transferId) providePayload,
  String transferId,
  void Function(int sent, int total)? onProgress, {
  Duration previewTimeout = _previewTimeout,
}) async {
  final payload = providePayload(transferId);
  // TransferManifest.of pre-checks the cap on the sender, so an
  // oversize library fails here instead of after shipping chunks
  // the receiver would refuse.
  final manifest = TransferManifest.of(transferId, payload);
  session.sendJson('manifest', manifest.toJson());
  final chunks = splitTransferPayload(payload);
  for (var i = 0; i < chunks.length; i++) {
    final body = Uint8List(4 + chunks[i].length);
    ByteData.sublistView(body).setUint32(0, i);
    body.setRange(4, body.length, chunks[i]);
    session.sendSealed('chunk', body);
    await session.pump.flush();
    onProgress?.call(i + 1, chunks.length);
  }
  // The receiver may spend up to the preview timeout deciding;
  // a refusal arrives as a sealed reject well before this.
  final (resultType, resultPlain) = await session.readSealed(
    previewTimeout + const Duration(minutes: 2),
  );
  Object? decodedResult;
  try {
    decodedResult = jsonDecode(utf8.decode(resultPlain));
  } catch (_) {
    decodedResult = null;
  }
  if (resultType == 'error') {
    // The receiver's commit failed with a real reason (e.g. rows
    // saved but the profile could not be adopted): surface that
    // code so the UI localizes the truth instead of a generic
    // "disconnected, nothing changed".
    final code = decodedResult is Map && decodedResult['code'] is String
        ? decodedResult['code'] as String
        : 'commit_failed';
    throw TransferException(
      code,
      'The transfer could not be completed on the other device.',
    );
  }
  if (resultType != 'result' || decodedResult is! Map) {
    throw const TransferException(
      'bad_frame',
      'The transfer was interrupted. Nothing was changed.',
    );
  }
  final result = Map<String, dynamic>.from(decodedResult);
  final previewJson = result['preview'];
  if (previewJson is! Map) {
    throw const TransferException(
      'bad_frame',
      'The transfer was interrupted. Nothing was changed.',
    );
  }
  final p = Map<String, dynamic>.from(previewJson);
  // Safe casts: a peer sending strings where numbers belong must
  // not crash the sender with a raw TypeError.
  int count(String key) {
    final value = p[key];
    return value is num && value.isFinite ? value.toInt() : 0;
  }

  final rawKeys = p['settingsKeys'];
  return TransferResult(
    direction: session.direction,
    alreadyApplied: result['alreadyApplied'] == true,
    planHash: result['planHash'] is String ? result['planHash'] as String : '',
    preview: TransferPreview(
      newRows: count('newRows'),
      updatedRows: count('updatedRows'),
      existingRows: count('existingRows'),
      conflicts: count('conflicts'),
      rejected: count('rejected'),
      settingsChanged: count('settingsChanged'),
      settingsKeys: [
        if (rawKeys is List)
          for (final key in rawKeys)
            if (key is String) key,
      ],
      profileCreated: p['profileCreated'] == true,
      profileConflict: p['profileConflict'] == true,
      adultRejected: count('adultRejected'),
      guestBucket: p['guestBucket'] == true,
      senderIsKids: p['senderIsKids'] == true,
      targetIsKids: p['targetIsKids'] == true,
    ),
  );
}

/// Runs the receiver half: manifest, chunks, validation, preview
/// decision, atomic commit, sealed result back to the sender.
Future<TransferResult> _runReceiver(
  _SealedSession session,
  String transferId,
  TransferPreviewDecision decide,
  Future<bool> Function(TransferMergePlan plan) commit,
  TransferCurrentSnapshot currentSnapshot,
  void Function(int received, int total)? onProgress, {
  Duration previewTimeout = _previewTimeout,
  Duration chunkPhaseTimeout = _chunkPhaseTimeout,
}) async {
  final chunkClock = Stopwatch()..start();
  Duration chunkBudget() {
    final remaining = chunkPhaseTimeout - chunkClock.elapsed;
    if (remaining <= Duration.zero) {
      throw const TransferException(
        'timeout',
        'The transfer timed out. Nothing was changed.',
      );
    }
    return remaining < _chunkTimeout ? remaining : _chunkTimeout;
  }

  final manifest = TransferManifest.fromJson(
    await session.readJson('manifest', chunkBudget()),
  );
  if (manifest.transferId != transferId) {
    throw const TransferException(
      'bad_manifest',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  final assembler = ChunkAssembler(manifest);
  var chunkFrames = 0;
  while (!assembler.complete) {
    if (++chunkFrames > manifest.chunkCount + _maxExtraChunkFrames) {
      throw const TransferException(
        'bad_chunk',
        'Transfer data is damaged. Nothing was changed.',
      );
    }
    final (type, plain) = await session.readSealed(chunkBudget());
    if (type != 'chunk' || plain.length < 4) {
      throw const TransferException(
        'bad_chunk',
        'Transfer data is damaged. Nothing was changed.',
      );
    }
    final index = ByteData.sublistView(plain).getUint32(0);
    assembler.add(index, Uint8List.sublistView(plain, 4));
    onProgress?.call(assembler.receivedChunks, manifest.chunkCount);
  }
  final payload = validateTransferPayload(assembler.finish());
  if (payload.transferId != transferId) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  // Preview → revalidate → commit. The displayed plan is cached
  // by the UI, but receiver state can change under the preview
  // (another import, a sync, the user editing elsewhere). Before
  // committing, the plan is recomputed from a fresh snapshot for
  // the same target/settings; if it differs, the user reviews
  // the fresh preview instead of the stale numbers landing.
  TransferMergePlan? plan;
  for (var attempt = 0; attempt < 3; attempt++) {
    String? chosenTarget;
    bool? chosenSettings;
    TransferMergePlan planFor(String targetProfileId, bool applySettings) {
      chosenTarget = targetProfileId;
      chosenSettings = applySettings;
      return computeTransferPlan(
        payload: payload,
        current: currentSnapshot(targetProfileId),
        targetProfileId: targetProfileId,
        applySettings: applySettings,
      );
    }

    try {
      plan = await session.raceDisconnect(
        session.raceCancel(
          decide(payload, planFor).timeout(previewTimeout),
        ),
      );
    } on TimeoutException {
      session.sendJson('reject', const {});
      throw const TransferException(
        'timeout',
        'The transfer timed out. Nothing was changed.',
      );
    }
    if (plan == null) {
      session.sendJson('reject', const {});
      throw const TransferException(
        'refused',
        'Transfer refused. Nothing was changed.',
      );
    }
    if (chosenTarget == null || chosenSettings == null) break;
    final fresh = computeTransferPlan(
      payload: payload,
      current: currentSnapshot(chosenTarget!),
      targetProfileId: chosenTarget!,
      applySettings: chosenSettings!,
    );
    if (fresh.planHash == plan.planHash) break;
    if (attempt == 2) {
      try {
        session.sendJson('error', const {'code': 'preview_stale'});
      } catch (_) {
        // Peer already gone; the local refusal still stands.
      }
      throw const TransferException(
        'preview_stale',
        'Data on this device changed during review. '
        'Nothing was changed; start the transfer again.',
      );
    }
    plan = null;
  }
  if (session.pump.peerGone) {
    throw const TransferException(
      'disconnected',
      'The other device disconnected. Nothing was changed.',
    );
  }
  final commitPlan = plan!;
  final bool applied;
  try {
    applied = await commit(commitPlan);
  } on TransferException catch (e) {
    // Tell the sender the real failure code; a silent socket close
    // would read as "disconnected, nothing changed" even when the
    // commit partially landed (adopt failure).
    try {
      session.sendJson('error', {'code': e.code});
    } catch (_) {
      // Peer already gone; the local failure still stands.
    }
    rethrow;
  }
  try {
    session.sendJson('result', {
      'preview': commitPlan.preview.toJson(),
      'alreadyApplied': !applied,
      'planHash': commitPlan.planHash,
    });
  } catch (_) {
    // Commit already landed; a cancel/disconnect racing the ack
    // must not turn a completed commit into a reported failure.
  }
  return TransferResult(
    direction: session.direction,
    preview: commitPlan.preview,
    alreadyApplied: !applied,
    planHash: commitPlan.planHash,
  );
}

/// Exchanges device names over the sealed channel. Names never
/// ride the plaintext hello: any LAN connector could otherwise
/// harvest hostnames before authentication. Only a peer that
/// proved the QR secret learns the name, and only in time for
/// the SAS screen to show it.
Future<String> _exchangeNames(
  _SealedSession session,
  String deviceName,
) async {
  session.sendJson('intro', {'name': sanitizeDeviceName(deviceName)});
  final intro = await session.readJson('intro', _confirmTimeout);
  return sanitizeDeviceName(intro['name']);
}

/// Both sides confirm the SAS explicitly, in parallel: each sends
/// its sealed confirmation only after its own user agreed, and waits
/// for the peer's. Either refusal aborts before payload.
Future<void> _confirmSas(
  _SealedSession session,
  String sas,
  String peerName,
  TransferSasConfirm confirm, {
  Duration confirmTimeout = _confirmTimeout,
}) async {
  bool local;
  try {
    local = await session.raceCancel(
      confirm(sas, peerName, session.direction).timeout(confirmTimeout),
    );
  } on TimeoutException {
    session.sendJson('reject', const {});
    throw const TransferException(
      'timeout',
      'The transfer timed out. Nothing was changed.',
    );
  }
  if (!local) {
    session.sendJson('reject', const {});
    throw const TransferException(
      'refused',
      'Transfer refused. Nothing was changed.',
    );
  }
  session.sendJson('confirm', const {'sas': true});
  await session.readJson('confirm', confirmTimeout);
}

/// Host side: displays the QR, accepts guests until one presents a
/// valid authenticated hello.
///
/// An unauthenticated connection — a stray device, a wrong or
/// companion secret, a replayed hello, a silent socket — never burns
/// the QR: that connection is dropped and the host keeps waiting
/// inside the TTL, up to [transferMaxFailedAttempts] failed attempts.
/// The secret is claimed only after the guest proof verifies, so a
/// photographed QR still cannot be reused after a real session, but
/// a stranger on the LAN cannot DoS the pairing by connecting first.
class TransferHost {
  TransferHost._(this._server, this.qr, this._secret, this._clock);

  final ServerSocket _server;
  final TransferQr qr;
  final TransferSecret _secret;
  final Stopwatch _clock;

  StreamSubscription<Socket>? _subscription;
  final List<Socket> _pendingSockets = [];
  Completer<Socket>? _acceptWaiter;
  _FramePump? _activePump;
  final Completer<void> _cancelSignal = Completer<void>();
  bool _cancelled = false;
  bool _closed = false;

  /// Binds an ephemeral LAN port and mints the one-shot secret.
  /// [addressOverride] exists for loopback tests.
  static Future<TransferHost> start({
    String? addressOverride,
    int port = 0,
  }) async {
    final ServerSocket server;
    try {
      server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    } on SocketException {
      throw const TransferException(
        'no_network',
        'Connect this device to Wi-Fi first.',
      );
    }
    final address = addressOverride ?? await _lanAddress();
    if (address == null) {
      await server.close();
      throw const TransferException(
        'no_network',
        'Connect this device to Wi-Fi first.',
      );
    }
    final clock = Stopwatch()..start();
    final secret = TransferSecret.fresh(clock.elapsedMilliseconds);
    return TransferHost._(
      server,
      TransferQr(address: address, port: server.port, secret: secret.value),
      secret,
      clock,
    );
  }

  static Future<String?> _lanAddress() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    return pickTransferLanAddress([
      for (final interface in interfaces)
        for (final address in interface.addresses)
          if (!address.isLoopback && !address.isLinkLocal) address.address,
    ]);
  }

  int get remainingMs => _secret.remainingMs(_clock.elapsedMilliseconds);

  /// Cancels waiting and any in-flight session: the listener, queued
  /// sockets, and the active guest socket are all closed, and the
  /// secret is burned.
  void cancel() {
    _cancelled = true;
    if (!_cancelSignal.isCompleted) _cancelSignal.complete();
    _secret.burn();
    _activePump?.close();
    for (final socket in _pendingSockets) {
      socket.destroy();
    }
    _pendingSockets.clear();
    final waiter = _acceptWaiter;
    _acceptWaiter = null;
    if (waiter != null && !waiter.isCompleted) {
      waiter.completeError(
        const TransferException(
          'cancelled',
          'Transfer cancelled. Nothing was changed.',
        ),
      );
    }
    unawaited(close());
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _secret.burn();
    await _subscription?.cancel();
    _subscription = null;
    for (final socket in _pendingSockets) {
      socket.destroy();
    }
    _pendingSockets.clear();
    await _server.close();
  }

  Future<Socket> _acceptNext() async {
    if (_cancelled) {
      throw const TransferException(
        'cancelled',
        'Transfer cancelled. Nothing was changed.',
      );
    }
    if (_pendingSockets.isNotEmpty) return _pendingSockets.removeAt(0);
    final remaining = remainingMs;
    if (remaining <= 0) {
      throw const TransferException(
        'secret_expired',
        'This transfer code expired. Create a new QR code.',
      );
    }
    final completer = Completer<Socket>();
    _acceptWaiter = completer;
    final timer = Timer(Duration(milliseconds: remaining.clamp(0, 120000)), () {
      if (!completer.isCompleted) {
        completer.completeError(
          const TransferException(
            'secret_expired',
            'This transfer code expired. Create a new QR code.',
          ),
        );
      }
    });
    try {
      return await completer.future;
    } finally {
      timer.cancel();
      if (identical(_acceptWaiter, completer)) _acceptWaiter = null;
    }
  }

  /// Waits for an authenticated guest, runs the session to
  /// completion, and always burns the secret and closes the
  /// listener afterwards.
  Future<TransferResult> run({
    required TransferDirection direction,
    required String deviceName,
    required TransferSasConfirm confirmSas,
    required List<int> Function(String transferId) providePayload,
    required TransferPreviewDecision decidePreview,
    required Future<bool> Function(TransferMergePlan plan) commit,
    required TransferCurrentSnapshot currentSnapshot,
    void Function(int done, int total)? onProgress,
    Duration confirmTimeout = _confirmTimeout,
    Duration previewTimeout = _previewTimeout,
    Duration chunkPhaseTimeout = _chunkPhaseTimeout,
  }) async {
    _subscription = _server.listen(
      (socket) {
        if (_cancelled || _closed) {
          socket.destroy();
          return;
        }
        // Bound the queue so a connection flood cannot pile up
        // sockets while one hello is being checked.
        if (_pendingSockets.length >= transferMaxFailedAttempts) {
          socket.destroy();
          return;
        }
        final waiter = _acceptWaiter;
        if (waiter != null && !waiter.isCompleted) {
          _acceptWaiter = null;
          waiter.complete(socket);
        } else {
          _pendingSockets.add(socket);
        }
      },
      onError: (Object e) {
        final waiter = _acceptWaiter;
        if (waiter != null && !waiter.isCompleted) {
          waiter.completeError(e);
        }
      },
    );
    try {
      var failedAttempts = 0;
      while (true) {
        final socket = await _acceptNext();
        final pump = _FramePump(socket);
        _activePump = pump;
        try {
          final key = CompanionKey.generate();
          final hostNonce = transferRandomHex();
          final transferId = transferRandomHex();
          pump.send({
            't': 'hello',
            'v': transferProtocolVersion,
            'hostKey': key.publicHex,
            'hostNonce': hostNonce,
            'transferId': transferId,
            'direction': direction.wireName,
          });
          // Unauthenticated phase: any failure here drops only this
          // connection. The secret is claimed after the proof
          // verifies, never before.
          final Map<String, dynamic> hello;
          final String guestKey;
          final String transcript;
          try {
            hello = await pump.read(_helloTimeout);
            if (hello['t'] != 'hello' ||
                hello['v'] != transferProtocolVersion ||
                hello['direction'] != direction.wireName) {
              throw const TransferException(
                'bad_version',
                'Update Hutatsu on both devices to move data between them.',
              );
            }
            guestKey = '${hello['guestKey'] ?? ''}';
            final guestNonce = '${hello['guestNonce'] ?? ''}';
            if (!CompanionKey.pattern.hasMatch(guestKey) ||
                !RegExp(r'^[0-9a-f]{64}$').hasMatch(guestNonce)) {
              throw const TransferException(
                'bad_handshake',
                'The transfer was interrupted. Nothing was changed.',
              );
            }
            transcript = transferTranscript(
              hostKey: key.publicHex,
              guestKey: guestKey,
              hostNonce: hostNonce,
              guestNonce: guestNonce,
              direction: direction,
              transferId: transferId,
            );
            final expected = transferProof(
              _secret.value,
              label: 'guest',
              transcript: transcript,
            );
            if (!companionProofMatches(expected, '${hello['proof'] ?? ''}')) {
              throw const TransferException(
                'bad_proof',
                'That QR code does not match. Create a new QR code.',
              );
            }
          } on TransferException {
            pump.close();
            _activePump = null;
            if (_cancelled) rethrow;
            failedAttempts++;
            if (failedAttempts >= transferMaxFailedAttempts ||
                remainingMs <= 0) {
              _secret.burn();
              throw const TransferException(
                'bad_proof',
                'That QR code does not match. Create a new QR code.',
              );
            }
            continue;
          }
          // Authenticated: claim (burns) exactly once, checking TTL.
          _secret.claim(_clock.elapsedMilliseconds);
          pump.send({
            't': 'paired',
            'proof': transferProof(
              _secret.value,
              label: 'host',
              transcript: transcript,
            ),
          });
          final keys = TransferSessionKeys.derive(
            sharedHex: key.shared(guestKey),
            transcript: transcript,
          );
          final session = _SealedSession(
            pump,
            SealedChannel(
              transferId: transferId,
              sendKey: keys.hostToGuest,
              receiveKey: keys.guestToHost,
              sendLabel: 'host',
              receiveLabel: 'guest',
            ),
            direction,
            cancelled: _cancelSignal.future,
          );
          final peerName = await _exchangeNames(session, deviceName);
          await _confirmSas(
            session,
            keys.sas,
            peerName,
            confirmSas,
            confirmTimeout: confirmTimeout,
          );
          if (direction == TransferDirection.pushToHost) {
            return await _runReceiver(
              session,
              transferId,
              decidePreview,
              commit,
              currentSnapshot,
              onProgress,
              previewTimeout: previewTimeout,
              chunkPhaseTimeout: chunkPhaseTimeout,
            );
          }
          return await _runSender(
            session,
            providePayload,
            transferId,
            onProgress,
            previewTimeout: previewTimeout,
          );
        } finally {
          pump.close();
          if (identical(_activePump, pump)) _activePump = null;
        }
      }
    } finally {
      await close();
    }
  }
}

/// Guest side: scanned the QR, connects to the host. Cancellable:
/// [cancel] closes the socket wherever the session currently is, so
/// a working-phase cancel on the phone really ends the session
/// instead of only changing the screen.
class TransferGuestSession {
  _FramePump? _pump;
  final Completer<void> _cancelSignal = Completer<void>();
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    if (!_cancelSignal.isCompleted) _cancelSignal.complete();
    _pump?.close();
  }

  Future<TransferResult> run({
    required TransferQr qr,
    required TransferDirection direction,
    required String deviceName,
    required TransferSasConfirm confirmSas,
    required List<int> Function(String transferId) providePayload,
    required TransferPreviewDecision decidePreview,
    required Future<bool> Function(TransferMergePlan plan) commit,
    required TransferCurrentSnapshot currentSnapshot,
    void Function(int done, int total)? onProgress,
    Duration confirmTimeout = _confirmTimeout,
    Duration previewTimeout = _previewTimeout,
    Duration chunkPhaseTimeout = _chunkPhaseTimeout,
  }) async {
    // Cancel races the connect itself: an unroutable address
    // would otherwise hold the guest for the full handshake
    // timeout after the user already cancelled.
    final connectFuture = Socket.connect(
      qr.address,
      qr.port,
      timeout: _handshakeTimeout,
    );
    final Socket socket;
    try {
      socket = await Future.any([
        connectFuture,
        _cancelSignal.future.then<Socket>(
          (_) => throw const TransferException(
            'cancelled',
            'Transfer cancelled. Nothing was changed.',
          ),
        ),
      ]);
    } catch (_) {
      // If the connect eventually lands after a cancel, close it
      // instead of leaking a socket nobody owns.
      unawaited(
        connectFuture.then((late) => late.destroy()).catchError((_) {}),
      );
      rethrow;
    }
    if (_cancelled) {
      socket.destroy();
      throw const TransferException(
        'cancelled',
        'Transfer cancelled. Nothing was changed.',
      );
    }
    final pump = _FramePump(socket);
    _pump = pump;
    try {
      final hello = await pump.read(_handshakeTimeout);
      if (hello['t'] != 'hello' || hello['v'] != transferProtocolVersion) {
        throw const TransferException(
          'bad_version',
          'Update Hutatsu on both devices to move data between them.',
        );
      }
      if (hello['direction'] != direction.wireName) {
        throw const TransferException(
          'direction_mismatch',
          'Both devices chose different directions. Start again.',
        );
      }
      final hostKey = '${hello['hostKey'] ?? ''}';
      final hostNonce = '${hello['hostNonce'] ?? ''}';
      final transferId = '${hello['transferId'] ?? ''}';
      if (!CompanionKey.pattern.hasMatch(hostKey) ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(hostNonce) ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(transferId)) {
        throw const TransferException(
          'bad_handshake',
          'The transfer was interrupted. Nothing was changed.',
        );
      }
      final key = CompanionKey.generate();
      final guestNonce = transferRandomHex();
      final transcript = transferTranscript(
        hostKey: hostKey,
        guestKey: key.publicHex,
        hostNonce: hostNonce,
        guestNonce: guestNonce,
        direction: direction,
        transferId: transferId,
      );
      pump.send({
        't': 'hello',
        'v': transferProtocolVersion,
        'guestKey': key.publicHex,
        'guestNonce': guestNonce,
        'direction': direction.wireName,
        'proof': transferProof(qr.secret, label: 'guest', transcript: transcript),
      });
      final paired = await pump.read(_handshakeTimeout);
      final expected = transferProof(
        qr.secret,
        label: 'host',
        transcript: transcript,
      );
      if (paired['t'] != 'paired' ||
          !companionProofMatches(expected, '${paired['proof'] ?? ''}')) {
        throw const TransferException(
          'bad_proof',
          'That QR code does not match. Create a new QR code.',
        );
      }
      final keys = TransferSessionKeys.derive(
        sharedHex: key.shared(hostKey),
        transcript: transcript,
      );
      final session = _SealedSession(
        pump,
        SealedChannel(
          transferId: transferId,
          sendKey: keys.guestToHost,
          receiveKey: keys.hostToGuest,
          sendLabel: 'guest',
          receiveLabel: 'host',
        ),
        direction,
        cancelled: _cancelSignal.future,
      );
      final peerName = await _exchangeNames(session, deviceName);
      await _confirmSas(
        session,
        keys.sas,
        peerName,
        confirmSas,
        confirmTimeout: confirmTimeout,
      );
      if (direction == TransferDirection.pushToHost) {
        return await _runSender(
          session,
          providePayload,
          transferId,
          onProgress,
          previewTimeout: previewTimeout,
        );
      }
      return await _runReceiver(
        session,
        transferId,
        decidePreview,
        commit,
        currentSnapshot,
        onProgress,
        previewTimeout: previewTimeout,
        chunkPhaseTimeout: chunkPhaseTimeout,
      );
    } finally {
      pump.close();
      if (identical(_pump, pump)) _pump = null;
    }
  }
}

/// One-shot guest convenience wrapper over [TransferGuestSession].
abstract final class TransferGuest {
  static Future<TransferResult> run({
    required TransferQr qr,
    required TransferDirection direction,
    required String deviceName,
    required TransferSasConfirm confirmSas,
    required List<int> Function(String transferId) providePayload,
    required TransferPreviewDecision decidePreview,
    required Future<bool> Function(TransferMergePlan plan) commit,
    required TransferCurrentSnapshot currentSnapshot,
    void Function(int done, int total)? onProgress,
    Duration confirmTimeout = _confirmTimeout,
    Duration previewTimeout = _previewTimeout,
    Duration chunkPhaseTimeout = _chunkPhaseTimeout,
  }) => TransferGuestSession().run(
    qr: qr,
    direction: direction,
    deviceName: deviceName,
    confirmSas: confirmSas,
    providePayload: providePayload,
    decidePreview: decidePreview,
    commit: commit,
    currentSnapshot: currentSnapshot,
    onProgress: onProgress,
    confirmTimeout: confirmTimeout,
    previewTimeout: previewTimeout,
    chunkPhaseTimeout: chunkPhaseTimeout,
  );
}
