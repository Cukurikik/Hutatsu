import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/share_target/android_share_target_policy.dart';

const proven = AndroidShareTargetAdoption(
  gateOpen: true,
  pin: '1.9.0',
  licenceVerified: true,
  resolveProvenOffline: true,
  valueOverNativeProven: true,
  deviceTestPassed: true,
  nativeHandlerDisabled: true,
);
const ready = AndroidShareContext(identityLoaded: true);
const textShare = AndroidSharePayload(
  mimeType: 'text/plain',
  text: 'judul bagus',
);

void main() {
  group('adoption gate', () {
    test('closed by default keeps native target', () {
      final d = decideAndroidShare(
        adoption: const AndroidShareTargetAdoption(),
        payload: textShare,
        context: ready,
      );
      expect(d.action, AndroidShareTargetAction.keepNativeTarget);
      expect(d.refusal, AndroidShareTargetRefusal.gateClosed);
    });

    test('each missing proof refuses with its own reason', () {
      final cases = <AndroidShareTargetAdoption, AndroidShareTargetRefusal>{
        const AndroidShareTargetAdoption(gateOpen: true):
            AndroidShareTargetRefusal.pinNotExact,
        const AndroidShareTargetAdoption(gateOpen: true, pin: '1.9.0'):
            AndroidShareTargetRefusal.licenceUnverified,
        const AndroidShareTargetAdoption(
          gateOpen: true,
          pin: '1.9.0',
          licenceVerified: true,
        ): AndroidShareTargetRefusal.resolveUnproven,
        const AndroidShareTargetAdoption(
          gateOpen: true,
          pin: '1.9.0',
          licenceVerified: true,
          resolveProvenOffline: true,
        ): AndroidShareTargetRefusal.valueUnproven,
        const AndroidShareTargetAdoption(
          gateOpen: true,
          pin: '1.9.0',
          licenceVerified: true,
          resolveProvenOffline: true,
          valueOverNativeProven: true,
        ): AndroidShareTargetRefusal.deviceTestMissing,
      };
      cases.forEach((adoption, refusal) {
        expect(adoption.adoptionRefusal, refusal);
        expect(adoption.adoptionAllowed, isFalse);
      });
    });

    test('dual handler is refused even when fully proven otherwise', () {
      const dual = AndroidShareTargetAdoption(
        gateOpen: true,
        pin: '1.9.0',
        licenceVerified: true,
        resolveProvenOffline: true,
        valueOverNativeProven: true,
        deviceTestPassed: true,
      );
      expect(
        dual.adoptionRefusal,
        AndroidShareTargetRefusal.dualHandler,
      );
    });

    test('wrong pin never opens', () {
      const wrong = AndroidShareTargetAdoption(
        gateOpen: true,
        pin: '^1.9.0',
        licenceVerified: true,
        resolveProvenOffline: true,
        valueOverNativeProven: true,
        deviceTestPassed: true,
        nativeHandlerDisabled: true,
      );
      expect(wrong.adoptionRefusal, AndroidShareTargetRefusal.pinNotExact);
    });
  });

  group('payload shape', () {
    AndroidShareDecision decide(
      AndroidSharePayload payload, [
      AndroidShareContext context = ready,
    ]) => decideAndroidShare(
      adoption: proven,
      payload: payload,
      context: context,
    );

    test('plain text and public https url deliver', () {
      expect(decide(textShare).action, AndroidShareTargetAction.deliverText);
      expect(
        decide(
          const AndroidSharePayload(
            mimeType: 'text/plain',
            text: 'https://example.com/judul',
          ),
        ).action,
        AndroidShareTargetAction.deliverUrl,
      );
    });

    test('non-text mime, empty, NUL and dangerous scheme refuse', () {
      expect(
        decide(
          const AndroidSharePayload(mimeType: 'image/png', text: 'x'),
        ).refusal,
        AndroidShareTargetRefusal.unsupportedMime,
      );
      expect(
        decide(const AndroidSharePayload(mimeType: 'text/plain')).refusal,
        AndroidShareTargetRefusal.malformed,
      );
      expect(
        decide(
          const AndroidSharePayload(mimeType: 'text/plain', text: 'a\u0000b'),
        ).refusal,
        AndroidShareTargetRefusal.malformed,
      );
      expect(
        decide(
          const AndroidSharePayload(
            mimeType: 'text/plain',
            text: 'javascript:alert(1)',
          ),
        ).refusal,
        AndroidShareTargetRefusal.malformed,
      );
    });

    test('oversize text and oversize url refuse whole', () {
      expect(
        decide(
          AndroidSharePayload(
            mimeType: 'text/plain',
            text: 'a' * (AndroidSharePayload.maxTextLength + 1),
          ),
        ).refusal,
        AndroidShareTargetRefusal.oversize,
      );
      expect(
        decide(
          AndroidSharePayload(
            mimeType: 'text/plain',
            text: 'https://example.com/${'a' * 2100}',
          ),
        ).refusal,
        AndroidShareTargetRefusal.oversize,
      );
    });

    test('stream needs the separate file import gate', () {
      const stream = AndroidSharePayload(
        mimeType: 'text/plain',
        text: 'berkas',
        hasStream: true,
      );
      expect(
        decide(stream).refusal,
        AndroidShareTargetRefusal.streamNotAllowed,
      );
      expect(
        decide(
          stream,
          const AndroidShareContext(
            identityLoaded: true,
            fileImportGateProven: true,
          ),
        ).action,
        AndroidShareTargetAction.deliverText,
      );
    });

    test('credential and private-host urls refuse', () {
      for (final url in [
        'https://user:pass@example.com/x',
        'http://192.168.1.5/x',
        'http://10.0.0.2/x',
        'http://localhost:8080/x',
        'https://nas.local/x',
      ]) {
        final d = decide(
          AndroidSharePayload(mimeType: 'text/plain', text: url),
        );
        expect(d.action, AndroidShareTargetAction.refuse, reason: url);
      }
    });

    test('consumed share never redelivers', () {
      expect(
        decide(
          const AndroidSharePayload(
            mimeType: 'text/plain',
            text: 'x',
            consumed: true,
          ),
        ).refusal,
        AndroidShareTargetRefusal.alreadyConsumed,
      );
    });
  });

  group('caller context', () {
    test('identity not loaded parks in memory only', () {
      final d = decideAndroidShare(
        adoption: proven,
        payload: textShare,
        context: const AndroidShareContext(),
      );
      expect(d.action, AndroidShareTargetAction.parkInMemory);
      expect(d.refusal, AndroidShareTargetRefusal.identityNotLoaded);
    });

    test('incognito and opt-out refuse delivery', () {
      expect(
        decideAndroidShare(
          adoption: proven,
          payload: textShare,
          context: const AndroidShareContext(
            identityLoaded: true,
            incognito: true,
          ),
        ).refusal,
        AndroidShareTargetRefusal.incognito,
      );
      expect(
        decideAndroidShare(
          adoption: proven,
          payload: textShare,
          context: const AndroidShareContext(
            identityLoaded: true,
            optedOut: true,
          ),
        ).refusal,
        AndroidShareTargetRefusal.optedOut,
      );
    });
  });
}
