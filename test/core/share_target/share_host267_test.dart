// Siklus267: ISATAP RFC5214 IID 0000:5efe:<v4> /
// 0200:5efe:<v4> tertanam privat di bawah prefix
// global dulu deliverUrl dua policy karena
// _embeddedV4 hanya mapped/kompatibel/NAT64/6to4;
// nilai tertanamnya, privat refuse, tertanam
// publik 8.8.8.8 + example.com tetap deliver.
// ORCHID lama/DET/dummy pin lama tidak diambil.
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
  'https://[2606:4700:4700::5efe:10.0.0.1]/x',
  'https://[2606:4700:4700:0:200:5efe:c0a8:101]/x',
  'https://[2606:4700:4700::5efe:127.0.0.1]/x',
];

const _publicHosts = [
  'https://[2606:4700:4700::5efe:8.8.8.8]/x',
  'https://[2606:4700:4700:0:200:5efe:808:808]/x',
  'https://example.com/x',
];

void main() {
  test('pin267 android ISATAP tertanam privat refuse publik deliver', () {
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

  test('pin267 ios ISATAP tertanam privat refuse publik deliver', () {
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
