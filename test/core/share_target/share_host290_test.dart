// Siklus290: namespace ticker naming alternatif xmr/dash/zec/avax/matic/lido/crv/aave/uni
// tak terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus288. Suffix
// persis + bare saja; xmr.com dan
// foo.xmr.example.com tetap publik.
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
  'https://name.xmr/x',
  'https://name.dash/x',
  'https://name.zec/x',
  'https://name.avax/x',
  'https://name.matic/x',
  'https://name.lido/x',
  'https://name.crv/x',
  'https://name.aave/x',
  'https://name.uni/x',
  'https://xmr/x',
  'https://dash/x',
  'https://zec/x',
  'https://avax/x',
  'https://matic/x',
  'https://lido/x',
  'https://crv/x',
  'https://aave/x',
  'https://uni/x',
  'https://name.xmr./x',
];

const _publicHosts = [
  'https://xmr.com/x',
  'https://dash.com/x',
  'https://zec.com/x',
  'https://avax.com/x',
  'https://matic.com/x',
  'https://lido.com/x',
  'https://crv.com/x',
  'https://aave.com/x',
  'https://uni.com/x',
  'https://foo.xmr.example.com/x',
  'https://foo.dash.example.com/x',
  'https://foo.zec.example.com/x',
  'https://foo.avax.example.com/x',
  'https://foo.matic.example.com/x',
  'https://foo.lido.example.com/x',
  'https://foo.crv.example.com/x',
  'https://foo.aave.example.com/x',
  'https://foo.uni.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin290 android xmr/dash/zec/avax/matic/lido/crv/aave/uni privat refuse publik deliver', () {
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

  test('pin290 ios xmr/dash/zec/avax/matic/lido/crv/aave/uni privat refuse publik deliver', () {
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
