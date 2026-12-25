import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/export/epub_writer.dart';

/// Siklus266: a non-finite chapter number (NaN/Infinity riding in on
/// Episode.number) must not kill the whole EPUB export. Infinity equals
/// its own roundToDouble, so the old code reached toInt() and threw
/// "Infinity or NaN toInt"; NaN slipped past and baked "Chapter NaN:"
/// into the book. Non-finite is unnumbered, exactly like null.
void main() {
  group('chapterTitle non-finite number siklus266', () {
    test('non-finite number leaves the title alone, never throws', () {
      for (final n in [double.nan, double.infinity, double.negativeInfinity]) {
        expect(
          EpubWriter.chapterTitle('The Battle', n, includeNumber: true),
          'The Battle',
          reason: '$n is unnumbered like null',
        );
      }
    });

    test('finite and null numbers are unchanged', () {
      expect(
        EpubWriter.chapterTitle('The Battle', 4.5, includeNumber: true),
        'Chapter 4.5: The Battle',
      );
      expect(
        EpubWriter.chapterTitle('The Battle', 4.0, includeNumber: true),
        'Chapter 4: The Battle',
      );
      expect(
        EpubWriter.chapterTitle('The Battle', 7, includeNumber: true),
        'Chapter 7: The Battle',
      );
      expect(
        EpubWriter.chapterTitle('Chapter 4: X', 4.0, includeNumber: true),
        'Chapter 4: X',
      );
      expect(
        EpubWriter.chapterTitle('The Battle', null, includeNumber: true),
        'The Battle',
      );
      expect(
        EpubWriter.chapterTitle('The Battle', 4.0, includeNumber: false),
        'The Battle',
      );
    });
  });
}
