// Siklus278: namespace alternatif Unstoppable/
// SNS crypto/nft/x/wallet/bitcoin/888/dao/
// blockchain/zil/sol tak terdelegasi ICANN dulu
// deliverUrl dua policy, sama non-globalnya
// dengan OpenNIC siklus277. Suffix persis +
// bare saja; x.com dan foo.x.example.com tetap
// publik.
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
  'https://name.crypto/x',
  'https://name.nft/x',
  'https://name.x/x',
  'https://name.wallet/x',
  'https://name.bitcoin/x',
  'https://name.888/x',
  'https://name.dao/x',
  'https://name.blockchain/x',
  'https://name.zil/x',
  'https://name.sol/x',
  'https://crypto/x',
  'https://nft/x',
  'https://x/x',
  'https://wallet/x',
  'https://bitcoin/x',
  'https://888/x',
  'https://dao/x',
  'https://blockchain/x',
  'https://zil/x',
  'https://sol/x',
  'https://name.crypto./x',
];

const _publicHosts = [
  'https://crypto.com/x',
  'https://nft.com/x',
  'https://x.com/x',
  'https://wallet.com/x',
  'https://bitcoin.com/x',
  'https://888.com/x',
  'https://dao.com/x',
  'https://blockchain.com/x',
  'https://zil.com/x',
  'https://sol.com/x',
  'https://foo.crypto.example.com/x',
  'https://foo.nft.example.com/x',
  'https://foo.x.example.com/x',
  'https://foo.wallet.example.com/x',
  'https://foo.bitcoin.example.com/x',
  'https://foo.888.example.com/x',
  'https://foo.dao.example.com/x',
  'https://foo.blockchain.example.com/x',
  'https://foo.zil.example.com/x',
  'https://foo.sol.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin278 android crypto/nft/x/wallet/bitcoin/888/dao/blockchain/zil/sol privat refuse publik deliver', () {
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

  test('pin278 ios crypto/nft/x/wallet/bitcoin/888/dao/blockchain/zil/sol privat refuse publik deliver', () {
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
