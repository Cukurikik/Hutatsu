import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/music_library_store.dart';

Map<String, dynamic> _base() => {
  'extensionKey': 'ext1',
  'id': 't1',
  'title': 'Lagu',
  'artists': ['A'],
  'durationMs': 180000,
  'savedAtMs': 1700000000000,
};

void main() {
  test('non-finite durationMs/savedAtMs degrade per-field', () {
    for (final bad in [double.infinity, double.negativeInfinity, double.nan]) {
      final dur = MusicTrackRef.fromJson(_base()..['durationMs'] = bad);
      expect(dur, isNotNull);
      expect(dur!.durationMs, isNull);
      expect(dur.savedAtMs, 1700000000000);
      expect(dur.title, 'Lagu');

      final saved = MusicTrackRef.fromJson(_base()..['savedAtMs'] = bad);
      expect(saved, isNotNull);
      expect(saved!.durationMs, 180000);
      expect(saved.savedAtMs, 0);
    }
  });

  test('finite and absent values parse exactly as before', () {
    final control = MusicTrackRef.fromJson(_base());
    expect(control!.durationMs, 180000);
    expect(control.savedAtMs, 1700000000000);

    final frac = MusicTrackRef.fromJson(
      _base()
        ..['durationMs'] = 180000.9
        ..['savedAtMs'] = 1700000000000.9,
    );
    expect(frac!.durationMs, 180000);
    expect(frac.savedAtMs, 1700000000000);

    final neg = MusicTrackRef.fromJson(_base()..['durationMs'] = -5);
    expect(neg!.durationMs, -5);

    final absent = MusicTrackRef.fromJson(
      _base()
        ..remove('durationMs')
        ..remove('savedAtMs'),
    );
    expect(absent!.durationMs, isNull);
    expect(absent.savedAtMs, 0);

    final junk = MusicTrackRef.fromJson(
      _base()
        ..['durationMs'] = 'x'
        ..['savedAtMs'] = 'x',
    );
    expect(junk!.durationMs, isNull);
    expect(junk.savedAtMs, 0);
  });
}
