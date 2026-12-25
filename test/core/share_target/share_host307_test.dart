// Siklus307: namespace neutron/akash/persistence/
// sentinel/dymension/stride/evmos/juno/axelar
// tak terdelegasi ICANN dulu deliverUrl dua
// policy, sama non-globalnya siklus306.
// Suffix persis + bare saja; neutron.com dan
// foo.neutron.example.com tetap publik.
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
  'https://name.neutron/x',
  'https://name.akash/x',
  'https://name.persistence/x',
  'https://name.sentinel/x',
  'https://name.dymension/x',
  'https://name.stride/x',
  'https://name.evmos/x',
  'https://name.juno/x',
  'https://name.axelar/x',
  'https://neutron/x',
  'https://akash/x',
  'https://persistence/x',
  'https://sentinel/x',
  'https://dymension/x',
  'https://stride/x',
  'https://evmos/x',
  'https://juno/x',
  'https://axelar/x',
  'https://name.neutron./x',
];

const _publicHosts = [
  'https://neutron.com/x',
  'https://akash.com/x',
  'https://persistence.com/x',
  'https://sentinel.com/x',
  'https://dymension.com/x',
  'https://stride.com/x',
  'https://evmos.com/x',
  'https://juno.com/x',
  'https://axelar.com/x',
  'https://foo.neutron.example.com/x',
  'https://foo.akash.example.com/x',
  'https://foo.persistence.example.com/x',
  'https://foo.sentinel.example.com/x',
  'https://foo.dymension.example.com/x',
  'https://foo.stride.example.com/x',
  'https://foo.evmos.example.com/x',
  'https://foo.juno.example.com/x',
  'https://foo.axelar.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin307 android neutron/akash/persistence/sentinel/dymension/stride/evmos/juno/axelar privat refuse publik deliver', () {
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

  test('pin307 ios neutron/akash/persistence/sentinel/dymension/stride/evmos/juno/axelar privat refuse publik deliver', () {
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
