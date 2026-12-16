import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart' as pc;

import '../companion/companion_wire.dart';

/// Wire protocol for one-shot LAN device transfer (round 69, option 8).
///
/// This is deliberately a SEPARATE session from the companion remote:
/// the companion QR secret is persistent and its post-pairing frames are
/// plaintext, so neither its secret, its PIN, nor its remembered token
/// authorizes moving library data. A transfer session instead uses a
/// fresh 256-bit secret shown only in a QR code, valid for
/// [transferSecretTtl] and burned by any outcome (success, refusal,
/// expiry, or failure). After an ECDH P-256 handshake whose transcript
/// is HMAC-authenticated with that secret, every frame is sealed with
/// AES-256-GCM under direction-specific keys derived from the ECDH
/// secret, with a strictly increasing counter per direction as both
/// nonce material and replay guard. There is no plaintext fallback and
/// no downgrade path: a peer that does not speak version
/// [transferProtocolVersion] is refused before any payload moves.
const int transferProtocolVersion = 1;

/// How long a transfer QR secret stays usable, measured on the host's
/// monotonic clock so wall-clock skew between phone and TV cannot
/// extend or shorten it.
const Duration transferSecretTtl = Duration(seconds: 120);

/// Largest payload (whole, before chunking) a receiver accepts.
const int transferMaxPayloadBytes = 32 * 1024 * 1024;

/// Largest plaintext carried by one sealed chunk frame.
const int transferChunkBytes = 128 * 1024;

/// Direction of the data flow inside one host/guest connection. The
/// host displays the QR (a TV has a screen but no camera); the guest
/// scans it (a phone has a camera). Data may flow guest→host
/// ([pushToHost], phone sends to TV) or host→guest ([exportToGuest],
/// the phone asks the TV to export, covering TV→phone without needing
/// a server on the phone).
enum TransferDirection {
  pushToHost('push'),
  exportToGuest('export');

  const TransferDirection(this.wireName);
  final String wireName;

  static TransferDirection? fromWire(Object? value) {
    for (final d in values) {
      if (d.wireName == value) return d;
    }
    return null;
  }
}

/// A transfer failure with a stable machine-readable [code] so the UI
/// can localize it and tests can pin the exact refusal reason.
class TransferException implements Exception {
  const TransferException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => 'TransferException($code): $message';
}

/// 32 secure-random bytes as lowercase hex (secret, nonce, transfer id).
String transferRandomHex([Random? random]) {
  final rnd = random ?? Random.secure();
  return List.generate(
    32,
    (_) => rnd.nextInt(256),
  ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

final RegExp _hex64 = RegExp(r'^[0-9a-f]{64}$');
final RegExp _ipv4Port = RegExp(
  r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3}):(\d{1,5})$',
);

/// One-shot QR secret. [claim] succeeds exactly once and only before
/// expiry; every other outcome burns it, so a photographed QR, a
/// refused session, and a finished session all leave nothing reusable.
class TransferSecret {
  TransferSecret({
    required this.value,
    required int createdAtMs,
    this.ttl = transferSecretTtl,
  }) : _expiresAtMs = createdAtMs + ttl.inMilliseconds;

  factory TransferSecret.fresh(int nowMs, [Random? random]) => TransferSecret(
    value: transferRandomHex(random),
    createdAtMs: nowMs,
  );

  final String value;
  final Duration ttl;
  final int _expiresAtMs;
  bool _burned = false;

  bool get burned => _burned;
  int remainingMs(int nowMs) => _expiresAtMs - nowMs;
  bool expiredAt(int nowMs) => nowMs >= _expiresAtMs;

  /// Consumes the secret for one session attempt. Throws
  /// [TransferException] `secret_expired` or `secret_used`; either way
  /// the secret is burned, including on a wrong-secret attempt handled
  /// by the caller via [burn].
  void claim(int nowMs) {
    if (_burned) {
      throw const TransferException(
        'secret_used',
        'This transfer code was already used. Create a new QR code.',
      );
    }
    _burned = true;
    if (expiredAt(nowMs)) {
      throw const TransferException(
        'secret_expired',
        'This transfer code expired. Create a new QR code.',
      );
    }
  }

  void burn() => _burned = true;

  /// Constant-time comparison against a presented secret.
  bool matches(String presented) => companionProofMatches(value, presented);
}

/// Parsed contents of a transfer QR code. Parsing is strict: the
/// companion remote QR scheme, a PIN parameter, a missing/short secret,
/// and a non-IPv4 address are all refused, so the two QR flows can
/// never be confused for each other.
class TransferQr {
  const TransferQr({
    required this.address,
    required this.port,
    required this.secret,
  });

  final String address;
  final int port;
  final String secret;

  String encode() =>
      'hutatsu-transfer://pair?v=$transferProtocolVersion'
      '&address=$address:$port&secret=$secret';

  static TransferQr parse(String raw) {
    final text = raw.trim();
    final uri = Uri.tryParse(text);
    // Strict shape: no fragment, no path, no userinfo or port in
    // the authority, and exactly the three known query parameters
    // once each. Duplicate parameters, extra parameters, and
    // authority tricks are refused rather than normalized, so the
    // address dialed is the one the QR plainly names.
    if (uri == null ||
        uri.scheme != 'hutatsu-transfer' ||
        uri.host != 'pair' ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.path.isNotEmpty ||
        uri.hasFragment ||
        text.contains('#') ||
        // Percent-encoding is not the raw QR shape encode()
        // emits: a `%61`-spelled secret (or parameter name, or
        // address) is refused rather than decoded into shape.
        text.contains('%') ||
        text.contains(RegExp(r'\s'))) {
      throw const TransferException(
        'bad_qr',
        'This is not a Hutatsu transfer QR code.',
      );
    }
    final paramKeys = <String>[];
    for (final pair in uri.query.split('&')) {
      final eq = pair.indexOf('=');
      if (eq <= 0) {
        throw const TransferException(
          'bad_qr',
          'Transfer QR code is damaged.',
        );
      }
      paramKeys.add(Uri.decodeQueryComponent(pair.substring(0, eq)));
    }
    const allowedParams = {'v', 'address', 'secret'};
    if (paramKeys.length != allowedParams.length ||
        !paramKeys.toSet().containsAll(allowedParams)) {
      // pin/qr parameters keep their specific refusal below.
      if (!paramKeys.contains('pin') && !paramKeys.contains('qr')) {
        throw const TransferException(
          'bad_qr',
          'Transfer QR code is damaged.',
        );
      }
    }
    if (uri.queryParameters['v'] != '$transferProtocolVersion') {
      throw const TransferException(
        'bad_version',
        'Update Hutatsu on both devices to move data between them.',
      );
    }
    if (uri.queryParameters.containsKey('pin') ||
        uri.queryParameters.containsKey('qr')) {
      throw const TransferException(
        'bad_qr',
        'Transfer uses its own one-time QR code, not the remote code.',
      );
    }
    final secret = uri.queryParameters['secret'] ?? '';
    if (!_hex64.hasMatch(secret)) {
      throw const TransferException('bad_qr', 'Transfer QR code is damaged.');
    }
    final match = _ipv4Port.firstMatch(uri.queryParameters['address'] ?? '');
    if (match == null) {
      throw const TransferException('bad_qr', 'Transfer QR code is damaged.');
    }
    // Leading-zero octets are refused: `010.0.0.1` is octal to
    // inet_aton-style resolvers and decimal to others, so the
    // address the guest dials must be the one the QR plainly
    // names. The returned address is rebuilt from the parsed
    // octets (canonical form), never the raw QR text.
    if ([for (var i = 1; i <= 5; i++) match.group(i)!].any(
      (part) => part.length > 1 && part.startsWith('0'),
    )) {
      throw const TransferException('bad_qr', 'Transfer QR code is damaged.');
    }
    final octets = [for (var i = 1; i <= 4; i++) int.parse(match.group(i)!)];
    if (octets.any((o) => o > 255)) {
      throw const TransferException('bad_qr', 'Transfer QR code is damaged.');
    }
    // LAN only: a transfer QR must point at a private IPv4 address
    // (RFC 1918) on an unprivileged port. A photographed or crafted
    // QR must not be able to aim the guest at a public host, a
    // link-local/multicast address, this device's own loopback
    // services, or a well-known service port.
    final isPrivate =
        octets[0] == 10 ||
        (octets[0] == 172 && octets[1] >= 16 && octets[1] <= 31) ||
        (octets[0] == 192 && octets[1] == 168);
    if (!isPrivate) {
      throw const TransferException('bad_qr', 'Transfer QR code is damaged.');
    }
    final port = int.parse(match.group(5)!);
    if (port < 1024 || port > 65535) {
      throw const TransferException('bad_qr', 'Transfer QR code is damaged.');
    }
    return TransferQr(
      address: octets.join('.'),
      port: port,
      secret: secret,
    );
  }
}

/// Picks the LAN address the host advertises in its QR code: the
/// first RFC 1918 private IPv4 address, or null when the device
/// has none. Advertising a public/VPN/docker address would aim
/// the guest at an interface the QR parser itself refuses (LAN
/// only), so public-only is an honest "no network" instead.
String? pickTransferLanAddress(List<String> addresses) {
  for (final address in addresses) {
    final parts = address.split('.');
    if (parts.length != 4) continue;
    // Same canonical-form rule as the QR parser: a leading-zero
    // octet would be refused by the guest, so never advertise it.
    if (parts.any((part) => part.length > 1 && part.startsWith('0'))) {
      continue;
    }
    final octets = [for (final part in parts) int.tryParse(part)];
    if (octets.any((o) => o == null || o < 0 || o > 255)) continue;
    final a = octets[0]!;
    final b = octets[1]!;
    if (a == 10 ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168)) {
      return octets.join('.');
    }
  }
  return null;
}

/// Strips control/RTL-override characters from a peer-supplied device
/// name and caps its length, so a hostile name cannot break the
/// confirmation layout on TV or phone.
String sanitizeDeviceName(Object? raw) {
  final text = raw is String ? raw : '';
  // Drop control chars, every bidi override/isolate/mark, the BOM,
  // and lone surrogates (a peer can send unpaired halves that
  // render as replacement glyphs or break text layout). The cap
  // counts runes, so it can never split a surrogate pair either.
  final cleaned = String.fromCharCodes(
    text.runes.where(
      (r) =>
          r >= 0x20 &&
          !(r >= 0x7f && r <= 0x9f) &&
          r != 0x061c &&
          r != 0x200e &&
          r != 0x200f &&
          r != 0xfeff &&
          !(r >= 0x202a && r <= 0x202e) &&
          !(r >= 0x2066 && r <= 0x2069) &&
          !(r >= 0xd800 && r <= 0xdfff),
    ),
  ).trim();
  if (cleaned.isEmpty) return 'Hutatsu device';
  return cleaned.runes.length <= 40
      ? cleaned
      : String.fromCharCodes(cleaned.runes.take(40));
}

/// The exact handshake transcript both sides HMAC with the QR secret.
/// Binding both ECDH public keys, both nonces, the direction, and the
/// transfer id means a MITM that swaps a key, flips the direction, or
/// replays an old handshake produces proofs neither side accepts.
String transferTranscript({
  required String hostKey,
  required String guestKey,
  required String hostNonce,
  required String guestNonce,
  required TransferDirection direction,
  required String transferId,
}) =>
    'hutatsu-transfer-v$transferProtocolVersion|$hostKey|$guestKey|'
    '$hostNonce|$guestNonce|${direction.wireName}|$transferId';

/// HMAC-SHA256 proof over the transcript, labelled by role so a host
/// proof can never be replayed as a guest proof.
String transferProof(
  String secret, {
  required String label,
  required String transcript,
}) => companionProof(secret, 'hutatsu-transfer-proof|$label|$transcript');

List<int> _hexBytes(String hex) => [
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
];

/// HKDF-SHA256 (RFC 5869) over the ECDH shared secret, salted with the
/// transcript hash so keys are bound to this exact handshake.
Uint8List transferHkdf(
  List<int> ikm, {
  required List<int> salt,
  required String info,
  int length = 64,
}) {
  final prk = Hmac(sha256, salt).convert(ikm).bytes;
  final out = <int>[];
  var block = <int>[];
  var counter = 1;
  while (out.length < length) {
    block = Hmac(
      sha256,
      prk,
    ).convert([...block, ...utf8.encode(info), counter]).bytes;
    out.addAll(block);
    counter++;
  }
  return Uint8List.fromList(out.sublist(0, length));
}

/// Direction-specific session keys plus the short authentication
/// string both screens show for explicit human comparison before any
/// payload moves.
class TransferSessionKeys {
  TransferSessionKeys._(this.hostToGuest, this.guestToHost, this.sas);

  factory TransferSessionKeys.derive({
    required String sharedHex,
    required String transcript,
  }) {
    final material = transferHkdf(
      _hexBytes(sharedHex),
      salt: sha256.convert(utf8.encode(transcript)).bytes,
      info: 'hutatsu-transfer-session-v$transferProtocolVersion',
    );
    final sasDigest = Hmac(
      sha256,
      material,
    ).convert(utf8.encode('hutatsu-transfer-sas|$transcript')).bytes;
    final sasValue =
        ((sasDigest[0] << 16) | (sasDigest[1] << 8) | sasDigest[2]) % 1000000;
    return TransferSessionKeys._(
      Uint8List.sublistView(material, 0, 32),
      Uint8List.sublistView(material, 32, 64),
      sasValue.toString().padLeft(6, '0'),
    );
  }

  final Uint8List hostToGuest;
  final Uint8List guestToHost;

  /// Six digits shown on both devices; both users must confirm the
  /// match explicitly. A relaying MITM that terminates two handshakes
  /// cannot make the two SAS values agree.
  final String sas;
}

/// AES-256-GCM sealed frame channel for one direction pair.
///
/// The sender counter starts at 1 and increases by one per frame; the
/// nonce is `0^32 || counter64`, unique per (key, direction) because
/// the keys differ per direction and the session keys are ephemeral.
/// The receiver accepts exactly the next counter — a replayed,
/// reordered, reflected, or injected frame fails AEAD or the counter
/// check, poisons the channel, and the session must die. Plaintext is
/// never accepted after the handshake.
class SealedChannel {
  SealedChannel({
    required this.transferId,
    required Uint8List sendKey,
    required Uint8List receiveKey,
    required this.sendLabel,
    required this.receiveLabel,
  }) : _sendKey = sendKey,
       _receiveKey = receiveKey;

  final String transferId;
  final String sendLabel;
  final String receiveLabel;
  final Uint8List _sendKey;
  final Uint8List _receiveKey;
  int _sendCounter = 0;
  int _receiveCounter = 0;
  bool _poisoned = false;

  bool get poisoned => _poisoned;
  int get sentFrames => _sendCounter;
  int get receivedFrames => _receiveCounter;

  Uint8List _nonce(int counter) {
    final nonce = Uint8List(12);
    ByteData.sublistView(nonce).setUint64(4, counter);
    return nonce;
  }

  Uint8List _aad(String label, int counter, String type) =>
      Uint8List.fromList(utf8.encode('$transferId|$label|$counter|$type'));

  /// Seals [plaintext] as one wire frame map `{t, c, d}`.
  Map<String, dynamic> seal(String type, List<int> plaintext) {
    if (_poisoned) {
      throw const TransferException(
        'channel_dead',
        'The secure transfer session has ended.',
      );
    }
    final counter = ++_sendCounter;
    final gcm = pc.GCMBlockCipher(pc.AESEngine())
      ..init(
        true,
        pc.AEADParameters(
          pc.KeyParameter(_sendKey),
          128,
          _nonce(counter),
          _aad(sendLabel, counter, type),
        ),
      );
    final sealed = gcm.process(Uint8List.fromList(plaintext));
    return {
      't': type,
      'c': counter,
      'd': base64Url.encode(sealed).replaceAll('=', ''),
    };
  }

  /// Opens one wire frame. Any failure poisons the channel: callers
  /// must abort the session and change nothing.
  Uint8List open(Map<String, dynamic> frame) {
    if (_poisoned) {
      throw const TransferException(
        'channel_dead',
        'The secure transfer session has ended.',
      );
    }
    try {
      final type = frame['t'];
      final counter = frame['c'];
      final data = frame['d'];
      if (type is! String || counter is! int || data is! String) {
        throw const FormatException('frame shape');
      }
      if (counter != _receiveCounter + 1) {
        throw const FormatException('frame counter');
      }
      final sealed = base64Url.decode(base64Url.normalize(data));
      if (sealed.length < 16) throw const FormatException('frame short');
      final gcm = pc.GCMBlockCipher(pc.AESEngine())
        ..init(
          false,
          pc.AEADParameters(
            pc.KeyParameter(_receiveKey),
            128,
            _nonce(counter),
            _aad(receiveLabel, counter, type),
          ),
        );
      final plain = gcm.process(sealed);
      _receiveCounter = counter;
      return plain;
    } catch (_) {
      _poisoned = true;
      throw const TransferException(
        'aead_failed',
        'The transfer was interrupted for safety. Nothing was changed.',
      );
    }
  }
}

/// Manifest sent (sealed) before payload chunks: total size, chunk
/// count, and the SHA-256 of the whole payload, so the receiver can
/// refuse an oversize transfer before allocating for it and verify
/// the reassembled bytes before preview.
class TransferManifest {
  const TransferManifest({
    required this.transferId,
    required this.totalBytes,
    required this.chunkCount,
    required this.sha256Hex,
  });

  factory TransferManifest.of(String transferId, List<int> payload) {
    if (payload.length > transferMaxPayloadBytes) {
      throw const TransferException(
        'payload_too_large',
        'This library is too large to move in one transfer.',
      );
    }
    return TransferManifest(
      transferId: transferId,
      totalBytes: payload.length,
      chunkCount: payload.isEmpty
          ? 0
          : (payload.length + transferChunkBytes - 1) ~/ transferChunkBytes,
      sha256Hex: sha256.convert(payload).toString(),
    );
  }

  factory TransferManifest.fromJson(Map<String, dynamic> json) {
    final total = json['totalBytes'];
    final chunks = json['chunkCount'];
    final hash = json['sha256'];
    final id = json['transferId'];
    if (total is! int ||
        chunks is! int ||
        hash is! String ||
        id is! String ||
        !_hex64.hasMatch(hash) ||
        !_hex64.hasMatch(id)) {
      throw const TransferException('bad_manifest', 'Transfer data is damaged.');
    }
    if (total < 0 || total > transferMaxPayloadBytes) {
      throw const TransferException(
        'payload_too_large',
        'This library is too large to move in one transfer.',
      );
    }
    final expected = total == 0
        ? 0
        : (total + transferChunkBytes - 1) ~/ transferChunkBytes;
    if (chunks != expected) {
      throw const TransferException('bad_manifest', 'Transfer data is damaged.');
    }
    return TransferManifest(
      transferId: id,
      totalBytes: total,
      chunkCount: chunks,
      sha256Hex: hash,
    );
  }

  final String transferId;
  final int totalBytes;
  final int chunkCount;
  final String sha256Hex;

  Map<String, dynamic> toJson() => {
    'transferId': transferId,
    'totalBytes': totalBytes,
    'chunkCount': chunkCount,
    'sha256': sha256Hex,
  };
}

/// Splits [payload] into chunks of at most [transferChunkBytes].
List<Uint8List> splitTransferPayload(List<int> payload) {
  if (payload.length > transferMaxPayloadBytes) {
    throw const TransferException(
      'payload_too_large',
      'This library is too large to move in one transfer.',
    );
  }
  return [
    for (var start = 0; start < payload.length; start += transferChunkBytes)
      Uint8List.fromList(
        payload.sublist(
          start,
          min(start + transferChunkBytes, payload.length),
        ),
      ),
  ];
}

/// Reassembles chunks against a [TransferManifest]. Duplicate chunks
/// with identical bytes are ignored, conflicting duplicates, wrong
/// sizes, and out-of-range indexes abort, and [finish] verifies the
/// total hash before any preview or merge can happen.
class ChunkAssembler {
  ChunkAssembler(this.manifest)
    : _chunks = List<Uint8List?>.filled(manifest.chunkCount, null);

  final TransferManifest manifest;
  final List<Uint8List?> _chunks;
  int _received = 0;

  int get receivedChunks => _received;
  bool get complete => _received == manifest.chunkCount;

  int _expectedSize(int index) => index == manifest.chunkCount - 1
      ? manifest.totalBytes - transferChunkBytes * index
      : transferChunkBytes;

  void add(int index, List<int> bytes) {
    if (index < 0 || index >= manifest.chunkCount) {
      throw const TransferException('bad_chunk', 'Transfer data is damaged.');
    }
    if (bytes.length != _expectedSize(index) ||
        bytes.length > transferChunkBytes) {
      throw const TransferException('bad_chunk', 'Transfer data is damaged.');
    }
    final existing = _chunks[index];
    if (existing != null) {
      if (existing.length == bytes.length &&
          List.generate(
            existing.length,
            (i) => existing[i] == bytes[i],
          ).every((same) => same)) {
        return;
      }
      throw const TransferException('bad_chunk', 'Transfer data is damaged.');
    }
    _chunks[index] = Uint8List.fromList(bytes);
    _received++;
  }

  Uint8List finish() {
    if (!complete) {
      throw const TransferException(
        'incomplete',
        'The transfer did not finish. Nothing was changed.',
      );
    }
    final out = Uint8List(manifest.totalBytes);
    var offset = 0;
    for (final chunk in _chunks) {
      out.setRange(offset, offset + chunk!.length, chunk);
      offset += chunk.length;
    }
    if (sha256.convert(out).toString() != manifest.sha256Hex) {
      throw const TransferException(
        'hash_mismatch',
        'Transfer data is damaged. Nothing was changed.',
      );
    }
    return out;
  }
}
