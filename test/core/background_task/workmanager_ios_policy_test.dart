import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/background_task/workmanager_android_policy.dart';
import 'package:hutatsu/core/background_task/workmanager_ios_policy.dart';

IosBgTaskSpec spec({
  BackgroundTaskKind kind = BackgroundTaskKind.episodeCheck,
  IosBgTaskClass taskClass = IosBgTaskClass.appRefresh,
  Duration earliestBeginDelay = const Duration(hours: 6),
  bool requiresNetworkConnectivity = false,
  bool requiresExternalPower = false,
  Duration workBudget = const Duration(seconds: 20),
  bool expirationHandlerCompletesTask = true,
  bool expectsExactSchedule = false,
  int maxAttempts = 3,
  Map<String, Object?> inputData = const {'scope': 'followed'},
}) {
  return IosBgTaskSpec(
    kind: kind,
    taskClass: taskClass,
    earliestBeginDelay: earliestBeginDelay,
    requiresNetworkConnectivity: requiresNetworkConnectivity,
    requiresExternalPower: requiresExternalPower,
    workBudget: workBudget,
    expirationHandlerCompletesTask: expirationHandlerCompletesTask,
    expectsExactSchedule: expectsExactSchedule,
    maxAttempts: maxAttempts,
    inputData: inputData,
  );
}

IosBgTaskSpec extensionSpec({
  bool requiresNetworkConnectivity = true,
  bool requiresExternalPower = false,
  Duration workBudget = const Duration(minutes: 4),
  Map<String, Object?> inputData = const {'channel': 'official'},
}) {
  return spec(
    kind: BackgroundTaskKind.extensionUpdateCheck,
    taskClass: IosBgTaskClass.processing,
    requiresNetworkConnectivity: requiresNetworkConnectivity,
    requiresExternalPower: requiresExternalPower,
    workBudget: workBudget,
    inputData: inputData,
  );
}

const openContext = BackgroundTaskContext(
  identityLoaded: true,
  incognito: false,
  optedIn: true,
);

void main() {
  group('registry identifier tertutup', () {
    test('tiga jenis dikenal dari identifier, lain ditolak', () {
      expect(
        BackgroundTaskKindIosIdentifier.fromIosBgIdentifier(
          'com.hutatsu.app.wm.episode-check',
        ),
        BackgroundTaskKind.episodeCheck,
      );
      expect(
        BackgroundTaskKindIosIdentifier.fromIosBgIdentifier(
          'com.hutatsu.app.wm.extension-update-check',
        ),
        BackgroundTaskKind.extensionUpdateCheck,
      );
      expect(
        BackgroundTaskKindIosIdentifier.fromIosBgIdentifier(
          'com.hutatsu.app.wm.cloud-sync',
        ),
        BackgroundTaskKind.cloudSync,
      );
      expect(
        BackgroundTaskKindIosIdentifier.fromIosBgIdentifier(
          'com.hutatsu.app.refresh',
        ),
        isNull,
      );
      expect(
        BackgroundTaskKindIosIdentifier.fromIosBgIdentifier(null),
        isNull,
      );
      expect(
        BackgroundTaskKindIosIdentifier.fromIosBgIdentifier(42),
        isNull,
      );
    });

    test('identifier plugin tidak menabrak identifier existing', () {
      for (final kind in BackgroundTaskKind.values) {
        expect(
          reservedIosBgIdentifiers.contains(kind.iosBgIdentifier),
          isFalse,
        );
      }
      expect(reservedIosBgIdentifiers, {
        'com.hutatsu.app.refresh',
        'com.hutatsu.app.processing',
      });
    });
  });

  group('validasi bentuk', () {
    test('refresh cek episode sah', () {
      expect(validateIosBgTaskSpec(spec()), isEmpty);
    });

    test('processing update ekstensi sah', () {
      expect(validateIosBgTaskSpec(extensionSpec()), isEmpty);
      expect(
        validateIosBgTaskSpec(
          extensionSpec(requiresExternalPower: true),
        ),
        isEmpty,
      );
    });

    test('sync cloud refresh sah dengan direction tertutup', () {
      expect(
        validateIosBgTaskSpec(
          spec(
            kind: BackgroundTaskKind.cloudSync,
            inputData: const {'direction': 'both', 'schemaVersion': 1},
          ),
        ),
        isEmpty,
      );
    });

    test('tipe tugas tertukar ditolak', () {
      expect(
        validateIosBgTaskSpec(
          spec(
            taskClass: IosBgTaskClass.processing,
            requiresNetworkConnectivity: true,
            workBudget: const Duration(minutes: 1),
          ),
        ),
        contains('task_class_mismatch'),
      );
      expect(
        validateIosBgTaskSpec(
          spec(
            kind: BackgroundTaskKind.extensionUpdateCheck,
            inputData: const {'channel': 'official'},
          ),
        ),
        contains('task_class_mismatch'),
      );
    });

    test('earliest begin di luar 15 menit–7 hari ditolak', () {
      expect(
        validateIosBgTaskSpec(
          spec(earliestBeginDelay: const Duration(minutes: 14)),
        ),
        contains('earliest_begin_below_15m'),
      );
      expect(
        validateIosBgTaskSpec(
          spec(earliestBeginDelay: const Duration(days: 8)),
        ),
        contains('earliest_begin_above_7d'),
      );
      expect(
        validateIosBgTaskSpec(
          spec(earliestBeginDelay: const Duration(minutes: 15)),
        ),
        isEmpty,
      );
    });

    test('klaim jadwal tepat ditolak jujur', () {
      expect(
        validateIosBgTaskSpec(spec(expectsExactSchedule: true)),
        contains('exact_schedule_not_promised_on_ios'),
      );
    });

    test('refresh dengan flag requirement ditolak', () {
      expect(
        validateIosBgTaskSpec(spec(requiresNetworkConnectivity: true)),
        contains('refresh_has_no_requirement_flags'),
      );
      expect(
        validateIosBgTaskSpec(spec(requiresExternalPower: true)),
        contains('refresh_has_no_requirement_flags'),
      );
    });

    test('processing tanpa jaringan ditolak', () {
      expect(
        validateIosBgTaskSpec(
          extensionSpec(requiresNetworkConnectivity: false),
        ),
        contains('processing_network_required'),
      );
    });

    test('anggaran kerja di atas plafon tipe ditolak', () {
      expect(
        validateIosBgTaskSpec(
          spec(workBudget: const Duration(seconds: 21)),
        ),
        contains('refresh_budget_above_20s'),
      );
      expect(
        validateIosBgTaskSpec(
          extensionSpec(workBudget: const Duration(minutes: 5)),
        ),
        contains('processing_budget_above_4m'),
      );
      expect(
        validateIosBgTaskSpec(
          spec(workBudget: const Duration(seconds: -1)),
        ),
        contains('refresh_budget_above_20s'),
      );
    });

    test('expiration handler yang tidak menyelesaikan ditolak', () {
      expect(
        validateIosBgTaskSpec(
          spec(expirationHandlerCompletesTask: false),
        ),
        contains('expiration_handler_must_complete'),
      );
    });

    test('maxAttempts di luar 1–5 ditolak', () {
      expect(
        validateIosBgTaskSpec(spec(maxAttempts: 0)),
        contains('max_attempts_out_of_range'),
      );
      expect(
        validateIosBgTaskSpec(spec(maxAttempts: 6)),
        contains('max_attempts_out_of_range'),
      );
    });
  });

  group('input data allowlist', () {
    test('URL/judul/token/id profil ditolak', () {
      for (final bad in [
        {'scope': 'https://example.com/episode'},
        {'title': 'Episode 1'},
        {'token': 'secret'},
        {'profileId': 'abc'},
        {'scope': 'followed', 'extra': 'x'},
      ]) {
        expect(
          validateIosBgTaskSpec(spec(inputData: bad)),
          contains('input_data_not_allowlisted'),
          reason: '$bad',
        );
      }
    });

    test('nilai scope di luar enum tertutup ditolak', () {
      expect(
        validateIosBgTaskSpec(
          spec(inputData: const {'scope': 'everything'}),
        ),
        contains('input_data_not_allowlisted'),
      );
      expect(
        validateIosBgTaskSpec(
          extensionSpec(inputData: const {'channel': 'community'}),
        ),
        contains('input_data_not_allowlisted'),
      );
    });

    test('schemaVersion sah 1–99, lain ditolak', () {
      expect(
        validateIosBgTaskSpec(
          spec(
            inputData: const {'scope': 'all', 'schemaVersion': 99},
          ),
        ),
        isEmpty,
      );
      expect(
        validateIosBgTaskSpec(
          spec(
            inputData: const {'scope': 'all', 'schemaVersion': 0},
          ),
        ),
        contains('input_data_not_allowlisted'),
      );
      expect(
        validateIosBgTaskSpec(
          spec(
            inputData: const {'scope': 'all', 'schemaVersion': '1'},
          ),
        ),
        contains('input_data_not_allowlisted'),
      );
    });
  });

  group('keputusan jadwal', () {
    test('gate terbuka + bentuk sah = schedule', () {
      expect(
        planIosBgTask(spec(), openContext, hasExistingSchedule: false),
        IosBgTaskDecision.schedule,
      );
    });

    test('bentuk tidak sah ditolak sebelum gate', () {
      expect(
        planIosBgTask(
          spec(expectsExactSchedule: true),
          openContext,
          hasExistingSchedule: true,
        ),
        IosBgTaskDecision.rejectInvalid,
      );
    });

    test('incognito menahan baru dan membatalkan lama', () {
      const incognito = BackgroundTaskContext(
        identityLoaded: true,
        incognito: true,
        optedIn: true,
      );
      expect(
        planIosBgTask(spec(), incognito, hasExistingSchedule: false),
        IosBgTaskDecision.holdGate,
      );
      expect(
        planIosBgTask(spec(), incognito, hasExistingSchedule: true),
        IosBgTaskDecision.cancelExisting,
      );
    });

    test('identitas belum termuat / opt-out menahan', () {
      for (final context in [
        const BackgroundTaskContext(
          identityLoaded: false,
          incognito: false,
          optedIn: true,
        ),
        const BackgroundTaskContext(
          identityLoaded: true,
          incognito: false,
          optedIn: false,
        ),
      ]) {
        expect(
          planIosBgTask(spec(), context, hasExistingSchedule: false),
          IosBgTaskDecision.holdGate,
        );
      }
    });
  });

  group('klasifikasi hasil jendela', () {
    test('sukses di dalam jendela', () {
      expect(
        classifyIosBgRun(
          succeeded: true,
          transientFailure: false,
          expiredBySystem: false,
          attempt: 1,
          maxAttempts: 3,
        ),
        IosBgRunOutcome.success,
      );
    });

    test('transien di bawah plafon = jendela berikutnya saja', () {
      expect(
        classifyIosBgRun(
          succeeded: false,
          transientFailure: true,
          expiredBySystem: false,
          attempt: 2,
          maxAttempts: 3,
        ),
        IosBgRunOutcome.rescheduleNextWindow,
      );
      expect(
        classifyIosBgRun(
          succeeded: false,
          transientFailure: true,
          expiredBySystem: false,
          attempt: 3,
          maxAttempts: 3,
        ),
        IosBgRunOutcome.failure,
      );
    });

    test('kedaluwarsa OS = failure jujur, bukan sukses/retry', () {
      expect(
        classifyIosBgRun(
          succeeded: true,
          transientFailure: false,
          expiredBySystem: true,
          attempt: 1,
          maxAttempts: 3,
        ),
        IosBgRunOutcome.failure,
      );
      expect(
        classifyIosBgRun(
          succeeded: false,
          transientFailure: true,
          expiredBySystem: true,
          attempt: 1,
          maxAttempts: 3,
        ),
        IosBgRunOutcome.failure,
      );
    });

    test('permanen = failure', () {
      expect(
        classifyIosBgRun(
          succeeded: false,
          transientFailure: false,
          expiredBySystem: false,
          attempt: 1,
          maxAttempts: 3,
        ),
        IosBgRunOutcome.failure,
      );
    });
  });

  group('gerbang adopsi', () {
    test('tertutup bawaan', () {
      expect(const WorkmanagerIosAdoptionGate().isOpen, isFalse);
    });

    test('terbuka hanya semua bukti + pin exact 0.10.x sama Android', () {
      const gate = WorkmanagerIosAdoptionGate(
        exactPin: '0.10.2',
        samePinAsAndroidRound: true,
        resolveProvenOnBaseline: true,
        licenseVerified: true,
        plistIdentifiersReviewed: true,
        appDelegateRegistrationReviewed: true,
        existingBgTaskMigrationReviewed: true,
        headlessCallbackGateReviewed: true,
        iosDeviceTestPassed: true,
      );
      expect(gate.isOpen, isTrue);
    });

    test('pin beda Android / bukan 0.10.x / bukti kurang tertutup', () {
      WorkmanagerIosAdoptionGate gate({
        String? pin = '0.10.2',
        bool samePin = true,
        bool device = true,
      }) {
        return WorkmanagerIosAdoptionGate(
          exactPin: pin,
          samePinAsAndroidRound: samePin,
          resolveProvenOnBaseline: true,
          licenseVerified: true,
          plistIdentifiersReviewed: true,
          appDelegateRegistrationReviewed: true,
          existingBgTaskMigrationReviewed: true,
          headlessCallbackGateReviewed: true,
          iosDeviceTestPassed: device,
        );
      }

      expect(gate(samePin: false).isOpen, isFalse);
      expect(gate(pin: '0.11.0').isOpen, isFalse);
      expect(gate(pin: '^0.10.2').isOpen, isFalse);
      expect(gate(pin: null).isOpen, isFalse);
      expect(gate(device: false).isOpen, isFalse);
    });
  });
}
