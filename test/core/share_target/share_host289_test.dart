// Siklus289: namespace ticker naming alternatif xrp/ada/ltc/trx/xlm/icp/fil/hbar/eos
// tak terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus288. Suffix
// persis + bare saja; xrp.com dan
// foo.xrp.example.com tetap publik.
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
  'https://name.xrp/x',
  'https://name.ada/x',
  'https://name.ltc/x',
  'https://name.trx/x',
  'https://name.xlm/x',
  'https://name.icp/x',
  'https://name.fil/x',
  'https://name.hbar/x',
  'https://name.eos/x',
  'https://xrp/x',
  'https://ada/x',
  'https://ltc/x',
  'https://trx/x',
  'https://xlm/x',
  'https://icp/x',
  'https://fil/x',
  'https://hbar/x',
  'https://eos/x',
  'https://name.xrp./x',
];

const _publicHosts = [
  'https://xrp.com/x',
  'https://ada.com/x',
  'https://ltc.com/x',
  'https://trx.com/x',
  'https://xlm.com/x',
  'https://icp.com/x',
  'https://fil.com/x',
  'https://hbar.com/x',
  'https://eos.com/x',
  'https://foo.xrp.example.com/x',
  'https://foo.ada.example.com/x',
  'https://foo.ltc.example.com/x',
  'https://foo.trx.example.com/x',
  'https://foo.xlm.example.com/x',
  'https://foo.icp.example.com/x',
  'https://foo.fil.example.com/x',
  'https://foo.hbar.example.com/x',
  'https://foo.eos.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin289 android xrp/ada/ltc/trx/xlm/icp/fil/hbar/eos privat refuse publik deliver', () {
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

  test('pin289 ios xrp/ada/ltc/trx/xlm/icp/fil/hbar/eos privat refuse publik deliver', () {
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
