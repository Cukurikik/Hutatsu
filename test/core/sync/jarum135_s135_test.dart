import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

Map<String, Object?> base() => {
      'collection': 'mylist',
      'item_id': 'item-1',
      'local_payload': {'title': 'Local'},
      'local_deleted': false,
      'server_payload': {'title': 'Server'},
      'server_version': 7,
      'server_seq': 42,
      'server_deleted': false,
      'error': 'base_version_conflict',
      'detected_at_ms': 123456,
    };

void main() {
  group('jarum135 SyncConflict.fromJson numerik mistyped tidak throw', () {
    test('string/bool/list pada field numerik degradasi ke 0, sisa utuh', () {
      for (final bad in <Object?>['7', true, [7], {'v': 7}]) {
        final c = SyncConflict.fromJson({
          ...base(),
          'server_version': bad,
          'server_seq': bad,
          'detected_at_ms': bad,
        });
        expect(c, isNotNull, reason: 'bad=$bad');
        expect(c!.serverVersion, 0, reason: 'bad=$bad');
        expect(c.serverSeq, 0, reason: 'bad=$bad');
        expect(c.detectedAtMs, 0, reason: 'bad=$bad');
        expect(c.collection, 'mylist');
        expect(c.itemId, 'item-1');
        expect(c.serverPayload, {'title': 'Server'});
        expect(c.error, 'base_version_conflict');
      }
    });

    test('non-finite degradasi ke 0 sama seperti absen', () {
      for (final bad in [double.infinity, double.negativeInfinity, double.nan]) {
        final c = SyncConflict.fromJson({
          ...base(),
          'server_version': bad,
          'server_seq': bad,
          'detected_at_ms': bad,
        });
        expect(c, isNotNull, reason: 'bad=$bad');
        expect(c!.serverVersion, 0, reason: 'bad=$bad');
        expect(c.serverSeq, 0, reason: 'bad=$bad');
        expect(c.detectedAtMs, 0, reason: 'bad=$bad');
      }
      final absent = SyncConflict.fromJson({
        'collection': 'mylist',
        'item_id': 'item-1',
      });
      expect(absent!.serverVersion, 0);
      expect(absent.serverSeq, 0);
      expect(absent.detectedAtMs, 0);
    });

    test('nilai sah utuh', () {
      final c = SyncConflict.fromJson(base());
      expect(c!.serverVersion, 7);
      expect(c.serverSeq, 42);
      expect(c.detectedAtMs, 123456);
      final d = SyncConflict.fromJson({
        ...base(),
        'server_version': 7.9,
        'server_seq': 42.0,
        'detected_at_ms': 123456.0,
      });
      expect(d!.serverVersion, 7);
      expect(d.serverSeq, 42);
      expect(d.detectedAtMs, 123456);
    });
  });
}
