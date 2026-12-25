// Siklus288: namespace alternatif OpenNIC bbs/chan/cyb/fur/glue/gopher/libre/neo/pirate
// tak terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus286. Suffix
// persis + bare saja; bbs.com dan
// foo.bbs.example.com tetap publik.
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
  'https://name.bbs/x',
  'https://name.chan/x',
  'https://name.cyb/x',
  'https://name.fur/x',
  'https://name.glue/x',
  'https://name.gopher/x',
  'https://name.libre/x',
  'https://name.neo/x',
  'https://name.pirate/x',
  'https://bbs/x',
  'https://chan/x',
  'https://cyb/x',
  'https://fur/x',
  'https://glue/x',
  'https://gopher/x',
  'https://libre/x',
  'https://neo/x',
  'https://pirate/x',
  'https://name.bbs./x',
];

const _publicHosts = [
  'https://bbs.com/x',
  'https://chan.com/x',
  'https://cyb.com/x',
  'https://fur.com/x',
  'https://glue.com/x',
  'https://gopher.com/x',
  'https://libre.com/x',
  'https://neo.com/x',
  'https://pirate.com/x',
  'https://foo.bbs.example.com/x',
  'https://foo.chan.example.com/x',
  'https://foo.cyb.example.com/x',
  'https://foo.fur.example.com/x',
  'https://foo.glue.example.com/x',
  'https://foo.gopher.example.com/x',
  'https://foo.libre.example.com/x',
  'https://foo.neo.example.com/x',
  'https://foo.pirate.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin288 android bbs/chan/cyb/fur/glue/gopher/libre/neo/pirate privat refuse publik deliver', () {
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

  test('pin288 ios bbs/chan/cyb/fur/glue/gopher/libre/neo/pirate privat refuse publik deliver', () {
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
