import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/features/player/subtitle_style.dart';

void main() {
  group('subtitlePositionAlignment (UX13 preview = overlay mapping)', () {
    test('top, centre and bottom map exactly', () {
      expect(subtitlePositionAlignment(0), Alignment.topCenter);
      expect(subtitlePositionAlignment(50), Alignment.center);
      expect(subtitlePositionAlignment(100), Alignment.bottomCenter);
    });

    test('out-of-range positions clamp instead of escaping the frame', () {
      expect(subtitlePositionAlignment(-40), Alignment.topCenter);
      expect(subtitlePositionAlignment(140), Alignment.bottomCenter);
    });
  });

  group('subtitleStyleWriteAllowed (fail-closed)', () {
    test('only loaded adult non-incognito may write', () {
      expect(
        subtitleStyleWriteAllowed(
          identityLoaded: true,
          isKidsProfile: false,
          incognito: false,
        ),
        isTrue,
      );
    });

    test('Kids, incognito and unloaded identity each block alone', () {
      expect(
        subtitleStyleWriteAllowed(
          identityLoaded: true,
          isKidsProfile: true,
          incognito: false,
        ),
        isFalse,
      );
      expect(
        subtitleStyleWriteAllowed(
          identityLoaded: true,
          isKidsProfile: false,
          incognito: true,
        ),
        isFalse,
      );
      expect(
        subtitleStyleWriteAllowed(
          identityLoaded: false,
          isKidsProfile: false,
          incognito: false,
        ),
        isFalse,
      );
      expect(
        subtitleStyleWriteAllowed(
          identityLoaded: false,
          isKidsProfile: true,
          incognito: true,
        ),
        isFalse,
      );
    });
  });

  group('SubtitleStylePreview', () {
    late Directory dir;
    late PlaybackPrefs prefs;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ux13_preview');
      Hive.init(dir.path);
      await Hive.openBox<dynamic>(PlaybackPrefs.boxName);
      prefs = PlaybackPrefs();
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    Future<Rect> pumpPreview(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SubtitleStylePreview(prefs: prefs, sampleText: 'Contoh'),
          ),
        ),
      );
      return tester.getRect(find.text('Contoh'));
    }

    testWidgets('sample moves with the stored position', (tester) async {
      await tester.runAsync(() => prefs.setSubtitlePosition(0));
      final top = await pumpPreview(tester);
      await tester.runAsync(() => prefs.setSubtitlePosition(100));
      final bottom = await pumpPreview(tester);
      expect(bottom.top, greaterThan(top.top + 40));
    });

    testWidgets('sample reflects size, colour and background', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await prefs.setSubtitleScale(1.5);
        await prefs.setSubtitleColorHex('#FFFF00FF');
        await prefs.setSubtitleBgOpacity(0.6);
      });
      await pumpPreview(tester);
      final text = tester.widget<Text>(find.text('Contoh'));
      expect(text.style?.fontSize, closeTo(33, 0.01));
      expect(text.style?.color, const Color(0xFFFFFF00));
      expect(text.style?.backgroundColor?.a, closeTo(0.6, 0.01));
    });
  });
}
