// Siklus298: namespace ticker uniswap/defi/farcaster/curve/compound/maker/pancakeswap/raydium tak
// terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus297. Suffix
// persis + bare saja; uniswap.com dan
// foo.uniswap.example.com tetap publik.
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
  'https://name.uniswap/x',
  'https://name.defi/x',
  'https://name.farcaster/x',
  'https://name.curve/x',
  'https://name.compound/x',
  'https://name.maker/x',
  'https://name.pancakeswap/x',
  'https://name.raydium/x',
  'https://uniswap/x',
  'https://defi/x',
  'https://farcaster/x',
  'https://curve/x',
  'https://compound/x',
  'https://maker/x',
  'https://pancakeswap/x',
  'https://raydium/x',
  'https://name.uniswap./x',
];

const _publicHosts = [
  'https://uniswap.com/x',
  'https://defi.com/x',
  'https://farcaster.com/x',
  'https://curve.com/x',
  'https://compound.com/x',
  'https://maker.com/x',
  'https://pancakeswap.com/x',
  'https://raydium.com/x',
  'https://foo.uniswap.example.com/x',
  'https://foo.defi.example.com/x',
  'https://foo.farcaster.example.com/x',
  'https://foo.curve.example.com/x',
  'https://foo.compound.example.com/x',
  'https://foo.maker.example.com/x',
  'https://foo.pancakeswap.example.com/x',
  'https://foo.raydium.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin298 android uniswap/defi/farcaster/curve/compound/maker/pancakeswap/raydium privat refuse publik deliver', () {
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

  test('pin298 ios uniswap/defi/farcaster/curve/compound/maker/pancakeswap/raydium privat refuse publik deliver', () {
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
