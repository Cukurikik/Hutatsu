import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/subtitle/ass_style.dart';
import 'package:hutatsu/features/player/ass_live_apply.dart';
import 'package:hutatsu/features/player/tv_audio_track_menu.dart';

const _ass = '''
[Script Info]
Title: Contoh
PlayResX: 1280
PlayResY: 720
ScaledBorderAndShadow: yes

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Default,Arial,48,&H0000FFFF,&H000000FF,&H00000000,&H80000000,-1,0,0,0,100,100,0,0,1,2.5,1,2,20,20,30,1

[Events]
Format: Layer, Start, End, Style, Text
Dialogue: 0,0:00:01.00,0:00:02.00,Default,Hi
''';

const _assBoxedTop = '''
[Script Info]
PlayResX: 384
PlayResY: 288

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Default,Arial,16,&H00FFFFFF,&H000000FF,&H00000000,&H40000000,0,0,0,0,100,100,0,0,3,0,0,8,10,10,12,1
''';

void main() {
  group('assLiveStyleFromScript', () {
    test('maps the Default style onto prefs values', () {
      final live = assLiveStyleFromScript(parseAssStyles(_ass))!;
      // &H0000FFFF is opaque yellow in ASS BGR order.
      expect(live.colorHex, '#FFFF00FF');
      expect(live.textOpacity, 1.0);
      expect(live.outlineColorHex, '#000000FF');
      expect(live.outlineType, 'outline');
      // 2.5 script units at PlayResY 720 -> 2.5/2.5 = 1.0 prefs width.
      expect(live.outlineWidth, closeTo(1.0, 0.001));
      expect(live.bgOpacity, 0.0);
      // Bottom alignment, margin 30/720 raises it off the floor.
      expect(live.position, 91);
      // 48/720 = 6.67% of height vs the 6% default look.
      expect(live.scale, closeTo(1.111, 0.01));
    });

    test('opaque-box top style becomes a boxed top position', () {
      final live = assLiveStyleFromScript(parseAssStyles(_assBoxedTop))!;
      expect(live.outlineType, 'none');
      // BackColour &H40000000: alpha 0x40 inverted -> 0xBF = 0.749.
      expect(live.bgOpacity, closeTo(0.749, 0.01));
      expect(live.position, 9);
    });

    test('no styles means no adoption', () {
      expect(assLiveStyleFromScript(parseAssStyles('bukan ass')), isNull);
      expect(assLiveStyleFromScript(AssScript.empty), isNull);
    });

    test('isAssSubtitlePath only accepts .ass/.ssa', () {
      expect(isAssSubtitlePath('/tmp/a.ASS'), isTrue);
      expect(isAssSubtitlePath('/tmp/a.ssa'), isTrue);
      expect(isAssSubtitlePath('/tmp/a.srt'), isFalse);
      expect(isAssSubtitlePath('/tmp/ass'), isFalse);
    });
  });

  group('applyAssStyleLive', () {
    late Directory dir;
    late PlaybackPrefs prefs;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ass_live');
      Hive.init(dir.path);
      await Hive.openBox<dynamic>(PlaybackPrefs.boxName);
      prefs = PlaybackPrefs();
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('adopts into prefs and pushes live exactly once', () async {
      final file = File('${dir.path}/sub.ass')..writeAsStringSync(_ass);
      var pushes = 0;
      final ok = await applyAssStyleLive(
        path: file.path,
        prefs: prefs,
        writeAllowed: () => true,
        onApplied: () async => pushes++,
      );
      expect(ok, isTrue);
      expect(pushes, 1);
      expect(prefs.subtitleColorHex, '#FFFF00FF');
      expect(prefs.subtitleOutlineType, 'outline');
      expect(prefs.subtitlePosition, 91);
    });

    test('closed gate writes nothing and pushes nothing', () async {
      final file = File('${dir.path}/sub.ass')..writeAsStringSync(_ass);
      var pushes = 0;
      final ok = await applyAssStyleLive(
        path: file.path,
        prefs: prefs,
        writeAllowed: () => false,
        onApplied: () async => pushes++,
      );
      expect(ok, isFalse);
      expect(pushes, 0);
      expect(prefs.subtitleColorHex, '#FFFFFFFF');
    });

    test('gate flipping closed during the read still writes nothing',
        () async {
      final file = File('${dir.path}/sub.ass')..writeAsStringSync(_ass);
      var calls = 0;
      final ok = await applyAssStyleLive(
        path: file.path,
        prefs: prefs,
        writeAllowed: () => ++calls == 1,
      );
      expect(ok, isFalse);
      expect(prefs.subtitleColorHex, '#FFFFFFFF');
    });

    test('non-ASS and missing files are inert', () async {
      final srt = File('${dir.path}/sub.srt')..writeAsStringSync(_ass);
      expect(
        await applyAssStyleLive(
          path: srt.path,
          prefs: prefs,
          writeAllowed: () => true,
        ),
        isFalse,
      );
      expect(
        await applyAssStyleLive(
          path: '${dir.path}/hilang.ass',
          prefs: prefs,
          writeAllowed: () => true,
        ),
        isFalse,
      );
      expect(prefs.subtitleColorHex, '#FFFFFFFF');
    });
  });

  group('tvAudioSubsSections', () {
    test('audio tracks render with selection and detail', () {
      var picked = '';
      final sections = tvAudioSubsSections(
        audioTitle: 'Audio',
        subtitlesTitle: 'Subtitles',
        defaultLabel: 'Default',
        offLabel: 'Off',
        categories: [
          (label: 'SUB', selected: true, onSelect: () {}),
          (label: 'DUB', selected: false, onSelect: () {}),
        ],
        audioTracks: [
          TvTrackChoice(
            label: 'Japanese',
            detail: '5.1 · EAC3',
            selected: true,
            onSelect: () => picked = 'ja',
          ),
          TvTrackChoice(
            label: 'English',
            onSelect: () => picked = 'en',
          ),
        ],
        subtitleTracks: [
          TvTrackChoice(label: 'Indonesia', onSelect: () {}),
        ],
        subtitlesOff: false,
        onSubtitlesOff: () {},
      );
      expect(sections.map((s) => s.title), ['Audio', 'Subtitles']);
      final audio = sections.first.options;
      expect(audio.map((o) => o.label), ['SUB', 'DUB', 'Japanese', 'English']);
      expect(audio[2].selected, isTrue);
      expect(audio[2].trailing, '5.1 · EAC3');
      audio[3].onSelect?.call();
      expect(picked, 'en');
      expect(sections.last.options.first.label, 'Off');
      expect(sections.last.options.first.selected, isFalse);
    });

    test('empty audio still shows a selected Default row', () {
      final sections = tvAudioSubsSections(
        audioTitle: 'Audio',
        subtitlesTitle: 'Subtitles',
        defaultLabel: 'Default',
        offLabel: 'Off',
        audioTracks: const [],
        subtitleTracks: const [],
        subtitlesOff: true,
        onSubtitlesOff: () {},
      );
      expect(sections.first.options.single.label, 'Default');
      expect(sections.first.options.single.selected, isTrue);
      expect(sections.last.options.single.selected, isTrue);
    });

    testWidgets('menu is D-pad navigable and OK selects audio',
        (tester) async {
      var picked = '';
      await tester.pumpWidget(
        MaterialApp(
          home: TvAudioSubsMenu(
            title: 'Audio & subs',
            onClose: () {},
            sections: tvAudioSubsSections(
              audioTitle: 'Audio',
              subtitlesTitle: 'Subtitles',
              defaultLabel: 'Default',
              offLabel: 'Off',
              audioTracks: [
                TvTrackChoice(
                  label: 'Japanese',
                  selected: true,
                  onSelect: () => picked = 'ja',
                ),
                TvTrackChoice(
                  label: 'English',
                  onSelect: () => picked = 'en',
                ),
              ],
              subtitleTracks: const [],
              subtitlesOff: true,
              onSubtitlesOff: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Japanese'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(picked, 'en');
    });
  });
}
