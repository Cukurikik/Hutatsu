// Siklus281: namespace alternatif gopher/libre/pirate/ku/ti/uu/dn42/mesh/uucp/bitnet
// tak terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus280. Suffix
// persis + bare saja; gopher.com dan
// foo.gopher.example.com tetap publik.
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
  'https://name.gopher/x',
  'https://name.libre/x',
  'https://name.pirate/x',
  'https://name.ku/x',
  'https://name.ti/x',
  'https://name.uu/x',
  'https://name.dn42/x',
  'https://name.mesh/x',
  'https://name.uucp/x',
  'https://name.bitnet/x',
  'https://gopher/x',
  'https://libre/x',
  'https://pirate/x',
  'https://ku/x',
  'https://ti/x',
  'https://uu/x',
  'https://dn42/x',
  'https://mesh/x',
  'https://uucp/x',
  'https://bitnet/x',
  'https://name.gopher./x',
];

const _publicHosts = [
  'https://gopher.com/x',
  'https://libre.com/x',
  'https://pirate.com/x',
  'https://ku.com/x',
  'https://ti.com/x',
  'https://uu.com/x',
  'https://dn42.com/x',
  'https://mesh.com/x',
  'https://uucp.com/x',
  'https://bitnet.com/x',
  'https://foo.gopher.example.com/x',
  'https://foo.libre.example.com/x',
  'https://foo.pirate.example.com/x',
  'https://foo.ku.example.com/x',
  'https://foo.ti.example.com/x',
  'https://foo.uu.example.com/x',
  'https://foo.dn42.example.com/x',
  'https://foo.mesh.example.com/x',
  'https://foo.uucp.example.com/x',
  'https://foo.bitnet.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin281 android gopher/libre/pirate/ku/ti/uu/dn42/mesh/uucp/bitnet privat refuse publik deliver', () {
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

  test('pin281 ios gopher/libre/pirate/ku/ti/uu/dn42/mesh/uucp/bitnet privat refuse publik deliver', () {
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
