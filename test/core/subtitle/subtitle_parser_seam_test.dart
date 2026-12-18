
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/subtitle/subtitle_parser_seam.dart';

void main() {
  const parser = HutatsuSubtitleParser();
  test('parse SRT', () {
    final cues = parser.parse('1\n00:00:01,000 --> 00:00:02,500\nHalo\n\n2\n00:00:03,000 --> 00:00:04,000\nDunia\n', 'srt');
    expect(cues.length, 2);
    expect(cues.first.text, 'Halo');
    expect(cues.first.end, const Duration(milliseconds: 2500));
  });
  test('ASS tidak diganti parser ini', () {
    expect(parser.parse('[Script Info]', 'ass'), isEmpty);
  });
  test('input kosong fail-closed', () {
    expect(parser.parse('  ', 'srt'), isEmpty);
  });
}
