import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/backup_payload.dart';
import 'package:hutatsu/core/backup/hutatsu_backup_plugin.dart';

const _hashA =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _hashB =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

Map<String, dynamic> _doc() => {
      'schemaVersion': 1,
      'kind': 'backup',
      'runtime': 'declarative',
      'id': 'org.example.backup',
      'name': 'Example Backup',
      'version': '1.2.3',
      'capabilities': ['backup.export', 'backup.import'],
      'export': <String, dynamic>{
        'bundles': ['library', 'settings'],
        'format': 'hutatsuEncryptedV1',
        'maxBytes': 1048576,
        'suggestedFileName': 'my-backup.hutatsu-backup',
      },
      'import': <String, dynamic>{
        'bundles': ['library'],
        'format': 'hutatsuEncryptedV1',
        'maxBytes': 1048576,
      },
    };

List<int> _bytes([Map<String, dynamic>? doc]) =>
    utf8.encode(jsonEncode(doc ?? _doc()));

HutatsuBackupPluginContext _ctx({
  bool identityLoaded = true,
  bool kids = false,
  bool incognito = false,
  bool enabled = true,
  Set<HutatsuBackupPluginCapability> granted = const {
    HutatsuBackupPluginCapability.export,
    HutatsuBackupPluginCapability.import,
  },
}) =>
    HutatsuBackupPluginContext(
      identityLoaded: identityLoaded,
      isKidsProfile: kids,
      incognito: incognito,
      enabledForProfile: enabled,
      grantedCapabilities: granted,
    );

HutatsuBackupPluginPlan _plan() =>
    HutatsuBackupPlugin.prepare(_bytes(), _ctx()).value!;

HutatsuBackupPluginImportCandidate _candidate({
  Set<BackupBundle> bundles = const {BackupBundle.library},
  String formatWire = 'hutatsuEncryptedV1',
  String sha256 = _hashA,
  String expectedSha256 = _hashA,
  int sizeBytes = 4096,
  String fileName = 'restore.hutatsu-backup',
  bool dataApproved = true,
}) =>
    HutatsuBackupPluginImportCandidate(
      bundles: bundles,
      formatWire: formatWire,
      sha256: sha256,
      expectedSha256: expectedSha256,
      sizeBytes: sizeBytes,
      fileName: fileName,
      dataApproved: dataApproved,
    );

void main() {
  group('document gate', () {
    test('valid document prepares an immutable plan', () {
      final result = HutatsuBackupPlugin.prepare(_bytes(), _ctx());
      expect(result.isOk, isTrue);
      final plan = result.value!;
      expect(plan.exportPlan!.bundles,
          {BackupBundle.library, BackupBundle.settings});
      expect(plan.importPlan!.bundles, {BackupBundle.library});
      expect(() => plan.capabilities.clear(), throwsUnsupportedError);
      expect(() => plan.exportPlan!.bundles.clear(), throwsUnsupportedError);
    });

    test('closed default context rejects before parsing', () {
      final result = HutatsuBackupPlugin.prepare(
        utf8.encode('not json'),
        const HutatsuBackupPluginContext(),
      );
      expect(result.reject, HutatsuBackupPluginReject.identityNotLoaded);
    });

    test('kids, incognito and not-enabled reject', () {
      expect(HutatsuBackupPlugin.prepare(_bytes(), _ctx(kids: true)).reject,
          HutatsuBackupPluginReject.kidsProfile);
      expect(
          HutatsuBackupPlugin.prepare(_bytes(), _ctx(incognito: true)).reject,
          HutatsuBackupPluginReject.incognito);
      expect(
          HutatsuBackupPlugin.prepare(_bytes(), _ctx(enabled: false)).reject,
          HutatsuBackupPluginReject.notEnabledForProfile);
    });

    test('each capability needs its own explicit grant', () {
      final result = HutatsuBackupPlugin.prepare(
        _bytes(),
        _ctx(granted: const {HutatsuBackupPluginCapability.export}),
      );
      expect(result.reject, HutatsuBackupPluginReject.capabilityNotGranted);
    });

    test('non-declarative runtimes and foreign kinds reject', () {
      for (final runtime in ['dart', 'js', 'native']) {
        final doc = _doc()..['runtime'] = runtime;
        expect(HutatsuBackupPlugin.parse(_bytes(doc)).reject,
            HutatsuBackupPluginReject.badRuntime);
      }
      final doc = _doc()..['kind'] = 'sync';
      expect(HutatsuBackupPlugin.parse(_bytes(doc)).reject,
          HutatsuBackupPluginReject.badKind);
    });

    test('credential and network fields reject at any depth', () {
      final nested = _doc();
      (nested['export'] as Map<String, dynamic>)['apiKey'] = 'x';
      expect(HutatsuBackupPlugin.parse(_bytes(nested)).reject,
          HutatsuBackupPluginReject.credentialField);
      final url = _doc()..['downloadUrl'] = 'https://example.invalid/x';
      expect(HutatsuBackupPlugin.parse(_bytes(url)).reject,
          HutatsuBackupPluginReject.credentialField);
      final password = _doc();
      (password['import'] as Map<String, dynamic>)['backup_password'] = 'x';
      expect(HutatsuBackupPlugin.parse(_bytes(password)).reject,
          HutatsuBackupPluginReject.credentialField);
    });

    test('unknown fields, duplicate keys and oversize reject', () {
      final doc = _doc()..['surprise'] = true;
      expect(HutatsuBackupPlugin.parse(_bytes(doc)).reject,
          HutatsuBackupPluginReject.unknownField);
      final dup = utf8.encode(
          '{"schemaVersion":1,"schemaVersion":1,"kind":"backup"}');
      expect(HutatsuBackupPlugin.parse(dup).reject,
          HutatsuBackupPluginReject.duplicateKey);
      final big = List<int>.filled(
          HutatsuBackupPlugin.maxDocumentBytes + 1, 0x20);
      expect(HutatsuBackupPlugin.parse(big).reject,
          HutatsuBackupPluginReject.tooLarge);
      expect(HutatsuBackupPlugin.parse(const [0xFF, 0xFE]).reject,
          HutatsuBackupPluginReject.malformed);
    });

    test('plaintext and foreign formats reject', () {
      for (final format in ['plainJson', 'zip', 'hutatsuEncryptedV2', '']) {
        final doc = _doc();
        (doc['export'] as Map<String, dynamic>)['format'] = format;
        expect(HutatsuBackupPlugin.parse(_bytes(doc)).reject,
            HutatsuBackupPluginReject.badFormat);
      }
    });

    test('capability declaration must match use exactly', () {
      final bait = _doc()..remove('import');
      expect(HutatsuBackupPlugin.parse(_bytes(bait)).reject,
          HutatsuBackupPluginReject.capabilityMismatch);
      final silent = _doc()..['capabilities'] = ['backup.export'];
      expect(HutatsuBackupPlugin.parse(_bytes(silent)).reject,
          HutatsuBackupPluginReject.capabilityMismatch);
      final empty = _doc()
        ..remove('export')
        ..remove('import');
      expect(HutatsuBackupPlugin.parse(_bytes(empty)).reject,
          HutatsuBackupPluginReject.emptyPlan);
    });

    test('bad bundles and caps reject', () {
      for (final bundles in <List<String>>[
        <String>[],
        ['library', 'library'],
        ['credentials'],
        ['library', 'settings', 'sources', 'notifications', 'library'],
      ]) {
        final doc = _doc();
        (doc['export'] as Map<String, dynamic>)['bundles'] = bundles;
        expect(HutatsuBackupPlugin.parse(_bytes(doc)).reject,
            HutatsuBackupPluginReject.badBundles);
      }
      for (final cap in <Object?>[0, 31, 2097153, 1048576.5, '1048576', null]) {
        final doc = _doc();
        (doc['export'] as Map<String, dynamic>)['maxBytes'] = cap;
        expect(HutatsuBackupPlugin.parse(_bytes(doc)).reject,
            HutatsuBackupPluginReject.badMaxBytes);
      }
    });

    test('traversal or foreign suggested file names reject', () {
      for (final name in [
        '../evil.hutatsu-backup',
        '/tmp/evil.hutatsu-backup',
        r'C:\evil.hutatsu-backup',
        'sub/evil.hutatsu-backup',
        '.hidden.hutatsu-backup',
        'evil.json',
        'evil..hutatsu-backup',
        'evil.hutatsu-backup ',
      ]) {
        final doc = _doc();
        (doc['export'] as Map<String, dynamic>)['suggestedFileName'] = name;
        expect(HutatsuBackupPlugin.parse(_bytes(doc)).reject,
            HutatsuBackupPluginReject.badFileName,
            reason: name);
      }
    });

    test('explicit null operation rejects, oversized version rejects', () {
      final doc = _doc()..['export'] = null;
      expect(HutatsuBackupPlugin.parse(_bytes(doc)).reject,
          HutatsuBackupPluginReject.malformed);
      final version = _doc()..['version'] = '99999999999999999999.0.0';
      expect(HutatsuBackupPlugin.parse(_bytes(version)).reject,
          HutatsuBackupPluginReject.badVersion);
    });

    test('evaluate re-checks a fresh context', () {
      expect(HutatsuBackupPlugin.evaluate(_plan(), _ctx()), isNull);
      expect(HutatsuBackupPlugin.evaluate(_plan(), _ctx(kids: true)),
          HutatsuBackupPluginReject.kidsProfile);
      expect(
          HutatsuBackupPlugin.evaluate(
              _plan(),
              _ctx(granted: const {
                HutatsuBackupPluginCapability.import
              })),
          HutatsuBackupPluginReject.capabilityNotGranted);
    });
  });

  group('export', () {
    test('approved subset export validates', () {
      final result = HutatsuBackupPlugin.prepareExport(
        _plan(),
        _ctx(),
        const HutatsuBackupPluginExportRequest(
          bundles: {BackupBundle.library},
          dataApproved: true,
        ),
      );
      expect(result.isOk, isTrue);
      expect(result.value!.format,
          HutatsuBackupPluginFormat.hutatsuEncryptedV1);
      expect(result.value!.suggestedFileName, 'my-backup.hutatsu-backup');
    });

    test('data approval is required and checked first', () {
      final result = HutatsuBackupPlugin.prepareExport(
        _plan(),
        _ctx(),
        const HutatsuBackupPluginExportRequest(
          bundles: {BackupBundle.sources},
        ),
      );
      expect(result.reject, HutatsuBackupPluginReject.dataNotApproved);
    });

    test('undeclared or empty bundles reject', () {
      expect(
        HutatsuBackupPlugin.prepareExport(
          _plan(),
          _ctx(),
          const HutatsuBackupPluginExportRequest(
            bundles: {BackupBundle.sources},
            dataApproved: true,
          ),
        ).reject,
        HutatsuBackupPluginReject.bundleNotDeclared,
      );
      expect(
        HutatsuBackupPlugin.prepareExport(
          _plan(),
          _ctx(),
          const HutatsuBackupPluginExportRequest(dataApproved: true),
        ).reject,
        HutatsuBackupPluginReject.badBundles,
      );
    });

    test('export ack must match host blob exactly', () {
      final plan = _plan();
      final validated = HutatsuBackupPlugin.prepareExport(
        plan,
        _ctx(),
        const HutatsuBackupPluginExportRequest(
          bundles: {BackupBundle.library, BackupBundle.settings},
          dataApproved: true,
        ),
      ).value!;
      HutatsuBackupPluginAck ack({
        String operation = 'export',
        Set<BackupBundle> bundles = const {
          BackupBundle.library,
          BackupBundle.settings
        },
        String format = 'hutatsuEncryptedV1',
        String sha = _hashA,
        int size = 4096,
      }) =>
          HutatsuBackupPluginAck(
            operationWire: operation,
            bundles: bundles,
            formatWire: format,
            sha256: sha,
            sizeBytes: size,
          );
      expect(
          HutatsuBackupPlugin.validateExportAck(
              plan, _ctx(), validated, _hashA, 4096, ack()),
          isNull);
      for (final bad in [
        ack(operation: 'import'),
        ack(bundles: const {BackupBundle.library}),
        ack(format: 'plainJson'),
        ack(sha: _hashB),
        ack(size: 4097),
      ]) {
        expect(
            HutatsuBackupPlugin.validateExportAck(
                plan, _ctx(), validated, _hashA, 4096, bad),
            HutatsuBackupPluginReject.ackMismatch);
      }
      // Host blob itself outside the declared cap or unhashed.
      expect(
          HutatsuBackupPlugin.validateExportAck(
              plan, _ctx(), validated, _hashA, 1048577, ack(size: 1048577)),
          HutatsuBackupPluginReject.sizeOutOfRange);
      expect(
          HutatsuBackupPlugin.validateExportAck(
              plan, _ctx(), validated, 'XYZ', 4096, ack(sha: 'XYZ')),
          HutatsuBackupPluginReject.badHash);
      // Profile switch to Kids holds the ack.
      expect(
          HutatsuBackupPlugin.validateExportAck(
              plan, _ctx(kids: true), validated, _hashA, 4096, ack()),
          HutatsuBackupPluginReject.kidsProfile);
    });
  });

  group('import', () {
    test('pinned candidate validates', () {
      final result =
          HutatsuBackupPlugin.prepareImport(_plan(), _ctx(), _candidate());
      expect(result.isOk, isTrue);
      expect(result.value!.sha256, _hashA);
      expect(result.value!.fileName, 'restore.hutatsu-backup');
    });

    test('closed defaults and missing approval reject', () {
      expect(
        HutatsuBackupPlugin.prepareImport(
          _plan(),
          _ctx(),
          const HutatsuBackupPluginImportCandidate(),
        ).reject,
        HutatsuBackupPluginReject.dataNotApproved,
      );
      expect(
        HutatsuBackupPlugin.prepareImport(
                _plan(), _ctx(incognito: true), _candidate())
            .reject,
        HutatsuBackupPluginReject.incognito,
      );
      expect(
        HutatsuBackupPlugin.prepareImport(
          _plan(),
          _ctx(granted: const {HutatsuBackupPluginCapability.export}),
          _candidate(),
        ).reject,
        HutatsuBackupPluginReject.capabilityNotGranted,
      );
    });

    test('foreign format, undeclared bundle and traversal reject', () {
      expect(
          HutatsuBackupPlugin.prepareImport(
                  _plan(), _ctx(), _candidate(formatWire: 'zip'))
              .reject,
          HutatsuBackupPluginReject.badFormat);
      expect(
          HutatsuBackupPlugin.prepareImport(_plan(), _ctx(),
                  _candidate(bundles: const {BackupBundle.settings}))
              .reject,
          HutatsuBackupPluginReject.bundleNotDeclared);
      for (final name in [
        '../restore.hutatsu-backup',
        'a/b.hutatsu-backup',
        r'a\b.hutatsu-backup',
        'restore.json',
      ]) {
        expect(
            HutatsuBackupPlugin.prepareImport(
                    _plan(), _ctx(), _candidate(fileName: name))
                .reject,
            HutatsuBackupPluginReject.badFileName,
            reason: name);
      }
    });

    test('size cap and exact hash pin enforced', () {
      expect(
          HutatsuBackupPlugin.prepareImport(
                  _plan(), _ctx(), _candidate(sizeBytes: 31))
              .reject,
          HutatsuBackupPluginReject.sizeOutOfRange);
      expect(
          HutatsuBackupPlugin.prepareImport(
                  _plan(), _ctx(), _candidate(sizeBytes: 1048577))
              .reject,
          HutatsuBackupPluginReject.sizeOutOfRange);
      expect(
          HutatsuBackupPlugin.prepareImport(
                  _plan(), _ctx(), _candidate(expectedSha256: ''))
              .reject,
          HutatsuBackupPluginReject.badHash);
      expect(
          HutatsuBackupPlugin.prepareImport(
                  _plan(),
                  _ctx(),
                  _candidate(sha256: _hashA.toUpperCase(),
                      expectedSha256: _hashA.toUpperCase()))
              .reject,
          HutatsuBackupPluginReject.badHash);
      expect(
          HutatsuBackupPlugin.prepareImport(
                  _plan(), _ctx(), _candidate(expectedSha256: _hashB))
              .reject,
          HutatsuBackupPluginReject.hashMismatch);
    });

    test('import ack must match validated import exactly', () {
      final plan = _plan();
      final validated =
          HutatsuBackupPlugin.prepareImport(plan, _ctx(), _candidate())
              .value!;
      const good = HutatsuBackupPluginAck(
        operationWire: 'import',
        bundles: {BackupBundle.library},
        formatWire: 'hutatsuEncryptedV1',
        sha256: _hashA,
        sizeBytes: 4096,
      );
      expect(
          HutatsuBackupPlugin.validateImportAck(
              plan, _ctx(), validated, good),
          isNull);
      const bad = HutatsuBackupPluginAck(
        operationWire: 'import',
        bundles: {BackupBundle.library},
        formatWire: 'hutatsuEncryptedV1',
        sha256: _hashB,
        sizeBytes: 4096,
      );
      expect(
          HutatsuBackupPlugin.validateImportAck(
              plan, _ctx(), validated, bad),
          HutatsuBackupPluginReject.ackMismatch);
      expect(
          HutatsuBackupPlugin.validateImportAck(
              plan, _ctx(identityLoaded: false), validated, good),
          HutatsuBackupPluginReject.identityNotLoaded);
    });


    test('adversarial probes: escaped credential key, stray fields', () {
      final escaped = utf8.encode(jsonEncode(_doc()).replaceFirst(
          '"maxBytes":1048576', '"\\u0070assword":"x","maxBytes":1048576'));
      expect(HutatsuBackupPlugin.parse(escaped).reject,
          HutatsuBackupPluginReject.credentialField);
      final stray = _doc();
      (stray['import'] as Map<String, dynamic>)['suggestedFileName'] =
          'x.hutatsu-backup';
      expect(HutatsuBackupPlugin.parse(_bytes(stray)).reject,
          HutatsuBackupPluginReject.unknownField);
      expect(
          HutatsuBackupPlugin.prepareImport(
                  _plan(), _ctx(), _candidate(bundles: const {}))
              .reject,
          HutatsuBackupPluginReject.badBundles);
      expect(HutatsuBackupPlugin.parse(utf8.encode('[]')).reject,
          HutatsuBackupPluginReject.malformed);
      expect(HutatsuBackupPlugin.parse(utf8.encode('{}')).reject,
          HutatsuBackupPluginReject.badSchemaVersion);
    });

    test('import-only document cannot export', () {
      final doc = _doc()
        ..remove('export')
        ..['capabilities'] = ['backup.import'];
      final plan = HutatsuBackupPlugin.prepare(_bytes(doc), _ctx()).value!;
      expect(
        HutatsuBackupPlugin.prepareExport(
          plan,
          _ctx(),
          const HutatsuBackupPluginExportRequest(
            bundles: {BackupBundle.library},
            dataApproved: true,
          ),
        ).reject,
        HutatsuBackupPluginReject.capabilityNotDeclared,
      );
    });
  });
}
