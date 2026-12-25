// Siklus300: namespace ticker aptos/tron/polkadot/cosmos/algorand/stellar/hedera/filecoin tak
// terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus299. Suffix
// persis + bare saja; aptos.com dan
// foo.aptos.example.com tetap publik.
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
  'https://name.aptos/x',
  'https://name.tron/x',
  'https://name.polkadot/x',
  'https://name.cosmos/x',
  'https://name.algorand/x',
  'https://name.stellar/x',
  'https://name.hedera/x',
  'https://name.filecoin/x',
  'https://aptos/x',
  'https://tron/x',
  'https://polkadot/x',
  'https://cosmos/x',
  'https://algorand/x',
  'https://stellar/x',
  'https://hedera/x',
  'https://filecoin/x',
  'https://name.aptos./x',
];

const _publicHosts = [
  'https://aptos.com/x',
  'https://tron.com/x',
  'https://polkadot.com/x',
  'https://cosmos.com/x',
  'https://algorand.com/x',
  'https://stellar.com/x',
  'https://hedera.com/x',
  'https://filecoin.com/x',
  'https://foo.aptos.example.com/x',
  'https://foo.tron.example.com/x',
  'https://foo.polkadot.example.com/x',
  'https://foo.cosmos.example.com/x',
  'https://foo.algorand.example.com/x',
  'https://foo.stellar.example.com/x',
  'https://foo.hedera.example.com/x',
  'https://foo.filecoin.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin300 android aptos/tron/polkadot/cosmos/algorand/stellar/hedera/filecoin privat refuse publik deliver', () {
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

  test('pin300 ios aptos/tron/polkadot/cosmos/algorand/stellar/hedera/filecoin privat refuse publik deliver', () {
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
