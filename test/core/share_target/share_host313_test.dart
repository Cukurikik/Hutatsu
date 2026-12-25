// Siklus313: namespace xem/nem/hot/iotx/ckb/dgb/zen/ankr/lrc tak terdelegasi ICANN dulu deliverUrl dua policy,
// sama non-globalnya siklus311. Suffix persis + bare saja;
// xem.com dan foo.xem.example.com tetap publik.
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

const _names = [
  'xem', 'nem', 'hot', 'iotx', 'ckb', 'dgb', 'zen', 'ankr', 'lrc',
];

void main() {
  test('pin313 android xem/nem/hot/iotx/ckb/dgb/zen/ankr/lrc privat refuse publik deliver', () {
    for (final n in _names) {
      for (final url in ['https://name.$n/x', 'https://$n/x']) {
        expect(_android(url).action, AndroidShareTargetAction.refuse,
            reason: url);
        expect(_android(url).refusal,
            AndroidShareTargetRefusal.privateHostUrl,
            reason: url);
      }
      for (final url in ['https://$n.com/x', 'https://foo.$n.example.com/x']) {
        expect(_android(url).action, AndroidShareTargetAction.deliverUrl,
            reason: url);
      }
    }
    expect(_android('https://example.com/x').action,
        AndroidShareTargetAction.deliverUrl);
  });

  test('pin313 ios xem/nem/hot/iotx/ckb/dgb/zen/ankr/lrc privat refuse publik deliver', () {
    for (final n in _names) {
      for (final url in ['https://name.$n/x', 'https://$n/x']) {
        expect(_ios(url).action, IosShareTargetAction.refuse, reason: url);
        expect(_ios(url).refusal, IosShareTargetRefusal.privateHostUrl,
            reason: url);
      }
      for (final url in ['https://$n.com/x', 'https://foo.$n.example.com/x']) {
        expect(_ios(url).action, IosShareTargetAction.deliverUrl, reason: url);
      }
    }
    expect(_ios('https://example.com/x').action,
        IosShareTargetAction.deliverUrl);
  });
}
