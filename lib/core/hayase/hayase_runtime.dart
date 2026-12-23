import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../error/exceptions.dart';
import '../logging/error_reporting.dart';
import '../network/bounded_stream.dart';
import '../network/public_https_url.dart';
import '../provider/js_engine.dart';
import '../provider/js_poll_backoff.dart';
import '../types/id_url_types.dart';
import 'hayase_shim.dart';

/// Per-extension Hayase runtimes (ronde 58).
///
/// Every enabled extension runs in its OWN QuickJS engine per
/// profile — separate from the Hutatsu provider host, from
/// Nuvio/Seanime, from every other Hayase extension, and from
/// the same extension under another profile — built lazily on
/// first use and disposed on disable/remove. Engines register
/// no `sendMessage` channels, XHR/fetch injection is off, and
/// Dart services each engine's outbox by polling. Every fetch
/// that comes out of an engine goes through the strict
/// public-https path whatever identity the payload claims;
/// console is dropped; no Hutatsu setting, token, or cookie
/// exists in these runtimes to read. Magnet links and queries
/// are never logged.
class HayaseRuntime {
  HayaseRuntime({required Dio dio}) : _dio = dio;

  static const int fetchMaxBytes = 4 * 1024 * 1024;
  static const int fetchMaxMs = 15000;
  static const int maxFetchesPerCall = 50;

  /// Request-side caps (ronde 58 review LOW 10): an extension
  /// fetch may not hand the host an unbounded URL, header set,
  /// or body to forward.
  static const int fetchMaxUrlChars = 4096;
  static const int fetchMaxHeaders = 50;
  static const int fetchMaxHeaderChars = 8192;
  static const int fetchMaxBodyBytes = 1024 * 1024;

  /// Why a fetch request is refused before any network work, or
  /// null when it is within bounds. Pure so the caps are unit
  /// tested without a JS engine.
  @visibleForTesting
  static String? fetchRequestError({
    required String url,
    required String method,
    required Map<String, String> headers,
    required Object? body,
  }) {
    if (url.length > fetchMaxUrlChars) return 'url too long';
    const methods = {'GET', 'HEAD', 'POST', 'PUT', 'PATCH', 'DELETE'};
    if (!methods.contains(method.toUpperCase())) return 'method not allowed';
    if (headers.length > fetchMaxHeaders) return 'too many headers';
    var headerChars = 0;
    for (final e in headers.entries) {
      if (e.key.isEmpty || e.key.length > 128) return 'bad header name';
      if (e.value.length > fetchMaxHeaderChars) return 'header too large';
      headerChars += e.key.length + e.value.length;
      if (headerChars > 32768) return 'headers too large';
    }
    if (body != null) {
      final encoded = body is String ? body : jsonEncode(body);
      if (utf8.encode(encoded).length > fetchMaxBodyBytes) {
        return 'body too large';
      }
    }
    return null;
  }

  /// Response headers handed back to the extension, capped in
  /// count and size so a hostile server cannot flood the JS
  /// heap through header volume.
  @visibleForTesting
  static Map<String, String> cappedResponseHeaders(
    Map<String, List<String>> raw,
  ) {
    final out = <String, String>{};
    var total = 0;
    for (final e in raw.entries) {
      if (out.length >= 100) break;
      final value = e.value.join(', ');
      final capped = value.length > fetchMaxHeaderChars
          ? value.substring(0, fetchMaxHeaderChars)
          : value;
      total += e.key.length + capped.length;
      if (total > 65536) break;
      out[e.key] = capped;
    }
    return out;
  }

  final Dio _dio;
  final Map<String, _ExtensionEngine> _engines = {};
  int _callSeq = 0;

  static String _engineKey(String sourceId, String profileId) =>
      '$profileId\u0000$sourceId';

  bool isLoaded(String sourceId, String profileId) =>
      _engines.containsKey(_engineKey(sourceId, profileId));

  /// Loads [js] (already export-transformed) into a fresh
  /// engine for [sourceId] under [profileId], replacing that
  /// profile's previous engine for the extension. Another
  /// profile's engine for the same extension is untouched.
  Future<void> load({
    required String sourceId,
    required String profileId,
    required String js,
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
      var r = await engine.eval(hayaseHardeningJs(sourceId: sourceId));
      if (r.isError) {
        throw JsRuntimeException('Hayase runtime hardening failed');
      }
      r = await engine.eval(hayaseCallJs);
      if (r.isError) throw JsRuntimeException('Hayase shim failed');
      r = await engine.eval(js);
      if (r.isError) {
        throw JsRuntimeException('Hayase extension eval failed');
      }
      r = await engine.eval(
        'typeof globalThis.__hayaseExtension === "object" && '
        'globalThis.__hayaseExtension !== null ? "ok" : "missing"',
      );
      if (r.isError || r.value != 'ok') {
        throw JsRuntimeException(
          'Hayase extension did not export a source instance',
        );
      }
    } catch (_) {
      unload(sourceId, profileId: profileId);
      rethrow;
    }
  }

  /// Disposes the extension's engine for [profileId], or every
  /// profile's engine for it when [profileId] is null (code
  /// dropped, repo deleted).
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
  }

  /// Calls one extension method and returns the JSON-encoded
  /// result. Serialised per extension by the manager.
  Future<String> call(
    String sourceId,
    String profileId,
    String method,
    List<Object?> args, {
    required Duration timeout,
  }) async {
    final holder = _engines[_engineKey(sourceId, profileId)];
    if (holder == null) {
      throw JsRuntimeException('Hayase extension not loaded');
    }
    holder.fetchesThisCall = 0;
    final engine = holder.engine;
    final callId = 'h${++_callSeq}';
    final expr =
        '''
(function() {
  __callHayaseExtension(${jsonEncode(method)}, ${jsonEncode(jsonEncode(args))}, ${timeout.inMilliseconds}).then(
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
      throw JsRuntimeException('Could not schedule Hayase $method');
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
          (payload['error'] ?? 'unknown Hayase error').toString(),
        );
      }
      await Future<void>.delayed(pollBackoff.next());
    }
    throw JsRuntimeException('$method timed out after ${timeout.inSeconds}s');
  }

  /// Services one outbox request. The claimed `__src` is never
  /// consulted: every fetch gets the strict treatment and
  /// console is dropped, so impersonating a provider (or
  /// another extension) gains nothing.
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
      case 'console':
      case 'crypto':
        break;
    }
  }

  Map<String, dynamic> _coerceMap(dynamic raw) {
    if (raw is String) return jsonDecode(raw) as Map<String, dynamic>;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    throw const FormatException('Unexpected Hayase payload');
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

  Future<void> _onFetch(_ExtensionEngine holder, dynamic raw) async {
    EntityId? id;
    try {
      final payload = _coerceMap(raw);
      id = EntityId(payload['id'] as String);
      if (++holder.fetchesThisCall > maxFetchesPerCall) {
        throw JsRuntimeException(
          'Hayase extension fetch limit reached for this call',
        );
      }
      final headers =
          (payload['headers'] as Map?)?.cast<String, dynamic>() ?? {};
      final headerMap = headers.map((k, v) => MapEntry(k, v.toString()));
      final url = payload['url'] as String;
      final method = (payload['method'] as String?) ?? 'GET';
      final requestError = fetchRequestError(
        url: url,
        method: method,
        headers: headerMap,
        body: payload['body'],
      );
      if (requestError != null) {
        throw JsRuntimeException(
          'Hayase extension fetch blocked: $requestError',
        );
      }
      await _strictFetch(
        holder.engine,
        id,
        url,
        method,
        headerMap,
        payload['body'],
        payload['followRedirects'] != false,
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
  /// streamed and cut off past the cap, and ONE total deadline
  /// across hops and body. The URL is never logged. Requests
  /// are marked in `extra` so shared Dio interceptors attach no
  /// Hutatsu credentials/conventions.
  Future<void> _strictFetch(
    JsEngine engine,
    EntityId id,
    String url,
    String method,
    Map<String, String> headers,
    dynamic body,
    bool follow,
  ) async {
    try {
      final deadline = DateTime.now().add(
        const Duration(milliseconds: fetchMaxMs),
      );
      var current = url;
      var currentMethod = method;
      dynamic currentBody = body;
      var currentHeaders = headers;
      var redirected = false;
      for (var hop = 0; hop <= 3; hop++) {
        final uri = Uri.tryParse(current);
        if (uri == null || !isPublicHttpsUrl(uri)) {
          throw JsRuntimeException(
            'Hayase extension fetch blocked: only public https URLs',
          );
        }
        final remaining = deadline.difference(DateTime.now());
        if (remaining <= Duration.zero) {
          throw JsRuntimeException('Hayase extension fetch timed out');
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
                  extra: const {'hutatsu.hayaseExtension': true},
                ),
              )
              .timeout(
                remaining,
                onTimeout: () {
                  cancel.cancel();
                  throw JsRuntimeException(
                    'Hayase extension fetch timed out',
                  );
                },
              );
        } on DioException catch (e) {
          if (CancelToken.isCancel(e)) {
            throw JsRuntimeException('Hayase extension fetch timed out');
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
              'Hayase extension fetch: too many redirects',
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
                ? 'Hayase extension fetch: response too large'
                : 'Hayase extension fetch timed out',
          );
        }
        final text = utf8.decode(bytes, allowMalformed: true);
        final responseHeaders = cappedResponseHeaders(resp.headers.map);
        engine.post(
          '__resolveFetch(${jsonEncode(id)}, ${jsonEncode(jsonEncode({
            'status': status,
            'statusText': resp.statusMessage ?? '',
            'headers': responseHeaders,
            'url': current,
            'redirected': redirected,
            'body': text,
          }))});',
        );
        return;
      }
    } catch (e) {
      // No URL in the log line: it may carry a session token.
      ErrorReporting.debug('fetch failed ${e.runtimeType}', context: 'hayase');
      engine.post(
        '__rejectFetch(${jsonEncode(id)}, ${jsonEncode(e.toString())});',
      );
    }
  }
}

class _ExtensionEngine {
  _ExtensionEngine(this.engine, this.sourceId, this.profileId);
  final JsEngine engine;
  final String sourceId;
  final String profileId;
  int fetchesThisCall = 0;
}
