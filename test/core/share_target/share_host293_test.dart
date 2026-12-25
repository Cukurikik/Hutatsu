// Siklus293: namespace ticker naming alternatif strk/link/mkr/snx/comp/yfi/sushi/bal
// tak terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus292. Suffix
// persis + bare saja; strk.com dan
// foo.strk.example.com tetap publik.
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
  'https://name.strk/x',
  'https://name.link/x',
  'https://name.mkr/x',
  'https://name.snx/x',
  'https://name.comp/x',
  'https://name.yfi/x',
  'https://name.sushi/x',
  'https://name.bal/x',
  'https://strk/x',
  'https://link/x',
  'https://mkr/x',
  'https://snx/x',
  'https://comp/x',
  'https://yfi/x',
  'https://sushi/x',
  'https://bal/x',
  'https://name.shib./x',
];

const _publicHosts = [
  'https://strk.com/x',
  'https://link.com/x',
  'https://mkr.com/x',
  'https://snx.com/x',
  'https://comp.com/x',
  'https://yfi.com/x',
  'https://sushi.com/x',
  'https://bal.com/x',
  'https://foo.strk.example.com/x',
  'https://foo.link.example.com/x',
  'https://foo.mkr.example.com/x',
  'https://foo.snx.example.com/x',
  'https://foo.comp.example.com/x',
  'https://foo.yfi.example.com/x',
  'https://foo.sushi.example.com/x',
  'https://foo.bal.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin293 android strk/link/mkr/snx/comp/yfi/sushi/bal privat refuse publik deliver', () {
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

  test('pin293 ios strk/link/mkr/snx/comp/yfi/sushi/bal privat refuse publik deliver', () {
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
