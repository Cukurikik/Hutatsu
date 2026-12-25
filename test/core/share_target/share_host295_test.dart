// Siklus295: namespace ticker naming alternatif ena/ondo/wif/bonk/floki/btt/pendle/eigen
// tak terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus294. Suffix
// persis + bare saja; ena.com dan
// foo.ena.example.com tetap publik.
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
  'https://name.ena/x',
  'https://name.ondo/x',
  'https://name.wif/x',
  'https://name.bonk/x',
  'https://name.floki/x',
  'https://name.btt/x',
  'https://name.pendle/x',
  'https://name.eigen/x',
  'https://ena/x',
  'https://ondo/x',
  'https://wif/x',
  'https://bonk/x',
  'https://floki/x',
  'https://btt/x',
  'https://pendle/x',
  'https://eigen/x',
  'https://name.op./x',
];

const _publicHosts = [
  'https://ena.com/x',
  'https://ondo.com/x',
  'https://wif.com/x',
  'https://bonk.com/x',
  'https://floki.com/x',
  'https://btt.com/x',
  'https://pendle.com/x',
  'https://eigen.com/x',
  'https://foo.ena.example.com/x',
  'https://foo.ondo.example.com/x',
  'https://foo.wif.example.com/x',
  'https://foo.bonk.example.com/x',
  'https://foo.floki.example.com/x',
  'https://foo.btt.example.com/x',
  'https://foo.pendle.example.com/x',
  'https://foo.eigen.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin295 android ena/ondo/wif/bonk/floki/btt/pendle/eigen privat refuse publik deliver', () {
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

  test('pin295 ios ena/ondo/wif/bonk/floki/btt/pendle/eigen privat refuse publik deliver', () {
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
