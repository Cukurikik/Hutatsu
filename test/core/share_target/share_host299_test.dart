// Siklus299: namespace ticker gmx/dydx/arbitrum/avalanche/cardano/solana/ripple/litecoin tak
// terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus298. Suffix
// persis + bare saja; gmx.com dan
// foo.gmx.example.com tetap publik.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/share_target/android_share_target_policy.dart';
import 'package:hutatsu/core/share_target/ios_share_target_policy.dart';

const _androidProven = AndroidShareTargetAdoption(
  gateOpen: true,
  pin: '1.9.0',
  licenceVerified: true,
  resolveProvenOffline: true,
  valueOverNativeProven: true,
  deviceTestPassed: true,
  nativeHandlerDisabled: true,
);
const _iosProven = IosShareTargetAdoption(
  gateOpen: true,
  pin: '1.9.0',
  licenceVerified: true,
  resolveProvenOffline: true,
  valueOverNativeProven: true,
  appGroupProvisionedByOwner: true,
  deviceTestPassed: true,
  nativeExtensionRemoved: true,
);

AndroidShareDecision _android(String url) => decideAndroidShare(
      adoption: _androidProven,
      payload: AndroidSharePayload(mimeType: 'text/plain', text: url),
      context: const AndroidShareContext(identityLoaded: true),
    );

IosShareDecision _ios(String url) => decideIosShare(
      adoption: _iosProven,
      payload: IosSharePayload(attachment: IosShareAttachment.text, text: url),
      context: const IosShareContext(identityLoaded: true),
    );

const _privateHosts = [
  'https://name.gmx/x',
  'https://name.dydx/x',
  'https://name.arbitrum/x',
  'https://name.avalanche/x',
  'https://name.cardano/x',
  'https://name.solana/x',
  'https://name.ripple/x',
  'https://name.litecoin/x',
  'https://gmx/x',
  'https://dydx/x',
  'https://arbitrum/x',
  'https://avalanche/x',
  'https://cardano/x',
  'https://solana/x',
  'https://ripple/x',
  'https://litecoin/x',
  'https://name.gmx./x',
];

const _publicHosts = [
  'https://gmx.com/x',
  'https://dydx.com/x',
  'https://arbitrum.com/x',
  'https://avalanche.com/x',
  'https://cardano.com/x',
  'https://solana.com/x',
  'https://ripple.com/x',
  'https://litecoin.com/x',
  'https://foo.gmx.example.com/x',
  'https://foo.dydx.example.com/x',
  'https://foo.arbitrum.example.com/x',
  'https://foo.avalanche.example.com/x',
  'https://foo.cardano.example.com/x',
  'https://foo.solana.example.com/x',
  'https://foo.ripple.example.com/x',
  'https://foo.litecoin.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin299 android gmx/dydx/arbitrum/avalanche/cardano/solana/ripple/litecoin privat refuse publik deliver', () {
    for (final url in _privateHosts) {
      expect(_android(url).action, AndroidShareTargetAction.refuse,
          reason: url);
      expect(_android(url).refusal,
          AndroidShareTargetRefusal.privateHostUrl,
          reason: url);
    }
    for (final url in _publicHosts) {
      expect(_android(url).action, AndroidShareTargetAction.deliverUrl,
          reason: url);
    }
  });

  test('pin299 ios gmx/dydx/arbitrum/avalanche/cardano/solana/ripple/litecoin privat refuse publik deliver', () {
    for (final url in _privateHosts) {
      expect(_ios(url).action, IosShareTargetAction.refuse, reason: url);
      expect(_ios(url).refusal, IosShareTargetRefusal.privateHostUrl,
          reason: url);
    }
    for (final url in _publicHosts) {
      expect(_ios(url).action, IosShareTargetAction.deliverUrl, reason: url);
    }
  });
}
