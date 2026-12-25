// Siklus142 RB4 yuzu: fontFamilyFromBytes must read the family from
// platform 0 encoding 0/1/2 name records (Unicode 1.0 / 1.1 /
// ISO 10646). Those encodings are UTF-16BE exactly like the platform 0
// encoding 3/4 records siklus139 already reads, but the parser skipped
// them, so a font whose name table carries only an older Unicode record
// returned null and addCustomFont fell back to the filename stem;
// libass matches sub-font against the family inside the file, so the
// stem never matches and subtitles silently render in the default
// font. Existing records keep their exact behaviour: nameID 16
// preferred over 1, first record wins.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/font_family_name.dart';

/// Minimal sfnt: header + one 'name' table record + name table holding
/// [records] as (platform, encoding, nameID, value). Values are stored
/// UTF-16BE, except platform 1 which is stored as single bytes.
Uint8List _sfnt(List<(int, int, int, String)> records) {
  final storage = <int>[];
  final recBytes = <int>[];
  for (final (platform, encoding, nameId, value) in records) {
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
      0x04, 0x09, // language en-US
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
  test('platform 0 encoding 0/1/2 family records are read', () {
    expect(fontFamilyFromBytes(_sfnt([(0, 0, 16, 'Unicode One') ])),
        'Unicode One');
    expect(fontFamilyFromBytes(_sfnt([(0, 1, 1, 'Unicode Eleven')])),
        'Unicode Eleven');
    expect(fontFamilyFromBytes(_sfnt([(0, 2, 16, 'ISO Family')])),
        'ISO Family');
  });

  test('existing records behave exactly as before', () {
    expect(fontFamilyFromBytes(_sfnt([(0, 3, 16, 'Unicode BMP')])),
        'Unicode BMP');
    expect(fontFamilyFromBytes(_sfnt([(3, 1, 1, 'Windows BMP')])),
        'Windows BMP');
    expect(fontFamilyFromBytes(_sfnt([(1, 0, 1, 'Mac Roman')])), 'Mac Roman');
    // nameID 16 still wins over 1, whichever encoding carries it.
    expect(
      fontFamilyFromBytes(_sfnt([(0, 0, 1, 'Legacy'), (0, 2, 16, 'Typo')])),
      'Typo',
    );
    expect(fontFamilyFromBytes(Uint8List(0)), isNull);
  });
}
