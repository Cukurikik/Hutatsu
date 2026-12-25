// Siklus306: namespace elrond/multiversx/osmosis/
// moonbeam/moonriver/astar/acala/bifrost/phala
// tak terdelegasi ICANN dulu deliverUrl dua
// policy, sama non-globalnya siklus305.
// Suffix persis + bare saja; elrond.com dan
// foo.elrond.example.com tetap publik.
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
  'https://name.elrond/x',
  'https://name.multiversx/x',
  'https://name.osmosis/x',
  'https://name.moonbeam/x',
  'https://name.moonriver/x',
  'https://name.astar/x',
  'https://name.acala/x',
  'https://name.bifrost/x',
  'https://name.phala/x',
  'https://elrond/x',
  'https://multiversx/x',
  'https://osmosis/x',
  'https://moonbeam/x',
  'https://moonriver/x',
  'https://astar/x',
  'https://acala/x',
  'https://bifrost/x',
  'https://phala/x',
  'https://name.elrond./x',
];

const _publicHosts = [
  'https://elrond.com/x',
  'https://multiversx.com/x',
  'https://osmosis.com/x',
  'https://moonbeam.com/x',
  'https://moonriver.com/x',
  'https://astar.com/x',
  'https://acala.com/x',
  'https://bifrost.com/x',
  'https://phala.com/x',
  'https://foo.elrond.example.com/x',
  'https://foo.multiversx.example.com/x',
  'https://foo.osmosis.example.com/x',
  'https://foo.moonbeam.example.com/x',
  'https://foo.moonriver.example.com/x',
  'https://foo.astar.example.com/x',
  'https://foo.acala.example.com/x',
  'https://foo.bifrost.example.com/x',
  'https://foo.phala.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin306 android elrond/multiversx/osmosis/moonbeam/moonriver/astar/acala/bifrost/phala privat refuse publik deliver', () {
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

  test('pin306 ios elrond/multiversx/osmosis/moonbeam/moonriver/astar/acala/bifrost/phala privat refuse publik deliver', () {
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
