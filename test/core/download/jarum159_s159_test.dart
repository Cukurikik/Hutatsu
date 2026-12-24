// jarum159: segmen WebVTT + EXTINF tak tepercaya tidak boleh throw,
// wrap negatif, atau memfabrikasi geseran cue. Timestamp rusak adalah
// malformed: null/dibuang, bukan cue di 0 dan bukan abort trek.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/webvtt_merge.dart';

void main() {
  test('jarum159 timestamp negatif/non-finite/di luar rentang null', () {
    expect(parseVttTimestamp('-1:30.000'), isNull);
    expect(parseVttTimestamp('00:-5.000'), isNull);
    expect(parseVttTimestamp('1:NaN'), isNull);
    expect(parseVttTimestamp('1:Infinity'), isNull);
    expect(parseVttTimestamp('00:00:90.000'), isNull);
    expect(parseVttTimestamp('00:90:00.000'), isNull);
    expect(parseVttTimestamp('00:00:01.500'), 1.5);
    expect(parseVttTimestamp('01:02.250'), 62.25);
  });

  test('jarum159 jam raksasa tidak overflow wrap negatif', () {
    final t = parseVttTimestamp('3000000000000000:00:00.000');
    expect(t, isNotNull);
    expect(t! > 0, isTrue);
    expect(t.isFinite, isTrue);
  });

  test('jarum159 startSeconds Infinity tidak throw, cue tak digeser', () {
    final out = mergeWebVtt(const [
      VttSegment(
        text: 'WEBVTT\n\n00:00:01.000 --> 00:00:02.000\nHello\n',
        startSeconds: double.infinity,
      ),
    ]);
    expect(out, contains('00:00:01.000 --> 00:00:02.000'));
    expect(out, contains('Hello'));
  });

  test('jarum159 startSeconds NaN/negatif tidak throw/menggeser mundur', () {
    for (final start in [double.nan, -30.0]) {
      final out = mergeWebVtt([
        VttSegment(
          text: 'WEBVTT\n\n00:00:01.000 --> 00:00:02.000\nHello\n',
          startSeconds: start,
        ),
      ]);
      expect(out, contains('00:00:01.000 --> 00:00:02.000'));
    }
  });

  test('jarum159 cue end<=start dibuang beserta payloadnya', () {
    final out = mergeWebVtt(const [
      VttSegment(
        text: 'WEBVTT\n\n'
            '00:00:01.000 --> 00:00:02.000\nkept\n\n'
            '00:00:05.000 --> 00:00:05.000\npoison-equal\n\n'
            '00:00:09.000 --> 00:00:08.000\npoison-backwards\n\n'
            '00:00:11.000 --> 00:00:12.000\nalso-kept\n',
        startSeconds: 0,
      ),
    ]);
    expect(out, contains('kept'));
    expect(out, contains('also-kept'));
    expect(out, isNot(contains('poison-equal')));
    expect(out, isNot(contains('poison-backwards')));
    expect(out, isNot(contains('00:00:05.000')));
    expect(out, isNot(contains('00:00:09.000')));
  });

  test('jarum159 cue relatif sah tetap digeser persis', () {
    final out = mergeWebVtt(const [
      VttSegment(
        text: 'WEBVTT\n\n00:00:00.000 --> 00:00:01.500\nShift me\n',
        startSeconds: 10,
      ),
    ]);
    expect(out, contains('00:00:10.000 --> 00:00:11.500'));
  });
}
