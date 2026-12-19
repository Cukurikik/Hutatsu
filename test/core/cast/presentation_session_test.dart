import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/cast/presentation_session.dart';

const openGate = PresentationGate(
  identityLoaded: true,
  isKidsProfile: false,
  incognito: false,
);

void main() {
  group('gate', () {
    test('bawaan tertutup semua', () {
      const gate = PresentationGate();
      expect(gate.castDeny, PresentationDeny.identityNotLoaded);
      expect(gate.localDeny, PresentationDeny.identityNotLoaded);
      expect(gate.castMetadataAllowed, isFalse);
    });
    test('urutan cast: identitas, Anak, incognito, dewasa', () {
      expect(
        const PresentationGate(isKidsProfile: true, incognito: true).castDeny,
        PresentationDeny.identityNotLoaded,
      );
      expect(
        const PresentationGate(
          identityLoaded: true,
          isKidsProfile: true,
          incognito: true,
        ).castDeny,
        PresentationDeny.kidsProfile,
      );
      expect(
        const PresentationGate(
          identityLoaded: true,
          isKidsProfile: false,
          incognito: true,
        ).castDeny,
        PresentationDeny.incognito,
      );
      expect(
        const PresentationGate(
          identityLoaded: true,
          isKidsProfile: false,
          incognito: false,
          mediaIsAdult: true,
        ).castDeny,
        PresentationDeny.adultNotAllowed,
      );
    });
    test('judul dewasa tidak pernah ke receiver walau toggle menyala', () {
      const gate = PresentationGate(
        identityLoaded: true,
        isKidsProfile: false,
        incognito: false,
        adultToggleEnabled: true,
        mediaIsAdult: true,
      );
      expect(gate.castDeny, isNull);
      expect(gate.castMetadataAllowed, isFalse);
      expect(openGate.castMetadataAllowed, isTrue);
    });
    test('PiP lokal: Anak/incognito boleh, dewasa tanpa toggle tidak', () {
      expect(
        const PresentationGate(
          identityLoaded: true,
          isKidsProfile: true,
          incognito: true,
        ).localDeny,
        isNull,
      );
      expect(
        const PresentationGate(
          identityLoaded: true,
          isKidsProfile: true,
          incognito: false,
          adultToggleEnabled: true,
          mediaIsAdult: true,
        ).localDeny,
        PresentationDeny.adultNotAllowed,
      );
    });
  });

  group('transisi satu pemilik', () {
    test('fullscreen ke cast membawa posisi dan melepas auto-PiP', () {
      final owner = PresentationSessionOwner();
      final decision = owner.requestTransition(
        to: PresentationSurface.cast,
        gate: openGate,
        position: const Duration(minutes: 5),
        duration: const Duration(minutes: 24),
        playing: true,
      );
      expect(decision.allowed, isTrue);
      expect(decision.carryPosition, const Duration(minutes: 5));
      expect(
        decision.actions,
        containsAll(<PresentationAction>{
          PresentationAction.pauseLocal,
          PresentationAction.disarmAutoPip,
          PresentationAction.loadCast,
        }),
      );
      expect(owner.castOwns, isTrue);
    });
    test('cast ke PiP/mini ditolak sampai disconnect', () {
      final owner = PresentationSessionOwner();
      owner.requestTransition(
        to: PresentationSurface.cast,
        gate: openGate,
        position: const Duration(minutes: 5),
      );
      for (final to in [PresentationSurface.pip, PresentationSurface.mini]) {
        final decision = owner.requestTransition(
          to: to,
          gate: openGate,
          position: const Duration(minutes: 6),
        );
        expect(decision.allowed, isFalse);
        expect(decision.deny, PresentationDeny.castOwnsPlayback);
        expect(owner.surface, PresentationSurface.cast);
      }
    });
    test('PiP ke cast menutup PiP dan membawa posisi', () {
      final owner = PresentationSessionOwner();
      owner.requestTransition(
        to: PresentationSurface.pip,
        gate: openGate,
        position: const Duration(minutes: 2),
      );
      final decision = owner.requestTransition(
        to: PresentationSurface.cast,
        gate: openGate,
        position: const Duration(minutes: 3),
      );
      expect(decision.allowed, isTrue);
      expect(decision.actions, contains(PresentationAction.exitPip));
      expect(decision.carryPosition, const Duration(minutes: 3));
    });
    test('disconnect cast ke fullscreen resume di posisi receiver', () {
      final owner = PresentationSessionOwner();
      owner.requestTransition(
        to: PresentationSurface.cast,
        gate: openGate,
        position: const Duration(minutes: 5),
        duration: const Duration(minutes: 24),
      );
      final decision = owner.requestTransition(
        to: PresentationSurface.fullscreen,
        gate: openGate,
        position: const Duration(minutes: 11),
      );
      expect(decision.allowed, isTrue);
      expect(decision.carryPosition, const Duration(minutes: 11));
      expect(
        decision.actions,
        containsAll(<PresentationAction>{
          PresentationAction.stopCast,
          PresentationAction.resumeLocal,
          PresentationAction.armAutoPip,
        }),
      );
    });
    test('gate tertutup menolak cast tanpa mengubah permukaan', () {
      final owner = PresentationSessionOwner();
      final decision = owner.requestTransition(
        to: PresentationSurface.cast,
        gate: const PresentationGate(
          identityLoaded: true,
          isKidsProfile: true,
          incognito: false,
        ),
        position: const Duration(minutes: 1),
      );
      expect(decision.allowed, isFalse);
      expect(decision.deny, PresentationDeny.kidsProfile);
      expect(owner.surface, PresentationSurface.fullscreen);
      expect(owner.generation, 0);
    });
    test('permukaan sama dan generasi basi ditolak', () {
      final owner = PresentationSessionOwner();
      expect(
        owner
            .requestTransition(
              to: PresentationSurface.fullscreen,
              gate: openGate,
              position: Duration.zero,
            )
            .deny,
        PresentationDeny.alreadyThere,
      );
      expect(
        owner
            .requestTransition(
              to: PresentationSurface.pip,
              gate: openGate,
              position: Duration.zero,
              expectedGeneration: 99,
            )
            .deny,
        PresentationDeny.staleGeneration,
      );
    });
    test('posisi ter-clamp durasi dan negatif', () {
      final owner = PresentationSessionOwner();
      final decision = owner.requestTransition(
        to: PresentationSurface.pip,
        gate: openGate,
        position: const Duration(minutes: 99),
        duration: const Duration(minutes: 24),
      );
      expect(decision.carryPosition, const Duration(minutes: 24));
      expect(
        PresentationSessionOwner.clampPosition(
          const Duration(seconds: -5),
          const Duration(minutes: 1),
        ),
        Duration.zero,
      );
    });
    test('mini ke PiP menutup mini; PiP ke fullscreen memasang auto-PiP', () {
      final owner = PresentationSessionOwner();
      owner.requestTransition(
        to: PresentationSurface.mini,
        gate: openGate,
        position: Duration.zero,
      );
      final toPip = owner.requestTransition(
        to: PresentationSurface.pip,
        gate: openGate,
        position: Duration.zero,
      );
      expect(toPip.actions, contains(PresentationAction.closeMini));
      final toFull = owner.requestTransition(
        to: PresentationSurface.fullscreen,
        gate: openGate,
        position: Duration.zero,
      );
      expect(toFull.actions, contains(PresentationAction.armAutoPip));
    });
  });

  group('posisi, transport, identitas', () {
    test('tick bukan pemilik diabaikan', () {
      final owner = PresentationSessionOwner();
      owner.requestTransition(
        to: PresentationSurface.cast,
        gate: openGate,
        position: const Duration(minutes: 5),
        duration: const Duration(minutes: 24),
      );
      expect(
        owner.recordPosition(
          from: PresentationSurface.fullscreen,
          position: const Duration(minutes: 5),
        ),
        isFalse,
      );
      expect(
        owner.recordPosition(
          from: PresentationSurface.cast,
          position: const Duration(minutes: 7),
        ),
        isTrue,
      );
      expect(owner.position, const Duration(minutes: 7));
    });
    test('transport PiP saat cast ke receiver, gate tutup ke none', () {
      final owner = PresentationSessionOwner();
      expect(owner.transportTarget(openGate), TransportTarget.local);
      owner.requestTransition(
        to: PresentationSurface.cast,
        gate: openGate,
        position: Duration.zero,
      );
      expect(owner.transportTarget(openGate), TransportTarget.cast);
      expect(
        owner.transportTarget(
          const PresentationGate(
            identityLoaded: true,
            isKidsProfile: false,
            incognito: true,
          ),
        ),
        TransportTarget.none,
      );
    });
    test('seek relatif ter-clamp', () {
      final owner = PresentationSessionOwner();
      owner.requestTransition(
        to: PresentationSurface.pip,
        gate: openGate,
        position: const Duration(seconds: 5),
        duration: const Duration(minutes: 1),
      );
      expect(owner.seekTarget(const Duration(seconds: -10)), Duration.zero);
      expect(
        owner.seekTarget(const Duration(minutes: 5)),
        const Duration(minutes: 1),
      );
    });
    test('episode/pemilik berganti reset dan membasikkan callback', () {
      final owner = PresentationSessionOwner();
      owner.bindIdentity(episodeKey: 'ep1', ownerKey: 'user1');
      owner.requestTransition(
        to: PresentationSurface.cast,
        gate: openGate,
        position: const Duration(minutes: 5),
      );
      final generation = owner.generation;
      expect(
        owner.bindIdentity(episodeKey: 'ep1', ownerKey: 'user1'),
        isFalse,
      );
      expect(
        owner.bindIdentity(episodeKey: 'ep2', ownerKey: 'user1'),
        isTrue,
      );
      expect(owner.surface, PresentationSurface.fullscreen);
      expect(owner.position, Duration.zero);
      expect(owner.isCurrent(generation), isFalse);
    });
    test('sinkronisasi OS PiP tidak merebut dari cast', () {
      final owner = PresentationSessionOwner();
      owner.requestTransition(
        to: PresentationSurface.cast,
        gate: openGate,
        position: const Duration(minutes: 5),
      );
      expect(
        owner.syncObservedSurface(
          PresentationSurface.pip,
          position: const Duration(minutes: 5),
        ),
        isFalse,
      );
      expect(owner.surface, PresentationSurface.cast);
      expect(
        owner.syncObservedSurface(
          PresentationSurface.fullscreen,
          position: const Duration(minutes: 8),
        ),
        isTrue,
      );
      expect(owner.position, const Duration(minutes: 8));
    });
    test('logSummary tanpa judul/posisi', () {
      final owner = PresentationSessionOwner();
      owner.requestTransition(
        to: PresentationSurface.cast,
        gate: openGate,
        position: const Duration(minutes: 5),
      );
      expect(owner.logSummary, 'surface=cast gen=1');
    });
  });
}
