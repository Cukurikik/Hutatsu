/// CF5 — Public-asset UI seam: PURE policy foundation.
///
/// [PublicAssetResolver] already resolves `hutatsu-assets` Worker
/// URLs and is called today only for the machine-readable
/// `ext-index/` fetch. No UI surface (placeholder covers, extension
/// icons, OG/share images) calls it yet. This policy is the missing
/// activation contract for that UI seam, so a future wiring round
/// cannot half-activate it:
///
/// * Nothing is configured by default and the gate is CLOSED:
///   every plan is "bundled/caller original only", exactly today's
///   behaviour, so shipping this file changes nothing on screen.
/// * Half-on is impossible. An OPEN gate with an inadmissible
///   configuration or request is a refusal with a reason, never a
///   silent partial remote fetch.
/// * No custom domain (owner decision, domain sendiri SKIP): the
///   origin must be an exact `https://<worker>.workers.dev` host
///   with no credentials, port, path, query, wildcard, or IP.
/// * Surfaces are a closed set mapped 1:1 to key prefixes.
///   Machine-readable prefixes (`ext-index/`, `release/`) are not
///   UI and are refused here; avatars/user data can never resolve
///   through this seam (the resolver allowlist already refuses
///   them, and the surface/prefix match refuses them again).
/// * Variants stay the two fixed Cloudflare widths. The bucket is
///   chosen from the measured display width, capped under data
///   saver; arbitrary widths are impossible by construction.
/// * Privacy/cost fail-closed: incognito never fetches remotely,
///   and data-saver on a metered link serves the bundled
///   placeholder instead of spending the user's quota on it.
/// * Failure handling is fixed: Images-quota (9422) falls back to
///   the untransformed original once, 404 goes straight to the
///   bundled asset with no retry, 401/403 disables the seam for
///   the session (misconfiguration, retrying cannot help), and
///   429/5xx/timeout retry at most twice with fixed backoff,
///   serving a stale cache entry inside its stale window first.
library;

import 'public_asset_resolver.dart';

/// UI surfaces allowed to use the public-asset seam. Closed on
/// purpose: a caller cannot invent a fourth surface.
enum PublicAssetUiSurface {
  placeholderCover('placeholder/'),
  extensionIcon('icons/'),
  ogShare('og/');

  const PublicAssetUiSurface(this.keyPrefix);

  /// The only key prefix this surface may resolve.
  final String keyPrefix;
}

/// One step a UI caller may try, in plan order.
enum PublicAssetUiStep {
  serveFreshCache,
  serveStaleCache,
  remoteVariant,
  remoteOriginal,
  bundledAsset,
  callerOriginal,
}

/// Why an open-gate plan was refused.
enum PublicAssetUiRefusal {
  badOrigin,
  surfaceNotEnabled,
  invalidKey,
  keySurfaceMismatch,
  badDisplayWidth,
  badCacheWindow,
}

/// What to do after a remote fetch failure.
enum PublicAssetUiFailureAction {
  tryOriginalOnce,
  bundledNoRetry,
  disableSeamSession,
  retryThenBundled,
  staleCacheOrBundled,
}

/// Activation configuration. Registered by nobody by default; an
/// owner/UI wiring round supplies it together with the open gate.
class PublicAssetUiConfig {
  const PublicAssetUiConfig({
    required this.gateOpen,
    required this.origin,
    required this.surfaces,
    required this.cacheTtl,
    required this.staleWindow,
  });

  final bool gateOpen;

  /// Exact workers.dev origin, e.g.
  /// `https://hutatsu-assets.njirlah.workers.dev`.
  final String origin;

  final Set<PublicAssetUiSurface> surfaces;

  /// Fresh-cache lifetime; admissible range 1 hour .. 90 days.
  final Duration cacheTtl;

  /// Extra window a stale entry may be served on failure;
  /// admissible range zero .. [cacheTtl].
  final Duration staleWindow;
}

/// No configuration is registered by default: UI surfaces keep
/// using bundled/caller assets exactly as today.
const PublicAssetUiConfig? publicAssetUiDefaultConfig = null;

/// One UI asset request. Pure values only; no widget, no I/O.
class PublicAssetUiRequest {
  const PublicAssetUiRequest({
    required this.surface,
    required this.key,
    required this.displayWidthPx,
    this.dataSaver = false,
    this.metered = false,
    this.incognito = false,
    this.cachedAge,
  });

  final PublicAssetUiSurface surface;
  final String key;

  /// Measured display width in physical pixels (logical x DPR),
  /// already rounded by the caller. Admissible 1 .. 8192.
  final int displayWidthPx;

  final bool dataSaver;
  final bool metered;
  final bool incognito;

  /// Age of the cached copy, or null when nothing is cached.
  final Duration? cachedAge;
}

/// A resolved plan: ordered steps plus the remote URLs for the
/// remote steps (variant first, then original), or a refusal.
class PublicAssetUiPlan {
  const PublicAssetUiPlan._({
    required this.steps,
    required this.remoteUrls,
    required this.variant,
    required this.refusal,
  });

  factory PublicAssetUiPlan.bundledOnly() => const PublicAssetUiPlan._(
        steps: [
          PublicAssetUiStep.bundledAsset,
          PublicAssetUiStep.callerOriginal,
        ],
        remoteUrls: [],
        variant: null,
        refusal: null,
      );

  factory PublicAssetUiPlan.refused(PublicAssetUiRefusal refusal) =>
      PublicAssetUiPlan._(
        steps: const [],
        remoteUrls: const [],
        variant: null,
        refusal: refusal,
      );

  final List<PublicAssetUiStep> steps;
  final List<Uri> remoteUrls;
  final PublicAssetVariant? variant;
  final PublicAssetUiRefusal? refusal;

  bool get isRefused => refusal != null;
  bool get touchesNetwork =>
      steps.contains(PublicAssetUiStep.remoteVariant) ||
      steps.contains(PublicAssetUiStep.remoteOriginal);
}

/// Fixed retry backoff for transient failures: at most two
/// retries, never a caller-invented schedule.
const List<Duration> publicAssetUiRetryBackoff = [
  Duration(seconds: 1),
  Duration(seconds: 4),
];

bool _isWorkersDevOrigin(String origin) {
  final uri = Uri.tryParse(origin);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.userInfo.isNotEmpty ||
      uri.hasPort ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.path.isNotEmpty && uri.path != '/')) {
    return false;
  }
  final host = uri.host;
  if (host.contains('*') || !host.endsWith('.workers.dev')) return false;
  final labels = host.split('.');
  // <worker>.<account>.workers.dev, every label non-empty and not
  // an IP literal.
  if (labels.length < 4 || labels.any((l) => l.isEmpty)) return false;
  if (labels.every((l) => int.tryParse(l) != null)) return false;
  return true;
}

/// The fixed variant bucket for a measured width. Data saver caps
/// at the small variant; nothing ever exceeds w640.
PublicAssetVariant publicAssetUiVariantFor(
  int displayWidthPx, {
  required bool dataSaver,
}) {
  if (dataSaver || displayWidthPx <= PublicAssetVariant.w320.width) {
    return PublicAssetVariant.w320;
  }
  return PublicAssetVariant.w640;
}

/// Plan one UI asset resolution under [config] (null = default,
/// bundled only). Pure and deterministic.
PublicAssetUiPlan planPublicAssetUi(
  PublicAssetUiRequest request, {
  PublicAssetUiConfig? config = publicAssetUiDefaultConfig,
}) {
  // Closed gate / no configuration: not an error, simply today.
  if (config == null || !config.gateOpen) {
    return PublicAssetUiPlan.bundledOnly();
  }
  // Open gate: everything must be admissible, or refuse whole.
  if (!_isWorkersDevOrigin(config.origin)) {
    return PublicAssetUiPlan.refused(PublicAssetUiRefusal.badOrigin);
  }
  if (config.cacheTtl < const Duration(hours: 1) ||
      config.cacheTtl > const Duration(days: 90) ||
      config.staleWindow.isNegative ||
      config.staleWindow > config.cacheTtl) {
    return PublicAssetUiPlan.refused(PublicAssetUiRefusal.badCacheWindow);
  }
  if (!config.surfaces.contains(request.surface)) {
    return PublicAssetUiPlan.refused(
      PublicAssetUiRefusal.surfaceNotEnabled,
    );
  }
  if (request.displayWidthPx < 1 || request.displayWidthPx > 8192) {
    return PublicAssetUiPlan.refused(PublicAssetUiRefusal.badDisplayWidth);
  }
  if (!PublicAssetResolver.isValidKey(request.key)) {
    return PublicAssetUiPlan.refused(PublicAssetUiRefusal.invalidKey);
  }
  if (!request.key.startsWith(request.surface.keyPrefix)) {
    return PublicAssetUiPlan.refused(
      PublicAssetUiRefusal.keySurfaceMismatch,
    );
  }
  // Privacy/cost fail-closed, still a valid (bundled) plan.
  if (request.incognito) return PublicAssetUiPlan.bundledOnly();
  if (request.dataSaver &&
      request.metered &&
      request.surface == PublicAssetUiSurface.placeholderCover) {
    return PublicAssetUiPlan.bundledOnly();
  }
  final cachedAge = request.cachedAge;
  if (cachedAge != null && !cachedAge.isNegative) {
    if (cachedAge <= config.cacheTtl) {
      return const PublicAssetUiPlan._(
        steps: [
          PublicAssetUiStep.serveFreshCache,
          PublicAssetUiStep.bundledAsset,
        ],
        remoteUrls: [],
        variant: null,
        refusal: null,
      );
    }
  }
  final variant = publicAssetUiVariantFor(
    request.displayWidthPx,
    dataSaver: request.dataSaver,
  );
  final resolver = PublicAssetResolver(baseUrl: config.origin);
  final urls = resolver.fallbackChain(request.key, variant: variant);
  if (urls.isEmpty) {
    return PublicAssetUiPlan.refused(PublicAssetUiRefusal.invalidKey);
  }
  final staleUsable = cachedAge != null &&
      !cachedAge.isNegative &&
      cachedAge <= config.cacheTtl + config.staleWindow;
  return PublicAssetUiPlan._(
    steps: [
      if (staleUsable) PublicAssetUiStep.serveStaleCache,
      if (urls.length > 1) PublicAssetUiStep.remoteVariant,
      PublicAssetUiStep.remoteOriginal,
      PublicAssetUiStep.bundledAsset,
      PublicAssetUiStep.callerOriginal,
    ],
    remoteUrls: urls,
    variant: variant,
    refusal: null,
  );
}

/// Fixed failure classification. [statusCode] null = network
/// error/timeout. Cloudflare Images quota is error 9422, surfaced
/// by the Worker as a 429 with that code in the body; callers pass
/// [imagesQuota] when they saw it, and it wins over plain 429.
PublicAssetUiFailureAction classifyPublicAssetUiFailure(
  int? statusCode, {
  bool imagesQuota = false,
  required bool hasStaleCache,
}) {
  if (imagesQuota) return PublicAssetUiFailureAction.tryOriginalOnce;
  if (statusCode == 404 || statusCode == 410) {
    return PublicAssetUiFailureAction.bundledNoRetry;
  }
  if (statusCode == 401 || statusCode == 403) {
    return PublicAssetUiFailureAction.disableSeamSession;
  }
  if (statusCode == null) {
    return hasStaleCache
        ? PublicAssetUiFailureAction.staleCacheOrBundled
        : PublicAssetUiFailureAction.retryThenBundled;
  }
  if (statusCode == 429 || statusCode >= 500) {
    return PublicAssetUiFailureAction.retryThenBundled;
  }
  return PublicAssetUiFailureAction.bundledNoRetry;
}
