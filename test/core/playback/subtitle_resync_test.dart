import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/subtitle_shift.dart';

void main() {
  group('resyncSubtitle scale (frame-rate conversion)', () {
    test('25 fps cues onto 23.976 fps video stretch later', () {
      const srt = '1\n00:10:00,000 --> 00:10:02,000\nLate cue\n';
      final scale = subtitleFpsScale(sourceFps: 25, targetFps: 23.976)!;
      expect(scale, closeTo(1.04271, 0.00001));
      final out = resyncSubtitle(srt, scale: scale);
      // 600 s * 25/23.976 = 625.63 s.
      expect(out, contains('00:10:25,626 --> 00:10:27,711'));
    });

    test('23.976 fps cues onto 25 fps video pull earlier', () {
      const vtt = 'WEBVTT\n\n00:10:00.000 --> 00:10:02.000\nHi\n';
      final scale = subtitleFpsScale(sourceFps: 23.976, targetFps: 25)!;
      final out = resyncSubtitle(vtt, scale: scale);
      expect(out, contains('00:09:35.424 --> 00:09:37.342'));
    });

    test('scale and offset combine, end never before start', () {
      const srt = '1\n00:00:01,000 --> 00:00:01,500\nHi\n';
      final out = resyncSubtitle(srt, offsetMs: -5000, scale: 1.04);
      expect(out, contains('00:00:00,000 --> 00:00:00,000'));
    });

    test('implausible scale or fps is rejected untouched', () {
      const srt = '1\n00:00:01,000 --> 00:00:02,000\nHi\n';
      expect(resyncSubtitle(srt, scale: 2), srt);
      expect(resyncSubtitle(srt, scale: double.nan), srt);
      expect(resyncSubtitle(srt, scale: 0), srt);
      expect(subtitleFpsScale(sourceFps: 0, targetFps: 25), isNull);
      expect(subtitleFpsScale(sourceFps: 25, targetFps: 1000), isNull);
      expect(subtitleFpsScale(sourceFps: 12, targetFps: 25), isNull);
      expect(resyncSubtitle(srt), srt);
    });
  });

  group('ASS resync', () {
    test('Format field order is honoured, text commas preserved', () {
      const ass = '[Script Info]\n[Events]\n'
          'Format: Start, End, Layer, Style, Text\n'
          'Dialogue: 0:00:01.00,0:00:02.50,0,Default,Hi, there, you\n';
      final out = shiftSubtitle(ass, 1000);
      expect(
        out,
        contains('Dialogue: 0:00:02.00,0:00:03.50,0,Default,Hi, there, you'),
      );
    });

    test('Comment events move with Dialogue events', () {
      const ass = '[Events]\n'
          'Format: Layer, Start, End, Style, Text\n'
          'Comment: 0,0:00:01.00,0:00:02.00,Default,note\n'
          'Dialogue: 0,0:00:01.00,0:00:02.00,Default,Hi\n';
      final out = shiftSubtitle(ass, 500);
      expect(out, contains('Comment: 0,0:00:01.50,0:00:02.50'));
      expect(out, contains('Dialogue: 0,0:00:01.50,0:00:02.50'));
    });

    test('centiseconds round to nearest instead of truncating', () {
      const ass = '[Events]\n'
          'Format: Layer, Start, End, Style, Text\n'
          'Dialogue: 0,0:00:01.00,0:00:02.00,Default,Hi\n';
      expect(shiftSubtitle(ass, 1235), contains('0:00:02.24'));
    });

    test('ASS scale applies and clamps at zero', () {
      const ass = '[Events]\n'
          'Format: Layer, Start, End, Style, Text\n'
          'Dialogue: 0,0:10:00.00,0:10:02.00,Default,Hi\n';
      final out = resyncSubtitle(ass, scale: 25 / 23.976);
      expect(out, contains('0:10:25.63'));
      final clamped = shiftSubtitle(ass, -700000);
      expect(clamped, contains('0:00:00.00,0:00:00.00'));
    });

    test('short fractions and a BOM ASS header still parse', () {
      const vtt = 'WEBVTT\n\n00:01.5 --> 00:02.25\nHi\n';
      expect(shiftSubtitle(vtt, 500),
          contains('00:00:02.000 --> 00:00:02.750'));
      const ass = '\uFEFF[Script Info]\n[Events]\n'
          'Format: Layer, Start, End, Style, Text\n'
          'Dialogue: 0,0:00:01.00,0:00:02.00,Default,Hi\n';
      expect(shiftSubtitle(ass, 1000), contains('0:00:02.00'));
    });

    test('SRT mentioning [Events] in dialogue is not misrouted', () {
      const srt = '1\n00:00:01,000 --> 00:00:02,000\n[Events] tonight\n';
      final out = shiftSubtitle(srt, 1000);
      expect(out, contains('00:00:02,000 --> 00:00:03,000'));
      expect(out, contains('[Events] tonight'));
    });
  });
}
