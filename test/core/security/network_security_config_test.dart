// AY4 guard: cleartext is narrowed only for Hutatsu's own https-only
// hosts; the base config stays permissive because content source hosts
// are arbitrary (built-in providers, user repos/addons, LAN servers) and
// narrowing them would break fresh-install content. Also pins the
// provenance of @raw/trusted_roots (docs/security/trusted-roots.md).
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter_test/flutter_test.dart';

void main() {
  final config = File(
    'android/app/src/main/res/xml/network_security_config.xml',
  ).readAsStringSync();

  test('own https-only hosts refuse cleartext', () {
    final domainConfig = RegExp(
      r'<domain-config cleartextTrafficPermitted="false">(.*?)</domain-config>',
      dotAll: true,
    ).firstMatch(config);
    expect(domainConfig, isNotNull);
    final body = domainConfig!.group(1)!;
    for (final host in [
      'supabase.co',
      'api.github.com',
      'github.com',
      'raw.githubusercontent.com',
    ]) {
      expect(body, contains(host), reason: host);
    }
  });

  test('base config still permits cleartext for arbitrary source hosts', () {
    expect(
      config,
      contains('<base-config cleartextTrafficPermitted="true">'),
    );
    expect(config, contains('@raw/trusted_roots'));
    expect(config, contains('src="system"'));
  });

  test('trusted_roots provenance pin: 121 certs, recorded sha256', () {
    final pem = File('android/app/src/main/res/raw/trusted_roots.pem');
    final bytes = pem.readAsBytesSync();
    final text = String.fromCharCodes(bytes);
    expect('BEGIN CERTIFICATE'.allMatches(text).length, 121);
    expect(
      sha256.convert(bytes).toString(),
      'a41b5d356aea97a529fe27e0f7316d2f9d946d75927476cf9cf1b90637d00505',
      reason: 'refresh must update docs/security/trusted-roots.md + this pin',
    );
  });

  test('domain-config carries system + trusted_roots trust anchors', () {
    // Review39: domain-config tanpa trust-anchors jatuh ke system
    // saja, mengalahkan supplement trusted_roots untuk host sendiri
    // di TV lama. Pin keduanya di dalam domain-config, bukan hanya
    // base-config.
    final domainConfig = RegExp(
      r'<domain-config cleartextTrafficPermitted="false">(.*?)</domain-config>',
      dotAll: true,
    ).firstMatch(config);
    expect(domainConfig, isNotNull);
    final body = domainConfig!.group(1)!;
    expect(body, contains('<trust-anchors>'));
    expect(body, contains('src="system"'));
    expect(body, contains('src="@raw/trusted_roots"'));
  });
}
