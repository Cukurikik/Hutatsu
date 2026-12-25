// Siklus285: namespace alternatif cjdns/yggdrasil/tox/briar/retroshare/bitmessage/veilid/libp2p/bittorrent/magnet
// tak terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus282. Suffix
// persis + bare saja; cjdns.com dan
// foo.cjdns.example.com tetap publik.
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
  'https://name.cjdns/x',
  'https://name.yggdrasil/x',
  'https://name.tox/x',
  'https://name.briar/x',
  'https://name.retroshare/x',
  'https://name.bitmessage/x',
  'https://name.veilid/x',
  'https://name.libp2p/x',
  'https://name.bittorrent/x',
  'https://name.magnet/x',
  'https://cjdns/x',
  'https://yggdrasil/x',
  'https://tox/x',
  'https://briar/x',
  'https://retroshare/x',
  'https://bitmessage/x',
  'https://veilid/x',
  'https://libp2p/x',
  'https://bittorrent/x',
  'https://magnet/x',
  'https://name.cjdns./x',
];

const _publicHosts = [
  'https://cjdns.com/x',
  'https://yggdrasil.com/x',
  'https://tox.com/x',
  'https://briar.com/x',
  'https://retroshare.com/x',
  'https://bitmessage.com/x',
  'https://veilid.com/x',
  'https://libp2p.com/x',
  'https://bittorrent.com/x',
  'https://magnet.com/x',
  'https://foo.cjdns.example.com/x',
  'https://foo.yggdrasil.example.com/x',
  'https://foo.tox.example.com/x',
  'https://foo.briar.example.com/x',
  'https://foo.retroshare.example.com/x',
  'https://foo.bitmessage.example.com/x',
  'https://foo.veilid.example.com/x',
  'https://foo.libp2p.example.com/x',
  'https://foo.bittorrent.example.com/x',
  'https://foo.magnet.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin285 android cjdns/yggdrasil/tox/briar/retroshare/bitmessage/veilid/libp2p/bittorrent/magnet privat refuse publik deliver', () {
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

  test('pin285 ios cjdns/yggdrasil/tox/briar/retroshare/bitmessage/veilid/libp2p/bittorrent/magnet privat refuse publik deliver', () {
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
