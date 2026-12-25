// Siklus282: namespace alternatif btc/stx/algo/apt/sui/dnsroot/opennic/handshake/root/cyber
// tak terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya dengan siklus281. Suffix
// persis + bare saja; btc.com dan
// foo.btc.example.com tetap publik.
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
  'https://name.btc/x',
  'https://name.stx/x',
  'https://name.algo/x',
  'https://name.apt/x',
  'https://name.sui/x',
  'https://name.dnsroot/x',
  'https://name.opennic/x',
  'https://name.handshake/x',
  'https://name.root/x',
  'https://name.cyber/x',
  'https://btc/x',
  'https://stx/x',
  'https://algo/x',
  'https://apt/x',
  'https://sui/x',
  'https://dnsroot/x',
  'https://opennic/x',
  'https://handshake/x',
  'https://root/x',
  'https://cyber/x',
  'https://name.btc./x',
];

const _publicHosts = [
  'https://btc.com/x',
  'https://stx.com/x',
  'https://algo.com/x',
  'https://apt.com/x',
  'https://sui.com/x',
  'https://dnsroot.com/x',
  'https://opennic.com/x',
  'https://handshake.com/x',
  'https://root.com/x',
  'https://cyber.com/x',
  'https://foo.btc.example.com/x',
  'https://foo.stx.example.com/x',
  'https://foo.algo.example.com/x',
  'https://foo.apt.example.com/x',
  'https://foo.sui.example.com/x',
  'https://foo.dnsroot.example.com/x',
  'https://foo.opennic.example.com/x',
  'https://foo.handshake.example.com/x',
  'https://foo.root.example.com/x',
  'https://foo.cyber.example.com/x',
  'https://example.com/x',
];

void main() {
  test('pin282 android btc/stx/algo/apt/sui/dnsroot/opennic/handshake/root/cyber privat refuse publik deliver', () {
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

  test('pin282 ios btc/stx/algo/apt/sui/dnsroot/opennic/handshake/root/cyber privat refuse publik deliver', () {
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
