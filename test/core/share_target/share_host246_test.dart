// Siklus246: host privat eksotik fail-closed dua policy,
// host publik mirip tetap deliver, rentang v4 tidak diperluas.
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
  'http://home.arpa/x',
  'http://router.home.arpa/x',
  'http://a.b.home.arpa./x',
  'http://internal/x',
  'http://db.internal/x',
  'http://a.b.internal../x',
  'http://a.b.localhost/x',
  'http://localhost../x',
  'http://127.0.0.1../x',
  'http://foo.local../x',
  'http://[::127.0.0.1]/x',
  'http://[::7f00:1]/x',
  'http://[0:0:0:0:0:0:127.0.0.1]/x',
  'http://[0::ffff:7f00:1]/x',
  'http://[64:ff9b::127.0.0.1]/x',
  'http://[64:ff9b:1::10.0.0.1]/x',
];

const _publicHosts = [
  'https://home.arpa.example.com/x',
  'https://internal.example.com/x',
  'https://myinternal.com/x',
  'https://home-arpa.example.com/x',
  'https://localhost.example.com/x',
  'https://example.com/x',
  'http://[2606:4700:4700::1111]/x',
  'http://[64:ff9b::8.8.8.8]/x',
  'http://[::ffff:8.8.8.8]/x',
];

void main() {
  test('siklus246 android host eksotik refuse publik deliver', () {
    for (final url in _privateHosts) {
      expect(_android(url).action, AndroidShareTargetAction.refuse, reason: url);
      expect(_android(url).refusal, AndroidShareTargetRefusal.privateHostUrl, reason: url);
    }
    for (final url in _publicHosts) {
      expect(_android(url).action, AndroidShareTargetAction.deliverUrl, reason: url);
    }
  });

  test('siklus246 ios host eksotik refuse publik deliver', () {
    for (final url in _privateHosts) {
      expect(_ios(url).action, IosShareTargetAction.refuse, reason: url);
      expect(_ios(url).refusal, IosShareTargetRefusal.privateHostUrl, reason: url);
    }
    for (final url in _publicHosts) {
      expect(_ios(url).action, IosShareTargetAction.deliverUrl, reason: url);
    }
  });
}
