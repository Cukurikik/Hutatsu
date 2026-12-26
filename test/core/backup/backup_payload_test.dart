import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/backup_payload.dart';

void main() {
  test('wrap then unwrap round-trips the selected bundles', () {
    final wrapped = wrapPayload(
      {BackupBundle.settings: {'k': 1}},
      createdAtIso: '2026-07-02T00:00:00Z',
    );
    expect(wrapped['app'], 'hutatsu');
    expect(wrapped['version'], 1);
    final out = unwrapPayload(wrapped);
    expect(out[BackupBundle.settings], {'k': 1});
    expect(out.containsKey(BackupBundle.library), isFalse);
  });

  test('unwrap rejects a foreign or newer payload', () {
    expect(() => unwrapPayload({'app': 'other', 'version': 1, 'bundles': {}}),
        throwsA(isA<BackupFormatException>()));
    expect(() => unwrapPayload({'app': 'hutatsu', 'version': 2, 'bundles': {}}),
        throwsA(isA<BackupFormatException>()));
  });

  test('decodeBackupBytes strips a UTF-8 BOM', () {
    final bytes = [0xEF, 0xBB, 0xBF, ...'{"app":"hutatsu"}'.codeUnits];
    expect(decodeBackupBytes(bytes), '{"app":"hutatsu"}');
  });

  test('unwrap accepts a string version, rejects garbage honestly', () {
    expect(
      unwrapPayload({'app': 'hutatsu', 'version': '1', 'bundles': {}}),
      isEmpty,
    );
    expect(
      () => unwrapPayload({'app': 'hutatsu', 'version': 'x', 'bundles': {}}),
      throwsA(isA<BackupFormatException>()),
    );
    expect(
      () => unwrapPayload({'app': 'hutatsu', 'version': '2', 'bundles': {}}),
      throwsA(isA<BackupFormatException>()),
    );
  });

  test('unwrap drops non-string bundle keys instead of throwing', () {
    final out = unwrapPayload({
      'app': 'hutatsu',
      'version': 1,
      'bundles': {
        'settings': {1: 'bad', 'k': 2},
      },
    });
    expect(out[BackupBundle.settings], {'k': 2});
  });
}
