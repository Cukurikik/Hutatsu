import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/dexgate/dex_trust.dart';
import 'package:hutatsu/core/mihon/mihon_repo.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// P0 27 Dec 2026 (owner phone): Mihon > keiyoushi/extensions, Pasang on
// BookOrbit/CloudInsect/Comic Growl/ComicsKingdom/Comikey all showed
// "Diblokir: ekstensi ini tidak ditandatangani penandatangan yang
// dinyatakan repositorinya."
//
// Proven on node-b against the real repo the same morning:
// - index.json/index.pb signingKey is the 64-hex SHA-256 below.
// - The real BookOrbit v1.6.1 and Comikey v1.6.15 APKs' v2 signing
//   certificate SHA-256 (openssl fingerprint) equals it exactly.
// So the index and the APKs agree; the signer set read on-device was
// empty. Root: ApkTrust.info requested GET_SIGNING_CERTIFICATES alone
// on API 28+, and getPackageArchiveInfo only collects archive
// certificates when GET_SIGNATURES is also passed (Android 13 archive
// bug, also API 28/29), leaving signingInfo null -> signers [] ->
// indexSignerMismatch for every signingKey repo.
const keiyoushiSigningKey =
    '9add655a78e96c4ec7a53ef89dccb557cb5d767489fac5e785d671a5a75d4da2';
const otherSigner =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const apkHash =
    '540a750579401b6abf5af4a31c7a998154cbd61e39d84e711fd787d7525f0c38';

void main() {
  group('keiyoushi Mihon signer (P0 27 Dec 2026)', () {
    test('real index.json signingKey carried onto the BookOrbit entry', () {
      final entries = MihonRepo.parseIndex(
        '''
        {
          "name": "Keiyoushi",
          "badgeLabel": "KEI",
          "signingKey": "$keiyoushiSigningKey",
          "extensionList": {"extensions": [{
            "name": "BookOrbit",
            "packageName": "eu.kanade.tachiyomi.extension.all.bookorbit",
            "resources": {
              "apkUrl": "https://github.com/keiyoushi/extensions/releases/download/0a06b5f-0/tachiyomi-all.bookorbit-v1.6.1.apk"
            },
            "versionName": "1.6.1",
            "versionCode": "4",
            "sources": [{"id": "1", "language": "all", "name": "BookOrbit"}]
          }]}
        }
        ''',
        repoBaseUrl: RepoUrl(
          'https://raw.githubusercontent.com/keiyoushi/extensions/repo',
        ),
      );
      expect(entries, hasLength(1));
      expect(entries.single.signingKey.value, keiyoushiSigningKey);
      expect(entries.single.signingKey.malformed, isFalse);
    });

    test('APK signed by the declared signer installs index-verified', () {
      final d = evaluateDexInstall(
        pin: null,
        hash: apkHash,
        signers: const [keiyoushiSigningKey],
        code: 4,
        indexSigner: IntegrityField.parse(keiyoushiSigningKey),
      );
      expect(d.rejected, isFalse);
      expect(d.needsConfirm, isFalse);
      expect(d.origin, DexTrustOrigin.indexVerified);
    });

    test('empty signer set reproduces the owner-phone block', () {
      // What the broken native read produced on-device.
      final d = evaluateDexInstall(
        pin: null,
        hash: apkHash,
        signers: const [],
        code: 4,
        indexSigner: IntegrityField.parse(keiyoushiSigningKey),
      );
      expect(d.rejected, isTrue);
      expect(d.reason, DexTrustReason.indexSignerMismatch);
    });

    test('a genuinely different signer still hard-rejects', () {
      final d = evaluateDexInstall(
        pin: null,
        hash: apkHash,
        signers: const [otherSigner],
        code: 4,
        indexSigner: IntegrityField.parse(keiyoushiSigningKey),
      );
      expect(d.rejected, isTrue);
      expect(d.reason, DexTrustReason.indexSignerMismatch);
    });

    test('channel fingerprint uppercase/colon form normalizes to match', () {
      final colonUpper = [
        for (var i = 0; i < keiyoushiSigningKey.length; i += 2)
          keiyoushiSigningKey.substring(i, i + 2).toUpperCase(),
      ].join(':');
      final info = ApkTrustInfo.fromChannel({
        'packageName': 'eu.kanade.tachiyomi.extension.all.bookorbit',
        'versionCode': 4,
        'signers': [colonUpper],
        'permissions': <String>[],
      });
      expect(info, isNotNull);
      expect(info!.signers, [keiyoushiSigningKey]);
    });

    test('native ApkTrust always requests GET_SIGNATURES for archives', () {
      final src = File(
        'android/app/src/main/kotlin/com/hutatsu/app/dexgate/DexTrust.kt',
      ).readAsStringSync();
      final apkTrust = src.substring(src.indexOf('object ApkTrust'));
      final flags = apkTrust.substring(
        apkTrust.indexOf('val flags'),
        apkTrust.indexOf('getPackageArchiveInfo(apkPath'),
      );
      expect(flags, contains('PackageManager.GET_SIGNATURES'));
      expect(flags, contains('PackageManager.GET_SIGNING_CERTIFICATES'));
      // Fallbacks keep a signer readable when archive signingInfo or
      // apkContentsSigners come back empty (current signers only).
      expect(apkTrust, contains('pkgInfo.signatures'));
    });
  });
}
