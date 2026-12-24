import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/auth/tv_pairing_service.dart';

void main() {
  group('jarum115 tv pairing poll cast mentah', () {
    test('trackerBlob bukan-String jadi null, appSecret sah utuh', () {
      for (final bad in [123, true, {'b': 'x'}, ['x']]) {
        final r = pairPollFromData({
          'ok': true,
          'status': 'approved',
          'appSecret': 'secret-1',
          'trackerBlob': bad,
        });
        expect(r.approved, isTrue);
        expect(r.appSecret, 'secret-1');
        expect(r.trackerBlob, isNull);
      }
    });

    test('appSecret bukan-String/kosong jadi null, trackerBlob sah utuh',
        () {
      for (final bad in [123, true, '', '   ', null]) {
        final r = pairPollFromData({
          'ok': true,
          'status': 'approved',
          'appSecret': bad,
          'trackerBlob': 'blob-1',
        });
        expect(r.approved, isTrue);
        expect(r.appSecret, isNull);
        expect(r.trackerBlob, 'blob-1');
      }
    });

    test('payload sah utuh ter-trim, pending/expired utuh', () {
      final ok = pairPollFromData({
        'ok': true,
        'status': 'approved',
        'appSecret': '  secret-1  ',
        'trackerBlob': '  blob-1  ',
      });
      expect(ok.appSecret, 'secret-1');
      expect(ok.trackerBlob, 'blob-1');
      expect(pairPollFromData({'ok': true, 'status': 'pending'}).approved,
          isFalse);
      expect(pairPollFromData({'error': 'expired'}).expired, isTrue);
      expect(pairPollFromData(const {}).approved, isFalse);
    });
  });
}
