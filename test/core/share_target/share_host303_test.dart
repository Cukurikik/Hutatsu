// Siklus303: namespace flow/vechain/iota/nano/
// waves/zilliqa/harmony/terra tak terdelegasi
// ICANN dulu deliverUrl dua policy, sama
// non-globalnya siklus302. Suffix persis + bare
// saja; flow.com dan foo.flow.example.com
// tetap publik.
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
  'https://name.flow/x',
  'https://name.vechain/x',
  'https://name.iota/x',
  'https://name.nano/x',
  'https://name.waves/x',
  'https://name.zilliqa/x',
  'https://name.harmony/x',
  'https://name.terra/x',
  'https://flow/x',
  'https://vechain/x',
  'https://iota/x',
  'https://nano/x',
  'https://waves/x',
  'https://zilliqa/x',
  'https://harmony/x',
  'https://terra/x',
  'https://name.flow./x',
];

const _publicHosts = [
  'https://flow.com/x',
  'https://vechain.com/x',
  'https://iota.com/x',
  'https://nano.com/x',
  'https://waves.com/x',
  'https://zilliqa.com/x',
  'https://harmony.com/x',
  'https://terra.com/x',
  'https://foo.flow.example.com/x',
  'https://foo.vechain.example.com/x',
  'https://foo.iota.example.com/x',
  'https://foo.nano.example.com/x',
  'https://foo.waves.example.com/x',
  'https://foo.zilliqa.example.com/x',
  'https://foo.harmony.example.com/x',
  'https://foo.terra.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin303 android flow/vechain/iota/nano/waves/zilliqa/harmony/terra privat refuse publik deliver', () {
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

  test('pin303 ios flow/vechain/iota/nano/waves/zilliqa/harmony/terra privat refuse publik deliver', () {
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
