// Siklus140 RB4 yuzu: fontFamilyFromBytes must read the family from a
// TrueType Collection ('ttcf'). SubtitleFontService already accepts the
// ttcf magic and addCustomFont copies the picked bytes as-is, but the
// family parser only understood a plain sfnt directory, so a collection
// font (the usual packaging for CJK faces) returned null and the caller
// fell back to the filename stem; libass matches sub-font against the
// family inside the file, so the stem never matches and subtitles
// silently render in the default font. Plain sfnt files keep their
// exact behaviour: nameID 16 preferred over 1, first record wins.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/font_family_name.dart';

/// Minimal sfnt whose table offsets are absolute from [base] (0 for a
/// plain font, the first-font offset inside a collection). One 'name'
/// table holding [records] as (platform, encoding, nameID, value),
/// stored UTF-16BE except platform 1 single bytes.
Uint8List _sfnt(List<(int, int, int, String)> records, {int base = 0}) {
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
  final nameOffset = base + 12 + 16;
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

/// One-font TrueType Collection wrapping [_sfnt] at offset 16.
Uint8List _ttc(List<(int, int, int, String)> records) {
  return Uint8List.fromList([
    0x74, 0x74, 0x63, 0x66, // 'ttcf'
    0, 1, 0, 0, // version 1.0
    0, 0, 0, 1, // numFonts
    0, 0, 0, 16, // offsetTable[0]
    ..._sfnt(records, base: 16),
  ]);
}

void main() {
  test('collection family record is read from the first font', () {
    expect(fontFamilyFromBytes(_ttc([(3, 1, 16, 'Noto Sans CJK JP')])),
        'Noto Sans CJK JP');
    expect(fontFamilyFromBytes(_ttc([(3, 1, 1, 'Legacy Collection')])),
        'Legacy Collection');
  });

  test('collection keeps nameID 16 over 1 and Unicode records', () {
    expect(
      fontFamilyFromBytes(
          _ttc([(3, 1, 1, 'Legacy'), (0, 4, 16, 'Typo Collection')])),
      'Typo Collection',
    );
  });

  test('malformed collection returns null, plain sfnt unchanged', () {
    final empty = Uint8List.fromList([
      0x74, 0x74, 0x63, 0x66, 0, 1, 0, 0, 0, 0, 0, 0, // numFonts 0
    ]);
    expect(fontFamilyFromBytes(empty), isNull);
    final dangling = Uint8List.fromList([
      0x74, 0x74, 0x63, 0x66, 0, 1, 0, 0, 0, 0, 0, 1, 0x7F, 0xFF, 0xFF, 0xFF,
    ]);
    expect(fontFamilyFromBytes(dangling), isNull);
    expect(fontFamilyFromBytes(_sfnt([(3, 1, 16, 'Plain Face')])),
        'Plain Face');
    expect(fontFamilyFromBytes(Uint8List(0)), isNull);
  });
}
