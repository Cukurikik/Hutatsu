// Siklus287: namespace alternatif cabal/rad/pear/keet/nostr/scuttlebutt/willow/earthstar/manyverse/patchwork
// tak terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus286. Suffix
// persis + bare saja; cabal.com dan
// foo.cabal.example.com tetap publik.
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
  'https://name.cabal/x',
  'https://name.rad/x',
  'https://name.pear/x',
  'https://name.keet/x',
  'https://name.nostr/x',
  'https://name.scuttlebutt/x',
  'https://name.willow/x',
  'https://name.earthstar/x',
  'https://name.manyverse/x',
  'https://name.patchwork/x',
  'https://cabal/x',
  'https://rad/x',
  'https://pear/x',
  'https://keet/x',
  'https://nostr/x',
  'https://scuttlebutt/x',
  'https://willow/x',
  'https://earthstar/x',
  'https://manyverse/x',
  'https://patchwork/x',
  'https://name.cabal./x',
];

const _publicHosts = [
  'https://cabal.com/x',
  'https://rad.com/x',
  'https://pear.com/x',
  'https://keet.com/x',
  'https://nostr.com/x',
  'https://scuttlebutt.com/x',
  'https://willow.com/x',
  'https://earthstar.com/x',
  'https://manyverse.com/x',
  'https://patchwork.com/x',
  'https://foo.cabal.example.com/x',
  'https://foo.rad.example.com/x',
  'https://foo.pear.example.com/x',
  'https://foo.keet.example.com/x',
  'https://foo.nostr.example.com/x',
  'https://foo.scuttlebutt.example.com/x',
  'https://foo.willow.example.com/x',
  'https://foo.earthstar.example.com/x',
  'https://foo.manyverse.example.com/x',
  'https://foo.patchwork.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin287 android cabal/rad/pear/keet/nostr/scuttlebutt/willow/earthstar/manyverse/patchwork privat refuse publik deliver', () {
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

  test('pin287 ios cabal/rad/pear/keet/nostr/scuttlebutt/willow/earthstar/manyverse/patchwork privat refuse publik deliver', () {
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
