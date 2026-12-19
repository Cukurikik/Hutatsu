import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/audio_eq_preset.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';

void main() {
  group('AudioEqPreset', () {
    test('flat is the legacy chain, byte for byte', () {
      expect(
        audioFilterChain(preset: AudioEqPreset.flat, normalize: false),
        '',
      );
      expect(
        audioFilterChain(preset: AudioEqPreset.flat, normalize: true),
        'dynaudnorm',
      );
      expect(AudioEqPreset.flat.mpvFilter, isNull);
    });

    test('parse fails closed to flat', () {
      expect(AudioEqPreset.parse('bass'), AudioEqPreset.bass);
      expect(AudioEqPreset.parse('loudness-war'), AudioEqPreset.flat);
      expect(AudioEqPreset.parse(null), AudioEqPreset.flat);
      expect(AudioEqPreset.parse(42), AudioEqPreset.flat);
    });

    test('cycle visits every preset and returns to flat', () {
      var p = AudioEqPreset.flat;
      final seen = <AudioEqPreset>{};
      for (var i = 0; i < AudioEqPreset.values.length; i++) {
        seen.add(p);
        p = p.next;
      }
      expect(seen, AudioEqPreset.values.toSet());
      expect(p, AudioEqPreset.flat);
    });

    test('gains are bounded and bands valid', () {
      for (final preset in AudioEqPreset.values) {
        for (final e in preset.bandGainsDb.entries) {
          expect(e.key, inInclusiveRange(1, 18), reason: preset.id);
          expect(e.value.abs(), lessThanOrEqualTo(4), reason: preset.id);
          expect(e.value, isNot(0), reason: preset.id);
        }
      }
    });

    test('filter string is a single lavfi superequalizer, bands sorted', () {
      expect(
        AudioEqPreset.bass.mpvFilter,
        'lavfi=[superequalizer=1b=4:2b=4:3b=3:4b=2:5b=1]',
      );
      expect(
        audioFilterChain(preset: AudioEqPreset.dialog, normalize: false),
        'lavfi=[superequalizer=3b=-2:4b=-1:9b=2:10b=3:11b=3:12b=2]',
      );
    });

    test('normalize composes after EQ; night forces it', () {
      expect(
        audioFilterChain(preset: AudioEqPreset.bass, normalize: true),
        endsWith(',dynaudnorm'),
      );
      expect(
        audioFilterChain(preset: AudioEqPreset.night, normalize: false),
        endsWith(',dynaudnorm'),
      );
      expect(
        audioFilterChain(preset: AudioEqPreset.bass, normalize: false),
        isNot(contains('dynaudnorm')),
      );
    });
  });

  group('PlaybackPrefs EQ + haptics', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('eq_prefs');
      Hive.init(dir.path);
      await PlaybackPrefs.init();
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('defaults preserve legacy behaviour', () {
      final p = PlaybackPrefs();
      expect(p.audioEqPreset, 'flat');
      expect(p.hapticIntensity, 'full');
    });

    test('round-trip, corrupt values sanitised on write and read', () async {
      final p = PlaybackPrefs();
      await p.setAudioEqPreset('night');
      await p.setHapticIntensity('off');
      expect(PlaybackPrefs().audioEqPreset, 'night');
      expect(PlaybackPrefs().hapticIntensity, 'off');
      await p.setAudioEqPreset('bogus');
      await p.setHapticIntensity('bogus');
      expect(p.audioEqPreset, 'flat');
      expect(p.hapticIntensity, 'full');
    });
  });
}
