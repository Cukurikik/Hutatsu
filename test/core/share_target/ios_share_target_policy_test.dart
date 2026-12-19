import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/share_target/ios_share_target_policy.dart';

const proven = IosShareTargetAdoption(
  gateOpen: true,
  pin: '1.9.0',
  licenceVerified: true,
  resolveProvenOffline: true,
  valueOverNativeProven: true,
  appGroupProvisionedByOwner: true,
  deviceTestPassed: true,
  nativeExtensionRemoved: true,
);
const ready = IosShareContext(identityLoaded: true);
const textShare = IosSharePayload(
  attachment: IosShareAttachment.text,
  text: 'judul bagus',
);

void main() {
  group('adoption gate', () {
    test('closed by default keeps native extension', () {
      final d = decideIosShare(
        adoption: const IosShareTargetAdoption(),
        payload: textShare,
        context: ready,
      );
      expect(d.action, IosShareTargetAction.keepNativeExtension);
      expect(d.refusal, IosShareTargetRefusal.gateClosed);
    });

    test('each missing proof refuses with its own reason', () {
      final cases = <IosShareTargetAdoption, IosShareTargetRefusal>{
        const IosShareTargetAdoption(gateOpen: true):
            IosShareTargetRefusal.pinNotExact,
        const IosShareTargetAdoption(gateOpen: true, pin: '1.9.0'):
            IosShareTargetRefusal.licenceUnverified,
        const IosShareTargetAdoption(
          gateOpen: true,
          pin: '1.9.0',
          licenceVerified: true,
        ): IosShareTargetRefusal.resolveUnproven,
        const IosShareTargetAdoption(
          gateOpen: true,
          pin: '1.9.0',
          licenceVerified: true,
          resolveProvenOffline: true,
        ): IosShareTargetRefusal.valueUnproven,
        const IosShareTargetAdoption(
          gateOpen: true,
          pin: '1.9.0',
          licenceVerified: true,
          resolveProvenOffline: true,
          valueOverNativeProven: true,
        ): IosShareTargetRefusal.appGroupUnprovisioned,
        const IosShareTargetAdoption(
          gateOpen: true,
          pin: '1.9.0',
          licenceVerified: true,
          resolveProvenOffline: true,
          valueOverNativeProven: true,
          appGroupProvisionedByOwner: true,
        ): IosShareTargetRefusal.deviceTestMissing,
      };
      cases.forEach((adoption, refusal) {
        expect(adoption.adoptionRefusal, refusal);
        expect(adoption.adoptionAllowed, isFalse);
      });
    });

    test('dual extension is refused even when proven otherwise', () {
      const dual = IosShareTargetAdoption(
        gateOpen: true,
        pin: '1.9.0',
        licenceVerified: true,
        resolveProvenOffline: true,
        valueOverNativeProven: true,
        appGroupProvisionedByOwner: true,
        deviceTestPassed: true,
      );
      expect(dual.adoptionRefusal, IosShareTargetRefusal.dualExtension);
    });

    test('pin must match the Android round exactly', () {
      const drift = IosShareTargetAdoption(
        gateOpen: true,
        pin: '^1.9.0',
        licenceVerified: true,
        resolveProvenOffline: true,
        valueOverNativeProven: true,
        appGroupProvisionedByOwner: true,
        deviceTestPassed: true,
        nativeExtensionRemoved: true,
      );
      expect(drift.adoptionRefusal, IosShareTargetRefusal.pinNotExact);
      expect(IosShareTargetAdoption.requiredPin, '1.9.0');
    });
  });

  group('payload shape', () {
    IosShareDecision decide(
      IosSharePayload payload, [
      IosShareContext context = ready,
    ]) => decideIosShare(
      adoption: proven,
      payload: payload,
      context: context,
    );

    test('text and public https url deliver', () {
      expect(decide(textShare).action, IosShareTargetAction.deliverText);
      expect(
        decide(
          const IosSharePayload(
            attachment: IosShareAttachment.url,
            text: 'https://example.com/judul',
          ),
        ).action,
        IosShareTargetAction.deliverUrl,
      );
    });

    test('image/file/movie attachments refuse', () {
      for (final kind in [
        IosShareAttachment.image,
        IosShareAttachment.file,
        IosShareAttachment.movie,
      ]) {
        expect(
          decide(IosSharePayload(attachment: kind, text: 'x')).refusal,
          IosShareTargetRefusal.unsupportedAttachment,
        );
      }
    });

    test('url attachment without a real url is malformed', () {
      expect(
        decide(
          const IosSharePayload(
            attachment: IosShareAttachment.url,
            text: 'bukan url',
          ),
        ).refusal,
        IosShareTargetRefusal.malformed,
      );
      expect(
        decide(
          const IosSharePayload(attachment: IosShareAttachment.text),
        ).refusal,
        IosShareTargetRefusal.malformed,
      );
    });

    test('oversize refuses whole, never truncated', () {
      expect(
        decide(
          IosSharePayload(
            attachment: IosShareAttachment.text,
            text: 'a' * (IosSharePayload.maxTextLength + 1),
          ),
        ).refusal,
        IosShareTargetRefusal.oversize,
      );
    });

    test('extension network fetch taints the payload', () {
      expect(
        decide(
          const IosSharePayload(
            attachment: IosShareAttachment.url,
            text: 'https://example.com/x',
            extensionFetchedNetwork: true,
          ),
        ).refusal,
        IosShareTargetRefusal.networkInExtension,
      );
    });

    test('credential and private-host urls refuse', () {
      for (final url in [
        'https://user:pass@example.com/x',
        'http://192.168.1.5/x',
        'http://172.16.0.9/x',
        'http://localhost/x',
        'https://nas.local/x',
      ]) {
        final d = decide(
          IosSharePayload(attachment: IosShareAttachment.url, text: url),
        );
        expect(d.action, IosShareTargetAction.refuse, reason: url);
      }
    });

    test('consumed inbox item never redelivers', () {
      expect(
        decide(
          const IosSharePayload(
            attachment: IosShareAttachment.text,
            text: 'x',
            consumed: true,
          ),
        ).refusal,
        IosShareTargetRefusal.alreadyConsumed,
      );
    });
  });

  group('caller context', () {
    test('identity not loaded parks in memory only', () {
      final d = decideIosShare(
        adoption: proven,
        payload: textShare,
        context: const IosShareContext(),
      );
      expect(d.action, IosShareTargetAction.parkInMemory);
      expect(d.refusal, IosShareTargetRefusal.identityNotLoaded);
    });

    test('incognito and opt-out refuse delivery', () {
      expect(
        decideIosShare(
          adoption: proven,
          payload: textShare,
          context: const IosShareContext(
            identityLoaded: true,
            incognito: true,
          ),
        ).refusal,
        IosShareTargetRefusal.incognito,
      );
      expect(
        decideIosShare(
          adoption: proven,
          payload: textShare,
          context: const IosShareContext(
            identityLoaded: true,
            optedOut: true,
          ),
        ).refusal,
        IosShareTargetRefusal.optedOut,
      );
    });
  });
}
