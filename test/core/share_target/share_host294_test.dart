// Siklus294: namespace ticker naming alternatif op/etc/wld/ldo/grt/rndr/jup/pyth
// tak terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus293. Suffix
// persis + bare saja; op.com dan
// foo.op.example.com tetap publik.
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
  'https://name.op/x',
  'https://name.etc/x',
  'https://name.wld/x',
  'https://name.ldo/x',
  'https://name.grt/x',
  'https://name.rndr/x',
  'https://name.jup/x',
  'https://name.pyth/x',
  'https://op/x',
  'https://etc/x',
  'https://wld/x',
  'https://ldo/x',
  'https://grt/x',
  'https://rndr/x',
  'https://jup/x',
  'https://pyth/x',
  'https://name.strk./x',
];

const _publicHosts = [
  'https://op.com/x',
  'https://etc.com/x',
  'https://wld.com/x',
  'https://ldo.com/x',
  'https://grt.com/x',
  'https://rndr.com/x',
  'https://jup.com/x',
  'https://pyth.com/x',
  'https://foo.op.example.com/x',
  'https://foo.etc.example.com/x',
  'https://foo.wld.example.com/x',
  'https://foo.ldo.example.com/x',
  'https://foo.grt.example.com/x',
  'https://foo.rndr.example.com/x',
  'https://foo.jup.example.com/x',
  'https://foo.pyth.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin294 android op/etc/wld/ldo/grt/rndr/jup/pyth privat refuse publik deliver', () {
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

  test('pin294 ios op/etc/wld/ldo/grt/rndr/jup/pyth privat refuse publik deliver', () {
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
