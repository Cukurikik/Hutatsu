import 'dart:convert';
import 'dart:typed_data';

import 'package:ed25519_edwards/ed25519_edwards.dart'
    as ed25519;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/sources/managed_extensions_index_signature.dart';

// Kunci UJI fixture saja: seed deterministik di
// test, bukan kunci produksi/owner. Pin produksi
// aplikasi masih kosong sampai owner/pipeline
// publish pertama mengisinya.
final _privateKey = ed25519.newKeyFromSeed(
  Uint8List.fromList(List.generate(32, (i) => i + 7)),
);
final _otherPrivateKey = ed25519.newKeyFromSeed(
  Uint8List.fromList(List.generate(32, (i) => 200 - i)),
);
final _pin = ManagedExtensionsIndexPin(
  keyId: 'test-2026',
  publicKeyBase64: base64Encode(
    ed25519.public(_privateKey).bytes,
  ),
);

Map<String, dynamic> _envelope({
  String keyId = 'test-2026',
  String? publicKey,
  Map<String, dynamic>? index,
}) {
  return {
    'schemaVersion': 2,
    'keyId': keyId,
    'publicKey': publicKey ?? _pin.publicKeyBase64,
    'index':
        index ??
        {
          'schemaVersion': 1,
          'generatedAt': '2026-12-19T05:00:00.000Z',
          'plugins': [
            {'id': 'resmi.satu', 'nsfw': false},
          ],
        },
  };
}

String _signed(
  Map<String, dynamic> envelope, {
  ed25519.PrivateKey? signer,
}) {
  final signed = Map<String, dynamic>.of(envelope);
  signed['signature'] = base64Encode(
    ed25519.sign(
      signer ?? _privateKey,
      managedExtensionsIndexCanonicalBytes(envelope)!,
    ),
  );
  return jsonEncode(signed);
}

void main() {
  test('envelope sah lolos, payload + keyId kembali', () {
    final result = managedExtensionsVerifySignedIndex(
      _signed(_envelope()),
      pins: [_pin],
    );
    expect(result.isOk, isTrue);
    expect(result.keyId, 'test-2026');
    final payload =
        jsonDecode(result.indexRaw!) as Map<String, dynamic>;
    expect(payload['schemaVersion'], 1);
    expect(payload['plugins'], hasLength(1));
  });

  test(
    'pin produksi kosong fail-closed: envelope sah pun '
    'ditolak sampai owner/pipeline mengisi pin',
    () {
      // Penjaga perubahan pin: mengisi pin produksi
      // wajib memperbarui test ini secara sadar.
      expect(managedExtensionsIndexPinnedKeys, isEmpty);
      final result = managedExtensionsVerifySignedIndex(
        _signed(_envelope()),
      );
      expect(
        result.reject,
        ManagedExtensionsIndexSignatureReject.pinNotConfigured,
      );
      expect(result.isOk, isFalse);
    },
  );

  test('index v1 polos tak bertanda tangan ditolak', () {
    final result = managedExtensionsVerifySignedIndex(
      jsonEncode({
        'schemaVersion': 1,
        'generatedAt': '2026-12-19T05:00:00.000Z',
        'plugins': <dynamic>[],
      }),
      pins: [_pin],
    );
    expect(
      result.reject,
      ManagedExtensionsIndexSignatureReject.unsigned,
    );
  });

  test('envelope tanpa signature ditolak unsigned', () {
    final result = managedExtensionsVerifySignedIndex(
      jsonEncode(_envelope()),
      pins: [_pin],
    );
    expect(
      result.reject,
      ManagedExtensionsIndexSignatureReject.unsigned,
    );
  });

  test('keyId tak dikenal ditolak walau tanda tangan sah', () {
    final result = managedExtensionsVerifySignedIndex(
      _signed(_envelope(keyId: 'asing-2099')),
      pins: [_pin],
    );
    expect(
      result.reject,
      ManagedExtensionsIndexSignatureReject.unknownKey,
    );
  });

  test(
    'publicKey envelope beda pin ditolak, tidak '
    'dipercaya sendiri',
    () {
      final otherPublic = base64Encode(
        ed25519.public(_otherPrivateKey).bytes,
      );
      final result = managedExtensionsVerifySignedIndex(
        _signed(
          _envelope(publicKey: otherPublic),
          signer: _otherPrivateKey,
        ),
        pins: [_pin],
      );
      expect(
        result.reject,
        ManagedExtensionsIndexSignatureReject
            .publicKeyMismatch,
      );
    },
  );

  test('tanda tangan kunci lain ditolak badSignature', () {
    final result = managedExtensionsVerifySignedIndex(
      _signed(_envelope(), signer: _otherPrivateKey),
      pins: [_pin],
    );
    expect(
      result.reject,
      ManagedExtensionsIndexSignatureReject.badSignature,
    );
  });

  test('payload diubah sesudah ditandatangani ditolak', () {
    final raw = _signed(_envelope());
    final tampered = raw.replaceFirst(
      'resmi.satu',
      'resmi.jahat',
    );
    final result = managedExtensionsVerifySignedIndex(
      tampered,
      pins: [_pin],
    );
    expect(
      result.reject,
      ManagedExtensionsIndexSignatureReject.badSignature,
    );
  });

  test('field asing envelope ditolak', () {
    final envelope = _envelope()..['channel'] = 'stable';
    final result = managedExtensionsVerifySignedIndex(
      _signed(envelope),
      pins: [_pin],
    );
    expect(
      result.reject,
      ManagedExtensionsIndexSignatureReject.malformedEnvelope,
    );
  });

  test('schemaVersion envelope bukan v2 ditolak', () {
    final envelope = _envelope()..['schemaVersion'] = 3;
    final result = managedExtensionsVerifySignedIndex(
      _signed(envelope),
      pins: [_pin],
    );
    expect(
      result.reject,
      ManagedExtensionsIndexSignatureReject.badSchemaVersion,
    );
  });

  test('kunci JSON duplikat ditolak', () {
    final raw = _signed(_envelope()).replaceFirst(
      '"keyId":"test-2026"',
      '"keyId":"test-2026","keyId":"test-2026"',
    );
    final result = managedExtensionsVerifySignedIndex(
      raw,
      pins: [_pin],
    );
    expect(
      result.reject,
      ManagedExtensionsIndexSignatureReject.duplicateKey,
    );
  });

  test('base64 longgar/ukuran salah ditolak', () {
    final envelope = _envelope();
    final signed = Map<String, dynamic>.of(envelope)
      ..['signature'] = base64Encode(List.filled(32, 1));
    final result = managedExtensionsVerifySignedIndex(
      jsonEncode(signed),
      pins: [_pin],
    );
    expect(
      result.reject,
      ManagedExtensionsIndexSignatureReject.malformedEnvelope,
    );
  });

  test('angka non-int di payload ditolak fail-closed', () {
    final envelope = _envelope(
      index: {
        'schemaVersion': 1,
        'generatedAt': '2026-12-19T05:00:00.000Z',
        'plugins': [
          {'id': 'resmi.satu', 'score': 1.5},
        ],
      },
    );
    // Penandatangan tidak bisa membuat byte kanonik
    // untuk double: canonical null di kedua sisi.
    expect(
      managedExtensionsIndexCanonicalBytes(envelope),
      isNull,
    );
    final signed = Map<String, dynamic>.of(envelope)
      ..['signature'] = base64Encode(List.filled(64, 1));
    final result = managedExtensionsVerifySignedIndex(
      jsonEncode(signed),
      pins: [_pin],
    );
    expect(
      result.reject,
      ManagedExtensionsIndexSignatureReject.malformedEnvelope,
    );
  });

  test('byte kanonik: kunci terurut semua kedalaman', () {
    final bytes = managedExtensionsIndexCanonicalBytes({
      'b': 1,
      'a': {
        'd': [true, null],
        'c': 'x',
      },
    });
    expect(
      utf8.decode(bytes!),
      '{"a":{"c":"x","d":[true,null]},"b":1}',
    );
    // Non-ASCII mentah UTF-8 (paritas pipeline
    // publish wajib byte sama persis).
    final unicode = managedExtensionsIndexCanonicalBytes({
      'name': 'Katalog é',
    });
    expect(utf8.decode(unicode!), '{"name":"Katalog é"}');
  });

  test('pin rusak di aplikasi fail-closed', () {
    final result = managedExtensionsVerifySignedIndex(
      _signed(_envelope()),
      pins: const [
        ManagedExtensionsIndexPin(
          keyId: 'test-2026',
          publicKeyBase64: 'bukan-base64!!',
        ),
      ],
    );
    expect(
      result.reject,
      ManagedExtensionsIndexSignatureReject.pinNotConfigured,
    );
  });

  test('rotasi: pin lama + baru dua-duanya diterima', () {
    final newPin = ManagedExtensionsIndexPin(
      keyId: 'test-2027',
      publicKeyBase64: base64Encode(
        ed25519.public(_otherPrivateKey).bytes,
      ),
    );
    final result = managedExtensionsVerifySignedIndex(
      _signed(
        _envelope(
          keyId: 'test-2027',
          publicKey: newPin.publicKeyBase64,
        ),
        signer: _otherPrivateKey,
      ),
      pins: [_pin, newPin],
    );
    expect(result.isOk, isTrue);
    expect(result.keyId, 'test-2027');
  });
}
