// Siklus296: namespace ticker stablecoin
// usdt/usdc/dai/pyusd/fdusd/tusd/paxg/wbtc tak
// terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus295. Suffix
// persis + bare saja; usdt.com dan
// foo.usdt.example.com tetap publik.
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
  'https://name.usdt/x',
  'https://name.usdc/x',
  'https://name.dai/x',
  'https://name.pyusd/x',
  'https://name.fdusd/x',
  'https://name.tusd/x',
  'https://name.paxg/x',
  'https://name.wbtc/x',
  'https://usdt/x',
  'https://usdc/x',
  'https://dai/x',
  'https://pyusd/x',
  'https://fdusd/x',
  'https://tusd/x',
  'https://paxg/x',
  'https://wbtc/x',
  'https://name.usdt./x',
];

const _publicHosts = [
  'https://usdt.com/x',
  'https://usdc.com/x',
  'https://dai.com/x',
  'https://pyusd.com/x',
  'https://fdusd.com/x',
  'https://tusd.com/x',
  'https://paxg.com/x',
  'https://wbtc.com/x',
  'https://foo.usdt.example.com/x',
  'https://foo.usdc.example.com/x',
  'https://foo.dai.example.com/x',
  'https://foo.pyusd.example.com/x',
  'https://foo.fdusd.example.com/x',
  'https://foo.tusd.example.com/x',
  'https://foo.paxg.example.com/x',
  'https://foo.wbtc.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin296 android usdt/usdc/dai/pyusd/fdusd/tusd/paxg/wbtc privat refuse publik deliver', () {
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

  test('pin296 ios usdt/usdc/dai/pyusd/fdusd/tusd/paxg/wbtc privat refuse publik deliver', () {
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
