import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
import 'package:hutatsu/features/reader/novel_font_import.dart';
import 'package:hutatsu/features/reader/novel_reader_text.dart';
import 'package:hutatsu/features/reader/novel_reader_theme.dart';
import 'package:hutatsu/features/reader/novel_reader_settings_sheet.dart';
import 'package:hutatsu/features/reader/novel_toc.dart';

/// Minimal sfnt: header + one table record pointing inside the file,
/// padded past the minimum size. No name table, so the family must
/// come from the filename stem.
Uint8List fakeSfnt({List<int> magic = const [0, 1, 0, 0], int size = 1024}) {
  final b = Uint8List(size);
  b.setRange(0, 4, magic);
  final d = ByteData.sublistView(b);
  d.setUint16(4, 1); // numTables
  b.setRange(12, 16, 'head'.codeUnits);
  d.setUint32(20, 28); // table offset
  d.setUint32(24, 54); // table length, 28+54 <= size
  return b;
}

void main() {
  group('AY17 validateNovelFontBytes', () {
    test('accepts TrueType and OTTO, family from stem', () {
      final ttf = validateNovelFontBytes(fakeSfnt(), 'OpenDyslexic-Regular.ttf');
      expect(ttf.ok, isTrue);
      expect(ttf.family, 'OpenDyslexic-Regular');
      final otf = validateNovelFontBytes(
        fakeSfnt(magic: 'OTTO'.codeUnits),
        'My Serif.otf',
      );
      expect(otf.ok, isTrue);
      expect(otf.family, 'My Serif');
    });

    test('rejects garbage, collections, woff, wrong ext, tiny, huge', () {
      expect(
        validateNovelFontBytes(
          Uint8List.fromList(List.filled(1024, 65)),
          'x.ttf',
        ).reject,
        NovelFontReject.notSfnt,
      );
      expect(
        validateNovelFontBytes(fakeSfnt(magic: 'ttcf'.codeUnits), 'x.ttf')
            .reject,
        NovelFontReject.notSfnt,
      );
      expect(
        validateNovelFontBytes(fakeSfnt(magic: 'wOF2'.codeUnits), 'x.ttf')
            .reject,
        NovelFontReject.notSfnt,
      );
      expect(
        validateNovelFontBytes(fakeSfnt(), 'x.zip').reject,
        NovelFontReject.badExtension,
      );
      expect(
        validateNovelFontBytes(fakeSfnt(size: 64), 'x.ttf').reject,
        NovelFontReject.tooSmall,
      );
      expect(
        validateNovelFontBytes(
          fakeSfnt(size: novelFontMaxBytes + 1),
          'x.ttf',
        ).reject,
        NovelFontReject.tooLarge,
      );
    });

    test('rejects table directory pointing outside the file', () {
      final b = fakeSfnt();
      ByteData.sublistView(b).setUint32(20, 100000); // offset beyond EOF
      expect(
        validateNovelFontBytes(b, 'x.ttf').reject,
        NovelFontReject.truncated,
      );
      final c = fakeSfnt();
      ByteData.sublistView(c).setUint16(4, 0); // no tables
      expect(
        validateNovelFontBytes(c, 'x.ttf').reject,
        NovelFontReject.truncated,
      );
    });

    test('rejects unusable family names', () {
      expect(
        validateNovelFontBytes(fakeSfnt(), '.ttf').reject,
        NovelFontReject.badFamily,
      );
      expect(
        validateNovelFontBytes(fakeSfnt(), '${'a' * 80}.ttf').reject,
        NovelFontReject.badFamily,
      );
    });
  });

  group('AY17 novelFontFamily custom', () {
    test('custom family passes through, junk falls back to Inter', () {
      expect(novelFontFamily('custom:OpenDyslexic'), 'OpenDyslexic');
      expect(novelFontFamily('custom:'), 'Inter');
      expect(novelFontFamily('custom:  '), 'Inter');
      expect(novelFontFamily('serif'), 'serif');
      expect(novelFontFamily('system'), isNull);
      expect(novelFontFamily('inter'), 'Inter');
    });
  });

  group('AY17 custom theme contrast', () {
    test('contrastRatio black/white is 21, same colour is 1', () {
      expect(contrastRatio(Colors.black, Colors.white), closeTo(21, 0.1));
      expect(contrastRatio(Colors.white, Colors.white), closeTo(1, 0.001));
    });

    test('custom pair used only when readable, else dark fallback', () {
      final ok = novelReaderTheme(
        'custom',
        customBg: const Color(0xFF1E2A38),
        customText: const Color(0xFFE8E0C8),
      );
      expect(ok.bg, const Color(0xFF1E2A38));
      expect(ok.text, const Color(0xFFE8E0C8));
      final bad = novelReaderTheme(
        'custom',
        customBg: const Color(0xFF777777),
        customText: const Color(0xFF888888),
      );
      expect(bad.bg, novelReaderTheme('dark').bg);
      // Presets unchanged.
      expect(novelReaderTheme('sepia').bg, const Color(0xFFF0E6D2));
    });

    test('every curated custom pair clears AA', () {
      for (final pair in novelCustomThemePairs) {
        expect(
          contrastRatio(Color(pair.$1), Color(pair.$2)),
          greaterThanOrEqualTo(4.5),
          reason: 'pair $pair',
        );
      }
    });

    test('prefs round-trip custom colours', () async {
      final dir = await Directory.systemTemp.createTemp('ay17_prefs');
      Hive.init(dir.path);
      try {
        await ReaderPrefs.init();
        final p = ReaderPrefs();
        expect(contrastRatio(Color(p.novelCustomBgArgb),
            Color(p.novelCustomTextArgb)), greaterThanOrEqualTo(4.5));
        await p.setNovelCustomTheme(0xFF102010, 0xFFD8F0D8);
        expect(p.novelCustomBgArgb, 0xFF102010);
        expect(p.novelCustomTextArgb, 0xFFD8F0D8);
      } finally {
        await Hive.close();
        await dir.delete(recursive: true);
      }
    });
  });

  group('AY17 novel TOC search + fast-scrub', () {
    final titles = [
      for (var i = 1; i <= 3000; i++)
        i == 2718 ? 'Café of the Dragon' : 'Chapter $i: The Road',
    ];
    final numbers = [for (var i = 1; i <= 3000; i++) i.toDouble()];

    test('empty query is every chapter, folded title search hits', () {
      expect(filterChapterIndices(titles, numbers, '').length, 3000);
      expect(filterChapterIndices(titles, numbers, 'cafe dragon'), [2717]);
      expect(filterChapterIndices(titles, numbers, 'CAFÉ'), [2717]);
    });

    test('number search matches chapter number exactly-ish', () {
      expect(filterChapterIndices(titles, numbers, '2718'), [2717]);
      expect(filterChapterIndices(titles, numbers, 'no such'), isEmpty);
    });

    test('scrub fraction maps and clamps both ways', () {
      expect(tocScrubIndex(0, 3000), 0);
      expect(tocScrubIndex(1, 3000), 2999);
      expect(tocScrubIndex(0.5, 3000), 1500);
      expect(tocScrubIndex(-1, 3000), 0);
      expect(tocScrubIndex(2, 3000), 2999);
      expect(tocScrubIndex(0.5, 0), 0);
      expect(tocScrubFraction(2999, 3000), 1);
      expect(tocScrubFraction(0, 3000), 0);
      expect(tocScrubFraction(5, 1), 0);
    });
  });
}
