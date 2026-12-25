// Siklus244: IPv6 privat ULA/link-local/loopback fail-closed dua
// policy, hostname publik awalan fc/fd/fe tetap deliver.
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

const _privateV6 = [
  'http://[fc00::1]/x',
  'http://[fd00::1]/x',
  'http://[fd12:3456::1]/x',
  'http://[fe80::1]/x',
  'http://[fe90::1]/x',
  'http://[febf::1]/x',
  'http://[::1]/x',
  'http://[0:0:0:0:0:0:0:1]/x',
  'http://[::]/x',
];

const _publicHosts = [
  'https://fdroid.org/x',
  'https://fc.example.com/x',
  'https://fe80.example.com/x',
  'https://example.com/x',
  'http://[2606:4700:4700::1111]/x',
];

void main() {
  test('siklus244 android IPv6 privat refuse publik deliver', () {
    for (final url in _privateV6) {
      final d = _android(url);
      expect(d.action, AndroidShareTargetAction.refuse, reason: url);
      expect(d.refusal, AndroidShareTargetRefusal.privateHostUrl, reason: url);
    }
    for (final url in _publicHosts) {
      expect(_android(url).action, AndroidShareTargetAction.deliverUrl,
          reason: url);
    }
  });

  test('siklus244 ios IPv6 privat refuse publik deliver', () {
    for (final url in _privateV6) {
      final d = _ios(url);
      expect(d.action, IosShareTargetAction.refuse, reason: url);
      expect(d.refusal, IosShareTargetRefusal.privateHostUrl, reason: url);
    }
    for (final url in _publicHosts) {
      expect(_ios(url).action, IosShareTargetAction.deliverUrl, reason: url);
    }
  });
}
