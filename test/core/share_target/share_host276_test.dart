// Siklus276: namespace alternatif bazar/coin/
// emc/lib/nxt/p2p tak terdelegasi (Emercoin/
// alt-DNS) dulu deliverUrl dua policy, sama
// non-globalnya dengan bit/eth/gnu/zkey.
// Suffix persis + bare saja; x.com dan
// foo.x.example.com tetap publik.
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
  'https://name.bazar/x',
  'https://name.coin/x',
  'https://name.emc/x',
  'https://name.lib/x',
  'https://name.nxt/x',
  'https://name.p2p/x',
  'https://bazar/x',
  'https://coin/x',
  'https://emc/x',
  'https://lib/x',
  'https://nxt/x',
  'https://p2p/x',
  'https://name.bazar./x',
];

const _publicHosts = [
  'https://bazar.com/x',
  'https://coin.com/x',
  'https://emc.com/x',
  'https://lib.com/x',
  'https://nxt.com/x',
  'https://p2p.com/x',
  'https://foo.bazar.example.com/x',
  'https://foo.coin.example.com/x',
  'https://foo.emc.example.com/x',
  'https://foo.lib.example.com/x',
  'https://foo.nxt.example.com/x',
  'https://foo.p2p.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin276 android bazar/coin/emc/lib/nxt/p2p privat refuse publik deliver', () {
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

  test('pin276 ios bazar/coin/emc/lib/nxt/p2p privat refuse publik deliver', () {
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
