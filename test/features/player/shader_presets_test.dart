import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/playback/shader_choice.dart';
import 'package:hutatsu/features/player/shader_presets.dart';

void main() {
  group('shader choice sanitize', () {
    test('known styles and tiers pass through', () {
      for (final s in ['off', 'a', 'b', 'c']) {
        expect(sanitizeShaderStyle(s), s);
      }
      for (final t in ['mid', 'high']) {
        expect(sanitizeShaderTier(t), t);
      }
    });

    test('hostile or newer-build values fall back honestly', () {
      expect(sanitizeShaderStyle('A'), 'off');
      expect(sanitizeShaderStyle('ultra'), 'off');
      expect(sanitizeShaderStyle('a;glsl-shaders=/etc/passwd'), 'off');
      expect(sanitizeShaderStyle(1), 'off');
      expect(sanitizeShaderStyle(null), 'off');
      expect(sanitizeShaderTier('HIGH'), 'mid');
      expect(sanitizeShaderTier('extreme'), 'mid');
      expect(sanitizeShaderTier(2), 'mid');
      expect(sanitizeShaderTier(null), 'mid');
    });

    test('hostile style cannot switch the renderer on its own', () {
      expect(shaderStyleEnabled('a'), isTrue);
      expect(shaderStyleEnabled('off'), isFalse);
      expect(shaderStyleEnabled('hostile'), isFalse);
      expect(
        resolveVideoOutput(isTv: false, choice: 'auto', shaderStyle: 'x'),
        isNull,
      );
      expect(
        resolveVideoOutput(isTv: false, choice: 'auto', shaderStyle: 'b'),
        'gpu-next',
      );
    });
  });

  group('shader chain files', () {
    test('off and hostile choices have no chain', () {
      expect(ShaderPresets.chainFiles('mid', 'off'), isEmpty);
      expect(ShaderPresets.chainFiles('mid', 'hostile'), isEmpty);
      expect(ShaderPresets.chainFiles('hostile', 'off'), isEmpty);
    });

    test('hostile tier falls back to the mid chain, never empty-on', () {
      expect(
        ShaderPresets.chainFiles('hostile', 'a'),
        ShaderPresets.chainFiles('mid', 'a'),
      );
      expect(ShaderPresets.chainFiles('mid', 'a'), isNotEmpty);
      expect(
        ShaderPresets.chainFiles('high', 'a').length,
        greaterThan(ShaderPresets.chainFiles('mid', 'a').length),
      );
    });
  });

  group('mpv value honest fallback', () {
    test('missing or invalid files yield no shader at all', () {
      expect(
        ShaderPresets.mpvValueInDir('/shaders', 'mid', 'a', (_) => false),
        '',
      );
      var calls = 0;
      final partial = ShaderPresets.mpvValueInDir('/shaders', 'mid', 'a', (
        _,
      ) {
        calls++;
        return calls < 3; // last chain file missing
      });
      expect(partial, '');
    });

    test('complete valid chain joins absolute paths in order', () {
      final value = ShaderPresets.mpvValueInDir(
        '/shaders',
        'mid',
        'c',
        (_) => true,
      );
      expect(
        value,
        '/shaders/Anime4K_Clamp_Highlights.glsl:'
        '/shaders/Anime4K_Upscale_Denoise_CNN_x2_M.glsl',
      );
    });

    test('off stays empty even when files exist', () {
      expect(
        ShaderPresets.mpvValueInDir('/shaders', 'high', 'off', (_) => true),
        '',
      );
    });
  });

  group('shader payload validity', () {
    test('real mpv shader header passes', () {
      final bytes = utf8.encode(
        '//!DESC Anime4K-Restore-CNN-M\n//!HOOK MAIN\n//!BIND HOOKED\n'
        'vec4 hook() { return HOOKED_tex(HOOKED_pos); }\n',
      );
      expect(ShaderPresets.isValidShaderBytes(bytes), isTrue);
    });

    test('empty, error-page and truncated payloads fail', () {
      expect(ShaderPresets.isValidShaderBytes(const []), isFalse);
      expect(
        ShaderPresets.isValidShaderBytes(
          utf8.encode('<html><body>404 Not Found</body></html>'),
        ),
        isFalse,
      );
      expect(
        ShaderPresets.isValidShaderBytes(utf8.encode('//!DESC only\n')),
        isFalse,
      );
    });
  });
}
