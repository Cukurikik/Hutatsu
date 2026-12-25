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
  'https://name.shiba/x',
  'https://name.celestia/x',
  'https://name.starknet/x',
  'https://name.zksync/x',
  'https://name.linea/x',
  'https://name.scroll/x',
  'https://name.blast/x',
  'https://name.mantle/x',
  'https://name.taiko/x',
  'https://shiba/x',
  'https://celestia/x',
  'https://starknet/x',
  'https://zksync/x',
  'https://linea/x',
  'https://scroll/x',
  'https://blast/x',
  'https://mantle/x',
  'https://taiko/x',
  'https://name.shiba./x',
];

const _publicHosts = [
  'https://shiba.com/x',
  'https://celestia.com/x',
  'https://starknet.com/x',
  'https://zksync.com/x',
  'https://linea.com/x',
  'https://scroll.com/x',
  'https://blast.com/x',
  'https://mantle.com/x',
  'https://taiko.com/x',
  'https://foo.shiba.example.com/x',
  'https://foo.celestia.example.com/x',
  'https://foo.starknet.example.com/x',
  'https://foo.zksync.example.com/x',
  'https://foo.linea.example.com/x',
  'https://foo.scroll.example.com/x',
  'https://foo.blast.example.com/x',
  'https://foo.mantle.example.com/x',
  'https://foo.taiko.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin304 android shiba/celestia/starknet/zksync/linea/scroll/blast/mantle/taiko privat refuse publik deliver', () {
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

  test('pin304 ios shiba/celestia/starknet/zksync/linea/scroll/blast/mantle/taiko privat refuse publik deliver', () {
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
