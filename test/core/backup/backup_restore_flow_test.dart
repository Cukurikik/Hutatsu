// P0 RB5 isi ulang 2 (box1): backup/restore local real flow —
// export -> wipe -> import -> data back, with honest errors.
// Real Hive boxes + real SettingsBackup + verified file write;
// only sources/library are fakes (their own suites cover them).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/backup_file.dart';
import 'package:hutatsu/core/backup/backup_payload.dart';
import 'package:hutatsu/core/backup/backup_service.dart';
import 'package:hutatsu/core/backup/library_backup.dart';
import 'package:hutatsu/core/backup/settings_backup.dart';
import 'package:hutatsu/core/backup/sources_backup.dart';
import 'package:hutatsu/core/collections/smart_collection_store.dart';
import 'package:hutatsu/core/download/offline_file_store.dart';

class _FakeSources implements SourcesBackup {
  @override
  Map<String, dynamic> build() => {'fake': 'sources'};
  @override
  Future<List<String>> merge(Map<String, dynamic> data) async => [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeLibrary implements LibraryBackup {
  bool merged = false;
  @override
  Map<String, dynamic> build() => {'fake': 'library'};
  @override
  Future<SmartImportReport> merge(Map<String, dynamic> data) async {
    merged = true;
    return const SmartImportReport();
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _ThrowingSettings implements SettingsBackup {
  @override
  Map<String, dynamic> build() => {'fake': 'settings'};
  @override
  Future<void> merge(Map<String, dynamic> data) async =>
      throw StateError('disk gone');
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('backup_flow');
    Hive.init(dir.path);
    await Hive.openBox<dynamic>('app_prefs');
    await Hive.openBox<dynamic>('playback_prefs');
  });

  tearDown(() async {
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test('export -> wipe -> import -> settings data is back', () async {
    final app = Hive.box<dynamic>('app_prefs');
    final playback = Hive.box<dynamic>('playback_prefs');
    await app.put('rb5_marker', 'torii');
    await playback.put('rb5_speed', 1.5);

    final service = BackupService(
      _FakeSources(),
      _FakeLibrary(),
      SettingsBackup(),
    );
    final payload = service.build({BackupBundle.settings});
    final bytes = utf8.encode(jsonEncode(payload));
    final file = File('${dir.path}/hutatsu-backup-test.json');
    final written = await writeOfflineFileVerified(file, bytes);
    expect(written, bytes.length);

    // Wipe: the data is really gone before import.
    await app.clear();
    await playback.clear();
    expect(app.get('rb5_marker'), isNull);
    expect(playback.get('rb5_speed'), isNull);

    final readBack = await file.readAsBytes();
    final parsed = parseBackupJson(utf8.decode(readBack));
    final report = await service.restore(parsed, {BackupBundle.settings});

    expect(report.restored, {BackupBundle.settings});
    expect(report.failures, isEmpty);
    expect(app.get('rb5_marker'), 'torii');
    expect(playback.get('rb5_speed'), 1.5);
  });

  test('one bundle failing does not abort or misreport the rest', () async {
    final library = _FakeLibrary();
    final service = BackupService(
      _FakeSources(),
      library,
      _ThrowingSettings(),
    );
    final payload = service.build(
      {BackupBundle.library, BackupBundle.settings},
    );
    final report = await service.restore(
      payload,
      {BackupBundle.library, BackupBundle.settings},
    );
    expect(library.merged, isTrue);
    expect(report.restored, {BackupBundle.library});
    expect(report.failures, hasLength(1));
    expect(report.failures.single, contains('settings'));
  });

  test('selected bundle missing from file is named, not silent', () async {
    final service = BackupService(
      _FakeSources(),
      _FakeLibrary(),
      SettingsBackup(),
    );
    final payload = service.build({BackupBundle.settings});
    final report = await service.restore(payload, {BackupBundle.library});
    expect(report.restored, isEmpty);
    expect(report.failures.single, contains('library'));
    expect(report.failures.single, contains('not present'));
  });

  test('empty selection restores nothing and says so', () async {
    final service = BackupService(
      _FakeSources(),
      _FakeLibrary(),
      SettingsBackup(),
    );
    final payload = service.build({BackupBundle.settings});
    final report = await service.restore(payload, {});
    expect(report.restored, isEmpty);
    expect(report.failures.single, contains('nothing was restored'));
  });

  test('corrupt backup file is an honest FormatException', () {
    expect(() => parseBackupJson('{"app":'), throwsFormatException);
    expect(() => parseBackupJson('[1,2,3]'), throwsFormatException);
  });
}
