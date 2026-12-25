// Siklus286: namespace alternatif kad/ed2k/gnutella/lokinet/oxen/tor/i2pd/web3/dapp/ord
// tak terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus285. Suffix
// persis + bare saja; kad.com dan
// foo.kad.example.com tetap publik.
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
  'https://name.kad/x',
  'https://name.ed2k/x',
  'https://name.gnutella/x',
  'https://name.lokinet/x',
  'https://name.oxen/x',
  'https://name.tor/x',
  'https://name.i2pd/x',
  'https://name.web3/x',
  'https://name.dapp/x',
  'https://name.ord/x',
  'https://kad/x',
  'https://ed2k/x',
  'https://gnutella/x',
  'https://lokinet/x',
  'https://oxen/x',
  'https://tor/x',
  'https://i2pd/x',
  'https://web3/x',
  'https://dapp/x',
  'https://ord/x',
  'https://name.kad./x',
];

const _publicHosts = [
  'https://kad.com/x',
  'https://ed2k.com/x',
  'https://gnutella.com/x',
  'https://lokinet.com/x',
  'https://oxen.com/x',
  'https://tor.com/x',
  'https://i2pd.com/x',
  'https://web3.com/x',
  'https://dapp.com/x',
  'https://ord.com/x',
  'https://foo.kad.example.com/x',
  'https://foo.ed2k.example.com/x',
  'https://foo.gnutella.example.com/x',
  'https://foo.lokinet.example.com/x',
  'https://foo.oxen.example.com/x',
  'https://foo.tor.example.com/x',
  'https://foo.i2pd.example.com/x',
  'https://foo.web3.example.com/x',
  'https://foo.dapp.example.com/x',
  'https://foo.ord.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin286 android kad/ed2k/gnutella/lokinet/oxen/tor/i2pd/web3/dapp/ord privat refuse publik deliver', () {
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

  test('pin286 ios kad/ed2k/gnutella/lokinet/oxen/tor/i2pd/web3/dapp/ord privat refuse publik deliver', () {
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
