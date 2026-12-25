// Siklus266: 64:ff9b:1::/48 local-use NAT64
// (RFC 8215, IANA special-purpose globally-reachable
// False) embedded publik + bentuk /48 non-embedded
// dulu deliverUrl dua policy karena _embeddedV4
// hanya menilai alamat tertanam; refuse persis /48,
// batas 64:ff9b::8.8.8.8 well-known NAT64 global +
// 64:ff9b:2::808:808 + example.com tetap deliver.
// ORCHID lama/DET/dummy pin lama tidak diambil.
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
  'https://[64:ff9b:1::8.8.8.8]/x',
  'https://[64:ff9b:1:ffff::1]/x',
  'https://[64:ff9b:1::10.0.0.1]/x',
];

const _publicHosts = [
  'https://[64:ff9b::8.8.8.8]/x',
  'https://[64:ff9b:2::808:808]/x',
  'https://example.com/x',
];

void main() {
  test('pin266 android local-use NAT64 refuse publik deliver', () {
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

  test('pin266 ios local-use NAT64 refuse publik deliver', () {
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
