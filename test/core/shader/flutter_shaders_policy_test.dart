import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/shader/flutter_shaders_policy.dart';

ShaderEffectContext ctx({
  bool animationsDisabled = false,
  ShaderDeviceTier deviceTier = ShaderDeviceTier.capable,
  bool visible = true,
  bool appForeground = true,
  bool contentSensitiveGated = false,
  bool batterySaver = false,
}) => ShaderEffectContext(
  animationsDisabled: animationsDisabled,
  deviceTier: deviceTier,
  visible: visible,
  appForeground: appForeground,
  contentSensitiveGated: contentSensitiveGated,
  batterySaver: batterySaver,
);

void main() {
  group('registry aset tertutup', () {
    test('path deterministik unik per efek', () {
      final paths = ShaderEffectKind.values.map((k) => k.assetPath).toSet();
      expect(paths, hasLength(ShaderEffectKind.values.length));
      for (final path in paths) {
        expect(path, startsWith('shaders/hutatsu_'));
        expect(path, endsWith('.frag'));
        expect(isAllowedShaderAsset(path), isTrue);
      }
    });

    test('aset luar registry ditolak', () {
      for (final path in [
        'shaders/custom.frag',
        '../shaders/hutatsu_hero_backdrop.frag',
        'https://example.com/x.frag',
        'shaders/Anime4K_Upscale_CNN_x2_M.glsl',
        'assets/shaders/hutatsu_hero_backdrop.frag',
        '',
      ]) {
        expect(isAllowedShaderAsset(path), isFalse, reason: path);
      }
    });

    test('semua efek beranimasi, transisi tidak loop', () {
      for (final kind in ShaderEffectKind.values) {
        expect(kind.isAnimated, isTrue);
      }
      expect(ShaderEffectKind.transitionDissolve.loops, isFalse);
      expect(ShaderEffectKind.heroBackdrop.loops, isTrue);
      expect(ShaderEffectKind.posterShimmer.loops, isTrue);
    });
  });

  group('keputusan fail-closed', () {
    test('konteks layak memakai shader', () {
      for (final kind in ShaderEffectKind.values) {
        final verdict = decideShaderEffect(kind, ctx());
        expect(verdict.usesShader, isTrue);
        expect(verdict.reason, ShaderFallbackReason.none);
      }
    });

    test('konten sensitif tergating tidak disampling', () {
      final verdict = decideShaderEffect(
        ShaderEffectKind.heroBackdrop,
        ctx(contentSensitiveGated: true),
      );
      expect(verdict.decision, ShaderDecision.fallbackStatic);
      expect(verdict.reason, ShaderFallbackReason.sensitiveContent);
    });

    test('reduced motion menurunkan efek beranimasi', () {
      for (final kind in ShaderEffectKind.values) {
        final verdict = decideShaderEffect(
          kind,
          ctx(animationsDisabled: true),
        );
        expect(verdict.reason, ShaderFallbackReason.reducedMotion);
      }
    });

    test('perangkat lemah dan unknown sama-sama fallback', () {
      for (final tier in [ShaderDeviceTier.lowEnd, ShaderDeviceTier.unknown]) {
        final verdict = decideShaderEffect(
          ShaderEffectKind.posterShimmer,
          ctx(deviceTier: tier),
        );
        expect(verdict.reason, ShaderFallbackReason.lowEndDevice);
      }
    });

    test('tidak terlihat fallback', () {
      final verdict = decideShaderEffect(
        ShaderEffectKind.transitionDissolve,
        ctx(visible: false),
      );
      expect(verdict.reason, ShaderFallbackReason.notVisible);
    });

    test('loop berhenti di background, transisi sekali jalan boleh', () {
      expect(
        decideShaderEffect(
          ShaderEffectKind.heroBackdrop,
          ctx(appForeground: false),
        ).reason,
        ShaderFallbackReason.appBackground,
      );
      expect(
        decideShaderEffect(
          ShaderEffectKind.transitionDissolve,
          ctx(appForeground: false),
        ).usesShader,
        isTrue,
      );
    });

    test('hemat baterai menghentikan loop saja', () {
      expect(
        decideShaderEffect(
          ShaderEffectKind.posterShimmer,
          ctx(batterySaver: true),
        ).reason,
        ShaderFallbackReason.batterySaver,
      );
      expect(
        decideShaderEffect(
          ShaderEffectKind.transitionDissolve,
          ctx(batterySaver: true),
        ).usesShader,
        isTrue,
      );
    });

    test('privasi menang atas reduced motion', () {
      final verdict = decideShaderEffect(
        ShaderEffectKind.heroBackdrop,
        ctx(contentSensitiveGated: true, animationsDisabled: true),
      );
      expect(verdict.reason, ShaderFallbackReason.sensitiveContent);
    });
  });

  group('kegagalan muat/kompilasi', () {
    test('di bawah plafon boleh coba lagi', () {
      expect(
        verdictAfterShaderFailure(
          compileFailure: true,
          attemptsSoFar: maxShaderLoadAttempts - 1,
        ).usesShader,
        isTrue,
      );
    });

    test('di plafon fallback permanen dengan alasan jujur', () {
      expect(
        verdictAfterShaderFailure(
          compileFailure: true,
          attemptsSoFar: maxShaderLoadAttempts,
        ).reason,
        ShaderFallbackReason.compileFailed,
      );
      expect(
        verdictAfterShaderFailure(
          compileFailure: false,
          attemptsSoFar: maxShaderLoadAttempts + 5,
        ).reason,
        ShaderFallbackReason.loadFailed,
      );
    });

    test('diagnostik tanpa path/judul/URL', () {
      final text = shaderFailureDiagnostic(
        ShaderEffectKind.heroBackdrop,
        compileFailure: true,
      );
      expect(text, contains('heroBackdrop'));
      expect(text, isNot(contains('.frag')));
      expect(text, isNot(contains('http')));
    });
  });

  group('anggaran', () {
    test('durasi dibatasi plafon registry', () {
      expect(
        boundedShaderDuration(
          ShaderEffectKind.transitionDissolve,
          const Duration(seconds: 5),
        ),
        const Duration(milliseconds: 600),
      );
      expect(
        boundedShaderDuration(
          ShaderEffectKind.heroBackdrop,
          const Duration(seconds: 3),
        ),
        const Duration(seconds: 3),
      );
    });

    test('durasi nol/negatif ditolak', () {
      expect(
        boundedShaderDuration(ShaderEffectKind.heroBackdrop, Duration.zero),
        isNull,
      );
      expect(
        boundedShaderDuration(
          ShaderEffectKind.heroBackdrop,
          const Duration(seconds: -1),
        ),
        isNull,
      );
    });

    test('skala resolusi dibatasi rentang hemat', () {
      expect(boundedShaderResolutionScale(2), maxShaderResolutionScale);
      expect(boundedShaderResolutionScale(0.1), minShaderResolutionScale);
      expect(boundedShaderResolutionScale(0.5), 0.5);
    });

    test('skala tidak sah ditolak', () {
      for (final value in [0.0, -1.0, double.nan, double.infinity]) {
        expect(boundedShaderResolutionScale(value), isNull);
      }
    });
  });

  group('uniform allowlist', () {
    test('uniform tema/waktu sah', () {
      expect(
        areAllowedShaderUniforms(['timeSeconds', 'progress', 'tintAlpha']),
        isTrue,
      );
      expect(areAllowedShaderUniforms(const []), isTrue);
    });

    test('judul/URL/token/id profil ditolak', () {
      for (final name in ['title', 'posterUrl', 'token', 'profileId']) {
        expect(areAllowedShaderUniforms(['progress', name]), isFalse);
      }
    });
  });

  group('gerbang adopsi', () {
    test('tertutup bawaan', () {
      expect(const FlutterShadersAdoptionGate().isOpen, isFalse);
    });

    test('satu syarat saja tidak membuka', () {
      expect(
        const FlutterShadersAdoptionGate(exactPinResolved: true).isOpen,
        isFalse,
      );
      expect(
        const FlutterShadersAdoptionGate(
          exactPinResolved: true,
          licenseVerified: true,
          assetRegistrationReviewed: true,
          fallbackWidgetTested: true,
          reducedMotionTested: true,
          goldenTested: true,
        ).isOpen,
        isFalse,
      );
    });

    test('semua syarat terbukti membuka', () {
      expect(
        const FlutterShadersAdoptionGate(
          exactPinResolved: true,
          licenseVerified: true,
          assetRegistrationReviewed: true,
          fallbackWidgetTested: true,
          reducedMotionTested: true,
          goldenTested: true,
          lowEndAndTvDeviceTested: true,
        ).isOpen,
        isTrue,
      );
    });
  });
}
