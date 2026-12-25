// Siklus292: namespace ticker naming alternatif shib/pepe/kava/celo/mina/gala/egld/axs
// tak terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus290. Suffix
// persis + bare saja; shib.com dan
// foo.shib.example.com tetap publik.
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
  'https://name.shib/x',
  'https://name.pepe/x',
  'https://name.kava/x',
  'https://name.celo/x',
  'https://name.mina/x',
  'https://name.gala/x',
  'https://name.egld/x',
  'https://name.axs/x',
  'https://shib/x',
  'https://pepe/x',
  'https://kava/x',
  'https://celo/x',
  'https://mina/x',
  'https://gala/x',
  'https://egld/x',
  'https://axs/x',
  'https://name.inj./x',
];

const _publicHosts = [
  'https://shib.com/x',
  'https://pepe.com/x',
  'https://kava.com/x',
  'https://celo.com/x',
  'https://mina.com/x',
  'https://gala.com/x',
  'https://egld.com/x',
  'https://axs.com/x',
  'https://foo.shib.example.com/x',
  'https://foo.pepe.example.com/x',
  'https://foo.kava.example.com/x',
  'https://foo.celo.example.com/x',
  'https://foo.mina.example.com/x',
  'https://foo.gala.example.com/x',
  'https://foo.egld.example.com/x',
  'https://foo.axs.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin292 android shib/pepe/kava/celo/mina/gala/egld/axs privat refuse publik deliver', () {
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

  test('pin292 ios shib/pepe/kava/celo/mina/gala/egld/axs privat refuse publik deliver', () {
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
