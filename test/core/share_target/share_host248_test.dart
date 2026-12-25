// Siklus248: benchmarking/dokumentasi/reserved non-global
// fail-closed dua policy, batas publik tetap deliver.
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
  'http://198.18.0.1/x',
  'http://198.19.255.254/x',
  'http://192.0.2.1/x',
  'http://198.51.100.1/x',
  'http://203.0.113.1/x',
  'http://240.0.0.1/x',
  'http://255.255.255.255/x',
  'http://[::ffff:198.18.0.1]/x',
  'http://[64:ff9b::203.0.113.1]/x',
  'http://[2001:db8::1]/x',
  'http://[2001:0db8:0:0:0:0:0:1]/x',
];

const _publicHosts = [
  'https://198.17.255.254/x',
  'https://198.20.0.1/x',
  'https://192.0.1.1/x',
  'https://192.0.3.1/x',
  'https://223.255.255.254/x',
  'https://8.8.8.8/x',
  'http://[2001:db9::1]/x',
  'http://[2606:4700:4700::1111]/x',
];

void main() {
  test('pin248 android rentang non-global refuse publik deliver', () {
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

  test('pin248 ios rentang non-global refuse publik deliver', () {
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
