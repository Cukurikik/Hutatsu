import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/companion/companion_wire.dart';
import 'package:hutatsu/features/transfer/transfer_protocol.dart';

void main() {
  group('one-shot secret (A1-A6)', () {
    test('A1 expired secret is refused and burned', () {
      final secret = TransferSecret(value: 'a' * 64, createdAtMs: 0);
      expect(
        () => secret.claim(121000),
        throwsA(
          isA<TransferException>().having((e) => e.code, 'code', 'secret_expired'),
        ),
      );
      expect(secret.burned, isTrue);
    });

    test('A1 secret at exactly 120s is expired, at 119s works', () {
      final ok = TransferSecret(value: 'a' * 64, createdAtMs: 1000);
      ok.claim(1000 + 119000);
      final late = TransferSecret(value: 'a' * 64, createdAtMs: 1000);
      expect(() => late.claim(1000 + 120000), throwsA(isA<TransferException>()));
    });

    test('A2 second use after success is refused', () {
      final secret = TransferSecret(value: 'b' * 64, createdAtMs: 0);
      secret.claim(1000);
      expect(
        () => secret.claim(2000),
        throwsA(
          isA<TransferException>().having((e) => e.code, 'code', 'secret_used'),
        ),
      );
    });

    test('A3 use after refusal burn is refused', () {
      final secret = TransferSecret(value: 'c' * 64, createdAtMs: 0);
      secret.burn();
      expect(() => secret.claim(1000), throwsA(isA<TransferException>()));
    });

    test('A4 wrong secret does not match, right secret does', () {
      final secret = TransferSecret(value: 'd' * 64, createdAtMs: 0);
      expect(secret.matches('d' * 63 + 'e'), isFalse);
      expect(secret.matches('d' * 64), isTrue);
    });

    test('A6 companion QR is refused by the transfer parser', () {
      expect(
        () => TransferQr.parse(
          'zan' 'getsu-remote://remote?v=1&address=192.168.1.2:1234&qr=${'a' * 64}',
        ),
        throwsA(isA<TransferException>()),
      );
    });

    test('A6 PIN parameter is refused (QR-only, no weak PIN)', () {
      expect(
        () => TransferQr.parse(
          'hutatsu-transfer://pair?v=1&address=192.168.1.2:1234&pin=123456',
        ),
        throwsA(isA<TransferException>()),
      );
    });

    test('QR round-trips and rejects bad version/address/secret', () {
      final qr = TransferQr(address: '192.168.1.9', port: 4321, secret: 'e' * 64);
      final parsed = TransferQr.parse(qr.encode());
      expect(parsed.address, '192.168.1.9');
      expect(parsed.port, 4321);
      expect(parsed.secret, 'e' * 64);
      expect(
        () => TransferQr.parse(
          'hutatsu-transfer://pair?v=2&address=192.168.1.9:1&secret=${'e' * 64}',
        ),
        throwsA(
          isA<TransferException>().having((e) => e.code, 'code', 'bad_version'),
        ),
      );
      expect(
        () => TransferQr.parse(
          'hutatsu-transfer://pair?v=1&address=999.1.1.1:1&secret=${'e' * 64}',
        ),
        throwsA(isA<TransferException>()),
      );
      expect(
        () => TransferQr.parse(
          'hutatsu-transfer://pair?v=1&address=192.168.1.9:1&secret=short',
        ),
        throwsA(isA<TransferException>()),
      );
    });

    test('A9 hostile device names are sanitized and capped', () {
      expect(sanitizeDeviceName('TV\u202eevil\u0007'), 'TVevil');
      expect(sanitizeDeviceName(''), 'Hutatsu device');
      expect(sanitizeDeviceName(null), 'Hutatsu device');
      expect(sanitizeDeviceName('x' * 100).length, 40);
    });
  });

  group('handshake transcript and keys (B2, B9, B10)', () {
    test('proof binds keys, nonces, direction and transfer id', () {
      final base = transferTranscript(
        hostKey: '04${'1' * 128}',
        guestKey: '04${'2' * 128}',
        hostNonce: 'a' * 64,
        guestNonce: 'b' * 64,
        direction: TransferDirection.pushToHost,
        transferId: 'c' * 64,
      );
      final swappedKey = transferTranscript(
        hostKey: '04${'3' * 128}',
        guestKey: '04${'2' * 128}',
        hostNonce: 'a' * 64,
        guestNonce: 'b' * 64,
        direction: TransferDirection.pushToHost,
        transferId: 'c' * 64,
      );
      final flipped = transferTranscript(
        hostKey: '04${'1' * 128}',
        guestKey: '04${'2' * 128}',
        hostNonce: 'a' * 64,
        guestNonce: 'b' * 64,
        direction: TransferDirection.exportToGuest,
        transferId: 'c' * 64,
      );
      final secret = 'f' * 64;
      final proof = transferProof(secret, label: 'guest', transcript: base);
      expect(
        transferProof(secret, label: 'guest', transcript: swappedKey),
        isNot(proof),
      );
      expect(
        transferProof(secret, label: 'guest', transcript: flipped),
        isNot(proof),
      );
      expect(
        transferProof(secret, label: 'host', transcript: base),
        isNot(proof),
      );
    });

    test('B9 off-curve peer key is rejected before ECDH', () {
      final key = CompanionKey.generate();
      expect(
        () => key.shared('04${'0' * 128}'),
        throwsA(isA<FormatException>()),
      );
      expect(() => key.shared('not-a-key'), throwsA(isA<FormatException>()));
    });

    test('ECDH both sides derive identical keys and SAS', () {
      final host = CompanionKey.generate();
      final guest = CompanionKey.generate();
      final transcript = transferTranscript(
        hostKey: host.publicHex,
        guestKey: guest.publicHex,
        hostNonce: 'a' * 64,
        guestNonce: 'b' * 64,
        direction: TransferDirection.pushToHost,
        transferId: 'c' * 64,
      );
      final hostKeys = TransferSessionKeys.derive(
        sharedHex: host.shared(guest.publicHex),
        transcript: transcript,
      );
      final guestKeys = TransferSessionKeys.derive(
        sharedHex: guest.shared(host.publicHex),
        transcript: transcript,
      );
      expect(hostKeys.hostToGuest, guestKeys.hostToGuest);
      expect(hostKeys.guestToHost, guestKeys.guestToHost);
      expect(hostKeys.hostToGuest, isNot(hostKeys.guestToHost));
      expect(hostKeys.sas, guestKeys.sas);
      expect(hostKeys.sas, matches(RegExp(r'^\d{6}$')));
    });

    test('HKDF is deterministic and info-separated', () {
      final a = transferHkdf(
        List.filled(32, 7),
        salt: List.filled(32, 1),
        info: 'x',
      );
      final b = transferHkdf(
        List.filled(32, 7),
        salt: List.filled(32, 1),
        info: 'x',
      );
      final c = transferHkdf(
        List.filled(32, 7),
        salt: List.filled(32, 1),
        info: 'y',
      );
      expect(a, b);
      expect(a, isNot(c));
      expect(a.length, 64);
    });
  });

  group('sealed channel (B1-B8, B12)', () {
    late TransferSessionKeys keys;
    late SealedChannel host;
    late SealedChannel guest;

    setUp(() {
      keys = TransferSessionKeys.derive(
        sharedHex: '11' * 32,
        transcript: 'test-transcript',
      );
      host = SealedChannel(
        transferId: 'c' * 64,
        sendKey: keys.hostToGuest,
        receiveKey: keys.guestToHost,
        sendLabel: 'host',
        receiveLabel: 'guest',
      );
      guest = SealedChannel(
        transferId: 'c' * 64,
        sendKey: keys.guestToHost,
        receiveKey: keys.hostToGuest,
        sendLabel: 'guest',
        receiveLabel: 'host',
      );
    });

    test('B1 sealed frame contains no plaintext title or profile', () {
      final frame = guest.seal(
        'chunk',
        utf8.encode('Secret Title — Profile B history'),
      );
      final wire = jsonEncode(frame);
      expect(wire.contains('Secret Title'), isFalse);
      expect(wire.contains('Profile B'), isFalse);
      expect(utf8.decode(host.open(frame)), contains('Secret Title'));
    });

    test('B3 one flipped byte fails AEAD and poisons the channel', () {
      final frame = guest.seal('chunk', utf8.encode('payload'));
      final data = frame['d'] as String;
      frame['d'] = (data[0] == 'A' ? 'B' : 'A') + data.substring(1);
      expect(
        () => host.open(frame),
        throwsA(
          isA<TransferException>().having((e) => e.code, 'code', 'aead_failed'),
        ),
      );
      expect(host.poisoned, isTrue);
      expect(
        () => host.open(guest.seal('chunk', utf8.encode('again'))),
        throwsA(isA<TransferException>()),
      );
    });

    test('B4 injected frame with next counter but no key fails', () {
      final attacker = SealedChannel(
        transferId: 'c' * 64,
        sendKey: Uint8List(32),
        receiveKey: Uint8List(32),
        sendLabel: 'guest',
        receiveLabel: 'host',
      );
      final forged = attacker.seal('chunk', utf8.encode('forged'));
      expect(() => host.open(forged), throwsA(isA<TransferException>()));
    });

    test('B5 replayed frame is rejected', () {
      final frame = guest.seal('chunk', utf8.encode('one'));
      host.open(frame);
      expect(() => host.open(frame), throwsA(isA<TransferException>()));
    });

    test('B5 out-of-order frame is rejected', () {
      guest.seal('chunk', utf8.encode('one'));
      final second = guest.seal('chunk', utf8.encode('two'));
      expect(() => host.open(second), throwsA(isA<TransferException>()));
    });

    test('B6 frame from an old session fails in a new session', () {
      final oldFrame = guest.seal('chunk', utf8.encode('old'));
      final newKeys = TransferSessionKeys.derive(
        sharedHex: '22' * 32,
        transcript: 'other-transcript',
      );
      final newHost = SealedChannel(
        transferId: 'd' * 64,
        sendKey: newKeys.hostToGuest,
        receiveKey: newKeys.guestToHost,
        sendLabel: 'host',
        receiveLabel: 'guest',
      );
      expect(() => newHost.open(oldFrame), throwsA(isA<TransferException>()));
    });

    test('B12 reflected frame is rejected (direction keys differ)', () {
      final frame = host.seal('chunk', utf8.encode('to guest'));
      expect(() => host.open(frame), throwsA(isA<TransferException>()));
    });

    test('type is authenticated: relabelled frame fails', () {
      final frame = guest.seal('chunk', utf8.encode('data'));
      frame['t'] = 'manifest';
      expect(() => host.open(frame), throwsA(isA<TransferException>()));
    });

    test('plaintext frame shape is never accepted', () {
      expect(
        () => host.open({'t': 'chunk', 'c': 1, 'd': 'aGVsbG8'}),
        throwsA(isA<TransferException>()),
      );
      expect(
        () => host.open({'action': 'transfer', 'payload': 'x'}),
        throwsA(isA<TransferException>()),
      );
    });
  });

  group('manifest and chunks (C2, C4)', () {
    test('chunking respects 128KiB and reassembles exactly', () {
      final payload = Uint8List.fromList(
        List.generate(transferChunkBytes * 2 + 17, (i) => i % 251),
      );
      final manifest = TransferManifest.of('a' * 64, payload);
      expect(manifest.chunkCount, 3);
      final chunks = splitTransferPayload(payload);
      expect(chunks.every((c) => c.length <= transferChunkBytes), isTrue);
      final assembler = ChunkAssembler(manifest);
      assembler.add(2, chunks[2]);
      assembler.add(0, chunks[0]);
      assembler.add(0, chunks[0]); // identical duplicate ignored
      expect(assembler.complete, isFalse);
      assembler.add(1, chunks[1]);
      expect(assembler.finish(), payload);
    });

    test('C4 conflicting duplicate, bad size, bad index abort', () {
      final payload = Uint8List.fromList(List.filled(100, 3));
      final manifest = TransferManifest.of('a' * 64, payload);
      final assembler = ChunkAssembler(manifest);
      assembler.add(0, payload);
      expect(
        () => assembler.add(0, Uint8List.fromList(List.filled(100, 4))),
        throwsA(isA<TransferException>()),
      );
      expect(
        () => ChunkAssembler(manifest).add(0, Uint8List(99)),
        throwsA(isA<TransferException>()),
      );
      expect(
        () => ChunkAssembler(manifest).add(5, payload),
        throwsA(isA<TransferException>()),
      );
    });

    test('C4 hash mismatch aborts before preview', () {
      final payload = Uint8List.fromList(List.filled(64, 1));
      final manifest = TransferManifest(
        transferId: 'a' * 64,
        totalBytes: 64,
        chunkCount: 1,
        sha256Hex: 'b' * 64,
      );
      final assembler = ChunkAssembler(manifest)..add(0, payload);
      expect(
        assembler.finish,
        throwsA(
          isA<TransferException>().having(
            (e) => e.code,
            'code',
            'hash_mismatch',
          ),
        ),
      );
    });

    test('C2 manifest at cap accepted, cap+1 refused', () {
      final atCap = TransferManifest.fromJson({
        'transferId': 'a' * 64,
        'totalBytes': transferMaxPayloadBytes,
        'chunkCount': transferMaxPayloadBytes ~/ transferChunkBytes,
        'sha256': 'b' * 64,
      });
      expect(atCap.totalBytes, transferMaxPayloadBytes);
      expect(
        () => TransferManifest.fromJson({
          'transferId': 'a' * 64,
          'totalBytes': transferMaxPayloadBytes + 1,
          'chunkCount': transferMaxPayloadBytes ~/ transferChunkBytes + 1,
          'sha256': 'b' * 64,
        }),
        throwsA(
          isA<TransferException>().having(
            (e) => e.code,
            'code',
            'payload_too_large',
          ),
        ),
      );
    });

    test('manifest chunk count must match total', () {
      expect(
        () => TransferManifest.fromJson({
          'transferId': 'a' * 64,
          'totalBytes': 10,
          'chunkCount': 7,
          'sha256': 'b' * 64,
        }),
        throwsA(isA<TransferException>()),
      );
    });

    test('empty payload has zero chunks and finishes empty', () {
      final manifest = TransferManifest.of('a' * 64, const []);
      expect(manifest.chunkCount, 0);
      expect(ChunkAssembler(manifest).finish(), isEmpty);
    });
  });
}
