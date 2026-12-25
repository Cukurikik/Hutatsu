// Siklus308: namespace secret/thorchain/maya/
// zetachain/dfinity/ontology/icon/qtum/manta
// tak terdelegasi ICANN dulu deliverUrl dua
// policy, sama non-globalnya siklus307.
// Suffix persis + bare saja; secret.com dan
// foo.secret.example.com tetap publik.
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
  'https://name.secret/x',
  'https://name.thorchain/x',
  'https://name.maya/x',
  'https://name.zetachain/x',
  'https://name.dfinity/x',
  'https://name.ontology/x',
  'https://name.icon/x',
  'https://name.qtum/x',
  'https://name.manta/x',
  'https://secret/x',
  'https://thorchain/x',
  'https://maya/x',
  'https://zetachain/x',
  'https://dfinity/x',
  'https://ontology/x',
  'https://icon/x',
  'https://qtum/x',
  'https://manta/x',
  'https://name.secret./x',
];

const _publicHosts = [
  'https://secret.com/x',
  'https://thorchain.com/x',
  'https://maya.com/x',
  'https://zetachain.com/x',
  'https://dfinity.com/x',
  'https://ontology.com/x',
  'https://icon.com/x',
  'https://qtum.com/x',
  'https://manta.com/x',
  'https://foo.secret.example.com/x',
  'https://foo.thorchain.example.com/x',
  'https://foo.maya.example.com/x',
  'https://foo.zetachain.example.com/x',
  'https://foo.dfinity.example.com/x',
  'https://foo.ontology.example.com/x',
  'https://foo.icon.example.com/x',
  'https://foo.qtum.example.com/x',
  'https://foo.manta.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin308 android secret/thorchain/maya/zetachain/dfinity/ontology/icon/qtum/manta privat refuse publik deliver', () {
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

  test('pin308 ios secret/thorchain/maya/zetachain/dfinity/ontology/icon/qtum/manta privat refuse publik deliver', () {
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
