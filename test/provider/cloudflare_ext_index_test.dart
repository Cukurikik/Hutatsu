import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/provider/cloudflare_ext_index.dart';

Map<String, Object?> _pkg({
  String key = 'packages/aidoku/ar.aasq-v3.aix',
  String? url,
  String sha = '9416ef36b2a5106e83535914cda0cc8de2e00c270578a2c999660de6cee1df89',
  Object? bytes = 116464,
  Object? source = 'aidoku',
  String origin = 'https://aidoku-community.github.io/sources/sources/ar.aasq-v3.aix',
  String batch = 'batch1',
  String ext = 'aix',
}) {
  return <String, Object?>{
    'key': key,
    'url': url ?? 'https://hutatsu-ext.njirlah.workers.dev/$key',
    'sha256': sha,
    'bytes': bytes,
    'source': source,
    'origin': origin,
    'batch': batch,
    'ext': ext,
  };
}

String _index(List<Map<String, Object?>> packages,
    {Map<String, Object?> overrides = const <String, Object?>{}}) {
  final hashes = packages.map((p) => p['sha256']).toSet().length;
  return jsonEncode(<String, Object?>{
    'schemaVersion': 1,
    'generatedAt': '2026-12-23T15:31:00+09:00',
    'count': packages.length,
    'uniqueHashes': hashes,
    'packages': packages,
    ...overrides,
  });
}

void main() {
  group('parseCloudflareExtIndex', () {
    test('index sah: source null, ext kosong, key ber-spasi lolos', () {
      final index = parseCloudflareExtIndex(_index(<Map<String, Object?>>[
        _pkg(),
        _pkg(
          key: 'packages/batch5/x/The Movie Flix.cs3',
          sha: 'a' * 64,
          bytes: 95,
          source: null,
          origin: 'https://example.com/The Movie Flix.cs3',
          batch: 'batch5',
          ext: 'cs3',
        ),
        _pkg(
          key: 'packages/batch1-extra/x/ireader-en-library%20genesis.apk',
          sha: 'e' * 64,
          bytes: 20,
          source: 'ireader',
          origin: 'https://example.com/ireader.apk',
          batch: 'batch1',
          ext: 'apk',
        ),
        _pkg(
          key: 'packages/batch2/noext',
          sha: 'b' * 64,
          bytes: 10,
          source: 'lnreader',
          origin: 'https://example.com/noext',
          batch: 'batch2',
          ext: '',
        ),
      ]));
      expect(index.schemaVersion, 1);
      expect(index.count, 4);
      expect(index.uniqueHashes, 4);
      expect(index.packages, hasLength(4));
      expect(index.packages[1].source, isNull);
      expect(index.packages[3].ext, '');
      expect(index.signatureVerified, isFalse,
          reason: 'parse teks saja belum verifikasi tanda tangan');
      expect(cloudflareExtIndexUrl.host, 'hutatsu-ext.njirlah.workers.dev');
    });

    test('pengelompokan dan saringan per source/ext/batch', () {
      final index = parseCloudflareExtIndex(_index(<Map<String, Object?>>[
        _pkg(),
        _pkg(
            key: 'packages/aidoku/b.aix',
            sha: 'c' * 64,
            origin: 'https://example.com/b.aix'),
        _pkg(
            key: 'packages/ln/c.js',
            sha: 'd' * 64,
            source: null,
            origin: 'https://example.com/c.js',
            batch: 'batch5',
            ext: 'js'),
      ]));
      expect(index.groupBySource()['aidoku'], hasLength(2));
      expect(index.groupBySource()[''], hasLength(1),
          reason: 'source null dikelompokkan di kunci kosong');
      expect(index.groupByExt()['aix'], hasLength(2));
      expect(index.filter(ext: 'js'), hasLength(1));
      expect(index.filter(source: 'aidoku', batch: 'batch1'), hasLength(2));
      expect(index.filter(source: 'tidak-ada'), isEmpty);
      expect(index.packageByKey('packages/ln/c.js')?.ext, 'js');
      expect(index.packageByKey('packages/tidak/ada.js'), isNull);
    });

    test('schemaVersion tak dikenal ditolak', () {
      expect(
        () => parseCloudflareExtIndex(
            _index([_pkg()], overrides: {'schemaVersion': 2})),
        throwsA(isA<CloudflareExtIndexException>().having((e) => e.reason,
            'reason', CloudflareExtIndexReject.unsupportedSchemaVersion)),
      );
    });

    test('JSON rusak dan field tak dikenal ditolak', () {
      expect(() => parseCloudflareExtIndex('{bukan json'),
          throwsA(isA<CloudflareExtIndexException>()));
      expect(
        () => parseCloudflareExtIndex(
            _index([_pkg()], overrides: {'signature': 'palsu'})),
        throwsA(isA<CloudflareExtIndexException>().having((e) => e.reason,
            'reason', CloudflareExtIndexReject.unknownField)),
      );
      final entry = _pkg()..['install'] = true;
      expect(() => parseCloudflareExtIndex(_index([entry])),
          throwsA(isA<CloudflareExtIndexException>()));
    });

    test('count dan uniqueHashes tak cocok ditolak', () {
      expect(
        () => parseCloudflareExtIndex(
            _index([_pkg()], overrides: {'count': 2})),
        throwsA(isA<CloudflareExtIndexException>().having((e) => e.reason,
            'reason', CloudflareExtIndexReject.countMismatch)),
      );
      expect(
        () => parseCloudflareExtIndex(
            _index([_pkg()], overrides: {'uniqueHashes': 7})),
        throwsA(isA<CloudflareExtIndexException>().having((e) => e.reason,
            'reason', CloudflareExtIndexReject.uniqueHashesMismatch)),
      );
    });

    test('sha256 bukan hex64 huruf kecil ditolak', () {
      for (final bad in <String>['XYZ', 'A' * 64, 'a' * 63, 'g' * 64]) {
        expect(() => parseCloudflareExtIndex(_index([_pkg(sha: bad)])),
            throwsA(isA<CloudflareExtIndexException>()), reason: bad);
      }
    });

    test('bytes negatif, nol, dan bukan int ditolak', () {
      for (final bad in <Object?>[-1, 0, 1.5, '116464', null]) {
        expect(() => parseCloudflareExtIndex(_index([_pkg(bytes: bad)])),
            throwsA(isA<CloudflareExtIndexException>()), reason: '$bad');
      }
    });

    test('url bukan https host index / path tak cocok ditolak', () {
      const key = 'packages/aidoku/ar.aasq-v3.aix';
      for (final bad in <String>[
        'http://hutatsu-ext.njirlah.workers.dev/$key',
        'https://evil.example.com/$key',
        'https://user@hutatsu-ext.njirlah.workers.dev/$key',
        'https://hutatsu-ext.njirlah.workers.dev/packages/lain.aix',
        'https://hutatsu-ext.njirlah.workers.dev/$key#frag',
      ]) {
        expect(() => parseCloudflareExtIndex(_index([_pkg(url: bad)])),
            throwsA(isA<CloudflareExtIndexException>()), reason: bad);
      }
    });

    test('key traversal, duplikat, ext tak cocok suffix ditolak', () {
      expect(
          () => parseCloudflareExtIndex(
              _index([_pkg(key: 'packages/../rahasia.aix')])),
          throwsA(isA<CloudflareExtIndexException>()));
      expect(
          () => parseCloudflareExtIndex(_index([_pkg(), _pkg()])),
          throwsA(isA<CloudflareExtIndexException>().having((e) => e.reason,
              'reason', CloudflareExtIndexReject.duplicateKey)));
      expect(() => parseCloudflareExtIndex(_index([_pkg(ext: 'apk')])),
          throwsA(isA<CloudflareExtIndexException>()));
    });

    test('generatedAt tanpa zona dan source tipe salah ditolak', () {
      expect(
        () => parseCloudflareExtIndex(_index([_pkg()],
            overrides: {'generatedAt': '2026-12-23T15:31:00'})),
        throwsA(isA<CloudflareExtIndexException>()),
      );
      expect(() => parseCloudflareExtIndex(_index([_pkg(source: 42)])),
          throwsA(isA<CloudflareExtIndexException>()));
    });
  });

  group('verifyCloudflareExtPackageBytes', () {
    test('cocok, beda isi, dan beda ukuran dibedakan jujur', () {
      final bytes = utf8.encode('paket-hutatsu');
      final digest = sha256.convert(bytes).toString();
      final pkg = parseCloudflareExtIndex(_index([
        _pkg(sha: digest, bytes: bytes.length),
      ])).packages.single;
      expect(verifyCloudflareExtPackageBytes(pkg, bytes),
          CloudflareExtPackageVerdict.match);
      final tampered = List<int>.of(bytes)..[0] ^= 1;
      expect(verifyCloudflareExtPackageBytes(pkg, tampered),
          CloudflareExtPackageVerdict.hashMismatch);
      expect(verifyCloudflareExtPackageBytes(pkg, <int>[1, 2, 3]),
          CloudflareExtPackageVerdict.sizeMismatch);
    });
  });

  group('fetchCloudflareExtIndex', () {
    test('fetch lewat fetcher suntikan lalu parse fail-closed', () async {
      Uri? seen;
      final index = await fetchCloudflareExtIndex(
        fetcher: (url) async {
          seen = url;
          return _index([_pkg()]);
        },
      );
      expect(seen, cloudflareExtIndexUrl);
      expect(index.count, 1);
    });

    test('url fetch di luar host index ditolak sebelum fetch', () async {
      var called = false;
      await expectLater(
        fetchCloudflareExtIndex(
          url: Uri.parse('https://evil.example.com/index.json'),
          fetcher: (url) async {
            called = true;
            return _index([_pkg()]);
          },
        ),
        throwsA(isA<CloudflareExtIndexException>()),
      );
      expect(called, isFalse);
    });
  });
}
