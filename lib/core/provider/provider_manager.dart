import '../profiles/profile_sources.dart';
import '../ui/global_messenger.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import '../repository/repo_update.dart';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

import '../aniyomi/aniyomi_extension_service.dart';
import '../cache/index_cache.dart';
import '../time/clock.dart';
import '../aniyomi/aniyomi_provider.dart';
import '../aniyomi/aniyomi_update.dart';
import '../async/single_flight.dart';
import '../error/exceptions.dart';
import '../models/episode.dart';
import '../models/home_section.dart';
import '../models/media_detail.dart';
import '../models/media_item.dart';
import '../models/page_content.dart';
import '../models/provider_info.dart';
import '../models/video_source.dart';
import '../network/bounded_stream.dart';
import '../network/public_https_url.dart';
import '../platform/apple_tv.dart';
import 'base_provider.dart';
import 'cf_clearance_store.dart';
import 'cf_solve_needed.dart';
import 'crypto_ops.dart';
import 'js_bootstrap.dart';
import 'js_call_scheduler.dart';
import 'js_channel_payload.dart';
import 'js_engine.dart';
import 'reading_provider.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

enum ProviderHealthStatus { healthy, degraded, broken }

class _ProviderHealth {
  _ProviderHealth({
    required this.failures,
    required this.lastError,
    required this.status,
  });
  final int failures;
  final String lastError;
  final ProviderHealthStatus status;
}

/// Single shared QuickJS runtime hosting every provider as
/// `__providers[sourceId]` and every extractor as `__extractors[host]`.
/// A Cloudflare **block** (error 1020), as opposed to a challenge.
///
/// The two look alike from the outside: both are a 403 served by Cloudflare, and
/// the block page even loads the same challenge-platform script, so the
/// challenge predicate says yes to both — and the app answers a block by opening
/// a solver that can never clear it. A block has no puzzle; the host refuses this
/// client outright, and kwik.cx refuses every HTTP/1.1 request whatever cookie it
/// carries. Only the wording separates them: a real challenge says "just a
/// moment", a block says it has blocked you.
bool looksLikeCloudflareBlock(int status, String body) {
  if (status != 403) return false;
  final b = body.toLowerCase();
  if (b.contains('just a moment') || b.contains('cf-chl')) return false;
  return b.contains('you have been blocked') || b.contains('error code: 1020');
}

/// Whether a JS-provider response is a Cloudflare challenge the WebView solver
/// could actually pass.
///
/// `server: cloudflare` used to be enough on its own. It is not evidence of
/// anything: Cloudflare fronts a large slice of the web and stamps that header
/// on every ordinary 403 it serves — a hotlink block on a stream CDN, a WAF
/// rule, an expired token. Each of those got latched as "needs a solve", which
/// made the resolver skip the source entirely and put up a button that opened
/// a WebView with no challenge in it, so the solve could never succeed. Across
/// 37 shared reports that was 22 sources flagged and not one solved; on the dev
/// phone it was `fetch.nexabloom.top` (403, `server: cloudflare`, no challenge
/// anywhere in the body) taking AniKoto out of every sweep.
///
/// So Cloudflare has to actually say it is challenging: the `cf-mitigated`
/// header it sets on a real one, or the interstitial's own markup.
///
/// Scope is deliberately the JS providers only. CloudStream keeps its own
/// predicate in PluginHost.kt, and Aniyomi/Mihon/LNReader theirs — none of
/// them route through here.
@visibleForTesting
bool looksLikeCfChallenge({
  required int status,
  required String body,
  String? cfMitigated,
}) {
  if (status != 403 && status != 503) return false;
  if ((cfMitigated ?? '').toLowerCase().contains('challenge')) return true;
  final b = body.toLowerCase();
  return b.contains('just a moment') ||
      b.contains('challenge-platform') ||
      b.contains('cf-chl') ||
      b.contains('checking your browser') ||
      b.contains('enable javascript and cookies');
}

/// Thrown instead of running a queued provider call whose caller has gone.
///
/// Its own type so a caller can tell "you left" apart from a real failure: a
/// screen that has closed must not record this against the source's health,
/// and must not show an error nobody is there to read.
class ProviderCallAbandoned implements Exception {
  const ProviderCallAbandoned();
  @override
  String toString() => 'Provider call abandoned — the caller had gone';
}

class _JsHost {
  /// Hard ceiling on any single provider fetch, whatever the source asked for.
  /// A source's patience must not become everyone else's stall.
  static const int maxProviderFetchTimeoutMs = 25000;

  /// Hard ceiling on a whole `call`, across every fetch it chains. The engine
  /// runs one call at a time, so this is what stops one slow source freezing
  /// the app instead of just its own screen.
  static const Duration maxProviderCallTimeout = Duration(seconds: 25);

  _JsHost({required this.dio}) {
    _engine = JsEngine(onChannel: _onChannel, polling: isAppleTv);
  }

  /// Everything the runtime asks Dart for. Deliberately all still on THIS
  /// isolate even when the engine is on its own: fetch needs Dio, the native
  /// Cloudflare solver, the Hive clearance store and [CfSolveNeeded]; console
  /// needs the app log. A port hop costs microseconds against an HTTP request,
  /// and this way none of that has to learn about isolates.
  void _onChannel(String channel, Object? payload) {
    switch (channel) {
      case 'fetch':
        _onFetch(payload);
      case 'console':
        _onConsole(payload);
      case 'crypto':
        _onCrypto(payload);
      case 'timer':
        _onTimer(payload);
    }
  }

  final Dio dio;
  late final JsEngine _engine;

  /// The Nuvio scraper runtime: a SEPARATE QuickJS engine from the
  /// provider host, built lazily on first scraper use. This is the
  /// security boundary for third-party scraper code (ronde 49
  /// review H1): scrapers previously shared the provider runtime,
  /// where `window = globalThis` handed them `__fetch` (whose
  /// routing trusted the caller's claimed `__src`, so a scraper
  /// could impersonate a provider and fetch loopback with the URL
  /// logged), `__console` (spoofable the same way), `__settings`
  /// (every provider's user settings, tokens included), and
  /// `__providers` itself (overwritable).
  ///
  /// Here there are no provider channels to steal: the engine
  /// registers no sendMessage channels (flutter_js binds each
  /// channel name to one runtime, last writer wins — registering
  /// would steal the provider host's), XHR/fetch injection is off,
  /// and Dart services the JS outbox by polling, exactly like the
  /// LNReader runtime. Every fetch that comes out of this runtime
  /// goes through the strict Nuvio path whatever `__src` it
  /// claims; console is dropped; `__settings`/`__providers` in
  /// this runtime are empty and locked (see [_hardenNuvioRuntime]).
  JsEngine? _nuvioEngine;
  Future<JsEngine>? _nuvioReady;

  Future<JsEngine> _ensureNuvioEngine() {
    final ready = _nuvioReady;
    if (ready != null) return ready;
    final engine = JsEngine(
      onChannel: (_, _) {},
      polling: true,
      registerChannels: false,
      xhr: false,
    );
    _nuvioEngine = engine;
    final future = () async {
      await engine.ready;
      final r = await engine.eval(_nuvioHardeningJs);
      if (r.isError) {
        throw JsRuntimeException('Nuvio runtime hardening failed: ${r.value}');
      }
      return engine;
    }();
    _nuvioReady = future;
    // A failed build must not be cached forever; the next scraper
    // load retries instead of replaying the same rejection.
    future.catchError((Object _) {
      if (identical(_nuvioReady, future)) {
        _nuvioReady = null;
        _nuvioEngine = null;
        engine.dispose();
      }
      return engine;
    });
    return future;
  }

  /// Locks the provider-shaped globals and the plumbing inside the
  /// Nuvio runtime. `__providers`/`__settings`/`__extractors` do
  /// not exist here in any meaningful sense — they are frozen
  /// empty objects, so a scraper reading them gets nothing and
  /// overwriting them fails. The bridge functions are locked so
  /// one scraper cannot replace the fetch/console/resolve plumbing
  /// another scraper (or Dart) relies on. `sendMessage` and
  /// `XMLHttpRequest` are removed: no channel out of this runtime
  /// exists except the polled outbox Dart services strictly.
  static const String _nuvioHardeningJs = r'''
(function() {
  function lock(name, value) {
    try {
      Object.defineProperty(globalThis, name, {
        value: value, writable: false, configurable: false
      });
    } catch (e) { /* lock best-effort: already non-configurable stays locked */ }
  }
  lock('__providers', Object.freeze({}));
  lock('__settings', Object.freeze({}));
  lock('__extractors', Object.freeze({}));
  lock('__nuvioScrapers', globalThis.__nuvioScrapers || {});
  ['__fetch', '__console', '__resolveFetch', '__rejectFetch',
   '__resolveCrypto', '__rejectCrypto',
   '__callNuvioScraper'].forEach(function(name) {
    lock(name, globalThis[name]);
  });
  // flutter_js's own setTimeout rides sendMessage, which this
  // runtime must not expose; timers go through the polled outbox
  // instead, with their own registry Dart fires via __fireTimer.
  var timers = {};
  var timerSeq = 0;
  lock('__fireTimer', function(id) {
    var fn = timers[id];
    if (!fn) return;
    delete timers[id];
    try { fn(); } catch (e) { /* timer callback error must not break the timer registry */ }
  });
  lock('setTimeout', function(fn, ms) {
    var id = 't' + (++timerSeq);
    timers[id] = fn;
    globalThis.__nativeRequests.push({
      channel: 'timer', payload: { id: id, ms: ms || 0 }
    });
    return id;
  });
  lock('clearTimeout', function(id) { delete timers[id]; });
  // The runtime's own console would log scraper text (stream
  // URLs, tokens) straight to the app log; the wrapper's local
  // console is dropped by Dart, and the global one is a no-op.
  var noop = function() {};
  lock('console', Object.freeze({
    log: noop, warn: noop, error: noop, info: noop, debug: noop
  }));
  lock('sendMessage', undefined);
  lock('XMLHttpRequest', undefined);
})();
''';
  final Map<String, JsProvider> providers = {};
  int _providerCallSeq = 0;

  // Serialize every provider call onto ONE queue. flutter_js/QuickJS is single-
  // threaded and non-reentrant; overlapping calls race its async FFI callback
  // ("Callback invoked after it has been deleted" → native SIGABRT, the frequent
  // crash). Running calls strictly one-at-a-time removes that race. The runtime's
  // OWN re-entrant resolves (__resolveFetch/__fireTimer/__resolveCrypto) do NOT
  // take this lock, so an in-flight call can still be fed while it pumps the JS
  // event loop — i.e. this can't deadlock.

  // Cloudflare bridge: JS providers opt into a CF-cleared request via
  // fetch(url, { browser: true }). We reuse the native WebView solver (the same
  // one the CloudStream side uses) over a MethodChannel and cache the solved
  // clearance cookie + matching User-Agent per host. Android-only; on platforms
  // without the handler the invoke throws and we fall back to a plain request.
  static const MethodChannel _cf = MethodChannel('hutatsu/cloudstream');

  final Map<String, String> _cfCookie = {}; // host -> cf_clearance cookie(s)
  // Persists solved clearances across restarts so a JS source cleared once
  // doesn't re-pop the "Verifying…" solver every fresh session (the CS path gets
  // this for free via the CookieManager jar; the Dart Dio client does not).
  final CfClearanceStore _cfStore = CfClearanceStore();
  // Negative cache: hosts where a solve just failed (e.g. a dead/parked domain
  // that never yields a clearance cookie). NOTE (2026-12-08, CI fix): the
  // cool-off check that read this map (_cfRecentlyFailed + _cfFailTtlMs) was
  // removed with the OWNER-DISABLED Cloudflare helpers — the map is still
  // written by _solveCfImpl, but nothing consults it until that handling is
  // restored (see the OWNER-DISABLED note in _onFetch).
  final Map<String, int> _cfFailedAt = {}; // host -> ms of last failed solve
  // In-flight solves keyed by host: concurrent requests (e.g. getHome fetching
  // several pages at once) share ONE 30s WebView solve instead of each spawning
  // its own — otherwise a single page load fires N parallel solvers.
  final _cfInflight = SingleFlight<String, void>();

  // While a `search` runs, never pop the blocking CF WebView solver: search is
  // a passive multi-source sweep, so a background source's challenge must not
  // hijack the screen. Cached clearance is still applied; an unsolved CF source
  // just returns nothing for search. The solve happens later, when the user
  // actually opens/plays from that source.
  bool _suppressCfSolve = false;

  /// Held above zero while a PASSIVE survey runs — the "where to watch" probe,
  /// which asks every source whether it lists an episode.
  ///
  /// Same rule as `search`, for the same reason, but it cannot be inferred
  /// from the method name: a probe calls `getEpisodes`, which on a normal play
  /// absolutely should solve a challenge. Measured on device, a probe of one
  /// Cloudflare-protected source launched the blocking WebView solver in the
  /// background and stalled the app for twelve seconds — long after the probe
  /// itself had been abandoned at its five-second budget.
  ///
  /// A counter, not a bool, so overlapping surveys can't clear each other's
  /// suppression on the way out.
  int _passiveDepth = 0;

  /// Runs [body] with the blocking Cloudflare solver disabled. A challenged
  /// source simply answers "nothing" and is recorded via [CfSolveNeeded], so
  /// the UI can still offer a manual solve later.
  Future<T> asPassiveSweep<T>(Future<T> Function() body) async {
    _passiveDepth++;
    try {
      return await body();
    } finally {
      _passiveDepth--;
    }
  }

  final Map<String, _ProviderHealth> _health = {};

  ProviderHealthStatus healthFor(SourceId sourceId) =>
      _health[sourceId]?.status ?? ProviderHealthStatus.healthy;
  String? lastErrorFor(SourceId sourceId) => _health[sourceId]?.lastError;
  int failuresFor(SourceId sourceId) => _health[sourceId]?.failures ?? 0;
  void resetHealth(SourceId sourceId) => _health.remove(sourceId);

  /// Awaits the engine so a bootstrap failure surfaces here rather than as a
  /// pile of confusing per-call errors later.
  Future<void> loadProvider(SourceId sourceId, String jsSource) async {
    await _engine.ready;
    final r = await _engine.eval(wrapProviderSource(sourceId, jsSource));
    if (r.isError) {
      throw JsRuntimeException(
        'Provider eval failed for $sourceId: ${r.value}',
      );
    }
  }

  Future<void> loadExtractor(ExtractorId extractorId, String jsSource) async {
    await _engine.ready;
    final r = await _engine.eval(wrapExtractorSource(extractorId, jsSource));
    if (r.isError) {
      throw JsRuntimeException(
        'Extractor eval failed for $extractorId: ${r.value}',
      );
    }
  }

  void removeProvider(SourceId sourceId) {
    _engine.post('delete globalThis.__providers[${jsonEncode(sourceId)}];');
  }

  /// Loads one Nuvio scraper into the separate Nuvio runtime.
  /// Deliberately not [loadProvider]: scrapers are not Hutatsu
  /// providers, must not appear in the provider map, and must
  /// never share a runtime with provider code or settings.
  Future<void> loadNuvioScraper(
    SourceId sourceId,
    String jsSource, {
    required String scraperId,
    required String platform,
  }) async {
    final engine = await _ensureNuvioEngine();
    final r = await engine.eval(
      wrapNuvioScraperSource(
        sourceId,
        jsSource,
        scraperId: scraperId,
        platform: platform,
      ),
    );
    if (r.isError) {
      throw JsRuntimeException(
        'Nuvio scraper eval failed for $sourceId: ${r.value}',
      );
    }
  }

  void removeNuvioScraper(SourceId sourceId) {
    // Never build the runtime just to delete from it.
    _nuvioEngine?.post(
      'delete globalThis.__nuvioScrapers[${jsonEncode(sourceId)}];',
    );
    resetHealth(sourceId);
  }

  /// Evaluates a bundled support library (the cheerio bundle) into
  /// the Nuvio runtime — never the provider runtime, so the
  /// globals the bundle installs (`process`, `Buffer`, `URL`, ...)
  /// exist only where scrapers run. Internal callers only; the JS
  /// is an app asset, never third-party code. `__cheerio` is
  /// locked afterwards so a scraper cannot swap it for the next.
  Future<void> evalAuxiliary(String js) async {
    final engine = await _ensureNuvioEngine();
    final r = await engine.eval(js);
    if (r.isError) {
      throw JsRuntimeException('Auxiliary eval failed: ${r.value}');
    }
    await engine.eval(
      'if (globalThis.__cheerio) { try {'
      ' Object.defineProperty(globalThis, "__cheerio",'
      ' { value: globalThis.__cheerio, writable: false,'
      ' configurable: false }); } catch (e) { /* cheerio lock best-effort: already non-configurable stays locked */ } }',
    );
  }

  /// Pushes [settings] into the JS runtime as `__settings[sourceId]`.
  /// Best-effort and never throws — the result is only read to log a failure.
  /// Replaces the slot entirely so cleared keys disappear from the JS side
  /// too. Providers read it as `__settings[__SOURCE_ID]` inside their wrapped
  /// closure.
  void setSettings(SourceId sourceId, Map<String, dynamic> settings) {
    _engine
        .eval('__settings[${jsonEncode(sourceId)}] = ${jsonEncode(settings)};')
        .then((r) {
          if (r.isError) {
            ErrorReporting.debug('[settings] push failed for $sourceId: ${r.value}');
          }
        })
        .catchError((Object e) {
          ErrorReporting.debug('[settings] push failed for $sourceId: $e');
        });
  }

  final _scheduler = JsCallScheduler();

  /// Reads the zone the call was scheduled in. A zone rather than a parameter
  /// because the call chain is six layers deep and threading a lane flag
  /// through all of them is a diff nobody can review — so only the few
  /// fire-and-forget origins set it, and everything else stays interactive.
  CallLane _laneNow() => Zone.current[ProviderManager.backgroundKey] == true
      ? CallLane.background
      : CallLane.interactive;

  Future<String> call(
    SourceId sourceId,
    String method,
    List<Object?> args, {
    Duration timeout = const Duration(seconds: 15),
    bool Function()? abandoned,
    bool nuvio = false,
  }) async {
    try {
      final v = await _scheduler
          .enqueue<String>(
            sourceId,
            method,
            () => _runCall(sourceId, method, args, timeout, nuvio: nuvio),
            lane: _laneNow(),
            abandoned: abandoned,
          )
          // One call owns the shared engine, so a call that overruns holds
          // every other source hostage. `maxProviderFetchTimeoutMs` bounds a
          // single fetch, but a call is several fetches chained inside the
          // provider, so the total could still reach ~30s (measured: a
          // `fuckingfast.net` download ran 30306ms and 82 calls queued behind
          // it, each then burning the full queue wait). Bound the whole call
          // so one slow site costs its own search and nothing else.
          .timeout(maxProviderCallTimeout);
      _health.remove(sourceId);
      return v;
    } on ProviderCallAbandoned {
      // The viewer left. That says nothing about the source, so it must not
      // count towards the failure tally that marks one degraded or broken.
      rethrow;
    } catch (e) {
      final failures = (_health[sourceId]?.failures ?? 0) + 1;
      _health[sourceId] = _ProviderHealth(
        failures: failures,
        lastError: e.toString(),
        status: failures >= 3
            ? ProviderHealthStatus.broken
            : ProviderHealthStatus.degraded,
      );
      rethrow;
    }
  }

  Future<String> _runCall(
    SourceId sourceId,
    String method,
    List<Object?> args,
    Duration timeout, {
    bool nuvio = false,
  }) async {
    final wasSuppress = _suppressCfSolve;
    _suppressCfSolve = _passiveDepth > 0 || method == 'search';
    try {
      final argsJson = jsonEncode(args);
      if (nuvio) {
        // Scrapers always run by polling their own runtime's
        // outbox — there is no channel for them to impersonate a
        // provider on, on any platform.
        return await _runNuvioCall(sourceId, argsJson, timeout);
      }
      if (isAppleTv) {
        return await _runAppleTvCall(sourceId, method, argsJson, timeout);
      }
      // __callProviderT (not __callProvider): a JS-side deadline settles the
      // promise even if the source hangs, so flutter_js's promise poller stops
      // instead of spinning QuickJS forever. The .timeout() below stays as a
      // backstop for the rare case the JS timer never fires.
      final expr =
          '__callProviderT(${jsonEncode(sourceId)}, ${jsonEncode(method)}, ${jsonEncode(argsJson)}, ${timeout.inMilliseconds})';
      // The engine gets a little longer than we are willing to wait, so that
      // when a source really does hang it is THIS timeout the user sees rather
      // than a raw TimeoutException from the other side of the port. The inner
      // one still matters: it stops the engine pumping a call nobody wants.
      final resolved = await _engine
          .callAsync(expr, timeout + const Duration(seconds: 2))
          .timeout(
            timeout,
            onTimeout: () {
              throw JsRuntimeException(
                '$method timed out after ${timeout.inSeconds}s',
              );
            },
          );
      if (resolved.isError) {
        var msg = resolved.value;
        if (msg.startsWith('"') && msg.endsWith('"')) {
          try {
            final unq = jsonDecode(msg);
            if (unq is String) msg = unq;
          } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in jsonDecode', context: 'provider'); }
        }
        throw JsRuntimeException(msg);
      }
      var s = resolved.value;
      if (s.isEmpty || s == 'null') {
        throw JsRuntimeException('$sourceId.$method returned null');
      }
      if (s.startsWith('"') && s.endsWith('"')) {
        try {
          final u = jsonDecode(s);
          if (u is String) s = u;
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in jsonDecode', context: 'provider'); }
      }
      return s;
    } finally {
      _suppressCfSolve = wasSuppress;
    }
  }

  /// Physical tvOS cannot call Dart re-entrantly through JavaScriptCore's FFI
  /// sendMessage callback. JS queues native requests; Dart polls, services
  /// them, and injects their results back into the runtime.
  Future<String> _runAppleTvCall(
    SourceId sourceId,
    String method,
    String argsJson,
    Duration timeout,
  ) async {
    final callId = 'p${++_providerCallSeq}';
    final callExpr =
        '__callProvider(${jsonEncode(sourceId)}, ${jsonEncode(method)}, ${jsonEncode(argsJson)})';
    final expr =
        '''
(function() {
  $callExpr.then(
    function(value) {
      globalThis.__providerResults[${jsonEncode(callId)}] =
        { ok: true, value: value };
    },
    function(error) {
      globalThis.__providerResults[${jsonEncode(callId)}] =
        { ok: false, error: String(error) };
    }
  );
  return 'scheduled';
})()
''';
    final scheduled = await _engine.eval(expr);
    if (scheduled.isError || scheduled.value != 'scheduled') {
      throw JsRuntimeException(
        'Could not schedule $sourceId.$method: ${scheduled.value}',
      );
    }
    return _pumpPollingCall(
      _engine,
      CallId(callId),
      method,
      timeout,
      service: _serviceProviderRequest,
      pumpJobs: false,
      awaitService: true,
    );
  }

  /// One Nuvio `getStreams` call on the separate scraper runtime,
  /// serviced by polling its outbox. The JS-side deadline in
  /// `__callNuvioScraper` settles a hung scraper; the pump
  /// deadline is the backstop.
  Future<String> _runNuvioCall(
    SourceId sourceId,
    String argsJson,
    Duration timeout,
  ) async {
    final engine = await _ensureNuvioEngine();
    final callId = 'n${++_providerCallSeq}';
    final expr =
        '''
(function() {
  __callNuvioScraper(${jsonEncode(sourceId)}, ${jsonEncode(argsJson)}, ${timeout.inMilliseconds}).then(
    function(value) {
      globalThis.__providerResults[${jsonEncode(callId)}] =
        { ok: true, value: value };
    },
    function(error) {
      globalThis.__providerResults[${jsonEncode(callId)}] =
        { ok: false, error: String(error) };
    }
  );
  return 'scheduled';
})()
''';
    final scheduled = await engine.eval(expr);
    if (scheduled.isError || scheduled.value != 'scheduled') {
      throw JsRuntimeException(
        'Could not schedule $sourceId.getStreams: ${scheduled.value}',
      );
    }
    return _pumpPollingCall(
      engine,
      CallId(callId),
      'getStreams',
      timeout,
      service: (channel, payload) =>
          _serviceNuvioRequest(engine, channel, payload),
      pumpJobs: true,
      // Fetches run concurrently with the pump: awaiting one
      // would starve timer requests queued behind it, so a
      // scraper's own Promise.race timeout could never fire.
      awaitService: false,
    );
  }

  /// Services one outbox request from the provider runtime
  /// (physical tvOS polling). Unchanged routing: this runtime is
  /// the provider host.
  Future<void> _serviceProviderRequest(String channel, Object? payload) async {
    if (channel == 'fetch') {
      await _onFetch(payload);
    } else if (channel == 'crypto') {
      _onCrypto(payload);
    } else if (channel == 'console') {
      _onConsole(payload);
    } else if (channel == 'timer') {
      _onTimer(payload);
    }
  }

  /// Services one outbox request from the Nuvio runtime. The
  /// claimed `__src` is never consulted: every fetch gets the
  /// strict public-https treatment and console is dropped, so a
  /// scraper impersonating a provider gains nothing.
  Future<void> _serviceNuvioRequest(
    JsEngine engine,
    String channel,
    Object? payload,
  ) async {
    switch (channel) {
      case 'fetch':
        await _onNuvioFetchRequest(engine, payload);
      case 'crypto':
        _onCrypto(payload, engine: engine);
      case 'timer':
        _onTimer(payload, engine: engine);
      case 'console':
        // Dropped, never logged: scraper console can carry stream
        // URLs and session headers.
        break;
    }
  }

  Future<String> _pumpPollingCall(
    JsEngine engine,
    CallId callId,
    String method,
    Duration timeout, {
    required Future<void> Function(String channel, Object? payload) service,
    required bool pumpJobs,
    required bool awaitService,
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (pumpJobs) engine.pump();
      final requestsResult = await engine.eval(
        'JSON.stringify(globalThis.__nativeRequests.splice(0))',
      );
      final decoded = jsonDecode(requestsResult.value);
      if (decoded is List) {
        for (final raw in decoded) {
          if (raw is! Map) continue;
          final request = Map<String, dynamic>.from(raw);
          final servicing = service(
            '${request['channel']}',
            request['payload'],
          );
          if (awaitService) {
            await servicing;
          } else {
            unawaited(servicing.catchError((Object _) {}));
          }
        }
      }

      final result = await engine.eval('''
(function() {
  var value = globalThis.__providerResults[${jsonEncode(callId)}];
  if (!value) return '';
  delete globalThis.__providerResults[${jsonEncode(callId)}];
  return JSON.stringify(value);
})()
''');
      if (result.value.isNotEmpty) {
        final payload = jsonDecode(result.value) as Map<String, dynamic>;
        if (payload['ok'] == true) {
          return (payload['value'] ?? '').toString();
        }
        final error = (payload['error'] ?? 'unknown provider error').toString();
        throw JsRuntimeException(error);
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    throw JsRuntimeException('$method timed out after ${timeout.inSeconds}s');
  }

  /// Fail-closed typed decode of one JS channel payload (Q9):
  /// malformed or non-JSON-shaped data throws here, at the
  /// boundary, instead of as a bare cast error inside a handler.
  JsonMap _coerceMap(Object? raw) {
    final payload = decodeJsChannelPayload(raw);
    if (payload == null) {
      throw const FormatException('Malformed JS channel payload');
    }
    return payload;
  }

  /// A fetch out of the Nuvio runtime. Unlike [_onFetch] there is
  /// no routing decision to make and no `__src` to trust: the
  /// strict path is the only path.
  Future<void> _onNuvioFetchRequest(JsEngine engine, Object? raw) async {
    EntityId? id;
    try {
      final payload = _coerceMap(raw);
      id = EntityId((jsString(payload, 'id') ?? (throw FormatException('JS payload missing string field: id'))));
      final url = (jsString(payload, 'url') ?? (throw FormatException('JS payload missing string field: url')));
      final method = jsString(payload, 'method') ?? 'GET';
      final headers = jsMap(payload, 'headers') ?? const {};
      final hdr = headers.map((k, v) => MapEntry(k, v.toString()));
      await _nuvioFetch(
        engine,
        id,
        url,
        method,
        hdr,
        payload['body'],
        jsBool(payload, 'followRedirects') != false,
        jsNum(payload, 'timeoutMs')?.toInt() ?? 0,
      );
    } catch (e) {
      // No log line here: fetch failures are already logged
      // (URL-free) inside _nuvioFetch; this is a malformed
      // payload, rejected silently.
      if (id != null) {
        engine.post(
          '__rejectFetch(${jsonEncode(id)}, ${jsonEncode(e.toString())});',
        );
      }
    }
  }

  Future<void> _onFetch(Object? raw) async {
    EntityId? id;
    try {
      final payload = _coerceMap(raw);
      id = EntityId((jsString(payload, 'id') ?? (throw FormatException('JS payload missing string field: id'))));
      final url = (jsString(payload, 'url') ?? (throw FormatException('JS payload missing string field: url')));
      // The JS bootstrap tags every fetch with its caller's __src: a real
      // provider's sourceId, or 'ex:<extractorId>' for an extractor call —
      // the latter names no installed source, so it's not a useful key here.
      // (The __src-derived source id and the request host were only consumed
      // by the OWNER-DISABLED Cloudflare handling below, so they are not
      // read here while that handling stays off.)
      final method = jsString(payload, 'method') ?? 'GET';
      final headers = jsMap(payload, 'headers') ?? const {};
      final body = payload['body'];
      final tMs = jsNum(payload, 'timeoutMs')?.toInt() ?? 0;
      final follow = jsBool(payload, 'followRedirects') != false;
      final wantCf =
          jsBool(payload, 'browser') == true || jsBool(payload, 'cf') == true;
      final hdr = headers.map((k, v) => MapEntry(k, v.toString()));
      final src = jsString(payload, '__src') ?? '';
      if (src.startsWith('nuvio:') ||
          src.startsWith('seanime:') ||
          src.startsWith('shos:')) {
        // Third-party scraper fetch: public https only (no LAN,
        // loopback, or cloud-metadata targets), redirects
        // re-validated hop by hop, bounded body and time, and
        // the URL is never logged — it can carry session tokens.
        await _nuvioFetch(_engine, id, url, method, hdr, body, follow, tMs);
        return;
      }
      // OWNER-DISABLED 2026-10-03: Hutatsu-provider Cloudflare handling is
      // off (owner request). The lines below used to attach a cached
      // clearance, retry protocol blocks over the native lane, and solve +
      // replay real challenges. With them off, a challenged host's raw
      // challenge page is handed to the provider as content. To re-enable,
      // uncomment the OWNER-DISABLED lines in this function AND restore the
      // helper methods they call (_ensureCfRestored, _applyCf,
      // _looksLikeBlocked, _retryOverNative, _looksLikeCfChallenge,
      // _cfRecentlyFailed, plus fields _cfRestored / _cfFailTtlMs / _cfUa /
      // _novelHttp) from git history — they were removed 2026-12-08 because
      // `dart analyze` flags them unused while the handling stays off.
      // _ensureCfRestored(); // reuse a clearance solved in a previous session
      // A cached clearance is attached; one is NOT solved for up front, even
      // when the provider asks via { browser: true }.
      //
      // That opt-in used to run the native solver BEFORE the first request to
      // a cold host, and the solver waits on a real WebView — up to
      // [solveTimeout]. JS providers run on the UI isolate, so that wait is an
      // app nobody can touch. AnimeKai set the flag, anikai.cc wasn't actually
      // challenging, and a tester's recording showed the UI unusable for the
      // whole stretch; on a device with the clearance already cached the same
      // build looked perfectly fine, which is what made it so easy to doubt.
      //
      // Nothing is given up. The challenge path below already solves and
      // replays when a response really is challenged — that is how every
      // provider WITHOUT the flag has always coped. The flag now only means
      // "this host may challenge", which the response answers better.
      //
      // [wantCf] is still read: it labels the request in the log, so a source
      // that expects Cloudflare is still identifiable when one misbehaves.
      // OWNER-DISABLED 2026-10-03 (see above): no clearance is attached.
      // _applyCf(host, hdr);
      // Did the original request carry a clearance? If so and it STILL gets
      // challenged below, that clearance is stale (e.g. a persisted cookie that
      // expired) and must be dropped rather than reused.
      // OWNER-DISABLED 2026-10-03 (see above): nothing is ever attached now.
      // final sentClearance = _cfCookie.containsKey(host);
      // No URL in the log line: a provider URL can carry a
      // session token (AY28). Method + cf flag only.
      ErrorReporting.debug('[fetch] $method${wantCf ? ' (cf)' : ''}');
      var resp = await _request(WebUrl(url), method, hdr, body, follow, tMs);
      // OWNER-DISABLED 2026-10-03 (see above): no blocked-lane retry, no
      // challenge solve + replay, no needs-solve recording. The raw response
      // goes straight to the provider.
      // if (Platform.isAndroid && follow && _looksLikeBlocked(resp)) {
      //   final viaNative = await _retryOverNative(url, method, hdr, body);
      //   if (viaNative != null && (viaNative.statusCode ?? 0) < 400) {
      //     ErrorReporting.debug('[fetch] retried over native lane -> ${viaNative.statusCode}');
      //     resp = viaNative;
      //   }
      // }
      // if (_looksLikeCfChallenge(resp) && !_suppressCfSolve) {
      // OWNER-DISABLED 2026-10-03 (see above): whole challenge block off.
      //   A challenge despite a clearance WE sent means it's stale → forget it
      //   (memory + disk) so the solve re-runs. A cookie a concurrent fetch just
      //   solved (sentClearance == false) is fresh — keep it and just replay.
      // if (sentClearance && _cfCookie.containsKey(host)) {
      //   _cfCookie.remove(host);
      //   _cfStore.forget(host);
      // }
      // if (!_cfCookie.containsKey(host) && !_cfRecentlyFailed(host)) {
      //   await _solveCf(url, host);
      // }
      // if (_cfCookie.containsKey(host)) {
      //   _applyCf(host, hdr);
      //   resp = await _request(url, method, hdr, body, follow, tMs);
      // } else {
      //   // Challenged, and we finished without a clearance — the solve failed,
      //   // timed out, or is in its cool-off. Record it so the UI can offer a
      //   // manual solve; the automatic path used to fail silently, leaving the
      //   // source looking merely broken with nothing to press.
      //   CfSolveNeeded.needsSolve(host, url, sourceId: srcId);
      // }
      // } else if (_looksLikeCfChallenge(resp) && _suppressCfSolve) {
      //   // Same challenge, but this call is a `search` — the solve is
      //   // deliberately skipped (see [_suppressCfSolve]) rather than popping
      //   // the blocking WebView mid-sweep. Stash it so the UI can offer a
      //   // solve instead of the source just silently returning nothing.
      //   CfSolveNeeded.needsSolve(host, url, sourceId: srcId);
      // }
      ErrorReporting.debug(
        '[fetch] <- ${resp.statusCode} ${(resp.data?.toString().length ?? 0)}B',
      );
      final responseHeaders = <String, String>{};
      resp.headers.forEach((k, v) => responseHeaders[k] = v.join(', '));
      final responseJson = jsonEncode({
        'status': resp.statusCode ?? 0,
        'statusText': resp.statusMessage ?? '',
        'headers': responseHeaders,
        'url': resp.realUri.toString(),
        'body': resp.data?.toString() ?? '',
      });
      _engine.post(
        '__resolveFetch(${jsonEncode(id)}, ${jsonEncode(responseJson)});',
      );
    } catch (e) {
      // Runtime type only: the raw error (DioException) embeds
      // the provider URL, token and all (AY28).
      ErrorReporting.debug('[fetch] FAILED ${e.runtimeType}');
      if (id != null) {
        _engine.post(
          '__rejectFetch(${jsonEncode(id)}, ${jsonEncode(e.toString())});',
        );
      }
    }
  }

  static const int _nuvioFetchMaxBytes = 8 * 1024 * 1024;
  static const int _nuvioFetchMaxMs = 15000;

  /// Headers that must not cross to a different host on redirect:
  /// a scraper's own credentials for site A are not site B's to
  /// receive just because A redirected there.
  static const Set<String> _nuvioSensitiveHeaders = {
    'authorization',
    'cookie',
    'proxy-authorization',
    'x-api-key',
  };

  /// One scraper fetch, bounded on every axis: public-https only
  /// (re-validated per redirect hop), at most 3 redirects,
  /// sensitive headers stripped when a redirect crosses hosts,
  /// the body streamed and cut off past 8 MiB instead of buffered
  /// whole and measured afterwards, and ONE total deadline across
  /// hops and body — not a fresh timeout per hop. The URL is
  /// never logged. Requests are marked in `extra` so the shared
  /// Dio interceptors do not attach Hutatsu's TMDB `api_key` (or
  /// AniList/Simkl conventions) to scraper traffic.
  Future<void> _nuvioFetch(
    JsEngine engine,
    EntityId id,
    String url,
    String method,
    Map<String, String> headers,
    dynamic body,
    bool follow,
    int tMs,
  ) async {
    try {
      final budgetMs = tMs > 0 && tMs < _nuvioFetchMaxMs
          ? tMs
          : _nuvioFetchMaxMs;
      final deadline = DateTime.now().add(Duration(milliseconds: budgetMs));
      var current = url;
      var currentMethod = method;
      dynamic currentBody = body;
      var currentHeaders = headers;
      for (var hop = 0; hop <= 3; hop++) {
        final uri = Uri.tryParse(current);
        if (uri == null || !isPublicHttpsUrl(uri)) {
          throw JsRuntimeException(
            'Nuvio scraper fetch blocked: only public https URLs',
          );
        }
        final remaining = deadline.difference(DateTime.now());
        if (remaining <= Duration.zero) {
          throw JsRuntimeException('Nuvio scraper fetch timed out');
        }
        final cancel = CancelToken();
        final Response<ResponseBody> resp;
        try {
          resp = await dio
              .requestUri<ResponseBody>(
                uri,
                data: currentBody,
                cancelToken: cancel,
                options: Options(
                  method: currentMethod,
                  headers: currentHeaders,
                  responseType: ResponseType.stream,
                  followRedirects: false,
                  validateStatus: (_) => true,
                  receiveTimeout: remaining,
                  sendTimeout: remaining,
                  extra: const {'hutatsu.nuvioScraper': true},
                ),
              )
              .timeout(
                remaining,
                onTimeout: () {
                  cancel.cancel();
                  throw JsRuntimeException('Nuvio scraper fetch timed out');
                },
              );
        } on DioException catch (e) {
          if (CancelToken.isCancel(e)) {
            throw JsRuntimeException('Nuvio scraper fetch timed out');
          }
          rethrow;
        }
        final status = resp.statusCode ?? 0;
        final location = resp.headers.value('location');
        if (follow &&
            status >= 300 &&
            status < 400 &&
            location != null &&
            location.isNotEmpty) {
          cancel.cancel();
          await cancelStream(resp.data?.stream);
          if (hop == 3) {
            throw JsRuntimeException(
              'Nuvio scraper fetch: too many redirects',
            );
          }
          final next = uri.resolve(location);
          if (next.host != uri.host || next.port != uri.port) {
            currentHeaders = {
              for (final e in currentHeaders.entries)
                if (!_nuvioSensitiveHeaders.contains(e.key.toLowerCase()))
                  e.key: e.value,
            };
          }
          current = next.toString();
          if (status == 303 ||
              ((status == 301 || status == 302) &&
                  currentMethod != 'GET' &&
                  currentMethod != 'HEAD')) {
            currentMethod = 'GET';
            currentBody = null;
          }
          continue;
        }
        final List<int> bytes;
        try {
          bytes = await readStreamBounded(
            resp.data!.stream,
            maxBytes: _nuvioFetchMaxBytes,
            deadline: deadline,
            onAbandon: cancel.cancel,
          );
        } on BoundedStreamException catch (e) {
          throw JsRuntimeException(
            e.failure == BoundedStreamFailure.tooLarge
                ? 'Nuvio scraper fetch: response too large'
                : 'Nuvio scraper fetch timed out',
          );
        }
        final text = utf8.decode(bytes, allowMalformed: true);
        final responseHeaders = <String, String>{};
        resp.headers.forEach((k, v) => responseHeaders[k] = v.join(', '));
        engine.post(
          '__resolveFetch(${jsonEncode(id)}, ${jsonEncode(jsonEncode({
            'status': status,
            'statusText': resp.statusMessage ?? '',
            'headers': responseHeaders,
            'url': current,
            'body': text,
          }))});',
        );
        return;
      }
    } catch (e) {
      // No URL in the log line: it may carry a session token.
      ErrorReporting.debug('fetch failed ${e.runtimeType}', context: 'nuvio');
      engine.post(
        '__rejectFetch(${jsonEncode(id)}, ${jsonEncode(e.toString())});',
      );
    }
  }

  /// In-flight provider fetches, keyed by method + url + body. A second
  /// request for a URL already being fetched waits for that one instead of
  /// issuing a duplicate.
  ///
  /// Measured over one browsing session: 873 requests, 206 unique. The same
  /// domains.json 19 times, the same TMDB title search 16 times, individual
  /// hubcloud links 12 times each. Those duplicates saturate a phone's
  /// connection, so every real request queues behind copies of itself — which is
  /// what "stuck" looks like, and it was self-inflicted rather than slow
  /// sources.
  ///
  /// In-flight only, deliberately: this is not a cache. Sharing a future is
  /// free and obviously correct, whereas caching would change what a viewer
  /// sees when a source changes under a pinned link, and would need an
  /// invalidation story nobody asked for. The same pattern is already used for
  /// source sweeps in `SourceMatcher._inFlight`.
  final _inFlightFetches = SingleFlight<String, Response<dynamic>>();

  Future<Response<dynamic>> _request(
    WebUrl url,
    String method,
    Map<String, String> headers,
    dynamic body,
    bool follow,
    int tMs,
  ) {
    final key = '$method\u0000$url\u0000${body ?? ''}';
    return _inFlightFetches.run(
      key,
      () => _requestUnshared(url, method, headers, body, follow, tMs),
    );
  }

  Future<Response<dynamic>> _requestUnshared(
    WebUrl url,
    String method,
    Map<String, String> headers,
    dynamic body,
    bool follow,
    int tMs,
  ) async {
    // `null` in Dio means "wait forever", which is what a provider fetch got
    // whenever the source didn't ask for a timeout — and WCCCNF shows the cost:
    // one title took 71.8s while every other request queued behind it. A
    // source's requested timeout is a FLOOR, not a ceiling: these sources ask
    // for 30s, and those 30s are spent inside one call that OWNS the shared JS
    // bridge, so a hostile host stalls every source in the app (5YD3QD:
    // `vegamovies.getDetail waited 20s in the queue`).
    //
    // 25s matches the hand-picked source's existing budget, so this changes
    // nothing about how long a source the viewer chose gets. It only stops
    // unbounded and 30s requests holding everyone else hostage. A request
    // asking for less still gets less.
    final ms = tMs > 0 && tMs < maxProviderFetchTimeoutMs
        ? tMs
        : maxProviderFetchTimeoutMs;
    // AY28: the provider chose this URL, so it crosses the same
    // anti-SSRF boundary as a scraper fetch — public http/https
    // only, re-validated on every redirect hop (an open redirect
    // on a public host must not land on loopback/LAN/metadata).
    // Redirects are therefore followed by hand; Dio-internal
    // following cannot re-validate a hop. The request is marked
    // in `extra` so the shared Dio interceptors never attach
    // Hutatsu's own credentials (TMDB api_key, AniList/Simkl
    // conventions) to third-party provider traffic — the old
    // unmarked path returned resp.realUri to the JS, api_key
    // and all.
    var current = Uri.tryParse(url);
    var currentMethod = method;
    var currentBody = body;
    var currentHeaders = headers;
    for (var hop = 0; hop <= 5; hop++) {
      if (current == null || !isPublicHttpUrl(current)) {
        throw JsRuntimeException(
          'Provider fetch blocked: only public http/https URLs',
        );
      }
      final resp = await dio.requestUri<dynamic>(
        current,
        data: currentBody,
        options: Options(
          method: currentMethod,
          headers: currentHeaders,
          responseType: ResponseType.plain,
          followRedirects: false,
          validateStatus: (_) => true,
          receiveTimeout: Duration(milliseconds: ms),
          sendTimeout: Duration(milliseconds: ms),
          extra: const {'hutatsu.providerFetch': true},
        ),
      );
      final status = resp.statusCode ?? 0;
      final location = resp.headers.value('location');
      if (!follow ||
          status < 300 ||
          status >= 400 ||
          location == null ||
          location.isEmpty) {
        return resp;
      }
      if (hop == 5) {
        throw JsRuntimeException(
          'Provider fetch: too many redirects',
        );
      }
      final next = current.resolve(location);
      if (next.host != current.host || next.port != current.port) {
        // A provider's own credentials for site A are not site
        // B's to receive just because A redirected there.
        currentHeaders = {
          for (final e in currentHeaders.entries)
            if (!_nuvioSensitiveHeaders.contains(e.key.toLowerCase()))
              e.key: e.value,
        };
      }
      if (status == 303 ||
          ((status == 301 || status == 302) &&
              currentMethod != 'GET' &&
              currentMethod != 'HEAD')) {
        currentMethod = 'GET';
        currentBody = null;
      }
      current = next;
    }
    throw JsRuntimeException('Provider fetch: too many redirects');
  }

  /// Solve Cloudflare for [host] via the native WebView solver and cache the
  /// clearance cookie + matching UA. Best-effort; silent on failure or on
  /// platforms without the native handler (the MethodChannel invoke throws).
  /// Solve CF for [host], deduping concurrent callers onto one in-flight solve.
  /// Ceiling for one native Cloudflare solve. The solver itself gives the
  /// challenge about 30s, so this only catches the case where it never comes
  /// back at all.
  static const Duration solveTimeout = Duration(seconds: 35);

  Future<void> _solveCf(WebUrl url, HostName host) {
    // A solve for this host may already be running; join it.
    return _cfInflight.run(host, () => _solveCfImpl(url, host));
  }

  /// UI-triggered solve for a host [CfSolveNeeded] flagged (the
  /// suppressed-during-search case) — reuses [_solveCf], so a manual solve
  /// gets the same in-flight de-dupe and cookie/UA storage an automatic one
  /// does. Returns true once a clearance is in hand.
  Future<bool> solveForUi(HostName host, WebUrl url) async {
    await _solveCf(url, host);
    return _cfCookie.containsKey(host);
  }

  Future<void> _solveCfImpl(WebUrl url, HostName host) async {
    try {
      // Bounded: the solver runs a real WebView against a real challenge, and
      // a challenge it cannot pass leaves this await hanging for good. Every
      // fetch waiting on it hangs with it, which is what turned one stubborn
      // host into a screen that span forever with nothing to act on.
      final res = await _cf
          .invokeMapMethod<String, dynamic>('solveCloudflare', {'url': url})
          .timeout(solveTimeout);
      final cookie = res?['cookie'] as String?;
      final ua = res?['userAgent'] as String?;
      if (cookie != null && cookie.isNotEmpty) {
        _cfCookie[host] = cookie;
        _cfFailedAt.remove(host); // solved → clear any negative-cache mark
        _cfStore.remember(host, cookie, ua); // reuse across restarts
        CfSolveNeeded.clear(host); // whatever needed the solve can retry now
        ErrorReporting.debug('[cf] solved $host (ua=${(ua ?? '').split(')').first})');
      } else {
        // Solver returned no clearance (dead/parked host, or not a real CF
        // challenge) → mark failed so we don't re-run the 30s solve every call.
        _cfFailedAt[host] = DateTime.now().millisecondsSinceEpoch;
      }
    } catch (_) {
      // No native solver (iOS / not wired) or the invoke threw → also mark
      // failed; we fall back to a plain request.
      _cfFailedAt[host] = DateTime.now().millisecondsSinceEpoch;
    }
  }

  // NOTE (2026-12-08, CI fix): the OWNER-DISABLED Cloudflare helpers that
  // lived here (_looksLikeBlocked, _retryOverNative, _looksLikeCfChallenge,
  // plus _ensureCfRestored / _cfRecentlyFailed / _applyCf above) were removed
  // — they were only called from the commented-out handling in _onFetch, so
  // `dart analyze` flagged them unused. Restore them from git history to
  // re-enable that handling (see the OWNER-DISABLED note in _onFetch).

  void _onCrypto(Object? raw, {JsEngine? engine}) {
    final target = engine ?? _engine;
    EntityId? id;
    try {
      final payload = _coerceMap(raw);
      id = EntityId((jsString(payload, 'id') ?? (throw FormatException('JS payload missing string field: id'))));
      final op = (jsString(payload, 'op') ?? (throw FormatException('JS payload missing string field: op')));
      String result;
      if (op == 'sha256') {
        result = sha256Hex((jsString(payload, 'message') ?? (throw FormatException('JS payload missing string field: message'))));
      } else if (op == 'aesCtrDecrypt') {
        final data = base64Decode((jsString(payload, 'dataB64') ?? (throw FormatException('JS payload missing string field: dataB64'))));
        result = aesCtrDecryptToString(
          keyHex: (jsString(payload, 'keyHex') ?? (throw FormatException('JS payload missing string field: keyHex'))),
          counterHex: (jsString(payload, 'counterHex') ?? (throw FormatException('JS payload missing string field: counterHex'))),
          data: Uint8List.fromList(data),
        );
      } else {
        throw FormatException('Unknown crypto op: $op');
      }
      target.post(
        '__resolveCrypto(${jsonEncode(id)}, ${jsonEncode(result)});',
      );
    } catch (e) {
      if (id != null) {
        target.post(
          '__rejectCrypto(${jsonEncode(id)}, ${jsonEncode(e.toString())});',
        );
      }
    }
  }

  void _onTimer(Object? raw, {JsEngine? engine}) {
    final target = engine ?? _engine;
    try {
      final payload = _coerceMap(raw);
      final id = (jsString(payload, 'id') ?? (throw FormatException('JS payload missing string field: id')));
      final ms = jsNum(payload, 'ms')?.toInt() ?? 0;
      Future<void>.delayed(Duration(milliseconds: ms < 0 ? 0 : ms), () {
        target.post('__fireTimer(${jsonEncode(id)});');
      });
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in target.post', context: 'provider'); }
  }

  void _onConsole(Object? raw) {
    try {
      final map = _coerceMap(raw);
      final src = jsString(map, '__src') ?? '?';
      // Scrapers run in their own runtime where console is dropped
      // before it can reach here; a provider-runtime payload
      // claiming a nuvio src is dropped too, never logged.
      if (src.startsWith('nuvio:') ||
          src.startsWith('seanime:') ||
          src.startsWith('shos:')) {
        return;
      }
      final level = jsString(map, 'level') ?? 'log';
      final message = jsString(map, 'message') ?? '';
      ErrorReporting.debug('[$src/js $level] $message');
    } catch (e) { /* Best-effort console forwarding: a logging failure must never propagate into the JS host callback. */ }
  }

  void dispose() {
    _engine.dispose();
    _nuvioEngine?.dispose();
    _nuvioEngine = null;
    _nuvioReady = null;
  }
}

/// Thin per-source wrapper. Calls route through the shared _JsHost and
/// deserialize into the video models. Also implements [ReadingProvider]:
/// manga/novel JS sources export `getPages`/`getText` the same way video
/// sources export `getVideoSources` — there's no separate provider type.
class JsProvider implements BaseProvider, ReadingProvider {
  JsProvider._({
    required this.sourceId,
    required this.originRepoUrl,
    required this.displayName,
    required _JsHost host,
  }) : _host = host;

  @override
  final SourceId sourceId;
  final RepoUrl originRepoUrl;
  @override
  final String displayName;
  final _JsHost _host;

  ProviderHealthStatus get healthStatus => _host.healthFor(sourceId);
  String? get lastError => _host.lastErrorFor(sourceId);

  Future<String> _call(
    String method,
    List<Object?> args, {
    Duration timeout = const Duration(seconds: 15),
    bool Function()? abandoned,
  }) => _host.call(
    sourceId,
    method,
    args,
    timeout: timeout,
    abandoned: abandoned,
  );

  ProviderInfo? _infoCache;

  @override
  Future<ProviderInfo> getInfo() async {
    final cached = _infoCache;
    if (cached != null) return cached;
    final raw = await _call('getInfo', const []);
    final info = ProviderInfo.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    _infoCache = info;
    return info;
  }

  /// CloudStream-style home rows. Returns the provider's own named sections,
  /// or `null` when the JS file doesn't define `getHome` (the caller then
  /// synthesizes default rows from [popular]). Never returns partial garbage:
  /// items without the basics are dropped, empty/untitled sections are kept
  /// out. Given a generous timeout since it may fan out several listing calls.
  // Decode a provider's JSON off the UI thread when it's big — same trick the
  // CloudStream path uses. Small results decode inline (spinning up an isolate
  // isn't worth it); the big browse feeds are the ones that'd skip a frame
  // otherwise. Playback (getVideoSources) is small + timing-sensitive, so it
  // deliberately stays inline.
  static dynamic _decodeJson(String s) => jsonDecode(s);
  static Future<dynamic> _decodeBig(String s) async =>
      s.length > 20000 ? await compute(_decodeJson, s) : jsonDecode(s);

  @override
  Future<List<HomeSection>?> getHome({String category = 'sub'}) async {
    try {
      final raw = await _call('getHome', [
        {'category': category},
      ], timeout: const Duration(seconds: 30));
      final decoded = await _decodeBig(raw);
      if (decoded is! List) return null;
      return homeSectionsFromJson(decoded, sourceId);
    } catch (e) {
      final msg = e is JsRuntimeException ? e.message : e.toString();
      // The bootstrap signals an absent function with this exact phrase.
      if (msg.contains('missing method: getHome')) return null;
      rethrow;
    }
  }

  /// Pure parse of a JS `getHome()` payload. A row with an `id` opts into
  /// server-side paging via `getHomePage`; rows without one (every existing
  /// provider) get the client-side lazy fallback in See All.
  static List<HomeSection> homeSectionsFromJson(
    List<dynamic> decoded,
    SourceId sourceId,
  ) {
    final out = <HomeSection>[];
    for (final s in decoded) {
      if (s is! Map) continue;
      final m = Map<String, dynamic>.from(s);
      final title = (m['title'] ?? '').toString().trim();
      if (title.isEmpty) continue;
      final rowId = (m['id'] ?? '').toString().trim();
      final rawItems = m['items'];
      final items = <MediaItem>[];
      if (rawItems is List) {
        for (final e in rawItems) {
          if (e is Map) {
            items.add(
              MediaItem.fromJson({
                ...Map<String, dynamic>.from(e),
                'sourceId': sourceId,
              }),
            );
          }
        }
      }
      out.add(
        HomeSection(
          title: title,
          items: items,
          lazyFallback: rowId.isEmpty,
          more: rowId.isEmpty
              ? null
              : BrowseMore(
                  sourceId: sourceId,
                  kind: 'js_home',
                  categoryId: CategoryId(rowId),
                ),
        ),
      );
    }
    return out;
  }

  Future<List<MediaItem>> getHomePage(
    RowId rowId,
    int page, {
    String category = 'sub',
  }) async {
    try {
      final raw = await _call('getHomePage', [
        rowId,
        page,
        {'category': category},
      ], timeout: const Duration(seconds: 20));
      final decoded = await _decodeBig(raw);
      final list = decoded is Map ? decoded['items'] : decoded;
      if (list is! List) return const [];
      final items = [
        for (final e in list)
          if (e is Map)
            MediaItem.fromJson({
              ...Map<String, dynamic>.from(e),
              'sourceId': sourceId,
            }),
      ];
      return items;
    } catch (_) {
      // Missing method, bad payload, provider error → no more items.
      return const [];
    }
  }

  @override
  Future<List<MediaItem>> popular({
    String category = 'sub',
    int dateRange = 7,
    int page = 1,
  }) async {
    final raw = await _call('popular', [
      {'category': category, 'dateRange': dateRange, 'page': page},
    ]);
    final list = (await _decodeBig(raw) as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    return list
        .map((m) => MediaItem.fromJson({...m, 'sourceId': sourceId}))
        .toList();
  }

  @override
  Future<List<MediaItem>> search(
    String query,
    int page, {
    String category = '',
  }) async {
    final raw = await _call('search', [
      query,
      page,
      {'category': category},
    ]);
    final list = (await _decodeBig(raw) as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    return list
        .map((m) => MediaItem.fromJson({...m, 'sourceId': sourceId}))
        .toList();
  }

  @override
  Future<MediaDetail> getDetail(
    WebUrl url, {
    String category = 'sub',
    // Adding an optional parameter is a valid override, so the interface and
    // every other provider stay exactly as they are.
    bool Function()? abandoned,
  }) async {
    // 30s: some providers enrich detail with extra metadata round-trips
    // (e.g. TMDB episode names/stills) on top of the page fetch.
    final raw = await _call(
      'getDetail',
      [
        url,
        {'category': category},
      ],
      timeout: const Duration(seconds: 30),
      abandoned: abandoned,
    );
    final map = jsonDecode(raw) as Map<String, dynamic>;
    // Sozo Read manga/novel detail payloads carry the chapter list under
    // `chapters`; Hutatsu's MediaDetail reads `episodes` (Task E4 compat
    // alias). Only fills in when `episodes` is absent, so a Hutatsu-shaped
    // payload's own `episodes` key always wins.
    if (!map.containsKey('episodes') && map.containsKey('chapters')) {
      map['episodes'] = map['chapters'];
    }
    return MediaDetail.fromJson({...map, 'sourceId': sourceId});
  }

  @override
  Future<List<Episode>> getEpisodes(
    WebUrl url, {
    String category = 'sub',
  }) async {
    final args = [
      url,
      {'category': category},
    ];
    String raw;
    try {
      raw = await _call('getEpisodes', args);
    } catch (e) {
      // Sozo Read manga/novel sources expose getChapters() instead of
      // getEpisodes() (Task E4 compat alias) — same chapter shape, different
      // name. Only fall back when the bootstrap reports the primary method
      // is absent; any other failure (network, parse, a real thrown Error
      // inside getEpisodes) must surface as-is, not get masked by a second
      // call. Promise rejections surface as a raw JsEvalResult rather than
      // JsRuntimeException — see `_JsHost._runCall` — so check both shapes,
      // same as the getHome/getSettings fallback checks above.
      final msg = e is JsRuntimeException ? e.message : e.toString();
      if (!msg.contains('missing method: getEpisodes')) rethrow;
      raw = await _call('getChapters', args);
    }
    final list = (await _decodeBig(raw) as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    return list.map(Episode.fromJson).toList();
  }

  @override
  Future<List<VideoSource>> getVideoSources(
    EpisodeUrl episodeUrl, {
    bool fast = false,
  }) async {
    // Video source resolution makes several network hops (decrypt + multiple
    // embed/clock resolves), so it needs a longer ceiling than the 15s default.
    // TorBox and similar debrid sources use [fast] to parallelize unlocks.
    final raw = await _call('getVideoSources', [
      episodeUrl,
      fast,
    ], timeout: const Duration(seconds: 60));
    final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    return list.map(VideoSource.fromJson).toList();
  }

  @override
  Future<List<PageImage>> getPages(ChapterUrl chapterUrl) async {
    final raw = await _call('getPages', [chapterUrl]);
    return PageImage.listFromJson(await _decodeBig(raw));
  }

  @override
  Future<ChapterText> getText(ChapterUrl chapterUrl) async {
    String raw;
    try {
      raw = await _call('getText', [chapterUrl]);
    } catch (e) {
      // Sozo Read novel sources expose getChapterContent() instead of
      // getText() (Task E4 compat alias) — same fallback rule as
      // getEpisodes() above: only on a genuine "method missing", never on a
      // real provider error.
      final msg = e is JsRuntimeException ? e.message : e.toString();
      if (!msg.contains('missing method: getText')) rethrow;
      raw = await _call('getChapterContent', [chapterUrl]);
    }
    // Chapter text/HTML can run long for novels, so route big payloads
    // through _decodeBig like the other listing calls rather than always
    // decoding inline on the UI thread.
    final decoded = await _decodeBig(raw);
    if (decoded is Map) return ChapterText.fromJson(decoded);
    return ChapterText(html: decoded?.toString() ?? '');
  }

  /// Returns the provider's raw settings schema (the JSON list returned
  /// by its `getSettings()`), or null if the JS file doesn't define
  /// `getSettings`. Never throws — the wrapped namespace sets the slot
  /// to `null` for providers without the function, which `__callProvider`
  /// reports as a "missing method" rejection; we treat that as "no
  /// schema". Parse the result with `ProviderSettingSchema.parseAll`.
  Future<List<dynamic>?> getSettingsSchema() async {
    try {
      final raw = await _call('getSettings', const []);
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded;
      return null;
    } catch (e) {
      final msg = e is JsRuntimeException ? e.message : e.toString();
      // The bootstrap signals an absent function with this exact prefix.
      if (msg.contains('missing method: getSettings')) return null;
      ErrorReporting.debug('[settings] schema load failed for $sourceId: $msg');
      return null;
    }
  }
}

/// Minimal contract the [ProviderRegistry] needs from a runtime host.
/// Lets tests inject a no-op loader without spinning up native QuickJS.
abstract interface class ProviderRuntimeLoader {
  JsProvider? get(EntityId id);

  /// Loads [jsSource] into the runtime under [sourceId]. Returns `Future<void>`
  /// here so test doubles needn't fabricate a [JsProvider]; the concrete
  /// [ProviderManager] still returns the loaded provider.
  ///
  /// Async because the runtime may be on another isolate — and because that
  /// finally makes [ProviderRegistry.loadAll]'s per-entry timeout real: a
  /// provider whose JS hangs used to block the boot regardless.
  Future<void> load({
    required SourceId sourceId,
    required String jsSource,
    RepoUrl originRepoUrl,
    String displayName,
  });

  /// Pushes per-source settings into the runtime as `__settings[sourceId]`.
  void setSettings(SourceId sourceId, Map<String, dynamic> settings);

  void remove(EntityId id);
}

/// Public manager. Owns the single shared QuickJS runtime + registered
/// providers and extractors.
class ProviderManager implements ProviderRuntimeLoader {
  /// Zone key marking a provider call as housekeeping nobody is waiting on.
  static final Object backgroundKey = Object();

  /// Runs [body] with every provider call it makes tagged background, so it
  /// queues behind the viewer's taps instead of competing with them.
  static Future<T> inBackground<T>(Future<T> Function() body) =>
      runZoned(body, zoneValues: {backgroundKey: true});

  ProviderManager({required Dio dio}) : _host = _JsHost(dio: dio);

  final _JsHost _host;

  /// Runs [body] with the blocking Cloudflare WebView solver disabled — see
  /// [_JsHost.asPassiveSweep].
  Future<T> asPassiveSweep<T>(Future<T> Function() body) =>
      _host.asPassiveSweep(body);

  Iterable<String> get installedIds => _host.providers.keys;
  List<JsProvider> get all => _host.providers.values.toList();
  @override
  JsProvider? get(EntityId id) => _host.providers[id];

  /// Loads [jsSource] as a provider under [sourceId]. One provider per
  /// sourceId is live at a time; reloading replaces it.
  @override
  Future<JsProvider> load({
    required SourceId sourceId,
    required String jsSource,
    RepoUrl originRepoUrl = const RepoUrl(''),
    String displayName = '',
  }) async {
    await _host.loadProvider(sourceId, jsSource);
    final provider = JsProvider._(
      sourceId: sourceId,
      originRepoUrl: originRepoUrl,
      displayName: displayName,
      host: _host,
    );
    _host.providers[sourceId] = provider;
    return provider;
  }

  /// Loads one Nuvio scraper into the separate Nuvio runtime. It
  /// does not enter the provider map, so it never shows up as an
  /// installed JS source, and it never shares a runtime with
  /// provider code or user settings.
  Future<void> loadNuvioScraper({
    required SourceId sourceId,
    required String jsSource,
    required String scraperId,
    required String platform,
  }) => _host.loadNuvioScraper(
    sourceId,
    jsSource,
    scraperId: scraperId,
    platform: platform,
  );

  void removeNuvioScraper(SourceId sourceId) =>
      _host.removeNuvioScraper(sourceId);

  /// Calls a loaded Nuvio scraper's `getStreams` on the separate
  /// scraper runtime. Same scheduler and health tracking as a
  /// provider call, so JS work stays serialised.
  Future<String> callNuvioScraper(
    SourceId sourceId,
    List<Object?> args, {
    Duration timeout = const Duration(seconds: 20),
  }) => _host.call(sourceId, 'getStreams', args, timeout: timeout, nuvio: true);

  /// Evaluates a bundled support library into the Nuvio runtime
  /// (the cheerio bundle). App assets only.
  Future<void> evalAuxiliary(String js) => _host.evalAuxiliary(js);

  /// Loads [jsSource] as an extractor; it registers itself under each host
  /// in its getInfo().hosts list and is reachable via extractVideo().
  Future<void> loadExtractor({
    required ExtractorId extractorId,
    required String jsSource,
  }) => _host.loadExtractor(extractorId, jsSource);

  /// Mirrors per-source settings into the JS runtime so subsequent
  /// provider calls can read them as `__settings[sourceId]`. Safe to
  /// call any time — the underlying eval is single-shot and best-effort.
  @override
  void setSettings(SourceId sourceId, Map<String, dynamic> settings) =>
      _host.setSettings(sourceId, settings);

  @override
  void remove(EntityId id) {
    _host.removeProvider(SourceId(id));
    _host.providers.remove(id);
    _host.resetHealth(SourceId(id));
  }

  /// Manually solve Cloudflare for [host] (opening [url] in the native
  /// solver) after the fetch path flagged it via `CfSolveNeeded` — the
  /// search-suppressed case. Distinct from [MihonExtensionService
  /// .solveCloudflare]: JS providers run on Dio, which has no jar reading
  /// Android's shared CookieManager, so the solved cookie has to land in
  /// THIS host's own cache, not just the system-wide one. Returns true once
  /// a clearance is obtained.
  Future<bool> solveCloudflareForHost(HostName host, WebUrl url) =>
      _host.solveForUi(host, url);

  void disposeAll() {
    _host.providers.clear();
    _host.dispose();
  }
}

// ── Aniyomi provider registry ────────────────────────────────────────────────

/// Holds all registered Aniyomi source providers — the counterpart to
/// [CloudStreamManager] for the native Aniyomi extension bridge.
///
/// Providers are added at install time via [registerAll] and reloaded on cold
/// start by the guarded boot step in [initDependencies]. All runtime state is
/// in-memory; the persistence record (pkg → apk path) lives in the
/// `'aniyomi_installed'` Hive box managed by [AniyomiExtensionService].
class AniyomiManager extends ChangeNotifier {
  AniyomiManager({this.profiles, Clock? clock, IndexCache? indexCache})
    : _clock = clock ?? const SystemClock(),
      _indexCache = indexCache ?? IndexCache.shared {
    // Switching profile or editing a list changes what every screen shows.
    profiles?.revision.addListener(notifyListeners);
  }

  /// Which profile has which extension. Null = one shared list (tests). The
  /// extensions are installed once on the device; this only decides what each
  /// profile sees, and may add or remove.
  final ProfileSources? profiles;
  final Clock _clock;
  final IndexCache _indexCache;
  final Set<String> _checkStale = {};
  final Set<String> _checkErrored = {};

  /// Ronde 55: true when the last check for [url] failed or was
  /// served stale, so "no updates" must not be read as up to date.
  bool checkFailedFor(WebUrl url) =>
      _checkStale.contains(url) || _checkErrored.contains(url);

  /// AY25: empat keadaan cek apa adanya (mutakhir/ada/unknown/
  /// gagal) — stale dan gagal tak lagi diringkas satu unknown.
  UpdateCheckState checkStateFor(WebUrl url) => deriveUpdateCheckState(
        stale: _checkStale.contains(url),
        errored: _checkErrored.contains(url),
        updateCount: pendingUpdatesFor(url).length,
      );

  // AY25 opt-out per item: pkg yang pengguna kecualikan dari
  // update-all. Persisten Hive box-guarded (dibuka malas saat
  // toggle pertama), in-memory bila box belum bisa dibuka.
  static const String _optOutBox = 'update_optout_aniyomi';
  final Set<String> _optedOutPkgs = {};
  bool _optOutLoaded = false;

  void _loadOptOuts() {
    if (_optOutLoaded || !Hive.isBoxOpen(_optOutBox)) return;
    _optOutLoaded = true;
    final raw = Hive.box(_optOutBox).get('pkgs');
    if (raw is List) _optedOutPkgs.addAll(raw.map((e) => '$e'));
  }

  /// Buka box opt-out (UI memanggil sebelum toggle pertama).
  Future<void> ensureUpdateOptOutBox() async {
    if (!Hive.isBoxOpen(_optOutBox)) await openBoxSafely(_optOutBox);
    _loadOptOuts();
  }

  bool isUpdateOptedOut(String pkg) {
    _loadOptOuts();
    return _optedOutPkgs.contains(pkg);
  }

  Future<void> setUpdateOptedOut(String pkg, bool optedOut) async {
    _loadOptOuts();
    if (optedOut) {
      _optedOutPkgs.add(pkg);
    } else {
      _optedOutPkgs.remove(pkg);
    }
    notifyListeners();
    // Persist hanya bila box terbuka (pola LangPrefs); pembukaan
    // box lewat ensureUpdateOptOutBox dari UI saat Hive siap.
    if (Hive.isBoxOpen(_optOutBox)) {
      _optOutLoaded = true;
      await Hive.box(_optOutBox).put('pkgs', _optedOutPkgs.toList());
    }
  }

  /// Update pending sesudah opt-out per item dikeluarkan.
  List<AniyomiUpdate> pendingUpdatesFor(WebUrl url) => [
        for (final u in updatesFor(url))
          if (!isUpdateOptedOut(u.pkg)) u,
      ];

  /// Whether the active profile has the extension [pkg].
  bool owns(String pkg) =>
      profiles == null || profiles!.isVisible(ProfileSources.nsAni, pkg);

  bool _owned(BaseProvider p) => p is! AniyomiProvider || owns(p.info.pkg);

  /// Take [pkg] off the active profile's list. True when nobody has it any
  /// more, so the caller can delete the APK and drop the providers; false when
  /// another profile still has it and nothing on the device should change.
  /// While the profile is on the main profile's list it only says so and
  /// returns false.
  Future<bool> releaseExtension(String pkg) async {
    final p = profiles;
    if (p == null) return true;
    if (p.isLocked) {
      showGlobalSnack("This profile uses the main profile's sources.");
      return false;
    }
    final last = await p.removeOwner(ProfileSources.nsAni, pkg);
    if (!last) {
      showGlobalSnack('Removed from this profile');
      notifyListeners();
    }
    return last;
  }

  final Map<String, BaseProvider> _providers = {};

  /// Available updates keyed by repo base URL. Mirrors CloudStreamManager._updates.
  final Map<String, List<AniyomiUpdate>> _updates = {};

  /// Overridable checker (test seam). Defaults to the real service fetch.
  Future<List<AniyomiUpdate>> Function(WebUrl url, Map<String, int> codes)?
  checkerOverride;

  DateTime? _lastUpdateCheck;
  static const Duration _updatesTtl = Duration(minutes: 30);

  /// Installed extension packages → versionCode, derived from registered
  /// Aniyomi providers (first source per pkg wins; all sources share a code).
  Map<String, int> get installedCodes {
    final m = <String, int>{};
    for (final p in _providers.values) {
      if (p is AniyomiProvider) {
        m.putIfAbsent(p.info.pkg, () => p.info.versionCode);
      }
    }
    return m;
  }

  /// Read-only update check for a single repo; stores + notifies. Never throws.
  /// Ronde 55: failed/stale keeps previous updates + unknown mark.
  Future<List<AniyomiUpdate>> checkRepoUpdates(WebUrl url) async {
    final checker =
        checkerOverride ??
        (u, codes) => AniyomiExtensionService().checkRepoForUpdates(RepoUrl(u), codes);
    _indexCache.clearRepoStatus('aniyomi', url);
    try {
      final list = await checker(url, installedCodes);
      if (_indexCache.repoStatus('aniyomi', url) ==
          IndexCacheFreshness.stale) {
        _checkStale.add(url);
      } else {
        _checkStale.remove(url);
      }
      _checkErrored.remove(url);
      if (list.isEmpty) {
        _updates.remove(url);
      } else {
        _updates[url] = list;
      }
      notifyListeners();
      return list;
    } catch (_) {
      _checkErrored.add(url);
      notifyListeners();
      return const [];
    }
  }

  List<AniyomiUpdate> updatesFor(WebUrl url) => _updates[url] ?? const [];

  /// The update for [pkg] across all repos, or null.
  AniyomiUpdate? updateFor(String pkg) {
    for (final list in _updates.values) {
      for (final u in list) {
        if (u.pkg == pkg) return u;
      }
    }
    return null;
  }

  int get updateCount => _updates.keys.fold(
      0, (a, url) => a + pendingUpdatesFor(WebUrl(url)).length);

  /// Checks every repo URL. TTL-debounced (30 min) unless [force]. Returns the
  /// total update count. Never throws.
  Future<int> checkAllUpdates(
    List<RepoUrl> repoUrls, {
    bool force = false,
  }) async {
    final last = _lastUpdateCheck;
    if (!force &&
        last != null &&
        _clock.now().difference(last) < _updatesTtl) {
      return updateCount;
    }
    var proven = false;
    for (final url in repoUrls) {
      if (url.isEmpty) continue;
      await checkRepoUpdates(WebUrl(url));
      if (!checkFailedFor(WebUrl(url))) proven = true;
    }
    if (proven) _lastUpdateCheck = _clock.now();
    return updateCount;
  }

  /// Drops [pkg] from all repos' update lists (after a successful update).
  void clearUpdatesForPkg(String pkg) {
    var changed = false;
    for (final url in _updates.keys.toList()) {
      final filtered = _updates[url]!.where((u) => u.pkg != pkg).toList();
      if (filtered.length != _updates[url]!.length) changed = true;
      if (filtered.isEmpty) {
        _updates.remove(url);
      } else {
        _updates[url] = filtered;
      }
    }
    if (changed) notifyListeners();
  }

  /// The registered Aniyomi providers (`ani:*` source ids) the ACTIVE profile
  /// has.
  List<BaseProvider> get all => _providers.values.where(_owned).toList();

  /// Every registered provider on the device, whoever has it.
  List<BaseProvider> get allInstalled => _providers.values.toList();

  /// Resolves a provider by its `ani:<sourceId>` identifier, or null when not
  /// installed.
  BaseProvider? get(SourceId sourceId) => _providers[sourceId];

  /// Register [provider] under its [BaseProvider.sourceId]. Replaces any
  /// existing entry with the same id.
  void register(BaseProvider provider) {
    _providers[provider.sourceId] = provider;
    notifyListeners();
  }

  /// Batch-register [providers]; notifies listeners once when non-empty.
  void registerAll(List<BaseProvider> providers) {
    for (final p in providers) {
      _providers[p.sourceId] = p;
    }
    if (providers.isNotEmpty) notifyListeners();
  }

  /// Removes all providers that match [predicate] and notifies listeners when
  /// at least one was removed.  Used by the uninstall flow to remove all
  /// sources that belong to a given extension package.
  void removeWhere(bool Function(BaseProvider provider) predicate) {
    final toRemove = _providers.entries
        .where((e) => predicate(e.value))
        .map((e) => e.key)
        .toList();
    for (final k in toRemove) {
      _providers.remove(k);
    }
    if (toRemove.isNotEmpty) notifyListeners();
  }
}
