import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/subtitle/ass_style.dart';

const _ass = '''
[Script Info]
Title: Contoh
PlayResX: 1280
PlayResY: 720
ScaledBorderAndShadow: yes

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Default,Arial,48,&H00FFFFFF,&H000000FF,&H00000000,&H80000000,-1,0,0,0,100,100,0,0,1,2.5,1,2,20,20,30,1
Style: Top,Roboto,36,&H0000FFFF,&H000000FF,&H00101010,&H00000000,0,-1,0,0,100,100,0,0,3,0,0,8,10,10,10,1

[Events]
Format: Layer, Start, End, Style, Text
Dialogue: 0,0:00:01.00,0:00:02.00,Default,Hi
''';

void main() {
  group('parseAssStyles', () {
    test('parses script info and named styles', () {
      final script = parseAssStyles(_ass);
      expect(script.playResX, 1280);
      expect(script.playResY, 720);
      expect(script.scaledBorderAndShadow, isTrue);
      expect(script.styles.keys, containsAll(['Default', 'Top']));
      final d = script.styles['Default']!;
      expect(d.fontName, 'Arial');
      expect(d.fontSize, 48);
      expect(d.bold, isTrue);
      expect(d.italic, isFalse);
      expect(d.outlineWidth, 2.5);
      expect(d.alignment, 2);
      expect(d.anchorX, 0);
      expect(d.anchorY, 1);
      expect(d.marginVertical, 30);
    });

    test('colours unswap BGR and uninvert alpha', () {
      final script = parseAssStyles(_ass);
      // &H00FFFFFF = opaque white; &H0000FFFF = opaque yellow (B=00,G=FF,R=FF).
      expect(script.styles['Default']!.primaryArgb, 0xFFFFFFFF);
      expect(script.styles['Top']!.primaryArgb, 0xFFFFFF00);
      // BackColour &H80000000: alpha 0x80 inverted -> 0x7F.
      expect(script.styles['Default']!.backArgb, 0x7F000000);
      expect(assColorToArgb('&HFF0000FF'), 0x00FF0000);
      expect(assColorToArgb('&H000000FF'), 0xFFFF0000);
      expect(assColorToArgb('bukan warna'), isNull);
      expect(assColorToArgb(''), isNull);
    });

    test('border scales with video height only when scaled flag is yes', () {
      final script = parseAssStyles(_ass);
      final d = script.styles['Default']!;
      final scaled = script.borderFor(d, videoHeight: 1440);
      expect(scaled.outline, 5.0);
      expect(scaled.shadow, 2.0);
      final unscaled = parseAssStyles(
        _ass.replaceAll('ScaledBorderAndShadow: yes',
            'ScaledBorderAndShadow: no'),
      );
      final raw = unscaled.borderFor(
        unscaled.styles['Default']!,
        videoHeight: 1440,
      );
      expect(raw.outline, 2.5);
      expect(script.fontSizeFraction(d), closeTo(48 / 720, 1e-9));
    });

    test('field order comes from Format, not an assumed layout', () {
      const reordered = '''
[Script Info]
PlayResY: 1080
[V4+ Styles]
Format: Alignment, Fontsize, Name, PrimaryColor, Outline, Shadow, BorderStyle
Style: 7,54,Sign,&H0000FF00,3,0,1
''';
      final script = parseAssStyles(reordered);
      final sign = script.styles['Sign']!;
      expect(sign.alignment, 7);
      expect(sign.anchorX, -1);
      expect(sign.anchorY, -1);
      expect(sign.fontSize, 54);
      expect(sign.primaryArgb, 0xFF00FF00);
      expect(sign.outlineWidth, 3);
    });

    test('legacy SSA alignment numbers map to numpad positions', () {
      const legacy = '''
[V4 Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, Alignment
Style: Old,Arial,24,&H00FFFFFF,6
''';
      final script = parseAssStyles(legacy);
      // Legacy 6 = top-centre = numpad 8.
      expect(script.styles['Old']!.alignment, 8);
      expect(script.styles['Old']!.anchorY, -1);
    });

    test('resolve falls back to Default then first style', () {
      final script = parseAssStyles(_ass);
      expect(script.resolve('Top')!.name, 'Top');
      expect(script.resolve('TidakAda')!.name, 'Default');
      expect(script.resolve(null)!.name, 'Default');
      expect(parseAssStyles('bukan ass').resolve('Default'), isNull);
    });

    test('fail-closed on empty, oversized and malformed input', () {
      expect(parseAssStyles('').isEmpty, isTrue);
      expect(parseAssStyles('x' * (2 * 1024 * 1024 + 1)).isEmpty, isTrue);
      const malformed = '''
[V4+ Styles]
Format: Name, Fontsize, Alignment
Style: Rusak
Style: ,40,2
Style: Bagus,99999,99
''';
      final script = parseAssStyles(malformed);
      expect(script.styles.keys, ['Bagus']);
      // Absurd values are clamped, alignment falls back to bottom-centre.
      expect(script.styles['Bagus']!.fontSize, 512);
      expect(script.styles['Bagus']!.alignment, 2);
    });

    test('first duplicate style wins and style count is capped', () {
      final buffer = StringBuffer('[V4+ Styles]\n'
          'Format: Name, Fontsize\n'
          'Style: Default,20\n'
          'Style: Default,99\n');
      for (var i = 0; i < 100; i++) {
        buffer.writeln('Style: S$i,20');
      }
      final script = parseAssStyles(buffer.toString());
      expect(script.styles['Default']!.fontSize, 20);
      expect(script.styles.length, lessThanOrEqualTo(64));
    });
  });
}
