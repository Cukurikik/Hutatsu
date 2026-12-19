import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_check/app_check_monitor.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/security/attestation_policy.dart';
import 'package:hutatsu/core/security/secure_screen.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hutatsu/core/profiles/profile_lock_store.dart';
import 'package:hutatsu/core/security/spki_pinning.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Self-signed test certificate (CN=hutatsu-c7-test, generated for this
// test only; no private key is kept anywhere). Its SPKI pin below was
// computed with openssl, independently of the Dart parser:
//   openssl x509 -pubkey | openssl pkey -pubin -outform DER |
//     openssl dgst -sha256 -binary | base64
const _certDerBase64 =
  'MIIDFTCCAf2gAwIBAgIUbo5Anf7phFuXgYwuC7Yq8g54G7EwDQYJKoZIhvcNAQEL'
  'BQAwGjEYMBYGA1UEAwwPaHV0YXRzdS1jNy10ZXN0MB4XDTI2MTIxOTA2MDUyNFoX'
  'DTM2MTIxNjA2MDUyNFowGjEYMBYGA1UEAwwPaHV0YXRzdS1jNy10ZXN0MIIBIjAN'
  'BgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAsP/XyVkyuwxRKAeBD3v7Nu9Ldjkc'
  'l06WdQTUtPYK6lxDp0f5shwf5X58LxX6WFx67G9u5BXwK0q5U067UztJG2OT8cfn'
  'fu7ixi0AkhNVE6lvrusCEQ8TKOzzsUoqsqw85LBjDvCmxmRuAzwFXsp7l0EPavDh'
  'cGpnUdWuXICul5s2rhwTz/2aVfmeRb6EkKX9Kyo4WoyN2maHE8hyGTTVYHSp4As0'
  'qamY6ULmwGTlBvszvZCNNRHOMW+1lJUTCl9ARVWjes/Lf+9uP5WHzvg5Id5J/Kca'
  'KKoDBBoiStnwu6KoNzOysf+JgKuUsA05QsnCKPGIhRjrccLMLLwbswxn5wIDAQAB'
  'o1MwUTAdBgNVHQ4EFgQUuKsKbwY1Aqx83p72UflmQBK+vIMwHwYDVR0jBBgwFoAU'
  'uKsKbwY1Aqx83p72UflmQBK+vIMwDwYDVR0TAQH/BAUwAwEB/zANBgkqhkiG9w0B'
  'AQsFAAOCAQEAgwXyCtYzoNF9j6oYDIiYbRbzMAA1XpYWpqshoSbNrqjm+om6UzGE'
  'oqsg5coMYEz+fWojV3QzKh2yBDgWUFVHkp3eSXghyux5eR2l3SXOCIsbl7Z/GsmF'
  'KAPje75+gM1s603Vt/V2SYhQRkFXEHIZLh6uFziqyc9FbTLywlrA8X60hoFuw1Yf'
  'dA+/fiH5RP8jQNsQy6K0UqfFlXRFG5LdWgXRp+LYlcbS+ZT21QHRBQpbdCBTDRKb'
  'snc0RxpM9yTFoZ7MoY/3S3GPieUom0OKoWQzfsueaLb43ZoUNCvs7rh2uLcCnDqC'
  '/hihF5CQRQbV0FWY+l62wZpV36U4WDTaLw==';
const _certPin = 'ENaHG5y6gAqF779KT22LBhxLTuzA6HAaX8fsqmqcRpw=';
const _backupPin = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=';

List<int> get _certDer => base64.decode(_certDerBase64);

Route<dynamic> _route(String? name) => MaterialPageRoute<void>(
  settings: RouteSettings(name: name),
  builder: (_) => const SizedBox(),
);

class _FakeSecureStorage extends FlutterSecureStorage {
  _FakeSecureStorage(this.map);
  final Map<String, String> map;
  bool failRead = false;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (failRead) throw StateError('secure storage unavailable');
    return map[key];
  }
}

void main() {
  group('SecureScreenPolicy', () {
    test('credential/pairing/backup/profile routes are secure', () {
      for (final name in [
        AppRoutes.login,
        AppRoutes.signup,
        AppRoutes.pairTv,
        AppRoutes.tvPair,
        AppRoutes.sendTrackers,
        AppRoutes.backup,
        AppRoutes.profilePicker,
        AppRoutes.viewerProfiles,
        AppRoutes.profileEditor,
        AppRoutes.drmPlayer,
      ]) {
        expect(SecureScreenPolicy.isSecureRoute(name), isTrue, reason: name);
      }
    });

    test('browsing/player/unknown routes stay capturable', () {
      for (final name in [
        AppRoutes.detail,
        AppRoutes.player,
        AppRoutes.search,
        AppRoutes.settings,
        AppRoutes.history,
        '/nope',
        null,
      ]) {
        expect(SecureScreenPolicy.isSecureRoute(name), isFalse, reason: '$name');
      }
    });
  });

  group('SecureScreenObserver', () {
    test('flag follows the top route through push/pop/replace', () async {
      final applied = <bool>[];
      final observer = SecureScreenObserver(
        applier: (secure) async => applied.add(secure),
      );
      observer.didPush(_route(AppRoutes.detail), null);
      await pumpEventQueue();
      observer.didPush(_route(AppRoutes.login), null);
      await pumpEventQueue();
      // PIN-dialog-like unnamed route over login: flag stays on.
      observer.didPush(_route(null), null);
      await pumpEventQueue();
      observer.didPop(_route(null), null);
      await pumpEventQueue();
      observer.didPop(_route(AppRoutes.login), null);
      await pumpEventQueue();
      expect(applied, [false, true, false]);
      expect(observer.appliedSecure, isFalse);
      expect(observer.lastApplyFailed, isFalse);
    });

    test('apply failure is honest and retried on next navigation', () async {
      var attempts = 0;
      final observer = SecureScreenObserver(
        applier: (secure) async {
          attempts++;
          if (attempts == 1) throw StateError('no channel');
        },
      );
      observer.didPush(_route(AppRoutes.login), null);
      await pumpEventQueue();
      expect(observer.lastApplyFailed, isTrue);
      expect(observer.appliedSecure, isNull);
      observer.didPush(_route(AppRoutes.backup), null);
      await pumpEventQueue();
      expect(attempts, 2);
      expect(observer.lastApplyFailed, isFalse);
      expect(observer.appliedSecure, isTrue);
    });
  });

  group('SPKI extraction', () {
    test('pin matches the openssl-computed pin for a real certificate', () {
      expect(spkiPinFromCertDer(_certDer), _certPin);
    });

    test('garbage and truncated certificates are unparseable, never throw', () {
      expect(spkiPinFromCertDer(const []), isNull);
      expect(spkiPinFromCertDer(const [0x30, 0x03, 0x02, 0x01, 0x05]), isNull);
      expect(spkiPinFromCertDer(_certDer.sublist(0, 100)), isNull);
      final corrupted = [..._certDer];
      corrupted[1] = 0xff; // absurd length-of-length
      expect(spkiPinFromCertDer(corrupted), isNull);
    });
  });

  group('SpkiPinPolicy', () {
    final expiry = DateTime.utc(2027, 6, 1);
    SpkiPinPolicy enforcing({List<String> pins = const [_certPin, _backupPin]}) {
      return SpkiPinPolicy(
        mode: SpkiPinningMode.enforce,
        pinSets: {
          'hutatsu-sync.njirlah.workers.dev': SpkiPinSet(
            pins: pins,
            expiresAt: expiry,
          ),
        },
      );
    }

    test('shipped policy enforces nothing and claims nothing', () {
      const policy = SpkiPinPolicy.shipped;
      for (final host in SpkiPinPolicy.defaultOwnBackendHosts) {
        expect(policy.isEnforcing(host), isFalse, reason: host);
        expect(policy.evaluate(host, _certDer), SpkiPinVerdict.unconfigured);
        expect(policy.validateCertificate(host, _certDer), isTrue);
      }
    });

    test('provider hosts are never pinned', () {
      final policy = enforcing();
      expect(
        policy.evaluate('example-provider.test', _certDer),
        SpkiPinVerdict.notPinned,
      );
      expect(policy.validateCertificate('example-provider.test', const []), isTrue);
    });

    test('enforce mode is fail-closed on mismatch and garbage', () {
      final policy = enforcing(pins: const [_backupPin, _backupPin]);
      const host = 'hutatsu-sync.njirlah.workers.dev';
      final now = DateTime.utc(2027, 1, 1);
      expect(policy.isEnforcing(host, now: now), isTrue);
      expect(policy.evaluate(host, _certDer, now: now), SpkiPinVerdict.mismatch);
      expect(policy.validateCertificate(host, _certDer, now: now), isFalse);
      expect(
        policy.validateCertificate(host, const [1, 2, 3], now: now),
        isFalse,
      );
    });

    test('enforce mode accepts an exact pin match (current or backup)', () {
      final policy = enforcing();
      const host = 'hutatsu-sync.njirlah.workers.dev';
      final now = DateTime.utc(2027, 1, 1);
      expect(policy.evaluate(host, _certDer, now: now), SpkiPinVerdict.match);
      expect(policy.validateCertificate(host, _certDer, now: now), isTrue);
    });

    test('single pin or expired set can never enforce (anti-brick)', () {
      const host = 'hutatsu-sync.njirlah.workers.dev';
      final single = enforcing(pins: const [_certPin]);
      expect(single.isEnforcing(host, now: DateTime.utc(2027, 1, 1)), isFalse);
      expect(
        single.validateCertificate(host, const [1], now: DateTime.utc(2027, 1, 1)),
        isTrue,
      );
      final expired = enforcing();
      final after = DateTime.utc(2027, 6, 2);
      expect(expired.isEnforcing(host, now: after), isFalse);
      expect(expired.evaluate(host, _certDer, now: after),
          SpkiPinVerdict.unconfigured);
    });

    test('monitor mode reports mismatch but still accepts', () {
      final policy = SpkiPinPolicy(
        pinSets: {
          'hutatsu-sync.njirlah.workers.dev': SpkiPinSet(
            pins: const [_backupPin, _backupPin],
            expiresAt: expiry,
          ),
        },
      );
      SpkiPinVerdict? seen;
      final ok = policy.validateCertificate(
        'hutatsu-sync.njirlah.workers.dev',
        _certDer,
        now: DateTime.utc(2027, 1, 1),
        onVerdict: (v) => seen = v,
      );
      expect(ok, isTrue);
      expect(seen, SpkiPinVerdict.mismatch);
    });
  });

  group('AttestationPolicy', () {
    test('shipped state is monitor-only with named gates', () {
      final decision = AttestationPolicy.evaluate(
        provider: AppCheckProviderKind.playIntegrity,
        monitorStatus: AppCheckStatus.active,
      );
      expect(decision.monitorOnly, isTrue);
      expect(decision.enforcementEligible, isFalse);
      expect(decision.blockingGates, contains(AttestationGate.paket5Signing));
      expect(
        decision.blockingGates,
        contains(AttestationGate.serverVerification),
      );
      expect(
        decision.blockingGates,
        contains(AttestationGate.distributionUnknown),
      );
    });

    test('direct APK blocks Play Integrity enforcement even when signed', () {
      final decision = AttestationPolicy.evaluate(
        provider: AppCheckProviderKind.playIntegrity,
        monitorStatus: AppCheckStatus.active,
        distribution: DistributionChannel.directApk,
        releaseSigningConfigured: true,
        serverVerificationConfigured: true,
      );
      expect(decision.enforcementEligible, isFalse);
      expect(
        decision.blockingGates,
        contains(AttestationGate.directApkDistribution),
      );
    });

    test('debug/unsupported providers and inactive monitor block', () {
      for (final provider in [
        AppCheckProviderKind.androidDebug,
        AppCheckProviderKind.appleDebug,
        AppCheckProviderKind.unsupported,
        AppCheckProviderKind.webRecaptcha,
      ]) {
        final decision = AttestationPolicy.evaluate(
          provider: provider,
          monitorStatus: AppCheckStatus.activeNoToken,
          distribution: DistributionChannel.playStore,
          releaseSigningConfigured: true,
          serverVerificationConfigured: true,
          appleEntitlementConfigured: true,
        );
        expect(decision.enforcementEligible, isFalse, reason: '$provider');
        expect(
          decision.blockingGates,
          contains(AttestationGate.providerUnsupported),
        );
        expect(
          decision.blockingGates,
          contains(AttestationGate.monitorNotActive),
        );
      }
    });

    test('App Attest needs Apple entitlement + server verification', () {
      final blocked = AttestationPolicy.evaluate(
        provider: AppCheckProviderKind.appAttestWithDeviceCheckFallback,
        monitorStatus: AppCheckStatus.active,
        distribution: DistributionChannel.appStore,
      );
      expect(
        blocked.blockingGates,
        contains(AttestationGate.appleEntitlement),
      );
      final eligible = AttestationPolicy.evaluate(
        provider: AppCheckProviderKind.appAttestWithDeviceCheckFallback,
        monitorStatus: AppCheckStatus.active,
        distribution: DistributionChannel.appStore,
        serverVerificationConfigured: true,
        appleEntitlementConfigured: true,
      );
      expect(eligible.enforcementEligible, isTrue);
      expect(eligible.blockingGates, isEmpty);
    });

    test('fully proven Play path is eligible (server still decides)', () {
      final decision = AttestationPolicy.evaluate(
        provider: AppCheckProviderKind.playIntegrity,
        monitorStatus: AppCheckStatus.active,
        distribution: DistributionChannel.playStore,
        releaseSigningConfigured: true,
        serverVerificationConfigured: true,
      );
      expect(decision.enforcementEligible, isTrue);
    });
  });

  group('ProfileLockStore fail-closed listing (C7)', () {
    test('corrupt lock entry lists as locked, never unlocked', () async {
      final store = ProfileLockStore(
        storage: _FakeSecureStorage({'profile_lock_p1': 'corrupted'}),
      );
      expect(await store.lockedProfileIds([EntityId('p1')]), {'p1'});
    });

    test('unreadable secure storage lists as locked', () async {
      final storage = _FakeSecureStorage({})..failRead = true;
      final store = ProfileLockStore(storage: storage);
      expect(await store.lockedProfileIds([EntityId('p1')]), {'p1'});
    });

    test('no lock entry still lists as unlocked', () async {
      final store = ProfileLockStore(storage: _FakeSecureStorage({}));
      expect(await store.lockedProfileIds([EntityId('p1')]), isEmpty);
    });
  });
}
