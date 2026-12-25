// Siklus284: namespace alternatif hype/loki/snode/ygg/gnunet/freenet/zeronet/meshname/alfis/nym
// tak terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus282. Suffix
// persis + bare saja; hype.com dan
// foo.hype.example.com tetap publik.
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
  'https://name.hype/x',
  'https://name.loki/x',
  'https://name.snode/x',
  'https://name.ygg/x',
  'https://name.gnunet/x',
  'https://name.freenet/x',
  'https://name.zeronet/x',
  'https://name.meshname/x',
  'https://name.alfis/x',
  'https://name.nym/x',
  'https://hype/x',
  'https://loki/x',
  'https://snode/x',
  'https://ygg/x',
  'https://gnunet/x',
  'https://freenet/x',
  'https://zeronet/x',
  'https://meshname/x',
  'https://alfis/x',
  'https://nym/x',
  'https://name.hype./x',
];

const _publicHosts = [
  'https://hype.com/x',
  'https://loki.com/x',
  'https://snode.com/x',
  'https://ygg.com/x',
  'https://gnunet.com/x',
  'https://freenet.com/x',
  'https://zeronet.com/x',
  'https://meshname.com/x',
  'https://alfis.com/x',
  'https://nym.com/x',
  'https://foo.hype.example.com/x',
  'https://foo.loki.example.com/x',
  'https://foo.snode.example.com/x',
  'https://foo.ygg.example.com/x',
  'https://foo.gnunet.example.com/x',
  'https://foo.freenet.example.com/x',
  'https://foo.zeronet.example.com/x',
  'https://foo.meshname.example.com/x',
  'https://foo.alfis.example.com/x',
  'https://foo.nym.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin284 android hype/loki/snode/ygg/gnunet/freenet/zeronet/meshname/alfis/nym privat refuse publik deliver', () {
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

  test('pin284 ios hype/loki/snode/ygg/gnunet/freenet/zeronet/meshname/alfis/nym privat refuse publik deliver', () {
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
