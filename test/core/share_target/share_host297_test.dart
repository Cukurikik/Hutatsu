// Siklus297: namespace ticker morpho/spark/ethena/jito/drift/weth/steth/cbeth tak
// terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus296. Suffix
// persis + bare saja; morpho.com dan
// foo.morpho.example.com tetap publik.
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
  'https://name.morpho/x',
  'https://name.spark/x',
  'https://name.ethena/x',
  'https://name.jito/x',
  'https://name.drift/x',
  'https://name.weth/x',
  'https://name.steth/x',
  'https://name.cbeth/x',
  'https://morpho/x',
  'https://spark/x',
  'https://ethena/x',
  'https://jito/x',
  'https://drift/x',
  'https://weth/x',
  'https://steth/x',
  'https://cbeth/x',
  'https://name.morpho./x',
];

const _publicHosts = [
  'https://morpho.com/x',
  'https://spark.com/x',
  'https://ethena.com/x',
  'https://jito.com/x',
  'https://drift.com/x',
  'https://weth.com/x',
  'https://steth.com/x',
  'https://cbeth.com/x',
  'https://foo.morpho.example.com/x',
  'https://foo.spark.example.com/x',
  'https://foo.ethena.example.com/x',
  'https://foo.jito.example.com/x',
  'https://foo.drift.example.com/x',
  'https://foo.weth.example.com/x',
  'https://foo.steth.example.com/x',
  'https://foo.cbeth.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin297 android morpho/spark/ethena/jito/drift/weth/steth/cbeth privat refuse publik deliver', () {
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

  test('pin297 ios morpho/spark/ethena/jito/drift/weth/steth/cbeth privat refuse publik deliver', () {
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
