// Siklus277: namespace alternatif OpenNIC
// geek/indy/micro/null/oss/parody/free/dyn/o
// tak terdelegasi ICANN dulu deliverUrl dua
// policy, sama non-globalnya dengan bazar/
// coin/emc/lib/nxt/p2p siklus276. Suffix
// persis + bare saja; x.com dan
// foo.x.example.com tetap publik.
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
  'https://name.geek/x',
  'https://name.indy/x',
  'https://name.micro/x',
  'https://name.null/x',
  'https://name.oss/x',
  'https://name.parody/x',
  'https://name.free/x',
  'https://name.dyn/x',
  'https://name.o/x',
  'https://geek/x',
  'https://indy/x',
  'https://micro/x',
  'https://null/x',
  'https://oss/x',
  'https://parody/x',
  'https://free/x',
  'https://dyn/x',
  'https://o/x',
  'https://name.geek./x',
];

const _publicHosts = [
  'https://geek.com/x',
  'https://indy.com/x',
  'https://micro.com/x',
  'https://null.com/x',
  'https://oss.com/x',
  'https://parody.com/x',
  'https://free.com/x',
  'https://dyn.com/x',
  'https://o.com/x',
  'https://foo.geek.example.com/x',
  'https://foo.indy.example.com/x',
  'https://foo.micro.example.com/x',
  'https://foo.null.example.com/x',
  'https://foo.oss.example.com/x',
  'https://foo.parody.example.com/x',
  'https://foo.free.example.com/x',
  'https://foo.dyn.example.com/x',
  'https://foo.o.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin277 android geek/indy/micro/null/oss/parody/free/dyn/o privat refuse publik deliver', () {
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

  test('pin277 ios geek/indy/micro/null/oss/parody/free/dyn/o privat refuse publik deliver', () {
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
