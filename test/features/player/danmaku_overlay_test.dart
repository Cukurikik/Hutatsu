import 'dart:io';

import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/features/player/danmaku_overlay.dart';

const _openGate = DanmakuGateContext(
  identityLoaded: true,
  isKidsProfile: false,
  incognito: false,
  provenSafeContent: true,
);

Widget _host({
  DanmakuGateContext gate = _openGate,
  bool optIn = true,
  bool playing = true,
  DanmakuOverlayController? controller,
}) {
  return MaterialApp(
    home: Scaffold(
      body: SizedBox(
        width: 800,
        height: 600,
        child: DanmakuOverlay(
          gate: gate,
          optIn: optIn,
          playing: playing,
          controller: controller,
        ),
      ),
    ),
  );
}

void main() {
  group('DanmakuGateContext', () {
    test('defaults are fail-closed', () {
      expect(const DanmakuGateContext().canShow, isFalse);
    });

    test('proven-safe content opens without the 18+ toggle', () {
      expect(_openGate.canShow, isTrue);
    });

    test('unproven content needs the 18+ toggle', () {
      const unproven = DanmakuGateContext(
        identityLoaded: true,
        isKidsProfile: false,
        incognito: false,
      );
      expect(unproven.canShow, isFalse);
      const unprovenAdultOn = DanmakuGateContext(
        identityLoaded: true,
        isKidsProfile: false,
        incognito: false,
        adultToggleOn: true,
      );
      expect(unprovenAdultOn.canShow, isTrue);
    });

    test('Kids, incognito and unloaded identity block even with 18+ on', () {
      for (final gate in const [
        DanmakuGateContext(
          identityLoaded: true,
          isKidsProfile: true,
          incognito: false,
          provenSafeContent: true,
          adultToggleOn: true,
        ),
        DanmakuGateContext(
          identityLoaded: true,
          isKidsProfile: false,
          incognito: true,
          provenSafeContent: true,
          adultToggleOn: true,
        ),
        DanmakuGateContext(
          identityLoaded: false,
          isKidsProfile: false,
          incognito: false,
          provenSafeContent: true,
          adultToggleOn: true,
        ),
      ]) {
        expect(gate.canShow, isFalse);
      }
    });
  });

  group('sanitizeDanmakuText', () {
    test('strips control characters and collapses whitespace', () {
      expect(
        sanitizeDanmakuText('  hello\n\tworld\u0007  again '),
        'hello world again',
      );
    });

    test('strips bidi-override and zero-width controls', () {
      expect(
        sanitizeDanmakuText('safe\u202Eevil\u2066text\u200B\uFEFF'),
        'safeeviltext',
      );
    });

    test('empty and control-only text sanitise to null', () {
      expect(sanitizeDanmakuText(''), isNull);
      expect(sanitizeDanmakuText(' \n\t\u0000 '), isNull);
    });

    test('caps at the maximum length in runes', () {
      final long = 'a' * (kDanmakuMaxTextLength + 50);
      expect(sanitizeDanmakuText(long)!.length, kDanmakuMaxTextLength);
      final emoji = '🎉' * (kDanmakuMaxTextLength + 10);
      expect(
        sanitizeDanmakuText(emoji)!.runes.length,
        kDanmakuMaxTextLength,
      );
    });
  });

  group('DanmakuOverlay', () {
    testWidgets('hidden by default (no opt-in) even with an open gate', (
      tester,
    ) async {
      await tester.pumpWidget(_host(optIn: false));
      expect(find.byType(DanmakuScreen<void>), findsNothing);
    });

    testWidgets('hidden for a Kids profile even when opted in', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          gate: const DanmakuGateContext(
            identityLoaded: true,
            isKidsProfile: true,
            incognito: false,
            provenSafeContent: true,
            adultToggleOn: true,
          ),
        ),
      );
      expect(find.byType(DanmakuScreen<void>), findsNothing);
    });

    testWidgets('shows when opted in and the gate is open', (tester) async {
      await tester.pumpWidget(_host());
      expect(find.byType(DanmakuScreen<void>), findsOneWidget);
    });

    testWidgets('add is rejected before mount and while paused', (
      tester,
    ) async {
      final controller = DanmakuOverlayController();
      expect(controller.add(const HutatsuDanmakuItem('early')), isFalse);

      await tester.pumpWidget(_host(playing: false, controller: controller));
      expect(controller.attached, isTrue);
      expect(controller.running, isFalse);
      expect(controller.add(const HutatsuDanmakuItem('paused')), isFalse);
      expect(controller.activeCount, 0);
    });

    testWidgets('pause and resume follow the playing flag', (tester) async {
      final controller = DanmakuOverlayController();
      await tester.pumpWidget(_host(controller: controller));
      expect(controller.add(const HutatsuDanmakuItem('hello')), isTrue);
      await tester.pump();
      expect(controller.activeCount, 1);
      expect(controller.running, isTrue);

      await tester.pumpWidget(_host(playing: false, controller: controller));
      expect(controller.running, isFalse);
      expect(controller.add(const HutatsuDanmakuItem('while paused')), isFalse);

      await tester.pumpWidget(_host(controller: controller));
      expect(controller.running, isTrue);
      expect(controller.add(const HutatsuDanmakuItem('back again')), isTrue);
    });

    testWidgets('active items are capped', (tester) async {
      final controller = DanmakuOverlayController(maxActiveItems: 2);
      await tester.pumpWidget(_host(controller: controller));
      expect(controller.add(const HutatsuDanmakuItem('one')), isTrue);
      expect(controller.add(const HutatsuDanmakuItem('two')), isTrue);
      await tester.pump();
      expect(controller.activeCount, 2);
      expect(controller.add(const HutatsuDanmakuItem('three')), isFalse);
    });

    testWidgets('empty text is dropped without touching the screen', (
      tester,
    ) async {
      final controller = DanmakuOverlayController();
      await tester.pumpWidget(_host(controller: controller));
      expect(controller.add(const HutatsuDanmakuItem(' \n ')), isFalse);
      expect(controller.activeCount, 0);
    });

    testWidgets('gate closing mid-playback hides, clears and detaches', (
      tester,
    ) async {
      final controller = DanmakuOverlayController();
      await tester.pumpWidget(_host(controller: controller));
      expect(controller.add(const HutatsuDanmakuItem('hello')), isTrue);
      await tester.pump();
      expect(controller.activeCount, 1);

      await tester.pumpWidget(
        _host(
          gate: const DanmakuGateContext(
            identityLoaded: true,
            isKidsProfile: false,
            incognito: true,
            provenSafeContent: true,
          ),
          controller: controller,
        ),
      );
      expect(find.byType(DanmakuScreen<void>), findsNothing);
      expect(controller.attached, isFalse);
      expect(controller.activeCount, 0);
      expect(controller.add(const HutatsuDanmakuItem('after close')), isFalse);
    });

    testWidgets('gate reopening remounts and reattaches the feed', (
      tester,
    ) async {
      final controller = DanmakuOverlayController();
      await tester.pumpWidget(_host(controller: controller));
      await tester.pumpWidget(_host(optIn: false, controller: controller));
      expect(controller.attached, isFalse);

      await tester.pumpWidget(_host(controller: controller));
      expect(find.byType(DanmakuScreen<void>), findsOneWidget);
      expect(controller.attached, isTrue);
      expect(controller.add(const HutatsuDanmakuItem('again')), isTrue);
    });

    testWidgets('opt-in turning off hides the layer', (tester) async {
      final controller = DanmakuOverlayController();
      await tester.pumpWidget(_host(controller: controller));
      expect(find.byType(DanmakuScreen<void>), findsOneWidget);

      await tester.pumpWidget(_host(optIn: false, controller: controller));
      expect(find.byType(DanmakuScreen<void>), findsNothing);
      expect(controller.attached, isFalse);
    });
  });

  group('PlaybackPrefs danmaku opt-in', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('danmaku_prefs');
      Hive.init(dir.path);
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('off by default and before the box opens', () async {
      expect(PlaybackPrefs().danmakuEnabled, isFalse);
      await PlaybackPrefs.init();
      expect(PlaybackPrefs().danmakuEnabled, isFalse);
    });

    test('opt-in persists and bumps the change notifier', () async {
      await PlaybackPrefs.init();
      final before = PlaybackPrefs.danmakuChanges.value;
      await PlaybackPrefs().setDanmakuEnabled(true);
      expect(PlaybackPrefs().danmakuEnabled, isTrue);
      expect(PlaybackPrefs.danmakuChanges.value, before + 1);
      await PlaybackPrefs().setDanmakuEnabled(false);
      expect(PlaybackPrefs().danmakuEnabled, isFalse);
    });

    test('a wrong-typed stored value reads as off', () async {
      await PlaybackPrefs.init();
      await Hive.box(PlaybackPrefs.boxName).put('danmakuEnabled', 'yes');
      expect(PlaybackPrefs().danmakuEnabled, isFalse);
    });
  });
}
