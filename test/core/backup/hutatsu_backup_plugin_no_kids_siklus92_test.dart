import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/hutatsu_backup_plugin.dart';

void main() {
  test('siklus92 seam backup plugin bebas gate Kids', () {
    final source =
        File('lib/core/backup/hutatsu_backup_plugin.dart').readAsStringSync();
    expect(source.contains('Kids'), isFalse);
    expect(source.contains('isKids'), isFalse);
    expect(source.contains('kidsProfile'), isFalse);
  });

  test('siklus92 konteks terbuka tanpa isKidsProfile lolos prepare', () {
    final doc = {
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
    const context = HutatsuBackupPluginContext(
      identityLoaded: true,
      incognito: false,
      enabledForProfile: true,
      grantedCapabilities: {
        HutatsuBackupPluginCapability.export,
        HutatsuBackupPluginCapability.import,
      },
    );
    final result =
        HutatsuBackupPlugin.prepare(utf8.encode(jsonEncode(doc)), context);
    expect(result.isOk, isTrue, reason: '${result.reject}');
    // Incognito/identity/enabled tetap fail-closed.
    expect(
      HutatsuBackupPlugin.evaluate(
        result.value!,
        const HutatsuBackupPluginContext(
          identityLoaded: true,
          incognito: true,
          enabledForProfile: true,
          grantedCapabilities: {
            HutatsuBackupPluginCapability.export,
            HutatsuBackupPluginCapability.import,
          },
        ),
      ),
      HutatsuBackupPluginReject.incognito,
    );
    expect(
      HutatsuBackupPlugin.evaluate(
          result.value!, const HutatsuBackupPluginContext()),
      HutatsuBackupPluginReject.identityNotLoaded,
    );
  });
}
