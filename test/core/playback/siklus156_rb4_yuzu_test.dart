import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/skip_service.dart';

SkipInterval _iv(int startS, int endS, String type) => SkipInterval(
      start: Duration(seconds: startS),
      end: Duration(seconds: endS),
      type: type,
    );

void main() {
  group('siklus156 overlapping skip selection is latest-start', () {
    final recap = _iv(0, 90, 'recap');
    final op = _iv(80, 170, 'op');

    test('manual pill in a recap/op overlap does not depend on list order',
        () {
      const pos = Duration(seconds: 85);
      expect(manualSkipAt([recap, op], pos), same(op));
      expect(manualSkipAt([op, recap], pos), same(op));
      // Outside the overlap the containing segment still wins.
      expect(manualSkipAt([recap, op], const Duration(seconds: 50)),
          same(recap));
      expect(manualSkipAt([recap, op], const Duration(seconds: 95)),
          same(op));
      expect(manualSkipAt([recap, op], const Duration(seconds: 170)),
          isNull);
    });

    test('manual pill offers a segment contained in a longer one', () {
      final outer = _iv(90, 180, 'op');
      final inner = _iv(100, 120, 'recap');
      const pos = Duration(seconds: 110);
      expect(manualSkipAt([outer, inner], pos), same(inner));
      expect(manualSkipAt([inner, outer], pos), same(inner));
    });

    test('manual eligibility still applies before latest-start selection',
        () {
      final outer = _iv(90, 180, 'op');
      final inner = _iv(100, 120, 'recap');
      final unknown = _iv(100, 120, 'preview');
      // An unknown type never shadows the known interval behind it.
      expect(manualSkipAt([outer, unknown], const Duration(seconds: 110)),
          same(outer));
      // hideBeforeEnd drops the inner pill at its edge; the outer remains.
      expect(
        manualSkipAt([outer, inner], const Duration(seconds: 119),
            hideBeforeEnd: const Duration(seconds: 1)),
        same(outer),
      );
      expect(
        manualSkipAt([outer, inner], const Duration(milliseconds: 118999),
            hideBeforeEnd: const Duration(seconds: 1)),
        same(inner),
      );
      // Same start: list order is preserved exactly.
      final sameStart = _iv(80, 90, 'recap');
      expect(manualSkipAt([op, sameStart], const Duration(seconds: 85)),
          same(op));
      expect(manualSkipAt([sameStart, op], const Duration(seconds: 85)),
          same(sameStart));
    });

    test('auto-skip in a recap/op overlap does not depend on list order',
        () {
      const pos = Duration(seconds: 85);
      expect(
        autoSkipAt([recap, op], pos,
            op: true, ed: true, recap: true, fired: {}),
        same(op),
      );
      expect(
        autoSkipAt([op, recap], pos,
            op: true, ed: true, recap: true, fired: {}),
        same(op),
      );
      final outer = _iv(90, 180, 'op');
      final inner = _iv(100, 120, 'recap');
      expect(
        autoSkipAt([outer, inner], const Duration(seconds: 110),
            op: true, ed: true, recap: true, fired: {}),
        same(inner),
      );
    });

    test('auto eligibility still applies before latest-start selection', () {
      const pos = Duration(seconds: 85);
      // The latest-starting segment already fired: the recap may still fire.
      expect(
        autoSkipAt([recap, op], pos,
            op: true, ed: true, recap: true, fired: {80000}),
        same(recap),
      );
      expect(
        autoSkipAt([recap, op], pos,
            op: true, ed: true, recap: true, fired: {0, 80000}),
        isNull,
      );
      // Toggles still govern each side independently.
      expect(
        autoSkipAt([recap, op], pos,
            op: false, ed: true, recap: true, fired: {}),
        same(recap),
      );
      expect(
        autoSkipAt([recap, op], pos,
            op: true, ed: true, recap: false, fired: {}),
        same(op),
      );
      // The last-second guard drops the inner segment; the outer remains.
      final outer = _iv(90, 180, 'op');
      final inner = _iv(100, 120, 'recap');
      expect(
        autoSkipAt([outer, inner], const Duration(seconds: 119),
            op: true, ed: true, recap: true, fired: {}),
        same(outer),
      );
      expect(
        autoSkipAt([outer, inner], const Duration(seconds: 118),
            op: true, ed: true, recap: true, fired: {}),
        same(inner),
      );
    });
  });
}
