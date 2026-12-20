import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/background_task/workmanager_android_policy.dart';

BackgroundTaskSpec spec({
  BackgroundTaskKind kind = BackgroundTaskKind.episodeCheck,
  bool periodic = true,
  Duration interval = const Duration(hours: 6),
  Duration flex = Duration.zero,
  Duration initialDelay = Duration.zero,
  BackgroundNetworkRequirement network =
      BackgroundNetworkRequirement.connected,
  bool requiresBatteryNotLow = true,
  bool requiresCharging = false,
  bool expedited = false,
  bool userInitiated = false,
  BackgroundExistingWorkPolicy existingPolicy =
      BackgroundExistingWorkPolicy.keep,
  Duration backoffDelay = const Duration(minutes: 30),
  int maxAttempts = 3,
  Map<String, Object?> inputData = const {'scope': 'followed'},
}) {
  return BackgroundTaskSpec(
    kind: kind,
    periodic: periodic,
    interval: interval,
    flex: flex,
    initialDelay: initialDelay,
    network: network,
    requiresBatteryNotLow: requiresBatteryNotLow,
    requiresCharging: requiresCharging,
    expedited: expedited,
    userInitiated: userInitiated,
    existingPolicy: existingPolicy,
    backoffDelay: backoffDelay,
    maxAttempts: maxAttempts,
    inputData: inputData,
  );
}

const openContext = BackgroundTaskContext(
  identityLoaded: true,
  incognito: false,
  optedIn: true,
);

void main() {
  group('registry tertutup', () {
    test('tiga jenis dikenal dari nama unik, lain ditolak', () {
      expect(
        BackgroundTaskKind.fromUniqueName('hutatsu_episode_check'),
        BackgroundTaskKind.episodeCheck,
      );
      expect(
        BackgroundTaskKind.fromUniqueName(
          'hutatsu_extension_update_check',
        ),
        BackgroundTaskKind.extensionUpdateCheck,
      );
      expect(
        BackgroundTaskKind.fromUniqueName('hutatsu_cloud_sync'),
        BackgroundTaskKind.cloudSync,
      );
      expect(BackgroundTaskKind.fromUniqueName('hutatsu_sub_check'), isNull);
      expect(BackgroundTaskKind.fromUniqueName('download'), isNull);
      expect(BackgroundTaskKind.fromUniqueName(null), isNull);
      expect(BackgroundTaskKind.fromUniqueName(42), isNull);
    });

    test('nama unik worker native existing tereservasi', () {
      expect(reservedNativeUniqueNames, contains('hutatsu_sub_check'));
      for (final kind in BackgroundTaskKind.values) {
        expect(reservedNativeUniqueNames, isNot(contains(kind.uniqueName)));
      }
    });

    test('spesifikasi bawaan sah', () {
      expect(validateBackgroundTaskSpec(spec()), isEmpty);
    });
  });

  group('bentuk periodik dan one-time', () {
    test('interval di bawah 15 menit ditolak, tepat 15 menit sah', () {
      expect(
        validateBackgroundTaskSpec(
          spec(interval: const Duration(minutes: 14)),
        ),
        contains('interval_below_15m'),
      );
      expect(
        validateBackgroundTaskSpec(
          spec(interval: const Duration(minutes: 15)),
        ),
        isEmpty,
      );
    });

    test('interval di atas 7 hari dan flex melebihi interval ditolak', () {
      expect(
        validateBackgroundTaskSpec(spec(interval: const Duration(days: 8))),
        contains('interval_above_7d'),
      );
      expect(
        validateBackgroundTaskSpec(
          spec(
            interval: const Duration(hours: 1),
            flex: const Duration(hours: 2),
          ),
        ),
        contains('flex_out_of_range'),
      );
    });

    test('expedited periodik dan append periodik ditolak', () {
      expect(
        validateBackgroundTaskSpec(spec(expedited: true, userInitiated: true)),
        contains('expedited_periodic'),
      );
      expect(
        validateBackgroundTaskSpec(
          spec(existingPolicy: BackgroundExistingWorkPolicy.append),
        ),
        contains('append_periodic'),
      );
    });

    test('expedited one-time hanya dari pengguna', () {
      expect(
        validateBackgroundTaskSpec(spec(periodic: false, expedited: true)),
        contains('expedited_not_user_initiated'),
      );
      expect(
        validateBackgroundTaskSpec(
          spec(periodic: false, expedited: true, userInitiated: true),
        ),
        isEmpty,
      );
    });

    test('initial delay negatif atau di atas 7 hari ditolak', () {
      expect(
        validateBackgroundTaskSpec(
          spec(initialDelay: const Duration(minutes: -1)),
        ),
        contains('initial_delay_out_of_range'),
      );
      expect(
        validateBackgroundTaskSpec(
          spec(initialDelay: const Duration(days: 8)),
        ),
        contains('initial_delay_out_of_range'),
      );
    });
  });

  group('constraint per jenis', () {
    test('semua jenis wajib jaringan', () {
      expect(
        validateBackgroundTaskSpec(
          spec(network: BackgroundNetworkRequirement.notRequired),
        ),
        contains('network_required'),
      );
    });

    test('update ekstensi periodik wajib unmetered', () {
      expect(
        validateBackgroundTaskSpec(
          spec(
            kind: BackgroundTaskKind.extensionUpdateCheck,
            inputData: const {'channel': 'official'},
          ),
        ),
        contains('extension_periodic_must_be_unmetered'),
      );
      expect(
        validateBackgroundTaskSpec(
          spec(
            kind: BackgroundTaskKind.extensionUpdateCheck,
            network: BackgroundNetworkRequirement.unmetered,
            inputData: const {'channel': 'official'},
          ),
        ),
        isEmpty,
      );
    });

    test('update ekstensi one-time pengguna boleh connected', () {
      expect(
        validateBackgroundTaskSpec(
          spec(
            kind: BackgroundTaskKind.extensionUpdateCheck,
            periodic: false,
            userInitiated: true,
            inputData: const {'channel': 'official'},
          ),
        ),
        isEmpty,
      );
    });

    test('periodik wajib baterai tidak kritis', () {
      expect(
        validateBackgroundTaskSpec(spec(requiresBatteryNotLow: false)),
        contains('periodic_battery_gate_required'),
      );
    });

    test('charging-only hanya update ekstensi', () {
      expect(
        validateBackgroundTaskSpec(spec(requiresCharging: true)),
        contains('charging_only_extension_update'),
      );
      expect(
        validateBackgroundTaskSpec(
          spec(
            kind: BackgroundTaskKind.extensionUpdateCheck,
            network: BackgroundNetworkRequirement.unmetered,
            requiresCharging: true,
            inputData: const {'channel': 'official'},
          ),
        ),
        isEmpty,
      );
    });
  });

  group('backoff dan attempt', () {
    test('backoff di luar 10 detik sampai 5 jam ditolak', () {
      expect(
        validateBackgroundTaskSpec(
          spec(backoffDelay: const Duration(seconds: 9)),
        ),
        contains('backoff_out_of_range'),
      );
      expect(
        validateBackgroundTaskSpec(
          spec(backoffDelay: const Duration(hours: 6)),
        ),
        contains('backoff_out_of_range'),
      );
      expect(
        validateBackgroundTaskSpec(
          spec(backoffDelay: const Duration(seconds: 10)),
        ),
        isEmpty,
      );
    });

    test('maxAttempts di luar 1 sampai 5 ditolak', () {
      expect(
        validateBackgroundTaskSpec(spec(maxAttempts: 0)),
        contains('max_attempts_out_of_range'),
      );
      expect(
        validateBackgroundTaskSpec(spec(maxAttempts: 6)),
        contains('max_attempts_out_of_range'),
      );
    });

    test('retry hanya transien di bawah plafon attempt', () {
      expect(
        classifyBackgroundRun(
          succeeded: true,
          transientFailure: false,
          attempt: 1,
          maxAttempts: 3,
        ),
        BackgroundRunOutcome.success,
      );
      expect(
        classifyBackgroundRun(
          succeeded: false,
          transientFailure: true,
          attempt: 1,
          maxAttempts: 3,
        ),
        BackgroundRunOutcome.retry,
      );
      expect(
        classifyBackgroundRun(
          succeeded: false,
          transientFailure: true,
          attempt: 3,
          maxAttempts: 3,
        ),
        BackgroundRunOutcome.failure,
      );
      expect(
        classifyBackgroundRun(
          succeeded: false,
          transientFailure: false,
          attempt: 1,
          maxAttempts: 3,
        ),
        BackgroundRunOutcome.failure,
      );
    });
  });

  group('input data allowlist', () {
    test('scope dan schemaVersion sah', () {
      expect(
        validateBackgroundTaskSpec(
          spec(inputData: const {'scope': 'all', 'schemaVersion': 1}),
        ),
        isEmpty,
      );
      expect(
        validateBackgroundTaskSpec(
          spec(
            kind: BackgroundTaskKind.cloudSync,
            inputData: const {'direction': 'both'},
          ),
        ),
        isEmpty,
      );
    });

    test('URL, judul, token, dan id profil ditolak', () {
      for (final data in const [
        {'scope': 'https://example.com/feed'},
        {'title': 'Judul Episode'},
        {'token': 'abc123'},
        {'profileId': 'user-1'},
        {'scope': 'followed', 'url': 'https://example.com'},
      ]) {
        expect(
          validateBackgroundTaskSpec(spec(inputData: data)),
          contains('input_data_not_allowlisted'),
          reason: '$data',
        );
      }
    });

    test('kunci jenis lain dan nilai bukan string ditolak', () {
      expect(
        validateBackgroundTaskSpec(
          spec(inputData: const {'direction': 'both'}),
        ),
        contains('input_data_not_allowlisted'),
      );
      expect(
        validateBackgroundTaskSpec(spec(inputData: const {'scope': 1})),
        contains('input_data_not_allowlisted'),
      );
      expect(
        validateBackgroundTaskSpec(
          spec(inputData: const {'schemaVersion': 0}),
        ),
        contains('input_data_not_allowlisted'),
      );
    });
  });

  group('keputusan gate konteks', () {
    test('gate terbuka menjadwalkan', () {
      expect(
        planBackgroundTask(spec(), openContext, hasExistingSchedule: false),
        BackgroundTaskDecision.schedule,
      );
    });

    test('incognito menahan tugas baru dan membatalkan jadwal lama', () {
      const incognito = BackgroundTaskContext(
        identityLoaded: true,
        incognito: true,
        optedIn: true,
      );
      expect(
        planBackgroundTask(spec(), incognito, hasExistingSchedule: false),
        BackgroundTaskDecision.holdGate,
      );
      expect(
        planBackgroundTask(spec(), incognito, hasExistingSchedule: true),
        BackgroundTaskDecision.cancelExisting,
      );
    });

    test('identitas belum termuat dan opt-in mati menahan', () {
      for (final context in const [
        BackgroundTaskContext(
          identityLoaded: false,
          incognito: false,
          optedIn: true,
        ),
        BackgroundTaskContext(
          identityLoaded: true,
          incognito: false,
          optedIn: false,
        ),
      ]) {
        expect(
          planBackgroundTask(spec(), context, hasExistingSchedule: false),
          BackgroundTaskDecision.holdGate,
        );
      }
    });

    test('bentuk tidak sah ditolak sebelum gate dinilai', () {
      const incognito = BackgroundTaskContext(
        identityLoaded: true,
        incognito: true,
        optedIn: true,
      );
      expect(
        planBackgroundTask(
          spec(interval: const Duration(minutes: 5)),
          incognito,
          hasExistingSchedule: true,
        ),
        BackgroundTaskDecision.rejectInvalid,
      );
    });
  });

  group('gerbang adopsi plugin', () {
    test('tertutup bawaan', () {
      expect(const WorkmanagerAdoptionGate().isOpen, isFalse);
    });

    test('terbuka hanya pin exact 0.10.x dan semua bukti ada', () {
      const gate = WorkmanagerAdoptionGate(
        exactPin: '0.10.2',
        resolveProvenOnBaseline: true,
        licenseVerified: true,
        nativeWorkerMigrationReviewed: true,
        headlessCallbackGateReviewed: true,
        universalAbiVerified: true,
      );
      expect(gate.isOpen, isTrue);
    });

    test('pin rentang, versi lain, atau bukti kurang tetap tertutup', () {
      for (final pin in const ['^0.10.2', '0.10.x', '0.11.0', '1.0.0', '']) {
        final gate = WorkmanagerAdoptionGate(
          exactPin: pin,
          resolveProvenOnBaseline: true,
          licenseVerified: true,
          nativeWorkerMigrationReviewed: true,
          headlessCallbackGateReviewed: true,
          universalAbiVerified: true,
        );
        expect(gate.isOpen, isFalse, reason: pin);
      }
      const missingHeadless = WorkmanagerAdoptionGate(
        exactPin: '0.10.2',
        resolveProvenOnBaseline: true,
        licenseVerified: true,
        nativeWorkerMigrationReviewed: true,
        universalAbiVerified: true,
      );
      expect(missingHeadless.isOpen, isFalse);
    });
  });
}
