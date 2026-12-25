// Siklus143 RB4 yuzu: fontFamilyFromBytes must prefer the English
// family record over a localized one that happens to come first.
// The parser never read languageID, so a font whose name table lists
// e.g. a zh-CN (0x0804) or ja-JP (0x0411) typographic family before
// the en-US (0x0409) one reported the localized name: the picker,
// sub-font and the built-in duplicate check then used a name that
// does not match the English family the same file also carries.
// English wins inside each nameID tier, nameID 16 still beats 1, a
// localized-only font still reports its family, and the first
// English record still wins over later English variants.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/font_family_name.dart';

/// Minimal sfnt: header + one 'name' table record + name table holding
/// [records] as (platform, encoding, language, nameID, value). Values
/// are stored UTF-16BE, except platform 1 which is single bytes.
Uint8List _sfnt(List<(int, int, int, int, String)> records) {
  final storage = <int>[];
  final recBytes = <int>[];
  for (final (platform, encoding, language, nameId, value) in records) {
    final offset = storage.length;
    if (platform == 1) {
      storage.addAll(value.codeUnits);
    } else {
      for (final unit in value.codeUnits) {
        storage.addAll([(unit >> 8) & 0xFF, unit & 0xFF]);
      }
    }
    final len = storage.length - offset;
    recBytes.addAll([
      (platform >> 8) & 0xFF, platform & 0xFF,
      (encoding >> 8) & 0xFF, encoding & 0xFF,
      (language >> 8) & 0xFF, language & 0xFF,
      (nameId >> 8) & 0xFF, nameId & 0xFF,
      (len >> 8) & 0xFF, len & 0xFF,
      (offset >> 8) & 0xFF, offset & 0xFF,
    ]);
  }
  final nameTable = <int>[
    0, 0, // format
    (records.length >> 8) & 0xFF, records.length & 0xFF,
    ((6 + recBytes.length) >> 8) & 0xFF, (6 + recBytes.length) & 0xFF,
    ...recBytes,
    ...storage,
  ];
  const nameOffset = 12 + 16;
  return Uint8List.fromList([
    0, 1, 0, 0, // sfnt version
    0, 1, // numTables
    0, 0, 0, 0, 0, 0, // searchRange/entrySelector/rangeShift
    0x6E, 0x61, 0x6D, 0x65, // 'name'
    0, 0, 0, 0, // checksum
    (nameOffset >> 24) & 0xFF, (nameOffset >> 16) & 0xFF,
    (nameOffset >> 8) & 0xFF, nameOffset & 0xFF,
    (nameTable.length >> 24) & 0xFF, (nameTable.length >> 16) & 0xFF,
    (nameTable.length >> 8) & 0xFF, nameTable.length & 0xFF,
    ...nameTable,
  ]);
}

void main() {
  test('English family wins over an earlier localized record', () {
    expect(
      fontFamilyFromBytes(_sfnt([
        (3, 1, 0x0804, 16, 'Localized Typo'),
        (3, 1, 0x0409, 16, 'English Typo'),
      ])),
      'English Typo',
    );
    expect(
      fontFamilyFromBytes(_sfnt([
        (3, 1, 0x0411, 1, 'Localized Legacy'),
        (3, 1, 0x0409, 1, 'Legacy English'),
      ])),
      'Legacy English',
    );
    // Macintosh language 0 is English too.
    expect(
      fontFamilyFromBytes(_sfnt([
        (3, 1, 0x0804, 1, 'Localized Legacy'),
        (1, 0, 0, 1, 'Mac English'),
      ])),
      'Mac English',
    );
  });

  test('localized-only and tier order behave exactly as before', () {
    expect(
      fontFamilyFromBytes(_sfnt([(3, 1, 0x0804, 16, 'Only Localized')])),
      'Only Localized',
    );
    // nameID 16 still beats 1, even when only the legacy is English.
    expect(
      fontFamilyFromBytes(_sfnt([
        (3, 1, 0x0804, 16, 'Typo Localized'),
        (3, 1, 0x0409, 1, 'Legacy English'),
      ])),
      'Typo Localized',
    );
    // First English record wins over later English variants.
    expect(
      fontFamilyFromBytes(_sfnt([
        (3, 1, 0x0809, 16, 'British Family'),
        (3, 1, 0x0409, 16, 'American Family'),
      ])),
      'British Family',
    );
    expect(fontFamilyFromBytes(Uint8List(0)), isNull);
  });
}
