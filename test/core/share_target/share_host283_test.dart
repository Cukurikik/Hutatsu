// Siklus283: namespace alternatif ipfs/ipns/dweb/hyper/dat/ssb/iroh/pkarr/arweave/ens
// tak terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus282. Suffix
// persis + bare saja; ipfs.com dan
// foo.ipfs.example.com tetap publik.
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
  'https://name.ipfs/x',
  'https://name.ipns/x',
  'https://name.dweb/x',
  'https://name.hyper/x',
  'https://name.dat/x',
  'https://name.ssb/x',
  'https://name.iroh/x',
  'https://name.pkarr/x',
  'https://name.arweave/x',
  'https://name.ens/x',
  'https://ipfs/x',
  'https://ipns/x',
  'https://dweb/x',
  'https://hyper/x',
  'https://dat/x',
  'https://ssb/x',
  'https://iroh/x',
  'https://pkarr/x',
  'https://arweave/x',
  'https://ens/x',
  'https://name.ipfs./x',
];

const _publicHosts = [
  'https://ipfs.com/x',
  'https://ipns.com/x',
  'https://dweb.com/x',
  'https://hyper.com/x',
  'https://dat.com/x',
  'https://ssb.com/x',
  'https://iroh.com/x',
  'https://pkarr.com/x',
  'https://arweave.com/x',
  'https://ens.com/x',
  'https://foo.ipfs.example.com/x',
  'https://foo.ipns.example.com/x',
  'https://foo.dweb.example.com/x',
  'https://foo.hyper.example.com/x',
  'https://foo.dat.example.com/x',
  'https://foo.ssb.example.com/x',
  'https://foo.iroh.example.com/x',
  'https://foo.pkarr.example.com/x',
  'https://foo.arweave.example.com/x',
  'https://foo.ens.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin283 android ipfs/ipns/dweb/hyper/dat/ssb/iroh/pkarr/arweave/ens privat refuse publik deliver', () {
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

  test('pin283 ios ipfs/ipns/dweb/hyper/dat/ssb/iroh/pkarr/arweave/ens privat refuse publik deliver', () {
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
