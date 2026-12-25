// Siklus280: namespace alternatif ton/sats/kred/bch/doge/dot/atom/chan/bbs/fur
// tak terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus279. Suffix
// persis + bare saja; ton.com dan
// foo.ton.example.com tetap publik.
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
  'https://name.ton/x',
  'https://name.sats/x',
  'https://name.kred/x',
  'https://name.bch/x',
  'https://name.doge/x',
  'https://name.dot/x',
  'https://name.atom/x',
  'https://name.chan/x',
  'https://name.bbs/x',
  'https://name.fur/x',
  'https://ton/x',
  'https://sats/x',
  'https://kred/x',
  'https://bch/x',
  'https://doge/x',
  'https://dot/x',
  'https://atom/x',
  'https://chan/x',
  'https://bbs/x',
  'https://fur/x',
  'https://name.ton./x',
];

const _publicHosts = [
  'https://ton.com/x',
  'https://sats.com/x',
  'https://kred.com/x',
  'https://bch.com/x',
  'https://doge.com/x',
  'https://dot.com/x',
  'https://atom.com/x',
  'https://chan.com/x',
  'https://bbs.com/x',
  'https://fur.com/x',
  'https://foo.ton.example.com/x',
  'https://foo.sats.example.com/x',
  'https://foo.kred.example.com/x',
  'https://foo.bch.example.com/x',
  'https://foo.doge.example.com/x',
  'https://foo.dot.example.com/x',
  'https://foo.atom.example.com/x',
  'https://foo.chan.example.com/x',
  'https://foo.bbs.example.com/x',
  'https://foo.fur.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin280 android ton/sats/kred/bch/doge/dot/atom/chan/bbs/fur privat refuse publik deliver', () {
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

  test('pin280 ios ton/sats/kred/bch/doge/dot/atom/chan/bbs/fur privat refuse publik deliver', () {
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
