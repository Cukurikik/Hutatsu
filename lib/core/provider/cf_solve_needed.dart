import 'package:hutatsu/core/aniyomi/aniyomi_source_info.dart'
    show normalizeCloudflareSolveUrl;
import 'package:hutatsu/core/types/id_url_types.dart';
/// Remembers which JS-provider hosts hit a Cloudflare challenge while a
/// solve was deliberately suppressed — see `_suppressCfSolve` in
/// `_JsHost._runCall`/`_onFetch` (provider_manager.dart), set for the
/// duration of a `search` call so a passive multi-source sweep never pops
/// the blocking WebView solver.
///
/// Z Mode matches a metadata title to a source BY searching it, so a
/// suppressed challenge makes that source return nothing and the matcher
/// silently drops it — nothing else records that the source would have
/// worked after a solve. Same shape as [NovelCloudflare]
/// (lib/core/lnreader/novel_cloudflare.dart): a provider swallows its own
/// failure (an empty result, not an exception), so the fact gets stashed
/// here for whoever renders the affected UI to pick up and act on.
///
/// In-memory only, on purpose: this is a transient signal, not a
/// preference. A stale "needs solving" flag would nag about a host that has
/// since started working, so it is never persisted to Hive.
class CfSolveNeeded {
  CfSolveNeeded._();

  // host -> (sourceId, challenge url). sourceId is best-effort — the JS
  // bootstrap tags every fetch with its provider's __src, but that's null
  // for a request made outside any loaded provider's namespace.
  static final Map<String, ({SourceId? sourceId, WebUrl url})> _hosts = {};

  // Siklus78: caller host -> validated latch key, for clear() only.
  // Solve success clears by the caller host (provider_manager and the
  // native extension services), which may differ from the validated
  // URL host the latch is keyed by; without this alias that clear
  // removed nothing and the latch stayed stale. hostFlagged() never
  // consults the alias, so a caller host still cannot flag itself.
  static final Map<String, String> _clearAlias = {};

  static String _key(String host) {
    var h = host.trim().toLowerCase();
    if (h.endsWith('.')) h = h.substring(0, h.length - 1);
    return h;
  }

  /// Fail-closed (siklus76): only a URL the one S74 definition accepts is
  /// latched, and the key host is bound to that validated URL's host — a
  /// caller-supplied host can never point the solver at another origin.
  static void needsSolve(HostName host, WebUrl url, {SourceId? sourceId}) {
    final clean = normalizeCloudflareSolveUrl(url, '');
    if (clean.isEmpty) return;
    final key = _key(Uri.parse(clean).host);
    _hosts[HostName(key)] = (sourceId: sourceId, url: clean);
    final caller = _key(host);
    if (caller.isNotEmpty && caller != key) {
      _clearAlias[caller] = key;
    } else {
      _clearAlias.remove(caller);
    }
  }

  /// Clears the flag for [host] — call once a solve for it succeeds.
  /// [host] may be the validated latch host or the caller host that
  /// latched it (siklus78 alias); either spelling, any case, with or
  /// without a trailing dot, removes the latch and its aliases so a
  /// stale alias can never clear a later latch for the same host.
  static void clear(HostName host) {
    final key = _key(host);
    final removed = _hosts.remove(HostName(key));
    final target = _clearAlias.remove(key);
    if (target != null) {
      _hosts.remove(HostName(target));
      _clearAlias.removeWhere((_, v) => v == target);
    }
    if (removed != null) {
      _clearAlias.removeWhere((_, v) => v == key);
    }
  }

  static bool hostFlagged(HostName host) =>
      _hosts.containsKey(HostName(_key(host)));

  static bool sourceFlagged(SourceId sourceId) =>
      _hosts.values.any((v) => v.sourceId == sourceId);

  /// The challenge url recorded for [sourceId], or null when it isn't flagged.
  static String? urlFor(SourceId sourceId) {
    for (final v in _hosts.values) {
      if (v.sourceId == sourceId) return v.url;
    }
    return null;
  }

  /// The challenge url for the first of [sourceIds] that's flagged, or null.
  static String? urlForAny(Iterable<SourceId> sourceIds) {
    for (final id in sourceIds) {
      final u = urlFor(id);
      if (u != null) return u;
    }
    return null;
  }
}
