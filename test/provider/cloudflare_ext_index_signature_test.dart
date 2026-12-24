import 'dart:convert';
import 'dart:typed_data';

import 'package:ed25519_edwards/ed25519_edwards.dart' as ed25519;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/provider/cloudflare_ext_index.dart';
import 'package:hutatsu/core/provider/cloudflare_ext_index_signature.dart';

// Kunci uji deterministik (seed tetap), BUKAN kunci produksi.
final _privateKey = ed25519.newKeyFromSeed(
  Uint8List.fromList(List<int>.generate(32, (i) => i + 1)),
);
final _foreignKey = ed25519.newKeyFromSeed(
  Uint8List.fromList(List<int>.generate(32, (i) => 200 - i)),
);

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

String get _testPinHex => _hex(ed25519.public(_privateKey).bytes);

Map<String, Object?> _pkg({
  String key = 'packages/aidoku/ar.aasq-v3.aix',
  String sha = '9416ef36b2a5106e83535914cda0cc8de2e00c270578a2c999660de6cee1df89',
  String source = 'aidoku',
  String batch = 'batch1',
  String ext = 'aix',
}) {
  return <String, Object?>{
    'key': key,
    'url': 'https://hutatsu-ext.njirlah.workers.dev/$key',
    'sha256': sha,
    'bytes': 116464,
    'source': source,
    'origin': 'https://example.com/$key',
    'batch': batch,
    'ext': ext,
  };
}

String _indexText(List<Map<String, Object?>> packages) {
  return jsonEncode(<String, Object?>{
    'schemaVersion': 1,
    'generatedAt': '2026-12-23T15:31:00+09:00',
    'count': packages.length,
    'uniqueHashes': packages.map((p) => p['sha256']).toSet().length,
    'packages': packages,
  });
}

String _builtinText(List<Map<String, Object?>> packages) {
  return jsonEncode(<String, Object?>{
    'schemaVersion': 1,
    'generatedAt': '2026-12-23T19:25:00+09:00',
    'count': packages.length,
    'note': 'kandidat bawaan fresh-install',
    'packages': packages,
  });
}

void main() {
  group('pin kunci publik produksi', () {
    test('satu definisi hex 64 = 32 byte, cocok index-pubkey.json live', () {
      expect(cloudflareExtIndexPinnedPublicKeyHex, hasLength(64));
      expect(
        RegExp(r'^[0-9a-f]{64}$')
            .hasMatch(cloudflareExtIndexPinnedPublicKeyHex),
        isTrue,
      );
      // Nilai dari probe live index-pubkey.json 23 Des 2026 JST.
      expect(
        cloudflareExtIndexPinnedPublicKeyHex,
        '1f6322c5f22d8ea077feee25a3ac6404f698c2545c16870ab0157930a5976a10',
      );
      expect(cloudflareExtIndexSignatureUrl.host, cloudflareExtIndexHost);
      expect(cloudflareExtBuiltinUrl.host, cloudflareExtIndexHost);
    });
  });

  group('verifyCloudflareExtIndexSignature', () {
    final indexBytes = utf8.encode(_indexText([_pkg()]));
    final signature = ed25519.sign(_privateKey, Uint8List.fromList(indexBytes));

    test('tanda tangan sah atas byte persis lolos', () {
      final result = verifyCloudflareExtIndexSignature(
        indexBytes: indexBytes,
        signatureBytes: signature,
        pinnedPublicKeyHex: _testPinHex,
      );
      expect(result.isVerified, isTrue);
      expect(result.reject, isNull);
    });

    test('index diubah satu byte ditolak utuh', () {
      final tampered = List<int>.of(indexBytes);
      tampered[tampered.length - 2] ^= 0x01;
      final result = verifyCloudflareExtIndexSignature(
        indexBytes: tampered,
        signatureBytes: signature,
        pinnedPublicKeyHex: _testPinHex,
      );
      expect(result.isVerified, isFalse);
      expect(result.reject, CloudflareExtSignatureReject.badSignature);
    });

    test('tanda tangan rusak ditolak', () {
      final bad = List<int>.of(signature);
      bad[10] ^= 0xff;
      final result = verifyCloudflareExtIndexSignature(
        indexBytes: indexBytes,
        signatureBytes: bad,
        pinnedPublicKeyHex: _testPinHex,
      );
      expect(result.isVerified, isFalse);
      expect(result.reject, CloudflareExtSignatureReject.badSignature);
    });

    test('kunci pin salah (penandatangan asing) ditolak', () {
      final foreignSig =
          ed25519.sign(_foreignKey, Uint8List.fromList(indexBytes));
      final result = verifyCloudflareExtIndexSignature(
        indexBytes: indexBytes,
        signatureBytes: foreignSig,
        pinnedPublicKeyHex: _testPinHex,
      );
      expect(result.isVerified, isFalse);
      expect(result.reject, CloudflareExtSignatureReject.badSignature);
    });

    test('tanda tangan hilang ditolak fail-closed', () {
      final result = verifyCloudflareExtIndexSignature(
        indexBytes: indexBytes,
        signatureBytes: null,
        pinnedPublicKeyHex: _testPinHex,
      );
      expect(result.isVerified, isFalse);
      expect(result.reject, CloudflareExtSignatureReject.signatureMissing);
    });

    test('panjang tanda tangan salah ditolak', () {
      for (final len in [0, 63, 65, 128]) {
        final result = verifyCloudflareExtIndexSignature(
          indexBytes: indexBytes,
          signatureBytes: List<int>.filled(len, 7),
          pinnedPublicKeyHex: _testPinHex,
        );
        expect(result.isVerified, isFalse, reason: 'panjang $len');
        expect(
          result.reject,
          CloudflareExtSignatureReject.signatureMalformed,
          reason: 'panjang $len',
        );
      }
    });

    test('pin rusak di aplikasi sendiri fail-closed', () {
      for (final pin in ['', 'zz', 'ab' * 31, 'AB' * 32]) {
        final result = verifyCloudflareExtIndexSignature(
          indexBytes: indexBytes,
          signatureBytes: signature,
          pinnedPublicKeyHex: pin,
        );
        expect(result.isVerified, isFalse, reason: 'pin "$pin"');
        expect(
          result.reject,
          CloudflareExtSignatureReject.pinMalformed,
          reason: 'pin "$pin"',
        );
      }
    });
  });

  group('fetchVerifiedCloudflareExtCatalog', () {
    final packages = [
      _pkg(),
      _pkg(
        key: 'packages/ln/c.js',
        sha: 'd' * 64,
        source: 'lnreader',
        batch: 'batch2',
        ext: 'js',
      ),
    ];
    final indexBytes = utf8.encode(_indexText(packages));
    final signature = ed25519.sign(_privateKey, Uint8List.fromList(indexBytes));
    final builtinBytes = utf8.encode(_builtinText([
      {..._pkg(), 'score': 5},
      // Tidak ada di index terverifikasi: wajib dibuang, bukan dipercaya.
      {
        ..._pkg(key: 'packages/asing/x.apk', sha: 'f' * 64, ext: 'apk'),
        'score': 9,
      },
      // Key sama tapi sha beda dari index: wajib dibuang.
      {..._pkg(key: 'packages/ln/c.js', sha: 'e' * 64, ext: 'js'), 'score': 3},
    ]));

    Future<List<int>> fetcher(Uri url) async {
      if (url == cloudflareExtIndexUrl) return indexBytes;
      if (url == cloudflareExtIndexSignatureUrl) return signature;
      if (url == cloudflareExtBuiltinUrl) return builtinBytes;
      throw StateError('URL tak terduga $url');
    }

    test('index terverifikasi + builtin subset irisan saja', () async {
      final catalog = await fetchVerifiedCloudflareExtCatalog(
        fetcher: fetcher,
        pinnedPublicKeyHex: _testPinHex,
      );
      expect(catalog.index.signatureVerified, isTrue);
      expect(catalog.index.count, 2);
      expect(catalog.builtinKeys, {'packages/aidoku/ar.aasq-v3.aix'});
      expect(catalog.builtinDropped, 2);
      expect(catalog.builtinError, isNull);
    });

    test('tanda tangan gagal: katalog ditolak utuh, nol parse-tepercaya',
        () async {
      Future<List<int>> badFetcher(Uri url) async {
        if (url == cloudflareExtIndexSignatureUrl) {
          return List<int>.filled(64, 1);
        }
        return fetcher(url);
      }

      await expectLater(
        fetchVerifiedCloudflareExtCatalog(
          fetcher: badFetcher,
          pinnedPublicKeyHex: _testPinHex,
        ),
        throwsA(isA<CloudflareExtSignatureException>().having(
          (e) => e.reject,
          'reject',
          CloudflareExtSignatureReject.badSignature,
        )),
      );
    });

    test('fetch tanda tangan gagal = hilang, fail-closed', () async {
      Future<List<int>> noSigFetcher(Uri url) async {
        if (url == cloudflareExtIndexSignatureUrl) {
          throw StateError('404');
        }
        return fetcher(url);
      }

      await expectLater(
        fetchVerifiedCloudflareExtCatalog(
          fetcher: noSigFetcher,
          pinnedPublicKeyHex: _testPinHex,
        ),
        throwsA(isA<CloudflareExtSignatureException>().having(
          (e) => e.reject,
          'reject',
          CloudflareExtSignatureReject.signatureMissing,
        )),
      );
    });

    test('builtin rusak tidak menjatuhkan katalog terverifikasi', () async {
      Future<List<int>> badBuiltinFetcher(Uri url) async {
        if (url == cloudflareExtBuiltinUrl) return utf8.encode('{rusak');
        return fetcher(url);
      }

      final catalog = await fetchVerifiedCloudflareExtCatalog(
        fetcher: badBuiltinFetcher,
        pinnedPublicKeyHex: _testPinHex,
      );
      expect(catalog.index.signatureVerified, isTrue);
      expect(catalog.builtinKeys, isEmpty);
      expect(catalog.builtinError, isNotNull);
    });

    test('URL luar host index ditolak sebelum fetch', () async {
      var fetched = false;
      Future<List<int>> spyFetcher(Uri url) async {
        fetched = true;
        return fetcher(url);
      }

      await expectLater(
        fetchVerifiedCloudflareExtCatalog(
          fetcher: spyFetcher,
          pinnedPublicKeyHex: _testPinHex,
          indexUrl: Uri.parse('https://example.com/index.json'),
        ),
        throwsA(isA<CloudflareExtIndexException>()),
      );
      expect(fetched, isFalse);
    });
  });

  group('parseCloudflareExtBuiltinKeys', () {
    final index = parseCloudflareExtIndex(_indexText([_pkg()]));

    test('skema rusak ditolak', () {
      expect(
        () => parseCloudflareExtBuiltinKeys('{bukan json', index),
        throwsA(isA<CloudflareExtBuiltinException>()),
      );
      expect(
        () => parseCloudflareExtBuiltinKeys(
          _builtinText([
            {..._pkg(), 'score': 'lima'},
          ]),
          index,
        ),
        throwsA(isA<CloudflareExtBuiltinException>()),
      );
    });
  });
}
