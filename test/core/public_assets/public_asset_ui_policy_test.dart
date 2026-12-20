import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/public_assets/public_asset_resolver.dart';
import 'package:hutatsu/core/public_assets/public_asset_ui_policy.dart';

void main() {
  const origin = 'https://hutatsu-assets.njirlah.workers.dev';
  PublicAssetUiConfig open({
    String originValue = origin,
    Set<PublicAssetUiSurface> surfaces = const {
      PublicAssetUiSurface.placeholderCover,
      PublicAssetUiSurface.extensionIcon,
      PublicAssetUiSurface.ogShare,
    },
    Duration ttl = const Duration(days: 7),
    Duration stale = const Duration(days: 1),
  }) =>
      PublicAssetUiConfig(
        gateOpen: true,
        origin: originValue,
        surfaces: surfaces,
        cacheTtl: ttl,
        staleWindow: stale,
      );

  PublicAssetUiRequest req({
    PublicAssetUiSurface surface = PublicAssetUiSurface.placeholderCover,
    String key = 'placeholder/anime.png',
    int width = 500,
    bool dataSaver = false,
    bool metered = false,
    bool incognito = false,
    Duration? cachedAge,
  }) =>
      PublicAssetUiRequest(
        surface: surface,
        key: key,
        displayWidthPx: width,
        dataSaver: dataSaver,
        metered: metered,
        incognito: incognito,
        cachedAge: cachedAge,
      );

  group('CF5 public asset UI policy', () {
    test('default config is null and plan is bundled only', () {
      expect(publicAssetUiDefaultConfig, isNull);
      final plan = planPublicAssetUi(req());
      expect(plan.isRefused, isFalse);
      expect(plan.touchesNetwork, isFalse);
      expect(plan.remoteUrls, isEmpty);
      expect(plan.steps.first, PublicAssetUiStep.bundledAsset);
    });

    test('closed gate is bundled only, not a refusal', () {
      final plan = planPublicAssetUi(
        req(),
        config: const PublicAssetUiConfig(
          gateOpen: false,
          origin: 'not a url',
          surfaces: {},
          cacheTtl: Duration.zero,
          staleWindow: Duration.zero,
        ),
      );
      expect(plan.isRefused, isFalse);
      expect(plan.touchesNetwork, isFalse);
    });

    test('open gate happy path: variant then original then bundled', () {
      final plan = planPublicAssetUi(req(), config: open());
      expect(plan.isRefused, isFalse);
      expect(plan.variant, PublicAssetVariant.w640);
      expect(plan.remoteUrls.length, 2);
      expect(plan.remoteUrls.first.queryParameters['v'], 'w640');
      expect(plan.remoteUrls.last.query, isEmpty);
      expect(
        plan.steps,
        [
          PublicAssetUiStep.remoteVariant,
          PublicAssetUiStep.remoteOriginal,
          PublicAssetUiStep.bundledAsset,
          PublicAssetUiStep.callerOriginal,
        ],
      );
    });

    test('custom domain origin refused (domain sendiri skip)', () {
      for (final bad in [
        'https://cdn.example.com',
        'http://hutatsu-assets.njirlah.workers.dev',
        'https://*.njirlah.workers.dev',
        'https://hutatsu-assets.njirlah.workers.dev:8443',
        'https://user@hutatsu-assets.njirlah.workers.dev',
        'https://hutatsu-assets.njirlah.workers.dev/assets',
        'https://workers.dev',
      ]) {
        final plan = planPublicAssetUi(req(), config: open(originValue: bad));
        expect(plan.refusal, PublicAssetUiRefusal.badOrigin, reason: bad);
      }
    });

    test('surface not enabled refused', () {
      final plan = planPublicAssetUi(
        req(),
        config: open(surfaces: {PublicAssetUiSurface.extensionIcon}),
      );
      expect(plan.refusal, PublicAssetUiRefusal.surfaceNotEnabled);
    });

    test('key must match surface prefix; JSON prefixes are not UI', () {
      final mismatch = planPublicAssetUi(
        req(key: 'icons/anime.png'),
        config: open(),
      );
      expect(mismatch.refusal, PublicAssetUiRefusal.keySurfaceMismatch);
      final json = planPublicAssetUi(
        req(key: 'ext-index/plugins/index.json'),
        config: open(),
      );
      expect(json.isRefused, isTrue);
      final avatar = planPublicAssetUi(
        req(key: 'avatar/user1.png'),
        config: open(),
      );
      expect(avatar.refusal, PublicAssetUiRefusal.invalidKey);
    });

    test('bad display width refused', () {
      for (final w in [0, -1, 8193]) {
        expect(
          planPublicAssetUi(req(width: w), config: open()).refusal,
          PublicAssetUiRefusal.badDisplayWidth,
        );
      }
    });

    test('bad cache window refused', () {
      expect(
        planPublicAssetUi(req(), config: open(ttl: Duration.zero)).refusal,
        PublicAssetUiRefusal.badCacheWindow,
      );
      expect(
        planPublicAssetUi(
          req(),
          config: open(
            ttl: const Duration(days: 1),
            stale: const Duration(days: 2),
          ),
        ).refusal,
        PublicAssetUiRefusal.badCacheWindow,
      );
    });

    test('variant buckets are fixed and capped', () {
      expect(
        publicAssetUiVariantFor(320, dataSaver: false),
        PublicAssetVariant.w320,
      );
      expect(
        publicAssetUiVariantFor(321, dataSaver: false),
        PublicAssetVariant.w640,
      );
      expect(
        publicAssetUiVariantFor(4000, dataSaver: false),
        PublicAssetVariant.w640,
      );
      expect(
        publicAssetUiVariantFor(4000, dataSaver: true),
        PublicAssetVariant.w320,
      );
    });

    test('incognito never touches network', () {
      final plan = planPublicAssetUi(req(incognito: true), config: open());
      expect(plan.touchesNetwork, isFalse);
      expect(plan.isRefused, isFalse);
    });

    test('data saver + metered placeholder stays bundled, icon fetches',
        () {
      final cover = planPublicAssetUi(
        req(dataSaver: true, metered: true),
        config: open(),
      );
      expect(cover.touchesNetwork, isFalse);
      final icon = planPublicAssetUi(
        req(
          surface: PublicAssetUiSurface.extensionIcon,
          key: 'icons/anime.png',
          dataSaver: true,
          metered: true,
        ),
        config: open(),
      );
      expect(icon.touchesNetwork, isTrue);
      expect(icon.variant, PublicAssetVariant.w320);
    });

    test('fresh cache served without network', () {
      final plan = planPublicAssetUi(
        req(cachedAge: const Duration(days: 1)),
        config: open(),
      );
      expect(plan.steps.first, PublicAssetUiStep.serveFreshCache);
      expect(plan.touchesNetwork, isFalse);
    });

    test('stale cache inside window is first step, remote refresh after',
        () {
      final plan = planPublicAssetUi(
        req(cachedAge: const Duration(days: 7, hours: 12)),
        config: open(),
      );
      expect(plan.steps.first, PublicAssetUiStep.serveStaleCache);
      expect(plan.touchesNetwork, isTrue);
      final tooOld = planPublicAssetUi(
        req(cachedAge: const Duration(days: 30)),
        config: open(),
      );
      expect(tooOld.steps, isNot(contains(PublicAssetUiStep.serveStaleCache)));
    });

    test('non-transformable asset resolves original only', () {
      final plan = planPublicAssetUi(
        req(
          surface: PublicAssetUiSurface.extensionIcon,
          key: 'icons/anime.svg',
        ),
        config: open(),
      );
      expect(plan.remoteUrls.length, 1);
      expect(plan.steps, isNot(contains(PublicAssetUiStep.remoteVariant)));
    });

    test('failure classification is fixed', () {
      expect(
        classifyPublicAssetUiFailure(429,
            imagesQuota: true, hasStaleCache: false),
        PublicAssetUiFailureAction.tryOriginalOnce,
      );
      expect(
        classifyPublicAssetUiFailure(404, hasStaleCache: true),
        PublicAssetUiFailureAction.bundledNoRetry,
      );
      expect(
        classifyPublicAssetUiFailure(403, hasStaleCache: false),
        PublicAssetUiFailureAction.disableSeamSession,
      );
      expect(
        classifyPublicAssetUiFailure(503, hasStaleCache: false),
        PublicAssetUiFailureAction.retryThenBundled,
      );
      expect(
        classifyPublicAssetUiFailure(null, hasStaleCache: true),
        PublicAssetUiFailureAction.staleCacheOrBundled,
      );
      expect(
        classifyPublicAssetUiFailure(null, hasStaleCache: false),
        PublicAssetUiFailureAction.retryThenBundled,
      );
      expect(publicAssetUiRetryBackoff.length, 2);
    });
  });
}
