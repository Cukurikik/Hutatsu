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

const _exoticPrivate = [
  'http://0177.0.0.1/x',
  'http://2130706433/x',
  'http://127.1/x',
  'http://0x7f000001/x',
  'http://0x7f.0.0.1/x',
  'http://3232235521/x',
  'http://192.168.1/x',
  'http://10.1/x',
  'http://0177.1/x',
  'http://127.0.0.1./x',
  'http://[::ffff:127.0.0.1]/x',
  'http://[0:0:0:0:0:ffff:7f00:1]/x',
];

void main() {
  test('siklus243 android host privat eksotik inet_aton refuse', () {
    for (final url in _exoticPrivate) {
      final d = _android(url);
      expect(d.action, AndroidShareTargetAction.refuse, reason: url);
      expect(d.refusal, AndroidShareTargetRefusal.privateHostUrl, reason: url);
    }
  });

  test('siklus243 ios host privat eksotik inet_aton refuse', () {
    for (final url in _exoticPrivate) {
      final d = _ios(url);
      expect(d.action, IosShareTargetAction.refuse, reason: url);
      expect(d.refusal, IosShareTargetRefusal.privateHostUrl, reason: url);
    }
  });

  test('siklus243 host publik sah tetap deliver dua policy', () {
    for (final url in [
      'https://example.com/x',
      'http://8.8.8.8/x',
      'http://134744072/x',
      'http://172.32.0.1/x',
      'http://192.169.1.1/x',
    ]) {
      expect(_android(url).action, AndroidShareTargetAction.deliverUrl, reason: url);
      expect(_ios(url).action, IosShareTargetAction.deliverUrl, reason: url);
    }
  });
}
