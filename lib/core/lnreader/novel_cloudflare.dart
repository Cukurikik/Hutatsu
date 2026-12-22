import 'package:hutatsu/core/aniyomi/aniyomi_source_info.dart'
    show normalizeCloudflareSolveUrl;
import 'package:hutatsu/core/types/id_url_types.dart';
/// Remembers that a novel source's last fetch hit a Cloudflare challenge.
///
/// Why a latch rather than an exception: an LNReader plugin is JavaScript and
/// catches its own fetch failures, so a rejected request surfaces as an empty
/// result list — nothing propagates out of the runtime for the UI to catch.
///
/// The prompt this drives is not cosmetic. Solving mints a `cf_clearance` under
/// the device's real User-Agent, which NovelHttp's cookie jar then sends; a
/// fresh install has no such cookie and stays blocked without it (verified —
/// with the right UA but no cookie, the source still fails).
///
/// In-memory on purpose: a clearance is short-lived, and a stale "needs
/// solving" flag would nag about a site that has since started working.
class NovelCloudflare {
  NovelCloudflare._();

  static WebUrl? _pendingUrl;

  /// The page to open in the solver, or null when nothing is waiting.
  static WebUrl? get pendingUrl => _pendingUrl;

  /// Fail-closed (siklus76): junk from the native injector is dropped and
  /// a previously latched valid URL stays pending.
  static void needsSolve(WebUrl url) {
    final clean = normalizeCloudflareSolveUrl(url, '');
    if (clean.isEmpty) return;
    _pendingUrl = clean;
  }

  static void clear() => _pendingUrl = null;
}
