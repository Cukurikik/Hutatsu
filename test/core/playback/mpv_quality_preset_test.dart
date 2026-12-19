import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/playback/mpv_quality_preset.dart';

void main() {
  group('preset bundles', () {
    test('hemat saves battery/data: no shader, no deband, low buffers', () {
      final b = mpvQualityBundleFor(MpvQualityPreset.hemat);
      expect(b.shaderStyle, 'off');
      expect(b.bufferSize, 'low');
      expect(b.bufferLength, 'low');
      expect(b.renderProperties['deband'], 'no');
      expect(b.renderProperties['scale'], 'bilinear');
      expect(MpvQualityPreset.hemat.needsShaders, isFalse);
    });

    test('anime is balanced: mid-tier sharpen, deband, default buffers', () {
      final b = mpvQualityBundleFor(MpvQualityPreset.anime);
      expect(b.shaderStyle, 'a');
      expect(b.shaderTier, 'mid');
      expect(b.bufferSize, 'default');
      expect(b.bufferLength, 'default');
      expect(b.renderProperties['deband'], 'yes');
      expect(b.renderProperties['deband-iterations'], '2');
      expect(b.renderProperties['deband-threshold'], '48');
      expect(MpvQualityPreset.anime.needsShaders, isTrue);
    });

    test('maks is maximum: high tier, stronger deband, spline36, high '
        'buffers', () {
      final b = mpvQualityBundleFor(MpvQualityPreset.maks);
      expect(b.shaderStyle, 'a');
      expect(b.shaderTier, 'high');
      expect(b.bufferSize, 'high');
      expect(b.bufferLength, 'high');
      expect(b.renderProperties['deband-iterations'], '4');
      expect(b.renderProperties['deband-threshold'], '64');
      expect(b.renderProperties['scale'], 'spline36');
      expect(b.renderProperties['dscale'], 'mitchell');
    });

    test('every bundle carries the same render keys (symmetric rollback) '
        'and interpolation stays off', () {
      for (final preset in MpvQualityPreset.values) {
        final keys = mpvQualityBundleFor(preset).renderProperties.keys;
        expect(keys.toSet(), kMpvQualityRenderKeys.toSet());
        expect(
          mpvQualityBundleFor(preset).renderProperties['interpolation'],
          'no',
        );
      }
    });

    test('stored id parsing: unknown/absent is legacy, never a guess', () {
      expect(mpvQualityPresetFromId('hemat'), MpvQualityPreset.hemat);
      expect(mpvQualityPresetFromId('anime'), MpvQualityPreset.anime);
      expect(mpvQualityPresetFromId('maks'), MpvQualityPreset.maks);
      expect(mpvQualityPresetFromId(null), isNull);
      expect(mpvQualityPresetFromId('ultra'), isNull);
      expect(mpvQualityPresetFromId(42), isNull);
    });

    test('snapshot map round-trips and malformed maps are rejected', () {
      final bundle = mpvQualityBundleFor(MpvQualityPreset.maks);
      final parsed = MpvQualityBundle.fromMap(bundle.toMap());
      expect(parsed, isNotNull);
      expect(parsed!.shaderTier, 'high');
      expect(parsed.renderProperties, bundle.renderProperties);

      expect(MpvQualityBundle.fromMap(null), isNull);
      expect(MpvQualityBundle.fromMap('maks'), isNull);
      final broken = bundle.toMap()..remove('prop:scale');
      expect(MpvQualityBundle.fromMap(broken), isNull);
      final badStyle = bundle.toMap()..['shaderStyle'] = 'zzz';
      expect(MpvQualityBundle.fromMap(badStyle), isNull);
      final badBuffer = bundle.toMap()..['bufferSize'] = 'huge';
      expect(MpvQualityBundle.fromMap(badBuffer), isNull);
    });

    test('legacy bundle mirrors existing render quality behaviour', () {
      final off = legacyMpvQualityBundle(
        shaderStyle: 'off',
        shaderTier: 'mid',
        bufferSize: 'default',
        bufferLength: 'default',
      );
      expect(off.renderProperties['deband'], 'no');
      expect(off.renderProperties['scale'], 'lanczos');

      final high = legacyMpvQualityBundle(
        shaderStyle: 'b',
        shaderTier: 'high',
        bufferSize: 'high',
        bufferLength: 'max',
      );
      expect(high.renderProperties['deband'], 'yes');
      expect(high.renderProperties['deband-iterations'], '2');
      expect(high.renderProperties['scale'], 'spline36');
    });
  });

  group('gate (fail-closed)', () {
    MpvPresetGate gate(
      MpvQualityPreset? preset, {
      bool identityLoaded = true,
      bool isKids = false,
      bool incognito = false,
    }) => evaluateMpvPresetGate(
      preset: preset,
      identityLoaded: identityLoaded,
      isKids: isKids,
      incognito: incognito,
    );

    test('adult loaded identity may pick any preset or clear', () {
      for (final preset in [...MpvQualityPreset.values, null]) {
        expect(gate(preset), MpvPresetGate.allowed);
      }
    });

    test('identity not loaded blocks everything', () {
      expect(
        gate(MpvQualityPreset.hemat, identityLoaded: false),
        MpvPresetGate.identityNotLoaded,
      );
      expect(gate(null, identityLoaded: false),
          MpvPresetGate.identityNotLoaded);
    });

    test('incognito blocks recording a preset change', () {
      expect(gate(MpvQualityPreset.anime, incognito: true),
          MpvPresetGate.incognito);
    });

    test('kids may only pick hemat or clear', () {
      expect(gate(MpvQualityPreset.hemat, isKids: true),
          MpvPresetGate.allowed);
      expect(gate(null, isKids: true), MpvPresetGate.allowed);
      expect(gate(MpvQualityPreset.anime, isKids: true),
          MpvPresetGate.kidsRestricted);
      expect(gate(MpvQualityPreset.maks, isKids: true),
          MpvPresetGate.kidsRestricted);
    });

    test('effective preset: kids downgrade, unknown identity is legacy', () {
      expect(
        effectiveMpvPreset(
          stored: MpvQualityPreset.maks,
          identityLoaded: true,
          isKids: true,
        ),
        MpvQualityPreset.hemat,
      );
      expect(
        effectiveMpvPreset(
          stored: MpvQualityPreset.maks,
          identityLoaded: false,
          isKids: false,
        ),
        isNull,
      );
      expect(
        effectiveMpvPreset(
          stored: MpvQualityPreset.anime,
          identityLoaded: true,
          isKids: false,
        ),
        MpvQualityPreset.anime,
      );
      expect(
        effectiveMpvPreset(stored: null, identityLoaded: true, isKids: false),
        isNull,
      );
    });
  });

  group('apply transaction + rollback', () {
    final previous = mpvQualityBundleFor(MpvQualityPreset.hemat);
    final target = mpvQualityBundleFor(MpvQualityPreset.maks);

    test('success sets every property, persists, refreshes shader chain',
        () async {
      final set = <String, String>{};
      MpvQualityPreset? persisted;
      MpvQualityBundle? persistedPrevious;
      MpvQualityBundle? refreshed;
      final result = await applyMpvQualityPreset(
        preset: MpvQualityPreset.maks,
        target: target,
        previousPreset: MpvQualityPreset.hemat,
        previous: previous,
        gate: MpvPresetGate.allowed,
        setProperty: (k, v) async => set[k] = v,
        persist: ({required preset, required previousPreset, required previous}) async {
          persisted = preset;
          persistedPrevious = previous;
        },
        refreshShaderChain: (b) async => refreshed = b,
      );
      expect(result.applied, isTrue);
      expect(result.rolledBack, isFalse);
      expect(set, target.renderProperties);
      expect(persisted, MpvQualityPreset.maks);
      expect(persistedPrevious, previous);
      expect(refreshed, target);
    });

    test('blocked gate applies and persists nothing', () async {
      var touched = false;
      final result = await applyMpvQualityPreset(
        preset: MpvQualityPreset.maks,
        target: target,
        previousPreset: MpvQualityPreset.hemat,
        previous: previous,
        gate: MpvPresetGate.kidsRestricted,
        setProperty: (k, v) async => touched = true,
        persist: ({required preset, required previousPreset, required previous}) async =>
            touched = true,
        refreshShaderChain: (b) async => touched = true,
      );
      expect(result.applied, isFalse);
      expect(result.rolledBack, isFalse);
      expect(result.gate, MpvPresetGate.kidsRestricted);
      expect(touched, isFalse);
    });

    test('property failure mid-apply rolls back to previous snapshot',
        () async {
      final set = <String, String>{};
      var calls = 0;
      MpvQualityPreset? persisted;
      MpvQualityBundle? refreshed;
      final result = await applyMpvQualityPreset(
        preset: MpvQualityPreset.maks,
        target: target,
        previousPreset: MpvQualityPreset.hemat,
        previous: previous,
        gate: MpvPresetGate.allowed,
        setProperty: (k, v) async {
          calls++;
          // Fail on the third property of the forward apply only.
          if (calls == 3) throw StateError('mpv rejected');
          set[k] = v;
        },
        persist: ({required preset, required previousPreset, required previous}) async =>
            persisted = preset,
        refreshShaderChain: (b) async => refreshed = b,
      );
      expect(result.applied, isFalse);
      expect(result.rolledBack, isTrue);
      // Final property state is exactly the previous bundle.
      expect(set, previous.renderProperties);
      // Persisted choice is the previous preset again.
      expect(persisted, MpvQualityPreset.hemat);
      expect(refreshed, previous);
    });

    test('persist failure rolls back properties and shader chain', () async {
      final set = <String, String>{};
      var persistCalls = 0;
      MpvQualityBundle? refreshed;
      final result = await applyMpvQualityPreset(
        preset: MpvQualityPreset.maks,
        target: target,
        previousPreset: null,
        previous: previous,
        gate: MpvPresetGate.allowed,
        setProperty: (k, v) async => set[k] = v,
        persist: ({required preset, required previousPreset, required previous}) async {
          persistCalls++;
          if (persistCalls == 1) throw StateError('hive write failed');
        },
        refreshShaderChain: (b) async => refreshed = b,
      );
      expect(result.applied, isFalse);
      expect(result.rolledBack, isTrue);
      expect(set, previous.renderProperties);
      expect(refreshed, previous);
    });

    test('shader refresh failure also rolls back', () async {
      final set = <String, String>{};
      MpvQualityPreset? persisted;
      var refreshCalls = 0;
      final result = await applyMpvQualityPreset(
        preset: MpvQualityPreset.anime,
        target: mpvQualityBundleFor(MpvQualityPreset.anime),
        previousPreset: MpvQualityPreset.hemat,
        previous: previous,
        gate: MpvPresetGate.allowed,
        setProperty: (k, v) async => set[k] = v,
        persist: ({required preset, required previousPreset, required previous}) async =>
            persisted = preset,
        refreshShaderChain: (b) async {
          refreshCalls++;
          if (refreshCalls == 1) throw StateError('shader load failed');
        },
      );
      expect(result.applied, isFalse);
      expect(result.rolledBack, isTrue);
      expect(set, previous.renderProperties);
      expect(persisted, MpvQualityPreset.hemat);
    });
  });

  group('per-profile persistence + effective shader style', () {
    late Directory tempDir;
    late PlaybackPrefs prefs;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('mpv_preset_test');
      Hive.init(tempDir.path);
      await Hive.openBox<dynamic>(PlaybackPrefs.boxName);
      prefs = PlaybackPrefs();
    });

    tearDown(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    test('preset is stored per identity and does not leak across profiles',
        () async {
      await prefs.storeMpvQualityPreset(
        identity: 'owner-a:profile-1',
        presetId: 'maks',
        previousSnapshot: {
          ...mpvQualityBundleFor(MpvQualityPreset.hemat).toMap(),
          'presetId': 'hemat',
        },
      );
      expect(prefs.mpvQualityPresetIdFor('owner-a:profile-1'), 'maks');
      expect(prefs.mpvQualityPresetIdFor('owner-a:profile-2'), isNull);
      expect(prefs.mpvQualityPresetIdFor('owner-b:profile-1'), isNull);
      final previous = prefs.mpvQualityPresetPreviousFor('owner-a:profile-1');
      expect(previous?['presetId'], 'hemat');
      expect(MpvQualityBundle.fromMap(previous), isNotNull);
    });

    test('clearing stores legacy and keeps the rollback snapshot', () async {
      await prefs.storeMpvQualityPreset(
        identity: 'owner:profile',
        presetId: null,
        previousSnapshot: {
          ...mpvQualityBundleFor(MpvQualityPreset.anime).toMap(),
          'presetId': 'anime',
        },
      );
      expect(prefs.mpvQualityPresetIdFor('owner:profile'), isNull);
      expect(
        prefs.mpvQualityPresetPreviousFor('owner:profile')?['presetId'],
        'anime',
      );
    });

    test('empty identity throws instead of persisting under a guessed key',
        () async {
      expect(
        () => prefs.storeMpvQualityPreset(
          identity: ' ',
          presetId: 'maks',
          previousSnapshot: const {},
        ),
        throwsArgumentError,
      );
    });

    test('effective shader style follows preset, kids downgrade, legacy',
        () async {
      await prefs.setVideoShaderStyle('off');
      await prefs.storeMpvQualityPreset(
        identity: 'owner:profile',
        presetId: 'maks',
        previousSnapshot: const {},
      );
      // Preset-only Maks still opens with a shader style (gpu-next).
      expect(
        effectiveMpvShaderStyle(
          prefs: prefs,
          identity: 'owner:profile',
          isKids: false,
        ),
        'a',
      );
      // Kids downgrade to Hemat: no shader.
      expect(
        effectiveMpvShaderStyle(
          prefs: prefs,
          identity: 'owner:profile',
          isKids: true,
        ),
        'off',
      );
      // Unknown identity: legacy app-wide style.
      expect(
        effectiveMpvShaderStyle(prefs: prefs, identity: null, isKids: false),
        'off',
      );
      // Other profile without a preset: legacy.
      expect(
        effectiveMpvShaderStyle(
          prefs: prefs,
          identity: 'owner:other',
          isKids: false,
        ),
        'off',
      );
    });
  });
}
