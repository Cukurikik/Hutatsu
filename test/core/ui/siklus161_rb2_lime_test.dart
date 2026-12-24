// Siklus161: regional-indicator run ganjil (lone/triple) dulu
// mencetak posterHeroTag utuh di id dan surface; RI hanya bermakna
// berpasangan (flag), run ganjil korup dan tidak stabil dipasangkan
// card-detail. Pasangan/quad sah persis, NBSP sah tetap.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/motion_system.dart';

void main() {
  test('siklus161 odd regional-indicator run gets no hero tag', () {
    for (final bad in [
      'a\u{1F1E6}b',
      '\u{1F1E6}',
      'a\u{1F1E6}\u{1F1E7}\u{1F1E8}b',
      'rail\u{1F1FF}',
    ]) {
      expect(posterHeroTag(surface: 'rail', id: bad), isNull, reason: bad);
      expect(posterHeroTag(surface: bad, id: '42'), isNull, reason: bad);
    }
  });

  test('siklus161 flag pairs and plain identity stay exact', () {
    expect(
      posterHeroTag(surface: 'rail', id: 'a\u{1F1E6}\u{1F1E7}b'),
      'poster:rail:a\u{1F1E6}\u{1F1E7}b',
    );
    expect(
      posterHeroTag(
        surface: 'rail',
        id: 'a\u{1F1E6}\u{1F1E7}\u{1F1E8}\u{1F1E9}b',
      ),
      'poster:rail:a\u{1F1E6}\u{1F1E7}\u{1F1E8}\u{1F1E9}b',
    );
    expect(posterHeroTag(surface: 'rail', id: 'a\u00A0b'), 'poster:rail:a\u00A0b');
    expect(posterHeroTag(surface: 'rail', id: '42'), 'poster:rail:42');
  });
}
