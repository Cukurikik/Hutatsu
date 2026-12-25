// Siklus291: namespace ticker naming alternatif inj/sei/tia/kas/rune/ftm/vet/theta/xtz
// tak terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus290. Suffix
// persis + bare saja; inj.com dan
// foo.inj.example.com tetap publik.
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
  'https://name.inj/x',
  'https://name.sei/x',
  'https://name.tia/x',
  'https://name.kas/x',
  'https://name.rune/x',
  'https://name.ftm/x',
  'https://name.vet/x',
  'https://name.theta/x',
  'https://name.xtz/x',
  'https://inj/x',
  'https://sei/x',
  'https://tia/x',
  'https://kas/x',
  'https://rune/x',
  'https://ftm/x',
  'https://vet/x',
  'https://theta/x',
  'https://xtz/x',
  'https://name.inj./x',
];

const _publicHosts = [
  'https://inj.com/x',
  'https://sei.com/x',
  'https://tia.com/x',
  'https://kas.com/x',
  'https://rune.com/x',
  'https://ftm.com/x',
  'https://vet.com/x',
  'https://theta.com/x',
  'https://xtz.com/x',
  'https://foo.inj.example.com/x',
  'https://foo.sei.example.com/x',
  'https://foo.tia.example.com/x',
  'https://foo.kas.example.com/x',
  'https://foo.rune.example.com/x',
  'https://foo.ftm.example.com/x',
  'https://foo.vet.example.com/x',
  'https://foo.theta.example.com/x',
  'https://foo.xtz.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin291 android inj/sei/tia/kas/rune/ftm/vet/theta/xtz privat refuse publik deliver', () {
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

  test('pin291 ios inj/sei/tia/kas/rune/ftm/vet/theta/xtz privat refuse publik deliver', () {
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
