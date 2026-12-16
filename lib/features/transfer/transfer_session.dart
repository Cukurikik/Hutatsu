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

/// NDJSON frame pump over one socket with a hard frame cap, so a
/// peer cannot make the receiver allocate without bound.
class _FramePump {
  _FramePump(this.socket) {
    socket.setOption(SocketOption.tcpNoDelay, true);
    _subscription = socket.listen(
      (bytes) {
        for (final byte in bytes) {
          if (byte == 10) {
            try {
              final decoded = jsonDecode(utf8.decode(_buffer));
              if (decoded is! Map) throw const FormatException('frame');
              _frames.add(Map<String, dynamic>.from(decoded));
            } catch (e) {
              _frames.addError(
                const TransferException(
                  'bad_frame',
                  'The transfer was interrupted. Nothing was changed.',
                ),
              );
              close();
              return;
            }
            _buffer.clear();
          } else {
            _buffer.add(byte);
            if (_buffer.length > _maxFrameBytes) {
              _frames.addError(
                const TransferException(
                  'frame_too_large',
                  'The transfer was interrupted. Nothing was changed.',
                ),
              );
              close();
              return;
            }
          }
        }
      },
      onError: (Object e) {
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
        if (!_frames.isClosed) unawaited(_frames.close());
      },
    );
    _reader = StreamIterator(_frames.stream);
  }

  final Socket socket;
  final _frames = StreamController<Map<String, dynamic>>();
  final _buffer = <int>[];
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
  _SealedSession(this.pump, this.channel, this.direction);

  final _FramePump pump;
  final SealedChannel channel;
  final TransferDirection direction;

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
  void Function(int sent, int total)? onProgress,
) async {
  final payload = providePayload(transferId);
  final manifest = TransferManifest.of(transferId, payload);
  session.sendJson('manifest', manifest.toJson());
  final chunks = splitTransferPayload(payload);
  for (var i = 0; i < chunks.length; i++) {
    final body = Uint8List(4 + chunks[i].length);
    ByteData.sublistView(body).setUint32(0, i);
    body.setRange(4, body.length, chunks[i]);
    session.sendSealed('chunk', body);
    onProgress?.call(i + 1, chunks.length);
  }
  final result = await session.readJson('result', const Duration(minutes: 10));
  final previewJson = result['preview'];
  if (previewJson is! Map) {
    throw const TransferException(
      'bad_frame',
      'The transfer was interrupted. Nothing was changed.',
    );
  }
  final p = Map<String, dynamic>.from(previewJson);
  return TransferResult(
    direction: session.direction,
    alreadyApplied: result['alreadyApplied'] == true,
    planHash: '${result['planHash'] ?? ''}',
    preview: TransferPreview(
      newRows: (p['newRows'] as num? ?? 0).toInt(),
      updatedRows: (p['updatedRows'] as num? ?? 0).toInt(),
      existingRows: (p['existingRows'] as num? ?? 0).toInt(),
      conflicts: (p['conflicts'] as num? ?? 0).toInt(),
      rejected: (p['rejected'] as num? ?? 0).toInt(),
      settingsChanged: (p['settingsChanged'] as num? ?? 0).toInt(),
      profileCreated: p['profileCreated'] == true,
      profileConflict: p['profileConflict'] == true,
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
  TransferSnapshot Function() currentSnapshot,
  void Function(int received, int total)? onProgress,
) async {
  final manifest = TransferManifest.fromJson(
    await session.readJson('manifest', _chunkTimeout),
  );
  if (manifest.transferId != transferId) {
    throw const TransferException(
      'bad_manifest',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  final assembler = ChunkAssembler(manifest);
  while (!assembler.complete) {
    final (type, plain) = await session.readSealed(_chunkTimeout);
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
  final current = currentSnapshot();
  final plan = await decide(
    payload,
    (targetProfileId, applySettings) => computeTransferPlan(
      payload: payload,
      current: current,
      targetProfileId: targetProfileId,
      applySettings: applySettings,
    ),
  );
  if (plan == null) {
    session.sendJson('reject', const {});
    throw const TransferException(
      'refused',
      'Transfer refused. Nothing was changed.',
    );
  }
  final applied = await commit(plan);
  session.sendJson('result', {
    'preview': plan.preview.toJson(),
    'alreadyApplied': !applied,
    'planHash': plan.planHash,
  });
  return TransferResult(
    direction: session.direction,
    preview: plan.preview,
    alreadyApplied: !applied,
    planHash: plan.planHash,
  );
}

/// Both sides confirm the SAS explicitly, in parallel: each sends
/// its sealed confirmation only after its own user agreed, and waits
/// for the peer's. Either refusal aborts before payload.
Future<void> _confirmSas(
  _SealedSession session,
  String sas,
  String peerName,
  TransferSasConfirm confirm,
) async {
  final local = await confirm(sas, peerName, session.direction);
  if (!local) {
    session.sendJson('reject', const {});
    throw const TransferException(
      'refused',
      'Transfer refused. Nothing was changed.',
    );
  }
  session.sendJson('confirm', const {'sas': true});
  await session.readJson('confirm', _confirmTimeout);
}

/// Host side: displays the QR, accepts exactly one guest.
class TransferHost {
  TransferHost._(this._server, this.qr, this._secret, this._clock);

  final ServerSocket _server;
  final TransferQr qr;
  final TransferSecret _secret;
  final Stopwatch _clock;
  bool _claimed = false;

  /// Binds an ephemeral LAN port and mints the one-shot secret.
  /// [addressOverride] exists for loopback tests.
  static Future<TransferHost> start({
    String? addressOverride,
    int port = 0,
  }) async {
    final server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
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
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        if (!address.isLoopback && !address.isLinkLocal) {
          return address.address;
        }
      }
    }
    return null;
  }

  int get remainingMs => _secret.remainingMs(_clock.elapsedMilliseconds);

  Future<void> close() async {
    _secret.burn();
    await _server.close();
  }

  /// Waits for the one guest, runs the session to completion, and
  /// always burns the secret and closes the listener afterwards.
  Future<TransferResult> run({
    required TransferDirection direction,
    required String deviceName,
    required TransferSasConfirm confirmSas,
    required List<int> Function(String transferId) providePayload,
    required TransferPreviewDecision decidePreview,
    required Future<bool> Function(TransferMergePlan plan) commit,
    required TransferSnapshot Function() currentSnapshot,
    void Function(int done, int total)? onProgress,
  }) async {
    try {
      final socket = await _acceptOne();
      final pump = _FramePump(socket);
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
          'name': sanitizeDeviceName(deviceName),
        });
        final hello = await pump.read(_handshakeTimeout);
        // One attempt only: claim (and burn) before checking the
        // proof, so wrong secrets, companion secrets, and replays
        // all leave nothing reusable behind.
        _secret.claim(_clock.elapsedMilliseconds);
        if (hello['t'] != 'hello' ||
            hello['v'] != transferProtocolVersion ||
            hello['direction'] != direction.wireName) {
          throw const TransferException(
            'bad_version',
            'Update Hutatsu on both devices to move data between them.',
          );
        }
        final guestKey = '${hello['guestKey'] ?? ''}';
        final guestNonce = '${hello['guestNonce'] ?? ''}';
        if (!CompanionKey.pattern.hasMatch(guestKey) ||
            !RegExp(r'^[0-9a-f]{64}$').hasMatch(guestNonce)) {
          throw const TransferException(
            'bad_handshake',
            'The transfer was interrupted. Nothing was changed.',
          );
        }
        final transcript = transferTranscript(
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
        );
        await _confirmSas(
          session,
          keys.sas,
          sanitizeDeviceName(hello['name']),
          confirmSas,
        );
        if (direction == TransferDirection.pushToHost) {
          return await _runReceiver(
            session,
            transferId,
            decidePreview,
            commit,
            currentSnapshot,
            onProgress,
          );
        }
        return await _runSender(session, providePayload, transferId, onProgress);
      } finally {
        pump.close();
      }
    } finally {
      await close();
    }
  }

  Future<Socket> _acceptOne() async {
    final completer = Completer<Socket>();
    late StreamSubscription<Socket> subscription;
    final timer = Timer(
      Duration(milliseconds: remainingMs.clamp(0, 120000)),
      () {
        if (!completer.isCompleted) {
          completer.completeError(
            const TransferException(
              'secret_expired',
              'This transfer code expired. Create a new QR code.',
            ),
          );
        }
      },
    );
    subscription = _server.listen(
      (socket) {
        if (_claimed || completer.isCompleted) {
          socket.destroy();
          return;
        }
        _claimed = true;
        completer.complete(socket);
      },
      onError: (Object e) {
        if (!completer.isCompleted) completer.completeError(e);
      },
    );
    try {
      return await completer.future;
    } finally {
      timer.cancel();
      await subscription.cancel();
    }
  }
}

/// Guest side: scanned the QR, connects to the host.
abstract final class TransferGuest {
  static Future<TransferResult> run({
    required TransferQr qr,
    required TransferDirection direction,
    required String deviceName,
    required TransferSasConfirm confirmSas,
    required List<int> Function(String transferId) providePayload,
    required TransferPreviewDecision decidePreview,
    required Future<bool> Function(TransferMergePlan plan) commit,
    required TransferSnapshot Function() currentSnapshot,
    void Function(int done, int total)? onProgress,
  }) async {
    final socket = await Socket.connect(
      qr.address,
      qr.port,
      timeout: _handshakeTimeout,
    );
    final pump = _FramePump(socket);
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
        'name': sanitizeDeviceName(deviceName),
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
      );
      await _confirmSas(
        session,
        keys.sas,
        sanitizeDeviceName(hello['name']),
        confirmSas,
      );
      if (direction == TransferDirection.pushToHost) {
        return await _runSender(session, providePayload, transferId, onProgress);
      }
      return await _runReceiver(
        session,
        transferId,
        decidePreview,
        commit,
        currentSnapshot,
        onProgress,
      );
    } finally {
      pump.close();
    }
  }
}
