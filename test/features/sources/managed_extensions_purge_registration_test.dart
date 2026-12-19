import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/sources/managed_extensions_profile_purge.dart';

ManagedExtensionsProfileIdentity _id({
  String owner = 'owner-a',
  String profile = 'p1',
  bool kids = false,
  bool loaded = true,
  Set<String> profiles = const {'p1', 'p2'},
}) {
  return ManagedExtensionsProfileIdentity(
    loaded: loaded,
    scope: loaded ? '$owner:$profile' : null,
    owner: loaded ? owner : null,
    isKids: kids,
    incognito: false,
    profileIds: loaded ? profiles : const {},
  );
}

ManagedExtensionsPurgeStep _step(
  String name,
  List<String> log, {
  int priority =
      ManagedExtensionsPurgePriorities.additionalDefault,
  bool Function()? fail,
  void Function(String? oldScope)? onRun,
}) {
  return ManagedExtensionsPurgeStep(
    name: name,
    priority: priority,
    run: (oldScope, next) async {
      log.add(name);
      onRun?.call(oldScope);
      if (fail?.call() ?? false) {
        throw StateError('gagal $name');
      }
    },
  );
}

/// Fixture port wilayah lain (store/consent atau
/// cache umum): mencatat konteks, idempoten.
class _FixturePort implements ManagedExtensionsPurgePort {
  _FixturePort({this.fail = false});

  bool fail;
  final contexts = <ManagedExtensionsPurgeContext>[];
  final purged = <String>{};

  @override
  Future<void> purge(
    ManagedExtensionsPurgeContext context,
  ) async {
    contexts.add(context);
    if (fail) throw StateError('port gagal');
    // Idempoten: scope yang sama boleh di-purge
    // berkali-kali.
    purged.add(context.oldScope ?? '<semua>');
  }
}

void main() {
  group('registrasi langkah purge tambahan', () {
    test(
      'urutan deterministik prioritas lalu nama, '
      'bukan urutan registrasi',
      () async {
        final log = <String>[];
        var identity = _id();
        final coordinator =
            ManagedExtensionsProfilePurgeCoordinator(
              identityReader: () => identity,
              steps: [
                _step('zeta', log, priority: 500),
                _step('boot-like', log, priority: 900),
                _step('alfa', log, priority: 500),
                _step('awal', log, priority: 100),
              ],
            );
        // Registrasi tepat waktu ikut urutan sama.
        final registration = coordinator.registerStep(
          _step('tengah', log, priority: 300),
        );
        expect(registration.accepted, isTrue);
        expect(registration.purge, isNull);
        expect(coordinator.registeredStepNames, [
          'awal',
          'tengah',
          'alfa',
          'zeta',
          'boot-like',
        ]);
        coordinator.handleIdentityMaybeChanged();
        identity = _id(profile: 'p2');
        final result = await coordinator
            .handleIdentityMaybeChanged()!;
        expect(result.clean, isTrue);
        expect(log, [
          'awal',
          'tengah',
          'alfa',
          'zeta',
          'boot-like',
        ]);
      },
    );

    test(
      'duplikat ditolak pertama menang, sama persis '
      'idempoten, nama tidak valid ditolak',
      () async {
        final log = <String>[];
        var identity = _id();
        final first = _step('consent', log);
        final coordinator =
            ManagedExtensionsProfilePurgeCoordinator(
              identityReader: () => identity,
              steps: [first, _step('consent', log)],
            );
        expect(coordinator.rejectedStepNames, [
          'consent',
        ]);
        expect(
          coordinator.registerStep(first).status,
          ManagedExtensionsPurgeStepRegistrationStatus
              .alreadyRegistered,
        );
        final duplicate = coordinator.registerStep(
          ManagedExtensionsPurgeStep(
            name: 'consent',
            run: (old, next) async => log.add('peniru'),
          ),
        );
        expect(
          duplicate.status,
          ManagedExtensionsPurgeStepRegistrationStatus
              .duplicateRejected,
        );
        expect(duplicate.accepted, isFalse);
        for (final bad in ['', 'Kapital', 'ada spasi']) {
          expect(
            coordinator
                .registerStep(_step(bad, log))
                .status,
            ManagedExtensionsPurgeStepRegistrationStatus
                .invalidNameRejected,
          );
        }
        coordinator.handleIdentityMaybeChanged();
        identity = _id(profile: 'p2');
        await coordinator.handleIdentityMaybeChanged();
        // Hanya langkah pertama, sekali.
        expect(log, ['consent']);
      },
    );

    test(
      'gerbang tutup sinkron sebelum langkah '
      'tambahan apa pun jalan',
      () async {
        final log = <String>[];
        final gateAtRun = <bool>[];
        var identity = _id();
        late ManagedExtensionsProfilePurgeCoordinator
        coordinator;
        coordinator =
            ManagedExtensionsProfilePurgeCoordinator(
              identityReader: () => identity,
              syncClears: [() => log.add('clear')],
              steps: [
                _step(
                  'tambahan',
                  log,
                  onRun: (_) => gateAtRun.add(
                    coordinator.readsAllowed,
                  ),
                ),
              ],
            );
        coordinator.handleIdentityMaybeChanged();
        identity = _id(profile: 'p2');
        final result = coordinator
            .handleIdentityMaybeChanged()!;
        // Sinkron: gerbang tertutup + snapshot
        // kosong sebelum langkah async jalan.
        expect(coordinator.readsAllowed, isFalse);
        expect(log, ['clear']);
        expect((await result).clean, isTrue);
        expect(gateAtRun, [false]);
        expect(coordinator.readsAllowed, isTrue);
      },
    );

    test(
      'semua langkah jalan walau satu gagal, '
      'kegagalan dinamai, retry membuka gerbang',
      () async {
        final log = <String>[];
        var fail = true;
        var identity = _id();
        final coordinator =
            ManagedExtensionsProfilePurgeCoordinator(
              identityReader: () => identity,
              steps: [
                _step('satu', log, priority: 100),
                _step(
                  'dua',
                  log,
                  priority: 200,
                  fail: () => fail,
                ),
                _step('tiga', log, priority: 300),
              ],
            );
        coordinator.handleIdentityMaybeChanged();
        identity = _id(profile: 'p2');
        final result = await coordinator
            .handleIdentityMaybeChanged()!;
        expect(log, ['satu', 'dua', 'tiga']);
        expect(result.clean, isFalse);
        expect(result.failedSteps, ['dua']);
        expect(coordinator.readsAllowed, isFalse);
        expect(coordinator.hasFailedPurge, isTrue);
        fail = false;
        final retry = await coordinator
            .retryFailedPurges()!;
        expect(retry.clean, isTrue);
        expect(coordinator.readsAllowed, isTrue);
        expect(coordinator.retryFailedPurges(), isNull);
      },
    );

    test(
      'hanya transisi terbaru bersih membuka gerbang',
      () async {
        final firstGate = Completer<void>();
        final secondGate = Completer<void>();
        var runs = 0;
        var identity = _id();
        final coordinator =
            ManagedExtensionsProfilePurgeCoordinator(
              identityReader: () => identity,
              steps: [
                ManagedExtensionsPurgeStep(
                  name: 'lambat',
                  run: (old, next) async {
                    runs++;
                    await (runs == 1
                        ? firstGate.future
                        : secondGate.future);
                  },
                ),
              ],
            );
        coordinator.handleIdentityMaybeChanged();
        identity = _id(profile: 'p2');
        final first = coordinator
            .handleIdentityMaybeChanged()!;
        identity = _id(kids: true);
        final second = coordinator
            .handleIdentityMaybeChanged()!;
        firstGate.complete();
        expect((await first).clean, isTrue);
        // Transisi lama bersih tidak membuka
        // gerbang transisi terbaru yang pending.
        expect(coordinator.readsAllowed, isFalse);
        secondGate.complete();
        expect((await second).clean, isTrue);
        expect(coordinator.readsAllowed, isTrue);
      },
    );

    test(
      'hapus non-aktif: langkah tambahan jalan, '
      'baca aktif tidak terkunci, gagal di-retry',
      () async {
        final log = <String>[];
        final scopes = <String?>[];
        var fail = true;
        var identity = _id();
        final coordinator =
            ManagedExtensionsProfilePurgeCoordinator(
              identityReader: () => identity,
              steps: [
                _step(
                  'tambahan',
                  log,
                  fail: () => fail,
                  onRun: scopes.add,
                ),
              ],
            );
        coordinator.handleIdentityMaybeChanged();
        identity = _id(profiles: const {'p1'});
        final result = await coordinator
            .handleIdentityMaybeChanged()!;
        expect(result.clean, isFalse);
        expect(result.failedSteps, ['tambahan']);
        expect(
          result.kind,
          ManagedExtensionsPurgeKind.deletedProfile,
        );
        expect(scopes, ['owner-a:p2']);
        expect(coordinator.readsAllowed, isTrue);
        expect(coordinator.failedDeletedPurgeCount, 1);
        expect(coordinator.lastFailedSteps, [
          'tambahan',
        ]);
        fail = false;
        // Identitas sama mendarat lagi = retry
        // hapus-profil gagal, tetap tanpa kunci.
        final retry = await coordinator
            .handleIdentityMaybeChanged()!;
        expect(retry.clean, isTrue);
        expect(scopes, ['owner-a:p2', 'owner-a:p2']);
        expect(coordinator.readsAllowed, isTrue);
        expect(coordinator.failedDeletedPurgeCount, 0);
      },
    );

    test(
      'registrasi terlambat sesudah transisi bersih: '
      'gerbang tutup sinkron + purge ulang scope lama',
      () async {
        final log = <String>[];
        final scopes = <String?>[];
        var identity = _id();
        final coordinator =
            ManagedExtensionsProfilePurgeCoordinator(
              identityReader: () => identity,
              steps: [_step('awal', log, priority: 100)],
            );
        coordinator.handleIdentityMaybeChanged();
        identity = _id(profile: 'p2');
        await coordinator.handleIdentityMaybeChanged();
        expect(coordinator.readsAllowed, isTrue);
        final registration = coordinator.registerStep(
          _step('terlambat', log, onRun: scopes.add),
        );
        expect(registration.accepted, isTrue);
        // Sinkron tertutup sebelum purge ulang.
        expect(coordinator.readsAllowed, isFalse);
        expect(registration.purge, isNotNull);
        final result = await registration.purge!;
        expect(result.clean, isTrue);
        expect(scopes, ['owner-a:p1']);
        expect(coordinator.readsAllowed, isTrue);
        // Duplikat terlambat tidak memicu purge.
        final duplicate = coordinator.registerStep(
          _step('terlambat', log),
        );
        expect(duplicate.purge, isNull);
        expect(coordinator.readsAllowed, isTrue);
      },
    );

    test(
      'registrasi di tengah purge tidak mengubah '
      'snapshot berjalan, purge ulang sebelum buka',
      () async {
        final log = <String>[];
        final gate = Completer<void>();
        var identity = _id();
        late ManagedExtensionsProfilePurgeCoordinator
        coordinator;
        coordinator =
            ManagedExtensionsProfilePurgeCoordinator(
              identityReader: () => identity,
              steps: [
                ManagedExtensionsPurgeStep(
                  name: 'lambat',
                  priority: 100,
                  run: (old, next) async {
                    log.add('lambat');
                    if (log.length == 1) {
                      await gate.future;
                    }
                  },
                ),
              ],
            );
        coordinator.handleIdentityMaybeChanged();
        identity = _id(profile: 'p2');
        final transition = coordinator
            .handleIdentityMaybeChanged()!;
        await Future<void>.delayed(Duration.zero);
        final registration = coordinator.registerStep(
          _step('baru', log, priority: 200),
        );
        expect(registration.purge, isNotNull);
        gate.complete();
        expect((await transition).clean, isTrue);
        // Purge berjalan bersih, tetapi gerbang
        // belum dibuka: langkah baru belum jalan.
        expect(coordinator.readsAllowed, isFalse);
        expect((await registration.purge!).clean, isTrue);
        expect(log, ['lambat', 'lambat', 'baru']);
        expect(coordinator.readsAllowed, isTrue);
      },
    );

    test(
      'sync-clear gagal dinamai dan menahan gerbang '
      'sampai retry bersih',
      () async {
        var clearFails = true;
        var identity = _id();
        final coordinator =
            ManagedExtensionsProfilePurgeCoordinator(
              identityReader: () => identity,
              syncClears: [
                () {
                  if (clearFails) {
                    throw StateError('snapshot macet');
                  }
                },
              ],
              steps: [_step('satu', <String>[])],
            );
        coordinator.handleIdentityMaybeChanged();
        identity = _id(profile: 'p2');
        final result = await coordinator
            .handleIdentityMaybeChanged()!;
        expect(result.clean, isFalse);
        expect(result.failedSteps, ['sync-clear']);
        expect(coordinator.readsAllowed, isFalse);
        clearFails = false;
        expect(
          (await coordinator.retryFailedPurges()!).clean,
          isTrue,
        );
        expect(coordinator.readsAllowed, isTrue);
      },
    );
  });

  group('adapter port store-consent + cache umum', () {
    test(
      'satu transisi menjalankan kedua adapter '
      'berurutan dengan konteks yang sama',
      () async {
        final consent = _FixturePort();
        final cache = _FixturePort();
        var identity = _id();
        final coordinator =
            ManagedExtensionsProfilePurgeCoordinator(
              identityReader: () => identity,
              steps: [
                // Urutan registrasi terbalik sengaja.
                managedExtensionsGeneralCachePurgeStep(
                  cache,
                ),
                managedExtensionsStoreConsentPurgeStep(
                  consent,
                ),
              ],
            );
        expect(coordinator.registeredStepNames, [
          'store-consent',
          'general-cache',
        ]);
        coordinator.handleIdentityMaybeChanged();
        identity = _id(profile: 'p2');
        final result = await coordinator
            .handleIdentityMaybeChanged()!;
        expect(result.clean, isTrue);
        for (final port in [consent, cache]) {
          expect(port.contexts, hasLength(1));
          expect(
            port.contexts.single.oldScope,
            'owner-a:p1',
          );
          expect(
            port.contexts.single.kind,
            ManagedExtensionsPurgeKind.transition,
          );
          expect(port.contexts.single.isStale, isFalse);
        }
        // Hapus non-aktif: jenis + scope terhapus.
        identity = _id(
          profile: 'p2',
          profiles: const {'p2'},
        );
        await coordinator.handleIdentityMaybeChanged();
        expect(
          consent.contexts.last.kind,
          ManagedExtensionsPurgeKind.deletedProfile,
        );
        expect(consent.contexts.last.oldScope, 'owner-a:p1');
        expect(coordinator.readsAllowed, isTrue);
      },
    );

    test(
      'cold-start gated: oldScope null = purge semua; '
      'port gagal tidak klaim bersih',
      () async {
        final consent = _FixturePort(fail: true);
        var identity = _id(kids: true);
        final coordinator =
            ManagedExtensionsProfilePurgeCoordinator(
              identityReader: () => identity,
              steps: [
                managedExtensionsStoreConsentPurgeStep(
                  consent,
                ),
                managedExtensionsGeneralCachePurgeStep(
                  ManagedExtensionsFunctionPurgePort(
                    (context) async {},
                  ),
                ),
              ],
            );
        final result = await coordinator
            .handleIdentityMaybeChanged()!;
        expect(consent.contexts.single.oldScope, isNull);
        expect(
          consent.contexts.single.newIdentity.gated,
          isTrue,
        );
        expect(result.clean, isFalse);
        expect(result.failedSteps, ['store-consent']);
        expect(coordinator.readsAllowed, isFalse);
        consent.fail = false;
        expect(
          (await coordinator.retryFailedPurges()!).clean,
          isTrue,
        );
        // Idempoten: purge ulang scope sama aman.
        expect(consent.purged, {'<semua>'});
      },
    );

    test(
      'hasil menyeberangi purge dibuang lewat '
      'context.isStale',
      () async {
        final gate = Completer<void>();
        final written = <String>[];
        var runs = 0;
        var identity = _id();
        final port = ManagedExtensionsFunctionPurgePort((
          context,
        ) async {
          runs++;
          if (runs == 1) {
            await gate.future;
            // Hasil profil lama menyeberangi purge:
            // konteks basi, jangan tulis/sajikan.
            if (!context.isStale) {
              written.add('lama');
            }
          } else if (!context.isStale) {
            written.add('baru');
          }
        });
        final coordinator =
            ManagedExtensionsProfilePurgeCoordinator(
              identityReader: () => identity,
              steps: [
                managedExtensionsGeneralCachePurgeStep(
                  port,
                ),
              ],
            );
        coordinator.handleIdentityMaybeChanged();
        identity = _id(profile: 'p2');
        final first = coordinator
            .handleIdentityMaybeChanged()!;
        await Future<void>.delayed(Duration.zero);
        identity = _id(kids: true);
        final second = coordinator
            .handleIdentityMaybeChanged()!;
        gate.complete();
        await first;
        await second;
        expect(written, ['baru']);
      },
    );

    test(
      'registrasi produksi tanpa koordinator ditolak '
      'jujur; dengan koordinator terdaftar',
      () async {
        final log = <String>[];
        ManagedExtensionsProfilePurgeCoordinator
            .production = null;
        final rejected =
            registerManagedExtensionsProductionPurgeStep(
              _step('tambahan', log),
            );
        expect(
          rejected.status,
          ManagedExtensionsPurgeStepRegistrationStatus
              .noCoordinatorRejected,
        );
        var identity = _id();
        final coordinator =
            ManagedExtensionsProfilePurgeCoordinator(
              identityReader: () => identity,
              steps: const [],
            );
        ManagedExtensionsProfilePurgeCoordinator
            .production = coordinator;
        addTearDown(() {
          ManagedExtensionsProfilePurgeCoordinator
              .production = null;
        });
        final accepted =
            registerManagedExtensionsProductionPurgeStep(
              managedExtensionsStoreConsentPurgeStep(
                _FixturePort(),
              ),
            );
        expect(accepted.accepted, isTrue);
        expect(coordinator.hasStep('store-consent'), isTrue);
      },
    );
  });
}
