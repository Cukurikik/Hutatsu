import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

import '../error/exceptions.dart';
import '../logging/error_reporting.dart';
import '../network/bounded_stream.dart';
import '../network/public_https_url.dart';
import '../provider/js_engine.dart';
import '../provider/js_poll_backoff.dart';
import '../types/id_url_types.dart';
import 'seanime_crypto_js.dart';
import 'seanime_shim.dart';

/// Per-extension Seanime runtimes (ronde 51).
///
/// Every enabled extension runs in its OWN QuickJS engine per
/// profile — separate from the Hutatsu provider host, separate
/// from the Nuvio scraper runtime, separate from every other
/// Seanime extension, and separate from the same extension
/// under another profile (userConfig and `$store` are baked in
/// at load, so a shared engine would leak one profile's
/// cookie/token and store into another's session) — built
/// lazily on first use and disposed on disable/remove. Engines register no `sendMessage` channels
/// (flutter_js binds each channel name to one runtime, last
/// writer wins — registering would steal the provider host's),
/// XHR/fetch injection is off, and Dart services each engine's
/// outbox by polling. Every fetch that comes out of an engine
/// goes through the strict public-https path whatever identity
/// the payload claims; console is dropped; no Hutatsu setting,
/// token, or cookie exists in these runtimes to read.
///
/// TypeScript payloads are transpiled once at enable time by the
/// bundled sucrase (MIT, assets/js/seanime_sucrase.js) in its own
/// throwaway-purpose engine that never loads extension code —
/// the input is data to a parser, never evaluated there.
class SeanimeRuntime {
  SeanimeRuntime({
    required Dio dio,
    Future<String> Function(String asset)? loadAsset,
    void Function(
      String sourceId,
      String profileId,
      String key,
      Object? value,
      bool deleted,
    )?
    onStoreChanged,
  }) : _dio = dio,
       _loadAsset = loadAsset ?? rootBundle.loadString,
       _onStoreChanged = onStoreChanged;

  static const int fetchMaxBytes = 8 * 1024 * 1024;
  static const int fetchMaxMs = 15000;
  static const int maxFetchesPerCall = 50;
  static const int maxTranspileInputBytes = 2 * 1024 * 1024;
  static const int maxTranspileOutputBytes = 3 * 1024 * 1024;

  final Dio _dio;
  final Future<String> Function(String asset) _loadAsset;
  final void Function(
    String sourceId,
    String profileId,
    String key,
    Object? value,
    bool deleted,
  )?
  _onStoreChanged;

  final Map<String, _ExtensionEngine> _engines = {};
  JsEngine? _transpiler;
  Future<JsEngine>? _transpilerReady;
  int _callSeq = 0;

  static String _engineKey(String sourceId, String profileId) =>
      '$profileId\u0000$sourceId';

  bool isLoaded(String sourceId, String profileId) =>
      _engines.containsKey(_engineKey(sourceId, profileId));

  /// Loads [js] (already transpiled and config-substituted) into
  /// a fresh engine for [sourceId] under [profileId], replacing
  /// that profile's previous engine for the extension. Another
  /// profile's engine for the same extension is untouched: its
  /// baked-in prefs/store are that profile's own.
  Future<void> load({
    required String sourceId,
    required String profileId,
    required String js,
    required Map<String, String> prefs,
    required Map<String, dynamic> store,
  }) async {
    unload(sourceId, profileId: profileId);
    final engine = JsEngine(
      onChannel: (_, _) {},
      polling: true,
      registerChannels: false,
      xhr: false,
    );
    final holder = _ExtensionEngine(engine, sourceId, profileId);
    _engines[_engineKey(sourceId, profileId)] = holder;
    try {
      await engine.ready;
      var r = await engine.eval(
        seanimeHardeningJs(sourceId: sourceId, prefs: prefs, store: store),
      );
      if (r.isError) {
        throw JsRuntimeException('Seanime runtime hardening failed');
      }
      // Cheerio powers LoadDoc. Best-effort like the Nuvio load:
      // a failure leaves LoadDoc to throw clearly per extension.
      try {
        final bundle = await _loadAsset('assets/js/lnreader_cheerio.js');
        final cr = await engine.eval(bundle);
        if (!cr.isError) {
          await engine.eval(
            'if (globalThis.__cheerio) { try {'
            ' Object.defineProperty(globalThis, "__cheerio",'
            ' { value: globalThis.__cheerio, writable: false,'
            ' configurable: false }); } catch (e) {} }',
          );
        }
      } catch (_) {}
      r = await engine.eval(seanimeCryptoJs);
      if (r.isError) throw JsRuntimeException('Seanime CryptoJS shim failed');
      r = await engine.eval(seanimeShimJs);
      if (r.isError) throw JsRuntimeException('Seanime shim failed');
      r = await engine.eval('$js\n$seanimeRegistrationJs');
      if (r.isError) {
        throw JsRuntimeException('Seanime extension eval failed: ${r.value}');
      }
    } catch (_) {
      unload(sourceId, profileId: profileId);
      rethrow;
    }
  }

  /// Disposes the extension's engine for [profileId], or every
  /// profile's engine for it when [profileId] is null (code
  /// dropped, repo deleted). Disabling/removing under one
  /// profile must not kill another profile's live engine. A
  /// provider object held by the resolver afterwards answers
  /// empty (the manager re-checks current state before every
  /// call), never stale code.
  void unload(String sourceId, {String? profileId}) {
    if (profileId != null) {
      _engines.remove(_engineKey(sourceId, profileId))?.engine.dispose();
      return;
    }
    final keys = [
      for (final e in _engines.entries)
        if (e.value.sourceId == sourceId) e.key,
    ];
    for (final key in keys) {
      _engines.remove(key)?.engine.dispose();
    }
  }

  void dispose() {
    for (final holder in _engines.values) {
      holder.engine.dispose();
    }
    _engines.clear();
    _transpiler?.dispose();
    _transpiler = null;
    _transpilerReady = null;
  }

  /// Calls one provider method and returns the JSON-encoded
  /// result. Serialised per extension by the manager; different
  /// extensions run on different engines and cannot block each
  /// other beyond their own timeout.
  Future<String> call(
    String sourceId,
    String profileId,
    String method,
    List<Object?> args, {
    required Duration timeout,
  }) async {
    final holder = _engines[_engineKey(sourceId, profileId)];
    if (holder == null) {
      throw JsRuntimeException('Seanime provider not loaded');
    }
    holder.fetchesThisCall = 0;
    final engine = holder.engine;
    final callId = 's${++_callSeq}';
    final expr =
        '''
(function() {
  __callSeanimeProvider(${jsonEncode(method)}, ${jsonEncode(jsonEncode(args))}, ${timeout.inMilliseconds}).then(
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
      throw JsRuntimeException('Could not schedule Seanime $method');
    }
    return _pump(holder, callId, method, timeout);
  }

  Future<String> _pump(
    _ExtensionEngine holder,
    String callId,
    String method,
    Duration timeout,
  ) async {
    final engine = holder.engine;
    final deadline = DateTime.now().add(timeout);
    final pollBackoff = JsPollBackoff();
    while (DateTime.now().isBefore(deadline)) {
      engine.pump();
      final requestsResult = await engine.eval(
        'JSON.stringify(globalThis.__nativeRequests.splice(0))',
      );
      final decoded = jsonDecode(requestsResult.value);
      if (decoded is List) {
        for (final raw in decoded) {
          if (raw is! Map) continue;
          final request = Map<String, dynamic>.from(raw);
          // Fetches run concurrently with the pump: awaiting one
          // would starve timer requests queued behind it.
          unawaited(
            _service(holder, '${request['channel']}', request['payload'])
                .catchError((Object _) {}),
          );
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
        if (payload['ok'] == true) return (payload['value'] ?? '').toString();
        throw JsRuntimeException(
          (payload['error'] ?? 'unknown Seanime error').toString(),
        );
      }
      await Future<void>.delayed(pollBackoff.next());
    }
    throw JsRuntimeException('$method timed out after ${timeout.inSeconds}s');
  }

  /// Services one outbox request from an extension engine. The
  /// claimed `__src` is never consulted: every fetch gets the
  /// strict treatment and console is dropped, so impersonating a
  /// provider (or another extension) gains nothing.
  Future<void> _service(
    _ExtensionEngine holder,
    String channel,
    dynamic payload,
  ) async {
    switch (channel) {
      case 'fetch':
        await _onFetch(holder, payload);
      case 'timer':
        _onTimer(holder, payload);
      case 'seanimeStore':
        _onStore(holder, payload);
      case 'console':
      case 'crypto':
        // Dropped: console can carry URLs/tokens, and the crypto
        // channel belongs to the provider host — Seanime gets
        // the in-runtime CryptoJS subset instead.
        break;
    }
  }

  Map<String, dynamic> _coerceMap(dynamic raw) {
    if (raw is String) return jsonDecode(raw) as Map<String, dynamic>;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    throw const FormatException('Unexpected Seanime payload');
  }

  void _onTimer(_ExtensionEngine holder, dynamic raw) {
    try {
      final payload = _coerceMap(raw);
      final id = payload['id'] as String;
      final ms = (payload['ms'] as num?)?.toInt() ?? 0;
      Future<void>.delayed(Duration(milliseconds: ms < 0 ? 0 : ms), () {
        holder.engine.post('__fireTimer(${jsonEncode(id)});');
      });
    } catch (_) {}
  }

  void _onStore(_ExtensionEngine holder, dynamic raw) {
    try {
      final payload = _coerceMap(raw);
      final key = '${payload['key'] ?? ''}';
      if (key.isEmpty || key.length > 256) return;
      // The write lands in the ENGINE's profile store, decided
      // at load — never whichever profile is active when the
      // outbox happens to be serviced.
      _onStoreChanged?.call(
        holder.sourceId,
        holder.profileId,
        key,
        payload['value'],
        payload['op'] == 'delete',
      );
    } catch (_) {}
  }

  Future<void> _onFetch(_ExtensionEngine holder, dynamic raw) async {
    EntityId? id;
    try {
      final payload = _coerceMap(raw);
      id = EntityId(payload['id'] as String);
      if (++holder.fetchesThisCall > maxFetchesPerCall) {
        throw JsRuntimeException(
          'Seanime extension fetch limit reached for this call',
        );
      }
      final headers =
          (payload['headers'] as Map?)?.cast<String, dynamic>() ?? {};
      await _strictFetch(
        holder.engine,
        id,
        payload['url'] as String,
        (payload['method'] as String?) ?? 'GET',
        headers.map((k, v) => MapEntry(k, v.toString())),
        payload['body'],
        payload['followRedirects'] != false,
        (payload['timeoutMs'] as num?)?.toInt() ?? 0,
      );
    } catch (e) {
      if (id != null) {
        holder.engine.post(
          '__rejectFetch(${jsonEncode(id)}, ${jsonEncode(e.toString())});',
        );
      }
    }
  }

  static const Set<String> _sensitiveHeaders = {
    'authorization',
    'cookie',
    'proxy-authorization',
    'x-api-key',
  };

  /// One extension fetch, bounded on every axis: public-https
  /// only (re-validated per redirect hop, at most 3), sensitive
  /// headers stripped when a redirect crosses hosts, the body
  /// streamed and cut off past the cap instead of buffered whole,
  /// and ONE total deadline across hops and body. The URL is
  /// never logged. Requests are marked in `extra` so shared Dio
  /// interceptors attach no Hutatsu credentials/conventions.
  Future<void> _strictFetch(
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
      final budgetMs = tMs > 0 && tMs < fetchMaxMs ? tMs : fetchMaxMs;
      final deadline = DateTime.now().add(Duration(milliseconds: budgetMs));
      var current = url;
      var currentMethod = method;
      dynamic currentBody = body;
      var currentHeaders = headers;
      var redirected = false;
      for (var hop = 0; hop <= 3; hop++) {
        final uri = Uri.tryParse(current);
        if (uri == null || !isPublicHttpsUrl(uri)) {
          throw JsRuntimeException(
            'Seanime extension fetch blocked: only public https URLs',
          );
        }
        final remaining = deadline.difference(DateTime.now());
        if (remaining <= Duration.zero) {
          throw JsRuntimeException('Seanime extension fetch timed out');
        }
        final cancel = CancelToken();
        final Response<ResponseBody> resp;
        try {
          resp = await _dio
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
                  extra: const {'hutatsu.seanimeExtension': true},
                ),
              )
              .timeout(
                remaining,
                onTimeout: () {
                  cancel.cancel();
                  throw JsRuntimeException(
                    'Seanime extension fetch timed out',
                  );
                },
              );
        } on DioException catch (e) {
          if (CancelToken.isCancel(e)) {
            throw JsRuntimeException('Seanime extension fetch timed out');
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
              'Seanime extension fetch: too many redirects',
            );
          }
          final next = uri.resolve(location);
          if (next.host != uri.host || next.port != uri.port) {
            currentHeaders = {
              for (final e in currentHeaders.entries)
                if (!_sensitiveHeaders.contains(e.key.toLowerCase()))
                  e.key: e.value,
            };
          }
          current = next.toString();
          redirected = true;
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
            maxBytes: fetchMaxBytes,
            deadline: deadline,
            onAbandon: cancel.cancel,
          );
        } on BoundedStreamException catch (e) {
          throw JsRuntimeException(
            e.failure == BoundedStreamFailure.tooLarge
                ? 'Seanime extension fetch: response too large'
                : 'Seanime extension fetch timed out',
          );
        }
        final text = utf8.decode(bytes, allowMalformed: true);
        final responseHeaders = <String, String>{};
        final rawHeaders = <String, List<String>>{};
        resp.headers.forEach((k, v) {
          responseHeaders[k] = v.join(', ');
          rawHeaders[k] = v;
        });
        final cookies = <String, String>{};
        for (final setCookie in rawHeaders['set-cookie'] ?? const <String>[]) {
          final pair = setCookie.split(';').first;
          final eq = pair.indexOf('=');
          if (eq > 0) {
            cookies[pair.substring(0, eq).trim()] = pair
                .substring(eq + 1)
                .trim();
          }
        }
        engine.post(
          '__resolveFetch(${jsonEncode(id)}, ${jsonEncode(jsonEncode({
            'status': status,
            'statusText': resp.statusMessage ?? '',
            'headers': responseHeaders,
            'rawHeaders': rawHeaders,
            'cookies': cookies,
            'url': current,
            'redirected': redirected,
            'contentType': resp.headers.value('content-type') ?? '',
            'contentLength': bytes.length,
            'body': text,
          }))});',
        );
        return;
      }
    } catch (e) {
      // No URL in the log line: it may carry a session token.
      ErrorReporting.debug('fetch failed ${e.runtimeType}', context: 'seanime');
      engine.post(
        '__rejectFetch(${jsonEncode(id)}, ${jsonEncode(e.toString())});',
      );
    }
  }

  Future<JsEngine> _ensureTranspiler() {
    final ready = _transpilerReady;
    if (ready != null) return ready;
    final engine = JsEngine(
      onChannel: (_, _) {},
      polling: true,
      registerChannels: false,
      xhr: false,
    );
    _transpiler = engine;
    final future = () async {
      await engine.ready;
      final bundle = await _loadAsset('assets/js/seanime_sucrase.js');
      final r = await engine.eval(bundle);
      if (r.isError) {
        throw JsRuntimeException('TypeScript transpiler failed to load');
      }
      return engine;
    }();
    _transpilerReady = future;
    future.catchError((Object _) {
      if (identical(_transpilerReady, future)) {
        _transpilerReady = null;
        _transpiler = null;
        engine.dispose();
      }
      return engine;
    });
    return future;
  }

  /// Transpiles TypeScript to JavaScript with the bundled
  /// sucrase. Deterministic (same input, same output), capped on
  /// both sides, and the input is only ever parsed — a payload
  /// with top-level side effects does not run here.
  Future<String> transpileTypeScript(String code) async {
    if (utf8.encode(code).length > maxTranspileInputBytes) {
      throw JsRuntimeException('Seanime extension code is too large');
    }
    final engine = await _ensureTranspiler();
    final r = await engine.eval(
      'globalThis.__seanimeTranspile(${jsonEncode(code)})',
    );
    if (r.isError) {
      throw JsRuntimeException(
        'Seanime extension TypeScript could not be transpiled',
      );
    }
    final out = r.value;
    if (out.isEmpty || utf8.encode(out).length > maxTranspileOutputBytes) {
      throw JsRuntimeException('Seanime extension code is too large');
    }
    return out;
  }
}

class _ExtensionEngine {
  _ExtensionEngine(this.engine, this.sourceId, this.profileId);
  final JsEngine engine;
  final String sourceId;
  final String profileId;
  int fetchesThisCall = 0;
}
