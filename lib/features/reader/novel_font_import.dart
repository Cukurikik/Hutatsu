// Validated novel font import (AY17).
//
// The novel reader only offered Inter / system serif / system. A
// first-class reader lets the user bring their own font file —
// including an OpenDyslexic copy they already have — but an
// unvalidated import fails silently: the subtitle import path
// accepts any non-empty bytes and forces a .ttf extension, so a
// renamed zip "adds" fine and then renders as the default forever
// with no explanation. This validator is the gate in front of that
// storage: only a structurally sound sfnt (TrueType/OpenType)
// within size bounds, whose table directory actually fits inside
// the file, gets through, and every rejection is named.
//
// No font is bought, downloaded or bundled here: the file is the
// user's own, picked on their device.
import 'dart:typed_data';

import '../../core/playback/font_family_name.dart';

/// Smallest plausible font file. Real faces are tens of KB at
/// least; anything under this is a stub or a renamed text file.
const int novelFontMinBytes = 512;

/// Largest import accepted. Variable CJK faces run ~10-16 MB;
/// beyond 20 MB it is not a reading font, it is a disk filler.
const int novelFontMaxBytes = 20 * 1024 * 1024;

enum NovelFontReject {
  badExtension,
  tooSmall,
  tooLarge,
  notSfnt,
  truncated,
  badFamily,
}

class NovelFontValidation {
  const NovelFontValidation.ok(this.family) : reject = null;
  const NovelFontValidation.rejected(this.reject) : family = null;

  /// Family name to register/select, from the font's own name
  /// table when readable, else the cleaned filename stem.
  final String? family;
  final NovelFontReject? reject;
  bool get ok => reject == null;
}

/// sfnt version tags Flutter's FontLoader can register: TrueType
/// (0x00010000, 'true', 'typ1') and CFF OpenType ('OTTO').
/// Collections ('ttcf') and web fonts ('wOFF'/'wOF2') are
/// deliberately not accepted — FontLoader cannot use them as a
/// single face, and accepting them would fail silently later.
bool _isSfntMagic(Uint8List b) {
  if (b[0] == 0 && b[1] == 1 && b[2] == 0 && b[3] == 0) return true;
  final tag = String.fromCharCodes(b.sublist(0, 4));
  return tag == 'OTTO' || tag == 'true' || tag == 'typ1';
}

String? _cleanFamily(String? raw) {
  if (raw == null) return null;
  final name = raw.trim();
  if (name.isEmpty || name.length > 64) return null;
  for (final rune in name.runes) {
    // Control characters, path separators and the ':' that joins
    // the 'custom:' pref prefix would corrupt the stored value.
    if (rune < 0x20 || rune == 0x7F || rune == 0x2F || rune == 0x5C ||
        rune == 0x3A) {
      return null;
    }
  }
  return name;
}

/// Validate [bytes] picked as [fileName] for novel reading.
/// Pure: no IO, no registration — storage stays with
/// SubtitleFontService, which this gate runs in front of.
NovelFontValidation validateNovelFontBytes(Uint8List bytes, String fileName) {
  final lower = fileName.toLowerCase();
  if (!lower.endsWith('.ttf') && !lower.endsWith('.otf')) {
    return const NovelFontValidation.rejected(NovelFontReject.badExtension);
  }
  if (bytes.length < novelFontMinBytes) {
    return const NovelFontValidation.rejected(NovelFontReject.tooSmall);
  }
  if (bytes.length > novelFontMaxBytes) {
    return const NovelFontValidation.rejected(NovelFontReject.tooLarge);
  }
  if (!_isSfntMagic(bytes)) {
    return const NovelFontValidation.rejected(NovelFontReject.notSfnt);
  }
  // Table directory: 12-byte header + 16 bytes per table record,
  // each record's (offset, length) must lie inside the file.
  // A directory pointing past EOF is a truncated download or a
  // crafted file; either way FontLoader would fail on it.
  final d = ByteData.sublistView(bytes);
  final numTables = d.getUint16(4);
  if (numTables == 0 || numTables > 64) {
    return const NovelFontValidation.rejected(NovelFontReject.truncated);
  }
  if (12 + numTables * 16 > bytes.length) {
    return const NovelFontValidation.rejected(NovelFontReject.truncated);
  }
  for (var i = 0; i < numTables; i++) {
    final rec = 12 + i * 16;
    final offset = d.getUint32(rec + 8);
    final length = d.getUint32(rec + 12);
    if (offset > bytes.length || length > bytes.length - offset) {
      return const NovelFontValidation.rejected(NovelFontReject.truncated);
    }
  }
  final stem = fileName
      .split(RegExp(r'[/\\]'))
      .last
      .replaceAll(RegExp(r'\.(ttf|otf)$', caseSensitive: false), '');
  final family = _cleanFamily(fontFamilyFromBytes(bytes)) ?? _cleanFamily(stem);
  if (family == null) {
    return const NovelFontValidation.rejected(NovelFontReject.badFamily);
  }
  return NovelFontValidation.ok(family);
}
