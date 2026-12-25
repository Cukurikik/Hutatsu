// Siklus304: namespace shiba/celestia/starknet/
// zksync/linea/scroll/blast/mantle/taiko tak terdelegasi
// ICANN dulu deliverUrl dua policy, sama
// non-globalnya siklus302. Suffix persis + bare
// saja; shiba.com dan foo.shiba.example.com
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
  'https://name.berachain/x',
  'https://name.monad/x',
  'https://name.megaeth/x',
  'https://name.soneium/x',
  'https://name.unichain/x',
  'https://name.corn/x',
  'https://name.mode/x',
  'https://name.zora/x',
  'https://name.fantom/x',
  'https://berachain/x',
  'https://monad/x',
  'https://megaeth/x',
  'https://soneium/x',
  'https://unichain/x',
  'https://corn/x',
  'https://mode/x',
  'https://zora/x',
  'https://fantom/x',
  'https://name.berachain./x',
];

const _publicHosts = [
  'https://berachain.com/x',
  'https://monad.com/x',
  'https://megaeth.com/x',
  'https://soneium.com/x',
  'https://unichain.com/x',
  'https://corn.com/x',
  'https://mode.com/x',
  'https://zora.com/x',
  'https://fantom.com/x',
  'https://foo.berachain.example.com/x',
  'https://foo.monad.example.com/x',
  'https://foo.megaeth.example.com/x',
  'https://foo.soneium.example.com/x',
  'https://foo.unichain.example.com/x',
  'https://foo.corn.example.com/x',
  'https://foo.mode.example.com/x',
  'https://foo.zora.example.com/x',
  'https://foo.fantom.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin305 android berachain/monad/megaeth/soneium/unichain/corn/mode/zora/fantom privat refuse publik deliver', () {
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

  test('pin305 ios berachain/monad/megaeth/soneium/unichain/corn/mode/zora/fantom privat refuse publik deliver', () {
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
