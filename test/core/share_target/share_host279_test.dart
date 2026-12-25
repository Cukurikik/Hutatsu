// Siklus279: namespace alternatif tez/hns/fio/
// near/bnb/arb/lens/polygon/unstoppable tak
// terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan Unstoppable siklus278.
// Suffix persis + bare saja; tez.com dan
// foo.tez.example.com tetap publik.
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
  'https://name.tez/x',
  'https://name.hns/x',
  'https://name.fio/x',
  'https://name.near/x',
  'https://name.bnb/x',
  'https://name.arb/x',
  'https://name.lens/x',
  'https://name.polygon/x',
  'https://name.unstoppable/x',
  'https://tez/x',
  'https://hns/x',
  'https://fio/x',
  'https://near/x',
  'https://bnb/x',
  'https://arb/x',
  'https://lens/x',
  'https://polygon/x',
  'https://unstoppable/x',
  'https://name.tez./x',
];

const _publicHosts = [
  'https://tez.com/x',
  'https://hns.com/x',
  'https://fio.com/x',
  'https://near.com/x',
  'https://bnb.com/x',
  'https://arb.com/x',
  'https://lens.com/x',
  'https://polygon.com/x',
  'https://unstoppable.com/x',
  'https://foo.tez.example.com/x',
  'https://foo.hns.example.com/x',
  'https://foo.fio.example.com/x',
  'https://foo.near.example.com/x',
  'https://foo.bnb.example.com/x',
  'https://foo.arb.example.com/x',
  'https://foo.lens.example.com/x',
  'https://foo.polygon.example.com/x',
  'https://foo.unstoppable.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin279 android tez/hns/fio/near/bnb/arb/lens/polygon/unstoppable privat refuse publik deliver', () {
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

  test('pin279 ios tez/hns/fio/near/bnb/arb/lens/polygon/unstoppable privat refuse publik deliver', () {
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
