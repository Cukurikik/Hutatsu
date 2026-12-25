// Siklus301: namespace ticker ethereum/binance/tether/chainlink/tezos/monero/zcash/dogecoin tak
// terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus300. Suffix
// persis + bare saja; ethereum.com dan
// foo.ethereum.example.com tetap publik.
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
  'https://name.ethereum/x',
  'https://name.binance/x',
  'https://name.tether/x',
  'https://name.chainlink/x',
  'https://name.tezos/x',
  'https://name.monero/x',
  'https://name.zcash/x',
  'https://name.dogecoin/x',
  'https://ethereum/x',
  'https://binance/x',
  'https://tether/x',
  'https://chainlink/x',
  'https://tezos/x',
  'https://monero/x',
  'https://zcash/x',
  'https://dogecoin/x',
  'https://name.ethereum./x',
];

const _publicHosts = [
  'https://ethereum.com/x',
  'https://binance.com/x',
  'https://tether.com/x',
  'https://chainlink.com/x',
  'https://tezos.com/x',
  'https://monero.com/x',
  'https://zcash.com/x',
  'https://dogecoin.com/x',
  'https://foo.ethereum.example.com/x',
  'https://foo.binance.example.com/x',
  'https://foo.tether.example.com/x',
  'https://foo.chainlink.example.com/x',
  'https://foo.tezos.example.com/x',
  'https://foo.monero.example.com/x',
  'https://foo.zcash.example.com/x',
  'https://foo.dogecoin.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin301 android ethereum/binance/tether/chainlink/tezos/monero/zcash/dogecoin privat refuse publik deliver', () {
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

  test('pin301 ios ethereum/binance/tether/chainlink/tezos/monero/zcash/dogecoin privat refuse publik deliver', () {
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
