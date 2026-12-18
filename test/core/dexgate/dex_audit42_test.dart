import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/dexgate/dex_trust.dart';

const hashA =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const hashB =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

void main() {
  group('audit 4.2 dex trust', () {
    test('pin tersimpan korup ditolak utuh', () {
      Map<String, Object?> pin({
        Object? code = 5,
        Object? signers = const [hashB],
        Object? pinnedAtMs = 1000,
      }) => {
        'hash': hashA,
        'signers': signers,
        'code': code,
        'origin': 'tofu',
        'pinnedAtMs': pinnedAtMs,
      };
      expect(DexTrustPin.fromJson('aniyomi:x', pin()), isNotNull);
      expect(DexTrustPin.fromJson('aniyomi:x', pin(code: -1)), isNull);
      expect(DexTrustPin.fromJson('aniyomi:x', pin(code: 1.5)), isNull);
      expect(
        DexTrustPin.fromJson(
          'aniyomi:x',
          pin(signers: const [hashB, hashB]),
        ),
        isNull,
      );
      expect(
        DexTrustPin.fromJson('aniyomi:x', pin(signers: const [42])),
        isNull,
      );
      expect(
        DexTrustPin.fromJson('aniyomi:x', pin(pinnedAtMs: -5)),
        isNull,
      );
    });

    test('signer channel malformed tidak dibuang diam-diam', () {
      expect(
        ApkTrustInfo.fromChannel({
          'packageName': 'com.example.ext',
          'versionCode': 3,
          'signers': [hashB],
          'permissions': ['android.permission.INTERNET'],
        }),
        isNotNull,
      );
      expect(
        ApkTrustInfo.fromChannel({
          'packageName': 'com.example.ext',
          'versionCode': 3,
          'signers': ['bukan-fingerprint'],
        }),
        isNull,
      );
      expect(
        ApkTrustInfo.fromChannel({
          'packageName': 'com.example.ext',
          'versionCode': -1,
          'signers': [hashB],
        }),
        isNull,
      );
      expect(
        ApkTrustInfo.fromChannel({
          'packageName': 'com.example.ext',
          'versionCode': 3,
          'signers': [hashB, hashB],
        }),
        isNull,
      );
    });

    test('identity part wajib alfanumerik di ujung', () {
      expect(isSafeDexIdentityPart('com.example.ext'), isTrue);
      expect(isSafeDexIdentityPart('a'), isTrue);
      // Tag repo Kotatsu hex bertanda tersimpan: awalan
      // '-' dengan alfanumerik tetap identitas sah.
      expect(isSafeDexIdentityPart('-3f9a1c'), isTrue);
      for (final bad in ['.', '-', '_', '.hidden', 'trailing.', 'a' * 129]) {
        expect(isSafeDexIdentityPart(bad), isFalse, reason: bad);
      }
    });
  });
}
