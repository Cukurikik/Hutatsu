import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/stremio/stremio_backup.dart';
import 'package:hutatsu/core/stremio/stremio_backup_cipher.dart';
import 'package:hutatsu/core/backup/backup_payload.dart';
import 'package:hutatsu/core/backup/backup_service.dart';
import 'package:hutatsu/core/backup/encrypted_backup.dart';
import 'package:hutatsu/core/backup/library_backup.dart';
import 'package:hutatsu/core/collections/smart_collection_store.dart';
import 'package:hutatsu/core/backup/settings_backup.dart';
import 'package:hutatsu/core/backup/sources_backup.dart';
import 'package:hutatsu/core/time/clock.dart';

// ── Fakes ──────────────────────────────────────────────────────────────────────

class FakeSourcesBackup implements SourcesBackup {
  bool mergeCalled = false;

  @override
  Map<String, dynamic> build() => {'fake': 'sources'};

  @override
  Future<List<String>> merge(Map<String, dynamic> data) async {
    mergeCalled = true;
    return ['boom'];
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class FakeLibraryBackup implements LibraryBackup {
  bool mergeCalled = false;
  SmartImportReport report = const SmartImportReport();

  @override
  Map<String, dynamic> build() => {'fake': 'library'};

  @override
  Future<SmartImportReport> merge(Map<String, dynamic> data) async {
    mergeCalled = true;
    return report;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class FakeSettingsBackup implements SettingsBackup {
  bool mergeCalled = false;
  bool buildCalled = false;
  Map<String, dynamic> buildData = {'fake': 'settings'};
  Map<String, dynamic>? mergedData;

  @override
  Map<String, dynamic> build() {
    buildCalled = true;
    return buildData;
  }

  @override
  Future<int> merge(Map<String, dynamic> data) async {
    mergeCalled = true;
    mergedData = data;
    return 0;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class FakeAddonBackup extends Fake implements StremioBackup {
  bool restored = false;
  bool wrongPassword = false;
  @override
  Future<Map<String, dynamic>> encode({
    String? password,
    bool forFile = false,
  }) async => {
    'format': forFile ? 'stremio-password-v1' : 'stremio-server-v1',
    'ciphertext': 'encrypted',
  };
  @override
  Future<Map<String, dynamic>> decode(
    Map<String, dynamic> envelope, {
    String? password,
  }) async {
    if (wrongPassword) throw const StremioBackupException('Incorrect password');
    return {'version': 1, 'installations': []};
  }

  @override
  Future<void> validate(Map<String, dynamic> configuration) async {}
  @override
  Future<void> Function(Map<String, dynamic>) guardedRestore() =>
      (configuration) async {
        restored = true;
      };
}

// ── Tests ──────────────────────────────────────────────────────────────────────

void main() {
  test(
    'protected backup export requires authorization for each operation',
    () async {
      var allowed = false;
      final protected = BackupService(
        FakeSourcesBackup(),
        FakeLibraryBackup(),
        FakeSettingsBackup(),
        authorize: () async {
          if (!allowed) throw StateError('Profile locked');
        },
      );
      expect(() => protected.build({BackupBundle.library}), throwsStateError);
      await expectLater(protected.authorize(), throwsStateError);
      allowed = true;
      await protected.authorize();
      expect(protected.build({BackupBundle.library})['app'], 'hutatsu');
      expect(() => protected.build({BackupBundle.library}), throwsStateError);
    },
  );

  test('locked backup restore does not merge any records', () async {
    final library = FakeLibraryBackup();
    final protected = BackupService(
      FakeSourcesBackup(),
      library,
      FakeSettingsBackup(),
      authorize: () async {
        throw StateError('Profile locked');
      },
    );
    final payload = BackupService(
      FakeSourcesBackup(),
      library,
      FakeSettingsBackup(),
    ).build({BackupBundle.library});
    await expectLater(
      protected.restore(payload, {BackupBundle.library}),
      throwsStateError,
    );
    expect(library.mergeCalled, isFalse);
  });

  late FakeSourcesBackup fakeSources;
  late FakeLibraryBackup fakeLibrary;
  late FakeSettingsBackup fakeSettings;
  late BackupService service;

  setUp(() {
    fakeSources = FakeSourcesBackup();
    fakeLibrary = FakeLibraryBackup();
    fakeSettings = FakeSettingsBackup();
    service = BackupService(
      fakeSources,
      fakeLibrary,
      fakeSettings,
      clock: FakeClock(DateTime.utc(2026, 7, 2)),
    );
  });

  test(
    'protected source backup includes encrypted addons and restores them',
    () async {
      final addons = FakeAddonBackup();
      final service = BackupService(
        fakeSources,
        fakeLibrary,
        fakeSettings,
        stremio: () => addons,
      );
      final payload = await service.buildProtected(
        {BackupBundle.sources},
        forFile: true,
        password: 'password',
      );
      expect(
        payload['bundles']['sources']['stremio']['format'],
        'stremio-password-v1',
      );
      await service.restore(payload, {
        BackupBundle.sources,
      }, password: 'password');
      expect(addons.restored, isTrue);
    },
  );
  test(
    'wrong addon password prevents changes to every selected bundle',
    () async {
      final addons = FakeAddonBackup()..wrongPassword = true;
      final service = BackupService(
        fakeSources,
        fakeLibrary,
        fakeSettings,
        stremio: () => addons,
      );
      final payload = await service.buildProtected(
        {...BackupBundle.values},
        forFile: true,
        password: 'password',
      );
      await expectLater(
        service.restore(payload, {...BackupBundle.values}, password: 'wrong'),
        throwsA(isA<StremioBackupException>()),
      );
      expect(fakeSources.mergeCalled, isFalse);
      expect(fakeLibrary.mergeCalled, isFalse);
      expect(fakeSettings.mergeCalled, isFalse);
    },
  );

  // 1. build with only settings bundle
  test(
    'build(settings) returns hutatsu payload with only settings bundle',
    () {
      final result = service.build({BackupBundle.settings});

      expect(result['app'], 'hutatsu');
      expect(result['createdAt'], '2026-07-02T00:00:00.000Z');

      final bundles = result['bundles'] as Map;
      expect(bundles.containsKey('settings'), isTrue);
      expect(bundles.containsKey('sources'), isFalse);
      expect(bundles.containsKey('library'), isFalse);
    },
  );

  // 2. restore merges both codecs and returns correct RestoreReport
  test(
    'restore merges sources and settings codecs and returns correct RestoreReport',
    () async {
      final payload = service.build({
        BackupBundle.settings,
        BackupBundle.sources,
      });
      final report = await service.restore(payload, {
        BackupBundle.settings,
        BackupBundle.sources,
      });

      expect(fakeSources.mergeCalled, isTrue);
      expect(fakeSettings.mergeCalled, isTrue);
      expect(report.failures, ['boom']);
      expect(
        report.restored,
        containsAll([BackupBundle.settings, BackupBundle.sources]),
      );
    },
  );

  test('H2 smart refusal report is returned and shown as a failure',
      () async {
    fakeLibrary.report = const SmartImportReport(
      imported: 2,
      skippedInvalid: 3,
      skippedOverCap: 1,
    );
    final payload = service.build({BackupBundle.library});
    final report = await service.restore(payload, {BackupBundle.library});
    expect(report.smartCollections?.imported, 2);
    expect(report.smartCollections?.refused, 4);
    // Sentence-shaped failures are structured, not English strings
    // in failures, so the screen can localize them (isi ulang 26).
    expect(report.failures, isEmpty);
    expect(report.hasFailures, isTrue);
    expect(report.failedCount, 4);
  });

  test('restore log counts refused smart collections as failed', () async {
    fakeLibrary.report = const SmartImportReport(
      imported: 1,
      skippedInvalid: 2,
      skippedOverCap: 1,
    );
    final lines = <String>[];
    final previousDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) {
      if (message != null) lines.add(message);
    };
    addTearDown(() => debugPrint = previousDebugPrint);
    final payload = service.build({BackupBundle.library});
    final report = await service.restore(payload, {BackupBundle.library});
    expect(report.failedCount, 3);
    expect(
      lines,
      contains(contains('[backup] restore · library · 3 failed')),
    );
  });

  // 3. restore throws BackupFormatException for wrong app field
  test(
    'restore throws BackupFormatException when app field does not match',
    () async {
      await expectLater(
        service.restore(
          {'app': 'other', 'version': 1, 'bundles': {}},
          {BackupBundle.settings},
        ),
        throwsA(isA<BackupFormatException>()),
      );
    },
  );

  test('consumeAuthorization spends the one-shot flag (transfer gate)', () async {
    final service = BackupService(
      FakeSourcesBackup(),
      FakeLibraryBackup(),
      FakeSettingsBackup(),
      authorize: () async {},
    );
    await service.authorize();
    service.consumeAuthorization();
    expect(() => service.build({BackupBundle.library}), throwsStateError);
    // A fresh authorization still works exactly once.
    await service.authorize();
    expect(service.build({BackupBundle.library})['app'], 'hutatsu');
    expect(() => service.build({BackupBundle.library}), throwsStateError);
  });

  group('encrypted backup wiring', () {
    const open = EncryptedBackupContext(
      identityLoaded: true,
      incognito: false,
      userConfirmed: true,
    );

    test('export -> candidate -> exact pin restores; wrong pin does not',
        () async {
      final exported = await service.exportEncrypted(
        {BackupBundle.settings},
        password: 'correct horse battery',
        context: open,
      );
      expect(exported.sha256Hex, EncryptedBackup.sha256Hex(exported.bytes));
      expect(
        EncryptedBackup.looksLikeEncryptedEnvelope(exported.bytes),
        isTrue,
      );
      final candidate = await service.importEncryptedCandidate(
        exported.bytes,
        password: 'correct horse battery',
        context: open,
      );
      expect(fakeSettings.mergeCalled, isFalse);
      await expectLater(
        service.restoreEncryptedCandidate(
          candidate,
          {BackupBundle.settings},
          freshContext: open,
          userConfirmedSha256Hex: '0' * 64,
        ),
        throwsA(
          isA<EncryptedBackupException>().having(
            (e) => e.reason,
            'reason',
            EncryptedBackupReject.pinMismatch,
          ),
        ),
      );
      expect(fakeSettings.mergeCalled, isFalse);
      final report = await service.restoreEncryptedCandidate(
        candidate,
        {BackupBundle.settings},
        freshContext: open,
        userConfirmedSha256Hex: candidate.sha256Hex,
      );
      expect(report.restored, contains(BackupBundle.settings));
      expect(fakeSettings.mergedData, {'fake': 'settings'});
    });

    test('gate flip to incognito after decryption blocks apply', () async {
      final exported = await service.exportEncrypted(
        {BackupBundle.settings},
        password: 'correct horse battery',
        context: open,
      );
      final candidate = await service.importEncryptedCandidate(
        exported.bytes,
        password: 'correct horse battery',
        context: open,
      );
      await expectLater(
        service.restoreEncryptedCandidate(
          candidate,
          {BackupBundle.settings},
          freshContext: const EncryptedBackupContext(
            identityLoaded: true,
            incognito: true,
            userConfirmed: true,
          ),
          userConfirmedSha256Hex: candidate.sha256Hex,
        ),
        throwsA(
          isA<EncryptedBackupException>().having(
            (e) => e.reason,
            'reason',
            EncryptedBackupReject.incognito,
          ),
        ),
      );
      expect(fakeSettings.mergeCalled, isFalse);
    });

    test('closed gate export builds no payload', () async {
      await expectLater(
        service.exportEncrypted(
          {BackupBundle.settings},
          password: 'correct horse battery',
          context: const EncryptedBackupContext(),
        ),
        throwsA(isA<EncryptedBackupException>()),
      );
      expect(fakeSettings.buildCalled, isFalse);
    });

    test('credential fields stripped at source and counted', () async {
      fakeSettings.buildData = {
        'theme': 'dark',
        'api_token': 'should-not-travel',
        'nested': {'password': 'nope', 'volume': 3},
      };
      final exported = await service.exportEncrypted(
        {BackupBundle.settings},
        password: 'correct horse battery',
        context: open,
      );
      expect(exported.excludedCredentialFields, 2);
      final candidate = await service.importEncryptedCandidate(
        exported.bytes,
        password: 'correct horse battery',
        context: open,
      );
      final settings =
          (candidate.payload['bundles'] as Map)['settings'] as Map;
      expect(settings, {
        'theme': 'dark',
        'nested': {'volume': 3},
      });
    });

    test('wrong password candidate fails authentication', () async {
      final exported = await service.exportEncrypted(
        {BackupBundle.settings},
        password: 'correct horse battery',
        context: open,
      );
      await expectLater(
        service.importEncryptedCandidate(
          exported.bytes,
          password: 'wrong password here',
          context: open,
        ),
        throwsA(
          isA<EncryptedBackupException>().having(
            (e) => e.reason,
            'reason',
            EncryptedBackupReject.authenticationFailed,
          ),
        ),
      );
    });
  });
}
