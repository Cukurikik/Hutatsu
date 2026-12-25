// Siklus302: namespace optimism/shibainu/kusama/
// internetcomputer/injective/toncoin/kaspa/base
// tak terdelegasi ICANN dulu deliverUrl dua
// policy, sama non-globalnya siklus301. Suffix
// persis + bare saja; optimism.com dan
// foo.optimism.example.com tetap publik.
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
  'https://name.optimism/x',
  'https://name.shibainu/x',
  'https://name.kusama/x',
  'https://name.internetcomputer/x',
  'https://name.injective/x',
  'https://name.toncoin/x',
  'https://name.kaspa/x',
  'https://name.base/x',
  'https://optimism/x',
  'https://shibainu/x',
  'https://kusama/x',
  'https://internetcomputer/x',
  'https://injective/x',
  'https://toncoin/x',
  'https://kaspa/x',
  'https://base/x',
  'https://name.optimism./x',
];

const _publicHosts = [
  'https://optimism.com/x',
  'https://shibainu.com/x',
  'https://kusama.com/x',
  'https://internetcomputer.com/x',
  'https://injective.com/x',
  'https://toncoin.com/x',
  'https://kaspa.com/x',
  'https://base.com/x',
  'https://foo.optimism.example.com/x',
  'https://foo.shibainu.example.com/x',
  'https://foo.kusama.example.com/x',
  'https://foo.internetcomputer.example.com/x',
  'https://foo.injective.example.com/x',
  'https://foo.toncoin.example.com/x',
  'https://foo.kaspa.example.com/x',
  'https://foo.base.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin302 android optimism/shibainu/kusama/internetcomputer/injective/toncoin/kaspa/base privat refuse publik deliver', () {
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

  test('pin302 ios optimism/shibainu/kusama/internetcomputer/injective/toncoin/kaspa/base privat refuse publik deliver', () {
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
