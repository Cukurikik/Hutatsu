import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/inbox_log.dart';

/// Siklus124 RB4 durian: InboxLog.sanitize must strip invisible
/// format characters that can disguise an inbox row, not only
/// C0 controls and the bidi overrides it already covered.
void main() {
  group('siklus124 inbox sanitize invisible format', () {
    test('bidi/format marks between letters become a space', () {
      for (final cp in [
        0x061c, // Arabic Letter Mark (bidi)
        0x2060, // word joiner
        0x180e, // Mongolian vowel separator (format)
        0x00ad, // soft hyphen
        0x034f, // combining grapheme joiner
        0x206a, // deprecated format
        0x206f, // deprecated format
        0xfff9, // interlinear annotation anchor
        0xfffa, // interlinear annotation separator
        0xfffb, // interlinear annotation terminator
      ]) {
        expect(
          InboxLog.sanitize('A${String.fromCharCode(cp)}B'),
          'A B',
          reason: 'U+${cp.toRadixString(16).toUpperCase()}',
        );
      }
    });

    test('already-covered controls still become a space', () {
      expect(InboxLog.sanitize('A\u0007B'), 'A B');
      expect(InboxLog.sanitize('A\u202eB'), 'A B');
      expect(InboxLog.sanitize('A\u200bB'), 'A B');
    });

    test('legitimate text is preserved exactly', () {
      expect(InboxLog.sanitize('  Café — Show!  '), 'Café — Show!');
      expect(InboxLog.sanitize('عنوان الحلقة ٣'), 'عنوان الحلقة ٣');
      expect(InboxLog.sanitize('Show ❤️ Ep 1'), 'Show ❤️ Ep 1');
      expect(InboxLog.sanitize('A  \n\t B'), 'A B');
    });
  });
}
