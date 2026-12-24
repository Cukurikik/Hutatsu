// S118 jarum118: pair-tv _invoke cast mentah
// (jsonDecode(d) as Map) throw pada string JSON
// non-objek/invalid; approve tanpa catch _busy macet.
// Satu definisi pairInvokeDataOrEmpty fail-closed.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/auth/tv_pairing_service.dart';

void main() {
  group('jarum118 pair-tv invoke data cast mentah', () {
    test('string JSON non-objek/invalid jadi map kosong', () {
      for (final bad in ['[]', '42', '"x"', 'null', 'true', '{rusak', '']) {
        expect(pairInvokeDataOrEmpty(bad), isEmpty, reason: bad);
      }
      expect(pairInvokeDataOrEmpty(null), isEmpty);
      expect(pairInvokeDataOrEmpty(42), isEmpty);
      expect(pairInvokeDataOrEmpty(['x']), isEmpty);
    });

    test('payload sah utuh: Map dan string JSON objek', () {
      expect(pairInvokeDataOrEmpty({'ok': true, 'status': 'approved'}),
          {'ok': true, 'status': 'approved'});
      expect(
          pairInvokeDataOrEmpty('{"ok":true,"appSecret":"s1"}'),
          {'ok': true, 'appSecret': 's1'});
      // Kunci bukan-String dibuang, entri sah utuh.
      expect(pairInvokeDataOrEmpty({1: 'x', 'ok': true}), {'ok': true});
    });
  });
}
