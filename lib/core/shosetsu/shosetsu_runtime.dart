import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:dio/dio.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:lua_dardo_plus/lua.dart';

import '../network/bounded_stream.dart';
import '../network/public_https_url.dart';

/// Per-extension Shosetsu Lua runtimes (ronde 56).
///
/// Every enabled extension runs in its OWN Lua state inside its
/// OWN worker isolate per profile — separate from every other
/// extension and from the same extension under another profile
/// (settings values are baked in at load). The interpreter is
/// lua_dardo_plus 0.3.1 (pure Dart Lua 5.3, Apache-2.0): no
/// native code, so the universal APK gains no ABI surface.
///
/// Why an isolate plus a reply file: a Shosetsu extension calls
/// `GET` synchronously in the middle of `parseNovel`, and the
/// interpreter's async Dart functions only work at the top
/// level (a nested call crashes — proven in the ronde-56
/// spike), while its coroutine yield never delivers a resume
/// value into the call register. So the worker isolate blocks
/// in the host `GET` on a reply file in its private temp
/// directory while the main isolate performs the strict fetch
/// and writes the envelope atomically. That keeps true
/// synchronous semantics — `pcall(GET)`, helpers, loops and
/// state all behave as the extension wrote them — and the
/// isolate can be killed whole when a method overruns its
/// timeout, which is the only loop bound a pure-Dart
/// interpreter without an instruction hook offers.
///
/// Sandbox: `io`/`debug`/`package`/`require`/`load`/`loadfile`/
/// `dofile` are removed, `os` is trimmed to the clock/date
/// subset the original host exposes, `string.dump` is removed,
/// library tables and `_G` are frozen read-only proxies (the
/// original host forbids new globals; overwriting an existing
/// host key, `rawset` and the `table.*` mutators are all
/// refused, so a library loaded later via `Require` never
/// inherits a poisoned host), `print` is dropped, and
/// no Hutatsu credential, cookie, setting or filesystem path
/// exists in the worker to read. Every fetch the extension
/// asks for goes through the strict public-https path whatever
/// it claims; URLs are never logged.

/// Rewrites the Lua length operator `#operand` into
/// `__hutatsu_len(operand)` in extension/library source.
///
/// Why: lua_dardo_plus 0.3.1's `len()` pushes the string
/// length, then falls through to the `__len` metamethod check
/// and throws when there is none — so `#"abc"` errors. The
/// obvious fix, installing `__len` on the string metatable,
/// is worse: `len()` then pushes BOTH the length and the
/// metamethod result, leaking one stack slot per use and
/// silently corrupting the surrounding expression (proven:
/// `local n = #"hello"; return n + 1` answers 5, and
/// `t[1] = #"abc"` loses the rest of the chunk). The helper
/// answers string lengths directly and delegates tables /
/// userdata to the interpreter, whose `len()` is correct for
/// those. The rewrite is lexer-based: strings and comments
/// are never touched, and an operand shape it cannot prove
/// (or one followed by `^`, which binds tighter than `#`)
/// is left as written — a table length still works there,
/// a string length fails visibly instead of corrupting.
String rewriteShosetsuLengthOperator(String code) {
  final tokens = _luaTokens(code);
  final edits = <(int, int, String)>[]; // start, end, replacement
  for (var i = 0; i < tokens.length; i++) {
    if (tokens[i].text != '#') continue;
    final operandEnd = _luaOperandEnd(tokens, i + 1);
    if (operandEnd == null) continue;
    if (operandEnd + 1 < tokens.length && tokens[operandEnd + 1].text == '^') {
      continue;
    }
    edits.add((tokens[i].start, tokens[i].end, '__hutatsu_len('));
    final at = tokens[operandEnd].end;
    edits.add((at, at, ')'));
  }
  if (edits.isEmpty) return code;
  edits.sort((a, b) => b.$1.compareTo(a.$1));
  var out = code;
  for (final (start, end, replacement) in edits) {
    out = out.replaceRange(start, end, replacement);
  }
  return out;
}

class _LuaToken {
  const _LuaToken(this.text, this.start, this.end, this.kind);
  final String text;
  final int start;
  final int end;
  final String kind; // name, string, number, punct
}

const _luaKeywords = {
  'and', 'break', 'do', 'else', 'elseif', 'end', 'false', 'for',
  'function', 'goto', 'if', 'in', 'local', 'nil', 'not', 'or',
  'repeat', 'return', 'then', 'true', 'until', 'while',
};

List<_LuaToken> _luaTokens(String code) {
  final tokens = <_LuaToken>[];
  final n = code.length;
  var i = 0;
  if (code.startsWith('#!')) {
    while (i < n && code[i] != '\n') {
      i++;
    }
  }
  bool isNameStart(String c) =>
      (c.compareTo('a') >= 0 && c.compareTo('z') <= 0) ||
      (c.compareTo('A') >= 0 && c.compareTo('Z') <= 0) ||
      c == '_';
  bool isNameChar(String c) =>
      isNameStart(c) || (c.compareTo('0') >= 0 && c.compareTo('9') <= 0);
  // Long bracket level at [at] (code[at] == '['), or -1.
  int longBracket(int at) {
    if (at >= n || code[at] != '[') return -1;
    var j = at + 1;
    while (j < n && code[j] == '=') {
      j++;
    }
    return (j < n && code[j] == '[') ? j - at - 1 : -1;
  }

  int longBracketEnd(int at, int level) {
    final close = ']${'=' * level}]';
    final found = code.indexOf(close, at);
    return found < 0 ? n : found + close.length;
  }

  while (i < n) {
    final c = code[i];
    if (c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' || c == '\v') {
      i++;
      continue;
    }
    if (c == '-' && i + 1 < n && code[i + 1] == '-') {
      final level = longBracket(i + 2);
      if (level >= 0) {
        i = longBracketEnd(i + 2, level);
      } else {
        while (i < n && code[i] != '\n') {
          i++;
        }
      }
      continue;
    }
    if (c == '"' || c == "'") {
      final start = i;
      i++;
      while (i < n && code[i] != c && code[i] != '\n') {
        if (code[i] == r'\') i++;
        i++;
      }
      if (i < n && code[i] == c) i++;
      tokens.add(_LuaToken(code.substring(start, i), start, i, 'string'));
      continue;
    }
    if (c == '[') {
      final level = longBracket(i);
      if (level >= 0) {
        final end = longBracketEnd(i, level);
        tokens.add(_LuaToken(code.substring(i, end), i, end, 'string'));
        i = end;
        continue;
      }
    }
    if (isNameStart(c)) {
      final start = i;
      while (i < n && isNameChar(code[i])) {
        i++;
      }
      tokens.add(_LuaToken(code.substring(start, i), start, i, 'name'));
      continue;
    }
    final isDigit = c.compareTo('0') >= 0 && c.compareTo('9') <= 0;
    if (isDigit || (c == '.' && i + 1 < n && code[i + 1].compareTo('0') >= 0 && code[i + 1].compareTo('9') <= 0)) {
      final start = i;
      while (i < n) {
        final ch = code[i];
        if (ch == '.' && i + 1 < n && code[i + 1] == '.') break;
        if (isNameChar(ch) || ch == '.') {
          i++;
          if ((ch == 'e' || ch == 'E' || ch == 'p' || ch == 'P') &&
              i < n &&
              (code[i] == '+' || code[i] == '-')) {
            i++;
          }
          continue;
        }
        break;
      }
      tokens.add(_LuaToken(code.substring(start, i), start, i, 'number'));
      continue;
    }
    var matched = c;
    for (final op in const ['...', '..', '==', '~=', '<=', '>=', '//', '<<', '>>', '::']) {
      if (code.startsWith(op, i)) {
        matched = op;
        break;
      }
    }
    tokens.add(_LuaToken(matched, i, i + matched.length, 'punct'));
    i += matched.length;
  }
  return tokens;
}

/// Index of the last token of the suffixed primary expression
/// starting at [i] (the operand of `#`), or null when the
/// shape is not one the rewrite can prove.
int? _luaOperandEnd(List<_LuaToken> tokens, int i) {
  if (i >= tokens.length) return null;
  final t = tokens[i];
  int? primary;
  if (t.text == '#' || t.text == '-' || t.text == 'not') {
    primary = _luaOperandEnd(tokens, i + 1);
    if (primary == null) return null;
    return primary;
  } else if (t.text == '(') {
    primary = _luaBalancedEnd(tokens, i, '(', ')');
  } else if (t.text == '{') {
    primary = _luaBalancedEnd(tokens, i, '{', '}');
  } else if (t.kind == 'string') {
    primary = i;
  } else if (t.kind == 'name' && !_luaKeywords.contains(t.text)) {
    primary = i;
  } else {
    return null;
  }
  if (primary == null) return null;
  var end = primary;
  while (end + 1 < tokens.length) {
    final next = tokens[end + 1];
    if (next.text == '.' &&
        end + 2 < tokens.length &&
        tokens[end + 2].kind == 'name') {
      end += 2;
    } else if (next.text == '[') {
      final close = _luaBalancedEnd(tokens, end + 1, '[', ']');
      if (close == null) return null;
      end = close;
    } else if (next.text == ':' &&
        end + 2 < tokens.length &&
        tokens[end + 2].kind == 'name') {
      final args = _luaCallArgsEnd(tokens, end + 3);
      if (args == null) return null;
      end = args;
    } else if (next.text == '(' || next.text == '{' || next.kind == 'string') {
      final args = _luaCallArgsEnd(tokens, end + 1);
      if (args == null) return null;
      end = args;
    } else {
      break;
    }
  }
  return end;
}

int? _luaCallArgsEnd(List<_LuaToken> tokens, int i) {
  if (i >= tokens.length) return null;
  final t = tokens[i];
  if (t.text == '(') return _luaBalancedEnd(tokens, i, '(', ')');
  if (t.text == '{') return _luaBalancedEnd(tokens, i, '{', '}');
  if (t.kind == 'string') return i;
  return null;
}

int? _luaBalancedEnd(List<_LuaToken> tokens, int i, String open, String close) {
  var depth = 0;
  for (var j = i; j < tokens.length; j++) {
    if (tokens[j].text == open) depth++;
    if (tokens[j].text == close) {
      depth--;
      if (depth == 0) return j;
    }
  }
  return null;
}

class ShosetsuRuntimeException implements Exception {
  const ShosetsuRuntimeException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Downloads (or returns the cached) Lua code for a shared
/// library of the extension's own repo. Throws
/// [ShosetsuRuntimeException] when the library cannot be had.
typedef ShosetsuLibraryLoader = Future<String> Function(String name);

class ShosetsuRuntime {
  ShosetsuRuntime({required Dio dio}) : _dio = dio;

  static const int fetchMaxBytes = 8 * 1024 * 1024;
  static const int fetchMaxMs = 15000;
  static const int maxFetchesPerCall = 50;
  static const int maxLibrariesPerCall = 20;
  static const int maxRequestBodyBytes = 1024 * 1024;

  final Dio _dio;
  final Map<String, _Engine> _engines = {};
  var _callSeq = 0;

  static String _engineKey(String sourceId, String profileId) =>
      '$profileId\u0000$sourceId';

  bool isLoaded(String sourceId, String profileId) =>
      _engines.containsKey(_engineKey(sourceId, profileId));

  /// Spawns a fresh worker for [sourceId] under [profileId],
  /// loads [code] into it and returns the extension metadata
  /// the host read off the returned table (name, baseURL,
  /// listings, chapterType, settings/filter schemas). Replaces
  /// that profile's previous engine; another profile's engine
  /// for the same extension is untouched.
  Future<Map<String, dynamic>> load({
    required String sourceId,
    required String profileId,
    required String code,
    required Map<String, Object?> settings,
    required ShosetsuLibraryLoader libraryLoader,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    unload(sourceId, profileId: profileId);
    final tempDir = await Directory.systemTemp.createTemp('hutatsu_shosetsu_');
    final inbox = ReceivePort();
    final engine = _Engine(
      sourceId: sourceId,
      profileId: profileId,
      inbox: inbox,
      tempDir: tempDir,
      libraryLoader: libraryLoader,
    );
    _engines[_engineKey(sourceId, profileId)] = engine;
    try {
      engine.isolate = await Isolate.spawn(
        _shosetsuWorkerMain,
        [inbox.sendPort, tempDir.path],
        debugName: 'shosetsu',
      );
      inbox.listen((message) => _onWorkerMessage(engine, message));
      await engine.ready.future.timeout(timeout);
      final result = await _send(
        engine,
        'load',
        {'code': code, 'settings': settings},
        timeout,
      );
      if (result is! Map) {
        throw const ShosetsuRuntimeException(
          'Shosetsu extension returned no metadata.',
        );
      }
      return Map<String, dynamic>.from(result);
    } catch (_) {
      unload(sourceId, profileId: profileId);
      rethrow;
    }
  }

  /// Calls one extension method. Serialised per extension by
  /// the manager. A timeout kills the worker isolate whole —
  /// an infinite Lua loop cannot be interrupted any other way —
  /// and the next call reloads the extension from cached code.
  Future<Object?> call(
    String sourceId,
    String profileId,
    String method,
    List<Object?> args, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final engine = _engines[_engineKey(sourceId, profileId)];
    if (engine == null) {
      throw const ShosetsuRuntimeException('Shosetsu provider not loaded');
    }
    engine.fetchesThisCall = 0;
    engine.librariesThisCall = 0;
    try {
      return await _send(
        engine,
        'call',
        {'method': method, 'args': args},
        timeout,
      );
    } on TimeoutException {
      unload(sourceId, profileId: profileId);
      throw ShosetsuRuntimeException(
        '$method timed out after ${timeout.inSeconds}s',
      );
    }
  }

  Future<Object?> _send(
    _Engine engine,
    String type,
    Map<String, Object?> payload,
    Duration timeout,
  ) {
    final id = ++_callSeq;
    final completer = Completer<Object?>();
    engine.pending[id] = completer;
    engine.fetchesThisCall = 0;
    engine.librariesThisCall = 0;
    engine.sendPort!.send({'type': type, 'id': id, ...payload});
    return completer.future.timeout(
      timeout,
      onTimeout: () {
        engine.pending.remove(id);
        throw TimeoutException('shosetsu $type');
      },
    );
  }

  void _onWorkerMessage(_Engine engine, Object? message) {
    if (message is SendPort) {
      engine.sendPort = message;
      if (!engine.ready.isCompleted) engine.ready.complete();
      return;
    }
    if (message is! Map) return;
    switch (message['type']) {
      case 'result':
        final completer = engine.pending.remove(message['id']);
        if (completer == null || completer.isCompleted) return;
        if (message['ok'] == true) {
          completer.complete(message['value']);
        } else {
          completer.completeError(
            ShosetsuRuntimeException(
              '${message['error'] ?? 'Shosetsu extension failed.'}',
            ),
          );
        }
      case 'host':
        unawaited(_serviceHost(engine, message));
    }
  }

  /// Services one synchronous host request from the worker
  /// (fetch or library) and writes the reply envelope the
  /// worker is polling for. The reply path must stay inside
  /// the engine's private temp directory.
  Future<void> _serviceHost(_Engine engine, Map<dynamic, dynamic> msg) async {
    final filePath = '${msg['file'] ?? ''}';
    if (!filePath.startsWith('${engine.tempDir.path}/')) return;
    Map<String, Object?> envelope = const {};
    try {
      final payload = msg['payload'] is Map
          ? Map<String, dynamic>.from(msg['payload'] as Map)
          : <String, dynamic>{};
      final result = switch (msg['kind']) {
        'fetch' => await _strictFetch(engine, payload),
        'library' => await _loadLibrary(engine, payload),
        _ => throw const ShosetsuRuntimeException('Unknown host request.'),
      };
      envelope = {'ok': true, 'result': result};
    } catch (e) {
      envelope = {
        'ok': false,
        'error': e is ShosetsuRuntimeException
            ? e.message
            : 'The request failed.',
      };
    }
    try {
      final tmp = File('$filePath.tmp');
      await tmp.writeAsString(jsonEncode(envelope), flush: true);
      await tmp.rename(filePath);
    } catch (_) {
      // Worker already killed (timeout/unload): nothing to serve.
    }
  }

  Future<Map<String, Object?>> _loadLibrary(
    _Engine engine,
    Map<String, dynamic> payload,
  ) async {
    if (++engine.librariesThisCall > maxLibrariesPerCall) {
      throw const ShosetsuRuntimeException(
        'Shosetsu extension library limit reached for this call',
      );
    }
    final name = '${payload['name'] ?? ''}';
    final code = await engine.libraryLoader(name);
    return {'code': code};
  }

  static const Set<String> _sensitiveHeaders = {
    'authorization',
    'cookie',
    'proxy-authorization',
    'x-api-key',
  };
  static const Set<String> _droppedHeaders = {
    'host',
    'content-length',
    'connection',
    'transfer-encoding',
  };

  Map<String, String> _cleanHeaders(Map<String, dynamic> raw) {
    final out = <String, String>{};
    for (final e in raw.entries) {
      final name = e.key.trim();
      final value = '${e.value}';
      if (name.isEmpty ||
          name.contains(':') ||
          name.contains('\r') ||
          name.contains('\n') ||
          value.contains('\r') ||
          value.contains('\n') ||
          _droppedHeaders.contains(name.toLowerCase())) {
        continue;
      }
      out[name] = value;
    }
    return out;
  }

  /// One extension fetch, bounded on every axis: public-https
  /// only (re-validated per redirect hop, at most 3), sensitive
  /// headers stripped when a redirect crosses hosts, the body
  /// streamed and cut off past the cap, one total deadline.
  /// Any HTTP status is returned to the extension (the original
  /// host hands it the response); only boundary/network/cap
  /// failures throw. The URL is never logged.
  Future<Map<String, Object?>> _strictFetch(
    _Engine engine,
    Map<String, dynamic> payload,
  ) async {
    if (++engine.fetchesThisCall > maxFetchesPerCall) {
      throw const ShosetsuRuntimeException(
        'Shosetsu extension fetch limit reached for this call',
      );
    }
    var method = '${payload['method'] ?? 'GET'}'.toUpperCase();
    if (method != 'GET' && method != 'POST' && method != 'HEAD') {
      throw const ShosetsuRuntimeException(
        'Shosetsu extension fetch method not supported',
      );
    }
    Object? body = payload['body'];
    if (body is String && utf8.encode(body).length > maxRequestBodyBytes) {
      throw const ShosetsuRuntimeException(
        'Shosetsu extension request body too large',
      );
    }
    var headers = _cleanHeaders(
      payload['headers'] is Map
          ? Map<String, dynamic>.from(payload['headers'] as Map)
          : const {},
    );
    var current = '${payload['url'] ?? ''}';
    final deadline = DateTime.now().add(
      const Duration(milliseconds: fetchMaxMs),
    );
    for (var hop = 0; hop <= 3; hop++) {
      final uri = Uri.tryParse(current);
      if (uri == null || !isPublicHttpsUrl(uri)) {
        throw const ShosetsuRuntimeException(
          'Shosetsu extension fetch blocked: only public https URLs',
        );
      }
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw const ShosetsuRuntimeException(
          'Shosetsu extension fetch timed out',
        );
      }
      final cancel = CancelToken();
      final Response<ResponseBody> resp;
      try {
        resp = await _dio
            .requestUri<ResponseBody>(
              uri,
              data: body,
              cancelToken: cancel,
              options: Options(
                method: method,
                headers: headers,
                responseType: ResponseType.stream,
                followRedirects: false,
                validateStatus: (_) => true,
                receiveTimeout: remaining,
                sendTimeout: remaining,
                extra: const {'hutatsu.shosetsuExtension': true},
              ),
            )
            .timeout(
              remaining,
              onTimeout: () {
                cancel.cancel();
                throw const ShosetsuRuntimeException(
                  'Shosetsu extension fetch timed out',
                );
              },
            );
      } on DioException catch (e) {
        if (CancelToken.isCancel(e)) {
          throw const ShosetsuRuntimeException(
            'Shosetsu extension fetch timed out',
          );
        }
        throw const ShosetsuRuntimeException(
          'Shosetsu extension fetch failed',
        );
      }
      final status = resp.statusCode ?? 0;
      final location = resp.headers.value('location');
      if (status >= 300 &&
          status < 400 &&
          location != null &&
          location.isNotEmpty) {
        cancel.cancel();
        await cancelStream(resp.data?.stream);
        if (hop == 3) {
          throw const ShosetsuRuntimeException(
            'Shosetsu extension fetch: too many redirects',
          );
        }
        final next = uri.resolve(location);
        if (next.host != uri.host || next.port != uri.port) {
          headers = {
            for (final e in headers.entries)
              if (!_sensitiveHeaders.contains(e.key.toLowerCase()))
                e.key: e.value,
          };
        }
        current = next.toString();
        if (status == 303 ||
            ((status == 301 || status == 302) &&
                method != 'GET' &&
                method != 'HEAD')) {
          method = 'GET';
          body = null;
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
        throw ShosetsuRuntimeException(
          e.failure == BoundedStreamFailure.tooLarge
              ? 'Shosetsu extension fetch: response too large'
              : 'Shosetsu extension fetch timed out',
        );
      }
      final responseHeaders = <String, String>{};
      resp.headers.forEach((k, v) {
        responseHeaders[k] = v.join(', ');
      });
      return {
        'status': status,
        'headers': responseHeaders,
        'body': utf8.decode(bytes, allowMalformed: true),
        'url': current,
      };
    }
    throw const ShosetsuRuntimeException(
      'Shosetsu extension fetch: too many redirects',
    );
  }

  /// Kills one profile's engine for the extension, or every
  /// profile's when [profileId] is null (code dropped, repo
  /// deleted). A provider held afterwards answers empty through
  /// the manager's re-check, never stale code.
  void unload(String sourceId, {String? profileId}) {
    if (profileId != null) {
      _engines.remove(_engineKey(sourceId, profileId))?.dispose();
      return;
    }
    final keys = [
      for (final e in _engines.entries)
        if (e.value.sourceId == sourceId) e.key,
    ];
    for (final key in keys) {
      _engines.remove(key)?.dispose();
    }
  }

  void dispose() {
    for (final engine in _engines.values) {
      engine.dispose();
    }
    _engines.clear();
  }
}

class _Engine {
  _Engine({
    required this.sourceId,
    required this.profileId,
    required this.inbox,
    required this.tempDir,
    required this.libraryLoader,
  });

  final String sourceId;
  final String profileId;
  final ReceivePort inbox;
  final Directory tempDir;
  final ShosetsuLibraryLoader libraryLoader;
  Isolate? isolate;
  SendPort? sendPort;
  final Completer<void> ready = Completer<void>();
  final Map<int, Completer<Object?>> pending = {};
  int fetchesThisCall = 0;
  int librariesThisCall = 0;

  void dispose() {
    isolate?.kill(priority: Isolate.immediate);
    inbox.close();
    for (final completer in pending.values) {
      if (!completer.isCompleted) {
        completer.completeError(
          const ShosetsuRuntimeException('Shosetsu engine stopped.'),
        );
      }
    }
    pending.clear();
    unawaited(
      tempDir.delete(recursive: true).catchError((Object _) => tempDir),
    );
  }
}

// ── Worker isolate ─────────────────────────────────────────────

void _shosetsuWorkerMain(List<Object?> args) {
  final mainPort = args[0] as SendPort;
  final tempDir = args[1] as String;
  final worker = _Worker(mainPort, tempDir);
  final inbox = ReceivePort();
  mainPort.send(inbox.sendPort);
  inbox.listen((message) {
    if (message is! Map) return;
    final id = message['id'];
    try {
      final Object? value = switch (message['type']) {
        'load' => worker.load(
          '${message['code'] ?? ''}',
          message['settings'] is Map
              ? Map<String, Object?>.from(message['settings'] as Map)
              : const {},
        ),
        'call' => worker.call(
          '${message['method'] ?? ''}',
          message['args'] is List
              ? List<Object?>.from(message['args'] as List)
              : const [],
        ),
        _ => throw const ShosetsuRuntimeException('Unknown worker message.'),
      };
      mainPort.send({'type': 'result', 'id': id, 'ok': true, 'value': value});
    } catch (e) {
      mainPort.send({
        'type': 'result',
        'id': id,
        'ok': false,
        'error': e is ShosetsuRuntimeException
            ? e.message
            : 'Shosetsu extension failed.',
      });
    }
  });
}

class _ResponseBox {
  _ResponseBox(this.status, this.headers, this.body, this.url);
  final int status;
  final Map<String, String> headers;
  final String body;
  final String url;
}

class _ElementBox {
  _ElementBox(this.element, this.baseUrl);
  final dom.Element element;
  final String baseUrl;
}

class _ElementsBox {
  _ElementsBox(this.elements, this.baseUrl);
  final List<dom.Element> elements;
  final String baseUrl;
}

class _Worker {
  _Worker(this._mainPort, this._tempDir);

  final SendPort _mainPort;
  final String _tempDir;
  late final LuaState _ls;
  int _extRef = -1;
  var _hostSeq = 0;
  final Map<String, int> _libraryRefs = {};
  final List<int> _frozenRefs = [];
  final Set<String> _librariesLoading = {};
  Map<String, dynamic> _metadata = const {};

  // ── synchronous host channel ──

  Map<String, dynamic> _hostRequest(String kind, Map<String, Object?> payload) {
    final seq = ++_hostSeq;
    final file = File('$_tempDir/reply-$seq.json');
    _mainPort.send({
      'type': 'host',
      'kind': kind,
      'payload': payload,
      'file': file.path,
    });
    final deadline = DateTime.now().add(const Duration(seconds: 30));
    while (!file.existsSync()) {
      if (DateTime.now().isAfter(deadline)) {
        throw const ShosetsuRuntimeException('Host request timed out.');
      }
      sleep(const Duration(milliseconds: 4));
    }
    final text = file.readAsStringSync();
    try {
      file.deleteSync();
    } catch (_) {}
    final envelope = jsonDecode(text);
    if (envelope is! Map || envelope['ok'] != true) {
      throw ShosetsuRuntimeException(
        envelope is Map
            ? '${envelope['error'] ?? 'The request failed.'}'
            : 'The request failed.',
      );
    }
    final result = envelope['result'];
    return result is Map
        ? Map<String, dynamic>.from(result)
        : <String, dynamic>{};
  }

  _ResponseBox _fetch(String method, String url, Object? headers, Object? body) {
    final result = _hostRequest('fetch', {
      'method': method,
      'url': url,
      'headers': _headersMap(headers),
      'body': body is String ? body : null,
    });
    return _ResponseBox(
      (result['status'] as num?)?.toInt() ?? 0,
      result['headers'] is Map
          ? Map<String, String>.from(
              (result['headers'] as Map).map(
                (k, v) => MapEntry('$k', '$v'),
              ),
            )
          : const {},
      '${result['body'] ?? ''}',
      '${result['url'] ?? url}',
    );
  }

  Map<String, String> _headersMap(Object? raw) {
    final out = <String, String>{};
    if (raw is Map) {
      for (final e in raw.entries) {
        // Array-of-pairs form: {{name, value}, …} arrives as a
        // list under integer keys after conversion.
        if (e.value is List && (e.value as List).length >= 2) {
          final pair = e.value as List;
          out['${pair[0]}'] = '${pair[1]}';
        } else if (e.key is String) {
          out[e.key as String] = '${e.value}';
        }
      }
    } else if (raw is List) {
      for (final entry in raw) {
        if (entry is List && entry.length >= 2) {
          out['${entry[0]}'] = '${entry[1]}';
        } else if (entry is Map && entry['name'] != null) {
          out['${entry['name']}'] = '${entry['value'] ?? ''}';
        }
      }
    }
    return out;
  }

  // ── Lua value conversion ──

  void _pushValue(Object? value) {
    final ls = _ls;
    switch (value) {
      case null:
        ls.pushNil();
      case bool b:
        ls.pushBoolean(b);
      case int n:
        ls.pushInteger(n);
      case num n:
        ls.pushNumber(n.toDouble());
      case String s:
        ls.pushString(s);
      case List list:
        ls.newTable();
        for (var i = 0; i < list.length; i++) {
          _pushValue(list[i]);
          ls.rawSetI(-2, i + 1);
        }
      case Map map:
        ls.newTable();
        for (final e in map.entries) {
          _pushValue(e.value);
          if (e.key is int) {
            ls.rawSetI(-2, e.key as int);
          } else {
            ls.setField(-2, '${e.key}');
          }
        }
      default:
        ls.pushString('$value');
    }
  }

  Object? _readValue(int idx, {int depth = 0, List<int>? budget}) {
    final ls = _ls;
    final counter = budget ?? [20000];
    if (--counter[0] < 0 || depth > 10) {
      throw const ShosetsuRuntimeException(
        'Shosetsu extension result too large.',
      );
    }
    final abs = ls.absIndex(idx);
    return switch (ls.type(abs)) {
      LuaType.luaNil || LuaType.luaNone => null,
      LuaType.luaBoolean => ls.toBoolean(abs),
      LuaType.luaNumber =>
        ls.isInteger(abs) ? ls.toInteger(abs) : ls.toNumber(abs),
      LuaType.luaString => ls.toStr(abs),
      LuaType.luaTable => _readTable(abs, depth, counter),
      _ => throw const ShosetsuRuntimeException(
        'Shosetsu extension returned an unsupported value.',
      ),
    };
  }

  Object? _readTable(int abs, int depth, List<int> budget) {
    final ls = _ls;
    final entries = <Object, Object?>{};
    ls.pushNil();
    while (ls.next(abs)) {
      final keyType = ls.type(-2);
      final Object? key = switch (keyType) {
        LuaType.luaString => ls.toStr(-2),
        LuaType.luaNumber =>
          ls.isInteger(-2) ? ls.toInteger(-2) : ls.toNumber(-2),
        LuaType.luaBoolean => ls.toBoolean(-2),
        _ => null,
      };
      if (key != null) {
        entries[key] = _readValue(-1, depth: depth + 1, budget: budget);
      }
      ls.pop(1);
    }
    if (entries.isEmpty) return <Object?>[];
    final intKeys = entries.keys.whereType<int>().toList()..sort();
    final isArray =
        intKeys.length == entries.length &&
        intKeys.first == 1 &&
        intKeys.last == entries.length;
    if (isArray) {
      return [for (var i = 1; i <= entries.length; i++) entries[i]];
    }
    return {
      for (final e in entries.entries) '${e.key}': e.value,
    };
  }

  // ── sandbox + host API ──

  Map<String, dynamic> load(String code, Map<String, Object?> settings) {
    _ls = LuaState.newState();
    final ls = _ls;
    ls.openLibs();
    _installHost(settings);
    final status = ls.loadString(rewriteShosetsuLengthOperator(code));
    if (status != ThreadStatus.luaOk) {
      throw ShosetsuRuntimeException(
        'Shosetsu extension did not parse: ${_errorText()}',
      );
    }
    final callStatus = ls.pCall(0, 1, 0);
    if (callStatus != ThreadStatus.luaOk) {
      throw ShosetsuRuntimeException(
        'Shosetsu extension failed to load: ${_errorText()}',
      );
    }
    if (!ls.isTable(-1)) {
      ls.pop(1);
      throw const ShosetsuRuntimeException(
        'Shosetsu extension did not return a source table.',
      );
    }
    _extRef = ls.ref(luaRegistryIndex);
    _validateExtension();
    _applySettings(settings);
    _metadata = _readMetadata();
    return _metadata;
  }

  String _errorText() {
    final text = _ls.toStr(-1) ?? 'unknown error';
    _ls.pop(1);
    // Lua errors carry the whole chunk source in this
    // interpreter; keep only the tail message, never code/URLs.
    var tail = text.split('] ').last.trim();
    // An extension can put a full URL (query included) in its
    // error message; that must not reach the UI or a log.
    tail = tail.replaceAll(RegExp(r"""https?://[^\s"')\]]+"""), '[url]');
    return tail.length > 300 ? tail.substring(tail.length - 300) : tail;
  }

  void _pushExtension() => _ls.rawGetI(luaRegistryIndex, _extRef);

  Object? _extField(String name) {
    _pushExtension();
    _ls.getField(-1, name);
    _ls.remove(-2);
    try {
      return _readValue(-1);
    } finally {
      _ls.pop(1);
    }
  }

  void _validateExtension() {
    final ls = _ls;
    _pushExtension();
    final types = <String, LuaType>{};
    for (final key in [
      'id',
      'name',
      'listings',
      'getPassage',
      'parseNovel',
      'search',
      'hasSearch',
    ]) {
      types[key] = ls.getField(-1, key);
      ls.pop(1);
    }
    ls.pop(1);
    bool isFn(String k) => types[k] == LuaType.luaFunction;
    if (types['id'] != LuaType.luaNumber &&
        types['id'] != LuaType.luaString) {
      throw const ShosetsuRuntimeException(
        'Shosetsu extension is missing its id.',
      );
    }
    if (types['name'] != LuaType.luaString ||
        types['listings'] != LuaType.luaTable ||
        !isFn('getPassage') ||
        !isFn('parseNovel')) {
      throw const ShosetsuRuntimeException(
        'Shosetsu extension does not implement the source contract.',
      );
    }
    final hasSearch = _extField('hasSearch');
    if (hasSearch != false && !isFn('search')) {
      throw const ShosetsuRuntimeException(
        'Shosetsu extension declares search but provides none.',
      );
    }
  }

  void _applySettings(Map<String, Object?> settings) {
    if (settings.isEmpty) return;
    final ls = _ls;
    _pushExtension();
    final hasUpdate = ls.getField(-1, 'updateSetting') == LuaType.luaFunction;
    ls.pop(1);
    // Reflect saved values into the declared schema states.
    ls.getField(-1, 'settings');
    if (ls.isTable(-1)) {
      final count = ls.rawLen(-1);
      for (var i = 1; i <= count; i++) {
        ls.rawGetI(-1, i);
        if (ls.isTable(-1)) {
          ls.getField(-1, 'id');
          final id = ls.toStr(-1);
          ls.pop(1);
          if (id != null && settings.containsKey(id)) {
            _pushValue(settings[id]);
            ls.setField(-2, 'state');
            _pushValue(settings[id]);
            ls.setField(-2, 'value');
          }
        }
        ls.pop(1);
      }
    }
    ls.pop(1);
    ls.pop(1);
    if (!hasUpdate) return;
    for (final e in settings.entries) {
      _pushExtension();
      ls.getField(-1, 'updateSetting');
      ls.remove(-2);
      ls.pushString(e.key);
      _pushValue(e.value);
      final status = ls.pCall(2, 0, 0);
      if (status != ThreadStatus.luaOk) {
        throw ShosetsuRuntimeException(
          'Shosetsu extension rejected a setting: ${_errorText()}',
        );
      }
    }
  }

  Map<String, dynamic> _readMetadata() {
    String str(String key) {
      final v = _extField(key);
      return v is String ? v : '';
    }

    // Read listings field by field: each entry carries a Lua
    // function, which the generic value reader rightly refuses
    // to convert.
    final listings = <Map<String, Object?>>[];
    final ls = _ls;
    _pushExtension();
    ls.getField(-1, 'listings');
    ls.remove(-2);
    if (ls.isTable(-1)) {
      final count = ls.rawLen(-1);
      for (var i = 1; i <= count; i++) {
        ls.rawGetI(-1, i);
        if (ls.isTable(-1)) {
          ls.getField(-1, 'name');
          final name = ls.toStr(-1) ?? '';
          ls.pop(1);
          ls.getField(-1, 'isIncrementing');
          final incrementing = ls.toBoolean(-1);
          ls.pop(1);
          listings.add({'name': name, 'isIncrementing': incrementing});
        } else if (ls.isFunction(-1)) {
          listings.add({'name': '', 'isIncrementing': false});
        }
        ls.pop(1);
      }
    }
    ls.pop(1);
    List<Object?> schema(String key) {
      final raw = _extField(key);
      return raw is List ? raw : const [];
    }

    final chapterType = _extField('chapterType');
    return {
      'id': '${_extField('id') ?? ''}',
      'name': str('name'),
      'baseURL': str('baseURL'),
      'imageURL': str('imageURL'),
      'hasSearch': _extField('hasSearch') != false,
      'hasCloudFlare': _extField('hasCloudFlare') == true,
      'chapterType': chapterType is num
          ? (chapterType.toInt() == 1 ? 'HTML' : 'STRING')
          : '${chapterType ?? 'STRING'}'.toUpperCase(),
      'startIndex': (_extField('startIndex') as num?)?.toInt() ?? 1,
      'listings': listings,
      'settings': schema('settings'),
      'searchFilters': schema('searchFilters'),
    };
  }

  Object? call(String method, List<Object?> args) {
    final ls = _ls;
    switch (method) {
      case 'metadata':
        return _metadata;
      case 'listing':
        final index = (args[0] as num).toInt();
        _pushExtension();
        ls.getField(-1, 'listings');
        ls.remove(-2);
        ls.rawGetI(-1, index + 1);
        ls.remove(-2);
        if (!ls.isTable(-1) && !ls.isFunction(-1)) {
          ls.pop(1);
          return const <Object?>[];
        }
        if (ls.isTable(-1)) {
          var found = false;
          for (final key in ['func', 'get', 'run', 'fetch']) {
            if (ls.getField(-1, key) == LuaType.luaFunction) {
              found = true;
              break;
            }
            ls.pop(1);
          }
          ls.remove(-2);
          if (!found) {
            ls.pop(1);
            return const <Object?>[];
          }
        }
        _pushValue({
          1: (args[1] as num).toInt(),
          if (args.length > 2 && args[2] is Map)
            for (final e in (args[2] as Map).entries) e.key: e.value,
        });
        return _callTop(1);
      case 'search':
        _pushMethod('search');
        _pushValue({
          0: '${args[0]}',
          1: (args[1] as num).toInt(),
          if (args.length > 2 && args[2] is Map)
            for (final e in (args[2] as Map).entries) e.key: e.value,
        });
        return _callTop(1);
      case 'parseNovel':
        _pushMethod('parseNovel');
        ls.pushString('${args[0]}');
        ls.pushBoolean(args.length > 1 && args[1] == true);
        return _callTop(2);
      case 'getPassage':
        _pushMethod('getPassage');
        ls.pushString('${args[0]}');
        final result = _callTop(1);
        if (result is! String) {
          throw const ShosetsuRuntimeException(
            'Shosetsu extension returned no chapter text.',
          );
        }
        return result;
      case 'expandURL':
      case 'shrinkURL':
        _pushExtension();
        final type = ls.getField(-1, method);
        ls.remove(-2);
        if (type != LuaType.luaFunction) {
          ls.pop(1);
          return null;
        }
        ls.pushString('${args[0]}');
        ls.pushInteger((args[1] as num).toInt());
        return _callTop(2);
      default:
        throw ShosetsuRuntimeException('Unknown Shosetsu method $method.');
    }
  }

  void _pushMethod(String name) {
    _pushExtension();
    final type = _ls.getField(-1, name);
    _ls.remove(-2);
    if (type != LuaType.luaFunction) {
      _ls.pop(1);
      throw ShosetsuRuntimeException(
        'Shosetsu extension does not implement $name.',
      );
    }
  }

  Object? _callTop(int nargs) {
    final status = _ls.pCall(nargs, 1, 0);
    if (status != ThreadStatus.luaOk) {
      throw ShosetsuRuntimeException(_errorText());
    }
    try {
      return _readValue(-1);
    } finally {
      _ls.pop(1);
    }
  }

  void _installHost(Map<String, Object?> settings) {
    final ls = _ls;
    // Close the dangerous surface before anything else runs.
    for (final global in [
      'io',
      'debug',
      'package',
      'require',
      'load',
      'loadstring',
      'loadfile',
      'dofile',
      'module',
    ]) {
      ls.pushNil();
      ls.setGlobal(global);
    }
    ls.getGlobal('os');
    for (final key in [
      'remove',
      'rename',
      'tmpname',
      'getenv',
      'execute',
      'exit',
    ]) {
      ls.pushNil();
      ls.setField(-2, key);
    }
    ls.pop(1);

    // String-allocation caps: one Lua call must not allocate
    // unboundedly before the isolate timeout can kill it.
    // string.rep counts the separator too (the ronde-56
    // review bypassed the cap with a 10k separator repeated
    // 20k times); string.format converts each %s argument
    // through __tostring once and counts the measured copy;
    // table.concat reads elements through __index/__len and
    // counts the joined total as it builds; string.gsub
    // projects its result match by match. The re-review
    // bypassed the first format/concat estimates through
    // metamethods, so all three are metamethod-aware now.
    // What remains uncapped, honestly: repeated `..`
    // concatenation (the interpreter never calls __concat
    // for string..string — probed), a single metamethod
    // that allocates through that same `..` path, plain
    // table growth, and json.encode of a table repeating
    // one large string. Those are bounded only by the
    // per-call timeout kill.
    final formatRef = _captureField('string', 'format');
    ls.getGlobal('string');
    ls.pushNil();
    ls.setField(-2, 'dump');
    ls.pushDartFunction((s) {
      final text = s.checkString(1) ?? '';
      final count = s.checkInteger(2) ?? 0;
      final sep = s.optString(3, '') ?? '';
      if (count < 0) {
        return s.error2('string.rep result too large');
      }
      if (count == 0 || (text.isEmpty && sep.isEmpty)) {
        s.pushString('');
        return 1;
      }
      // Total is text*count + sep*(count-1); compare by
      // division so a huge count cannot overflow the check.
      final per = text.length + sep.length;
      if (count > (_maxLuaString + sep.length) ~/ per) {
        return s.error2('string.rep result too large');
      }
      s.pushString((text + sep) * (count - 1) + text);
      return 1;
    });
    ls.setField(-2, 'rep');
    ls.pushDartFunction((s) => _formatCapped(s, formatRef));
    ls.setField(-2, 'format');
    ls.pushDartFunction(_gsubCapped);
    ls.setField(-2, 'gsub');
    ls.pop(1);

    ls.getGlobal('table');
    ls.pushDartFunction(_concatCapped);
    ls.setField(-2, 'concat');
    // The table.* mutators write raw, bypassing __newindex;
    // guard them so a frozen host table stays frozen.
    for (final name in ['insert', 'remove', 'move', 'sort']) {
      final ref = _captureField('table', name);
      ls.pushDartFunction((s) {
        if (_isFrozen(s, 1)) {
          return s.error2('attempt to modify a frozen table');
        }
        return _delegate(s, ref);
      });
      ls.setField(-2, name);
    }
    ls.pop(1);

    // rawset bypasses __newindex by design; the guarded
    // replacement refuses frozen host tables and otherwise
    // behaves exactly like the original.
    ls.register('rawset', (s) {
      if (s.getTop() < 3) return s.error2('rawset expects 3 arguments');
      if (_isFrozen(s, 1)) {
        return s.error2('attempt to modify a frozen table');
      }
      s.pushValue(2);
      s.pushValue(3);
      s.rawSet(1);
      s.pushValue(1);
      return 1;
    });
    // Length helper the source rewrite targets (see
    // rewriteShosetsuLengthOperator). Strings answer
    // directly; tables/userdata delegate to the interpreter.
    ls.register('__hutatsu_len', (s) {
      if (s.type(1) == LuaType.luaString) {
        s.pushInteger((s.toStr(1) ?? '').length);
        return 1;
      }
      try {
        s.len(1);
      } catch (_) {
        return s.error2(
          'attempt to get length of a ${s.typeName2(1)} value',
        );
      }
      return 1;
    });
    // Protect the string metatable: replacing its __index
    // would poison every string method lookup.
    ls.pushString('');
    if (ls.getMetatable(-1)) {
      ls.pushString('frozen');
      ls.setField(-2, '__metatable');
      ls.pop(1);
    }
    ls.pop(1);
    ls.register('print', (_) => 0);
    ls.register('xpcall', _xpcall);

    ls.pushInteger(0);
    ls.setGlobal('QUERY');
    ls.pushInteger(1);
    ls.setGlobal('PAGE');
    ls.pushInteger(1);
    ls.setGlobal('KEY_NOVEL_URL');
    ls.pushInteger(2);
    ls.setGlobal('KEY_CHAPTER_URL');

    ls.register('GET', (s) => _httpGlobal(s, 'GET'));
    ls.register('POST', (s) => _httpGlobal(s, 'POST'));
    ls.register('_GET', (s) => _httpGlobal(s, 'GET'));
    ls.register('Request', (s) {
      final arg = _readValue(1);
      if (arg is! Map) return s.error2('Request expects a table');
      final response = _fetch(
        '${arg['method'] ?? 'GET'}',
        '${arg['url'] ?? ''}',
        arg['headers'],
        arg['body'] ?? arg['data'],
      );
      _pushResponse(response);
      return 1;
    });
    ls.register('RequestDocument', (s) {
      final box = _responseArg(s, 1);
      if (box != null) {
        _pushElement(_parseDocument(box.body), box.url);
        return 1;
      }
      final arg = _readValue(1);
      if (arg is String) {
        _pushElement(_parseDocument(_fetch('GET', arg, null, null).body), arg);
        return 1;
      }
      if (arg is Map) {
        final response = _fetch(
          '${arg['method'] ?? 'GET'}',
          '${arg['url'] ?? ''}',
          arg['headers'],
          arg['body'] ?? arg['data'],
        );
        _pushElement(_parseDocument(response.body), response.url);
        return 1;
      }
      return s.error2('RequestDocument expects a request');
    });
    ls.register('Document', (s) {
      final box = _responseArg(s, 1);
      if (box != null) {
        _pushElement(_parseDocument(box.body), box.url);
        return 1;
      }
      final html = s.checkString(1);
      if (html == null) return s.error2('Document expects a string');
      _pushElement(_parseDocument(html), '');
      return 1;
    });
    int pageOfElem(LuaState s) {
      final box = _elementArg(s, 1);
      if (box == null) return s.error2('pageOfElem expects an element');
      s.pushString(_pageOfElem(box.element));
      return 1;
    }

    ls.register('pageOfElem', pageOfElem);
    ls.register('_PageOfElem', pageOfElem);
    ls.register('Require', _require);

    _installConstructors();
    _installJson();

    // Host utility functions (our own implementations of the
    // documented kotlin-lib helpers).
    final preludeStatus = ls.loadString(rewriteShosetsuLengthOperator(r'''
      function map(t, f)
        local out = {}
        for i, v in ipairs(t) do out[i] = f(v, i) end
        return out
      end
      function filter(t, f)
        local out = {}
        for _, v in ipairs(t) do if f(v) then out[#out + 1] = v end end
        return out
      end
      function flatten(t)
        local out = {}
        for _, v in ipairs(t) do
          if type(v) == "table" then
            for _, x in ipairs(v) do out[#out + 1] = x end
          else
            out[#out + 1] = v
          end
        end
        return out
      end
      function pipeline(...)
        local fns = {...}
        return function(v)
          for _, f in ipairs(fns) do v = f(v) end
          return v
        end
      end
    '''));
    if (preludeStatus == ThreadStatus.luaOk) {
      ls.pCall(0, 0, 0);
    } else {
      ls.pop(1);
    }

    // Freeze library tables and the global table read-only:
    // the original host forbids new globals, and a
    // monkey-patched library must not answer for the host
    // (a Require-loaded library inherits whatever the host
    // tables answer at call time).
    for (final global in [
      'string',
      'table',
      'math',
      'os',
      'coroutine',
      'Novel',
      'ChapterType',
      'NovelStatus',
      'json',
      'base64',
    ]) {
      if (ls.getGlobal(global) == LuaType.luaTable) {
        _freeze(ls.getTop());
      }
      ls.pop(1);
    }
    ls.pushGlobalTable();
    _freeze(ls.getTop());
    ls.pop(1);
  }

  static const int _maxLuaString = 16 * 1024 * 1024;

  /// Registry ref of `global.field`, for delegating wrappers.
  int _captureField(String global, String field) {
    final ls = _ls;
    ls.getGlobal(global);
    ls.getField(-1, field);
    final ref = ls.ref(luaRegistryIndex);
    ls.pop(1);
    return ref;
  }

  /// Calls the captured original with the wrapper's own
  /// arguments and returns however many values it returns.
  int _delegate(LuaState s, int ref) {
    final nargs = s.getTop();
    s.rawGetI(luaRegistryIndex, ref);
    for (var i = 1; i <= nargs; i++) {
      s.pushValue(i);
    }
    final status = s.pCall(nargs, -1, 0);
    if (status != ThreadStatus.luaOk) {
      return s.error();
    }
    return s.getTop() - nargs;
  }

  bool _isFrozen(LuaState s, int idx) {
    if (!s.isTable(idx)) return false;
    for (final ref in _frozenRefs) {
      s.rawGetI(luaRegistryIndex, ref);
      final same = s.rawEqual(idx, -1);
      s.pop(1);
      if (same) return true;
    }
    return false;
  }

  /// string.format with the 16 MiB result cap enforced
  /// against metamethods and missing arguments. A conversion
  /// whose argument is missing is refused outright — real
  /// Lua errors (`bad argument #n to 'format' (no value)`) —
  /// because the delegate reads it with `toString2(argIdx)`
  /// and no bounds check, and `toString2` PUSHES its result:
  /// the next missing `%s` then reads that pushed conversion
  /// and repeats it, so `format("%s%s", evil)` with one
  /// 4,000,000-char `__tostring` argument produced two
  /// copies while an estimator counting a missing argument
  /// as `"nil"`-sized saw one (ronde-56 re-review 2). The
  /// estimate parser mirrors the
  /// interpreter's own tag pattern exactly (one flag char,
  /// digits, optional precision, one conversion letter —
  /// no `*` width, no length modifiers), because a parser
  /// that consumes arguments differently from the delegate
  /// lets a `%s` argument slip past unmeasured (proven:
  /// `"%5s%*s%s"` shifts every later argument). Each
  /// `%s`/`%q` argument is converted ONCE here through
  /// `__tostring` and replaced on the stack by the plain
  /// string, so the delegate never re-invokes a metamethod
  /// that could answer bigger the second time; the measured
  /// length is the length that gets formatted. A single
  /// `__tostring` can still allocate on its own (bounded by
  /// the rep/format/concat/gsub caps inside it, or by the
  /// uncapped `..` class), but the copies this call makes
  /// are counted before the delegate allocates. `%q` and
  /// `%e`/`%g` are not supported by the interpreter at all
  /// and fail visibly in the delegate, after conversion.
  int _formatCapped(LuaState s, int formatRef) {
    final fmt = s.checkString(1) ?? '';
    final tagPattern =
        RegExp(r'%[ #+-0]?[0-9]*(\.[0-9]+)?[cdeEfgGioqsuxX%]');
    // First pass: parse only, so a huge width/precision is
    // refused before any __tostring side effect runs.
    final conversions = <(int, String, int, int?)>[];
    var total = fmt.length;
    var arg = 1;
    for (final match in tagPattern.allMatches(fmt)) {
      final tag = match.group(0)!;
      if (tag == '%%') continue;
      arg++;
      final conversion = tag[tag.length - 1];
      var i = 1;
      if (i < tag.length && ' #+-0'.contains(tag[i])) i++;
      var width = 0;
      while (i < tag.length && _isDigit(tag[i])) {
        width = width * 10 + (tag.codeUnitAt(i) - 48);
        if (width > _maxLuaString) {
          return s.error2('string.format result too large');
        }
        i++;
      }
      int? precision;
      if (i < tag.length && tag[i] == '.') {
        i++;
        var value = 0;
        while (i < tag.length && _isDigit(tag[i])) {
          value = value * 10 + (tag.codeUnitAt(i) - 48);
          if (value > _maxLuaString) {
            return s.error2('string.format result too large');
          }
          i++;
        }
        precision = value;
      }
      conversions.add((arg, conversion, width, precision));
      if (conversion != 's' && conversion != 'q') {
        // Numeric/char conversions: width or precision,
        // plus a baseline for the digits themselves (a
        // 64-bit integer is at most 22 octal digits; %f
        // adds at most ~21 integer digits to its precision
        // in this interpreter's sprintf — probed). Without
        // the baseline, a format string of nothing but %d
        // tags expands ~10x past the estimate.
        final digits = (precision ?? 0) + 32;
        total += width > digits ? width : digits;
        if (total > _maxLuaString) {
          return s.error2('string.format result too large');
        }
      }
    }
    // Every conversion must have its argument present
    // (explicit nil is present and formats as "nil" for %s).
    // Refused here, before any __tostring side effect runs,
    // so the delegate can never read a pushed conversion as
    // a missing argument and repeat it past the cap.
    if (arg > s.getTop()) {
      return s.error2(
        "bad argument #%d to 'format' (no value)",
        [s.getTop() + 1],
      );
    }
    // Second pass: convert %s/%q arguments once, measure,
    // replace the stack slot with the plain string. Every
    // argIndex is within the stack by the check above.
    for (final (argIndex, conversion, width, precision)
        in conversions) {
      if (conversion != 's' && conversion != 'q') continue;
      var length = 0;
      if (s.type(argIndex) == LuaType.luaString) {
        length = (s.toStr(argIndex) ?? '').length;
      } else {
        final converted = s.toString2(argIndex) ?? '';
        s.pop(1); // toString2 leaves its result pushed
        length = converted.length;
        s.pushString(converted);
        s.replace(argIndex);
      }
      if (precision != null && length > precision) {
        length = precision;
      }
      total += width > length ? width : length;
      if (total > _maxLuaString) {
        return s.error2('string.format result too large');
      }
    }
    return _delegate(s, formatRef);
  }

  bool _isDigit(String ch) =>
      ch.compareTo('0') >= 0 && ch.compareTo('9') <= 0;

  /// table.concat implemented here instead of delegated,
  /// so the cap is exact against metamethods: elements are
  /// read once through __index (getI, not rawGetI — the
  /// ronde-56 re-review bypassed the old raw estimate with
  /// __index returning 200k strings and __len returning
  /// 100), the default last index comes from __len, each
  /// element is measured as it arrives and the running
  /// total (separators included) is refused the moment it
  /// passes the cap, before the joined string exists.
  /// Stored parts never exceed the cap; one transient
  /// element can exceed it only if it was allocated by an
  /// uncapped path (`..` doubling) before this call.
  int _concatCapped(LuaState s) {
    s.len(1);
    final tabLen = s.toIntegerX(-1);
    s.pop(1);
    if (tabLen == null) {
      return s.error2('object length is not an integer');
    }
    final sep = s.optString(2, '') ?? '';
    final first = s.optInteger(3, 1) ?? 1;
    final last = s.optInteger(4, tabLen) ?? tabLen;
    if (last < first) {
      s.pushString('');
      return 1;
    }
    final countBig =
        BigInt.from(last) - BigInt.from(first) + BigInt.one;
    if (countBig > BigInt.from(4 * 1024 * 1024)) {
      return s.error2('table.concat result too large');
    }
    final count = countBig.toInt();
    if (count > 1 && sep.length > _maxLuaString ~/ (count - 1)) {
      return s.error2('table.concat result too large');
    }
    var total = sep.length * (count - 1);
    final parts = <String>[];
    for (var k = first; k <= last; k++) {
      s.getI(1, k);
      if (!s.isString(-1)) {
        final typeName = s.typeName2(-1);
        s.pop(1);
        return s.error2(
          "invalid value (%s) at index %d in table for 'concat'",
          [typeName, k],
        );
      }
      final text = s.toStr(-1) ?? '';
      s.pop(1);
      total += text.length;
      if (total > _maxLuaString) {
        return s.error2('table.concat result too large');
      }
      parts.add(text);
    }
    s.pushString(parts.join(sep));
    return 1;
  }

  /// string.gsub implemented here with the semantics the
  /// interpreter already has (Dart RegExp pattern, literal
  /// replacement string — function/table replacements are
  /// not supported by lua_dardo_plus 0.3.1 at all and fail
  /// in checkString, probed) plus the result cap: the
  /// result length is projected match by match and refused
  /// before the replacement that would pass the cap is
  /// handed to the buffer. The projection adds the
  /// not-yet-scanned tail at full length, so a call whose
  /// later matches would delete most of the tail can be
  /// refused slightly early near the cap; it never lets
  /// the built string pass the cap.
  int _gsubCapped(LuaState s) {
    final subject = s.checkString(1) ?? '';
    final pattern = s.checkString(2) ?? '';
    final repl = s.checkString(3) ?? '';
    final limit = s.optInteger(4, -1) ?? -1;
    if (subject.isEmpty || limit == 0) {
      s.pushString(subject);
      s.pushInteger(0);
      return 2;
    }
    var count = 0;
    var built = 0;
    var lastEnd = 0;
    final result = subject.replaceAllMapped(RegExp(pattern), (match) {
      if (limit > 0 && count >= limit) {
        return match.group(0)!;
      }
      count++;
      built += (match.start - lastEnd) + repl.length;
      lastEnd = match.end;
      if (built + (subject.length - lastEnd) > _maxLuaString) {
        s.error2('string.gsub result too large');
      }
      return repl;
    });
    s.pushString(result);
    s.pushInteger(count);
    return 2;
  }

  /// Makes the table at [absIndex] a read-only proxy: its
  /// entries move to a hidden backing table served through
  /// __index/__pairs, the visible table is emptied so EVERY
  /// assignment (existing key included) hits the __newindex
  /// error, and the metatable is protected. rawset and the
  /// table.* mutators are guarded separately by identity
  /// (_frozenRefs), since they bypass __newindex. Honest
  /// caveats: rawget/next on a frozen table see the empty
  /// proxy, not the backing.
  void _freeze(int absIndex) {
    final ls = _ls;
    final target = ls.absIndex(absIndex);
    ls.pushValue(target);
    _frozenRefs.add(ls.ref(luaRegistryIndex));
    ls.newTable();
    final backing = ls.getTop();
    final keys = <Object>[];
    ls.pushNil();
    while (ls.next(target)) {
      final keyType = ls.type(-2);
      if (keyType == LuaType.luaString) {
        keys.add(ls.toStr(-2) ?? '');
      } else if (keyType == LuaType.luaNumber && ls.isInteger(-2)) {
        keys.add(ls.toInteger(-2));
      } else if (keyType == LuaType.luaBoolean) {
        keys.add(ls.toBoolean(-2));
      }
      ls.pushValue(-2);
      ls.pushValue(-2);
      ls.rawSet(backing);
      ls.pop(1);
    }
    for (final key in keys) {
      if (key is String) {
        ls.pushString(key);
      } else if (key is int) {
        ls.pushInteger(key);
      } else {
        ls.pushBoolean(key as bool);
      }
      ls.pushNil();
      ls.rawSet(target);
    }
    ls.pushValue(backing);
    final backingRef = ls.ref(luaRegistryIndex);
    // Preserve an existing metatable (Novel carries __call):
    // freezing adds the proxy fields instead of replacing it.
    if (!ls.getMetatable(target)) {
      ls.newTable();
    }
    final metatable = ls.getTop();
    ls.pushValue(backing);
    ls.setField(metatable, '__index');
    ls.pushDartFunction(
      (s) => s.error2('attempt to modify a frozen table'),
    );
    ls.setField(metatable, '__newindex');
    ls.pushString('frozen');
    ls.setField(metatable, '__metatable');
    // __pairs iterates the backing through a closure, so the
    // backing table itself never reaches Lua code.
    ls.pushDartFunction((s) {
      Object? lastKey;
      var started = false;
      s.pushDartFunction((inner) {
        inner.rawGetI(luaRegistryIndex, backingRef);
        if (!started) {
          started = true;
          inner.pushNil();
        } else if (lastKey is String) {
          inner.pushString(lastKey as String);
        } else if (lastKey is int) {
          inner.pushInteger(lastKey as int);
        } else if (lastKey is bool) {
          inner.pushBoolean(lastKey as bool);
        } else {
          inner.pushNil();
        }
        if (!inner.next(-2)) {
          inner.pop(1);
          inner.pushNil();
          return 1;
        }
        final keyType = inner.type(-2);
        lastKey = switch (keyType) {
          LuaType.luaString => inner.toStr(-2),
          LuaType.luaNumber => inner.toInteger(-2),
          LuaType.luaBoolean => inner.toBoolean(-2),
          _ => null,
        };
        inner.remove(-3);
        return 2;
      });
      s.pushNil();
      s.pushNil();
      return 3;
    });
    ls.setField(metatable, '__pairs');
    ls.setMetatable(target);
    ls.pop(1); // backing
  }

  int _xpcall(LuaState s) {
    final nargs = s.getTop();
    if (nargs < 2) return s.error2('xpcall expects a function and handler');
    // Stack: f, handler, args… — move handler aside by calling
    // f with the remaining args through pCall.
    s.pushValue(1);
    for (var i = 3; i <= nargs; i++) {
      s.pushValue(i);
    }
    final status = s.pCall(nargs - 2, -1, 0);
    if (status == ThreadStatus.luaOk) {
      s.pushBoolean(true);
      s.insert(1);
      // Drop f and handler, keep true + results.
      s.remove(2);
      s.remove(2);
      return s.getTop();
    }
    final error = s.toStr(-1);
    s.pop(1);
    s.pushValue(2);
    s.pushString(error ?? 'error');
    final handlerStatus = s.pCall(1, 1, 0);
    if (handlerStatus != ThreadStatus.luaOk) {
      s.pop(1);
      s.pushString(error ?? 'error');
    }
    s.pushBoolean(false);
    s.insert(1);
    s.remove(2);
    s.remove(2);
    return s.getTop();
  }

  int _httpGlobal(LuaState s, String method) {
    try {
      final first = _readValue(1);
      final _ResponseBox response;
      if (first is Map) {
        response = _fetch(
          '${first['method'] ?? method}',
          '${first['url'] ?? ''}',
          first['headers'],
          first['body'] ?? first['data'],
        );
      } else if (first is String) {
        final second = s.getTop() >= 2 ? _readValue(2) : null;
        final third = s.getTop() >= 3 ? _readValue(3) : null;
        // GET(url, headers?) / POST(url, headers, body) /
        // POST(url, body). A string second argument is a body.
        final headers = second is Map || second is List ? second : null;
        final body = third ?? (second is String ? second : null);
        response = _fetch(method, first, headers, body);
      } else {
        return s.error2('$method expects a URL');
      }
      _pushResponse(response);
      return 1;
    } on ShosetsuRuntimeException catch (e) {
      return s.error2(e.message);
    }
  }

  int _require(LuaState s) {
    final name = s.checkString(1) ?? '';
    if (name.isEmpty ||
        name.contains('/') ||
        name.contains('..') ||
        name.contains(r'\')) {
      return s.error2('MissingExtensionLibrary: $name');
    }
    final cached = _libraryRefs[name];
    if (cached != null) {
      s.rawGetI(luaRegistryIndex, cached);
      return 1;
    }
    if (!_librariesLoading.add(name)) {
      return s.error2('Circular library Require: $name');
    }
    try {
      final result = _hostRequest('library', {'name': name});
      final code = '${result['code'] ?? ''}';
      if (code.isEmpty) {
        return s.error2('MissingExtensionLibrary: $name');
      }
      final status = s.loadString(rewriteShosetsuLengthOperator(code));
      if (status != ThreadStatus.luaOk) {
        _errorText();
        return s.error2('Library $name did not parse');
      }
      final callStatus = s.pCall(0, 1, 0);
      if (callStatus != ThreadStatus.luaOk) {
        final message = _errorText();
        return s.error2('Library $name failed: $message');
      }
      if (s.isNil(-1)) {
        s.pop(1);
        s.pushBoolean(true);
      }
      _libraryRefs[name] = s.ref(luaRegistryIndex);
      s.rawGetI(luaRegistryIndex, _libraryRefs[name]!);
      return 1;
    } on ShosetsuRuntimeException catch (e) {
      return s.error2(e.message);
    } finally {
      _librariesLoading.remove(name);
    }
  }

  void _installConstructors() {
    final ls = _ls;
    int listing(LuaState s) {
      s.newTable();
      if (s.isTable(1)) {
        for (final key in ['name', 'isIncrementing', 'func', 'get']) {
          s.getField(1, key);
          s.setField(-2, key);
        }
      } else {
        s.pushValue(1);
        s.setField(-2, 'name');
        s.pushBoolean(s.toBoolean(2));
        s.setField(-2, 'isIncrementing');
        s.pushValue(3);
        s.setField(-2, 'func');
      }
      return 1;
    }

    ls.register('Listing', listing);
    ls.register('_Listing', listing);

    int novelItem(LuaState s) {
      s.newTable();
      if (s.isTable(1)) {
        s.pushNil();
        while (s.next(1)) {
          s.pushValue(-2);
          s.pushValue(-2);
          s.rawSet(-5);
          s.pop(1);
        }
      }
      return 1;
    }

    // Novel table with Info/Chapter/Listing constructors and a
    // __call that builds a listing item.
    ls.newTable();
    ls.pushDartFunction(novelItem);
    ls.setField(-2, 'Info');
    ls.pushDartFunction(novelItem);
    ls.setField(-2, 'Chapter');
    ls.pushDartFunction(listing);
    ls.setField(-2, 'Listing');
    ls.newTable();
    ls.pushDartFunction((s) {
      // __call(self, table?)
      s.newTable();
      if (s.isTable(2)) {
        s.pushNil();
        while (s.next(2)) {
          s.pushValue(-2);
          s.pushValue(-2);
          s.rawSet(-5);
          s.pop(1);
        }
      }
      return 1;
    });
    ls.setField(-2, '__call');
    ls.setMetatable(-2);
    ls.setGlobal('Novel');
    ls.register('_Novel', novelItem);
    ls.register('_NovelInfo', novelItem);
    ls.register('_NovelChapter', novelItem);

    void statusTable(String global) {
      _pushValue({
        'UNKNOWN': 0,
        'ONGOING': 1,
        'COMPLETED': 2,
        'PAUSED': 3,
        'DROPPED': 4,
        'HIATUS': 3,
      });
      ls.setGlobal(global);
    }

    statusTable('NovelStatus');
    ls.register('_NovelStatus', (s) {
      _pushValue({
        'UNKNOWN': 0,
        'ONGOING': 1,
        'COMPLETED': 2,
        'PAUSED': 3,
        'DROPPED': 4,
        'HIATUS': 3,
      });
      return 1;
    });
    _pushValue({'STRING': 0, 'HTML': 1});
    ls.setGlobal('ChapterType');
    ls.register('_ChapterType', (s) {
      _pushValue({'STRING': 0, 'HTML': 1});
      return 1;
    });

    // Declarative filter/setting factories. Each returns a
    // plain table the schema reader and the data map understand.
    void factory(String name, String type, Object? defaultState) {
      ls.register(name, (s) {
        s.newTable();
        final id = s.type(1) == LuaType.luaNumber
            ? s.toInteger(1)
            : s.toStr(1);
        _pushValue(id);
        s.setField(-2, 'id');
        s.pushString(s.toStr(2) ?? '');
        s.setField(-2, 'name');
        s.pushString(type);
        s.setField(-2, 'type');
        if (s.getTop() >= 3 && !s.isNoneOrNil(3)) {
          s.pushValue(3);
          s.setField(-2, type == 'select' ? 'options' : 'state');
          if (type == 'select') {
            _pushValue(defaultState);
            s.setField(-2, 'state');
          }
        } else {
          _pushValue(defaultState);
          s.setField(-2, 'state');
        }
        return 1;
      });
    }

    factory('TextFilter', 'text', '');
    factory('CheckboxFilter', 'checkbox', false);
    factory('SwitchFilter', 'switch', false);
    factory('TriStateFilter', 'tristate', 0);
    factory('SelectFilter', 'select', 0);
    factory('DropdownFilter', 'select', 0);
    factory('RadioGroupFilter', 'select', 0);
    factory('TextSetting', 'text', '');
    factory('CheckboxSetting', 'checkbox', false);
    factory('SwitchSetting', 'switch', false);
    factory('SelectSetting', 'select', 0);
    int filterGroup(LuaState s) {
      s.newTable();
      // FilterGroup(name, filters) or FilterGroup(id, name, filters)
      final hasId = s.getTop() >= 3;
      if (hasId) {
        s.pushValue(1);
        s.setField(-2, 'id');
        s.pushString(s.toStr(2) ?? '');
        s.setField(-2, 'name');
        s.pushValue(3);
        s.setField(-2, 'filters');
      } else {
        s.pushString(s.toStr(1) ?? '');
        s.setField(-2, 'name');
        s.pushValue(2);
        s.setField(-2, 'filters');
      }
      s.pushString('group');
      s.setField(-2, 'type');
      return 1;
    }

    ls.register('FilterGroup', filterGroup);
    ls.register('SettingGroup', filterGroup);
  }

  void _installJson() {
    final ls = _ls;
    ls.newTable();
    ls.pushDartFunction((s) {
      try {
        _pushValue(jsonDecode(s.checkString(1) ?? ''));
      } catch (_) {
        return s.error2('invalid JSON');
      }
      return 1;
    });
    ls.setField(-2, 'decode');
    ls.pushDartFunction((s) {
      try {
        s.pushString(jsonEncode(_readValue(1)));
      } catch (_) {
        return s.error2('value is not JSON encodable');
      }
      return 1;
    });
    ls.setField(-2, 'encode');
    ls.setGlobal('json');
    ls.newTable();
    ls.pushDartFunction((s) {
      s.pushString(base64Encode(utf8.encode(s.checkString(1) ?? '')));
      return 1;
    });
    ls.setField(-2, 'encode');
    ls.pushDartFunction((s) {
      try {
        s.pushString(utf8.decode(base64Decode(s.checkString(1) ?? '')));
      } catch (_) {
        return s.error2('invalid base64');
      }
      return 1;
    });
    ls.setField(-2, 'decode');
    ls.setGlobal('base64');
  }

  // ── Document / Element / Elements / Response userdata ──

  dom.Element _parseDocument(String html) {
    final document = html_parser.parse(html);
    return document.documentElement ?? document.body!;
  }

  String _pageOfElem(dom.Element element) {
    final clone = element.clone(true);
    for (final bad in clone.querySelectorAll(
      'script, style, noscript, iframe, form',
    )) {
      bad.remove();
    }
    if (clone.localName == 'html' || clone.localName == 'body') {
      return clone.outerHtml;
    }
    return '<html><body>${clone.outerHtml}</body></html>';
  }

  _ResponseBox? _responseArg(LuaState s, int idx) =>
      s.isUserdata(idx) ? s.toUserdata<_ResponseBox>(idx)?.data : null;

  _ElementBox? _elementArg(LuaState s, int idx) =>
      s.isUserdata(idx) ? s.toUserdata<_ElementBox>(idx)?.data : null;

  _ElementsBox? _elementsArg(LuaState s, int idx) =>
      s.isUserdata(idx) ? s.toUserdata<_ElementsBox>(idx)?.data : null;

  void _pushResponse(_ResponseBox box) {
    final ls = _ls;
    final userdata = ls.newUserdata<_ResponseBox>();
    userdata.data = box;
    ls.newTable();
    ls.newTable();
    void method(String name, int Function(LuaState, _ResponseBox) fn) {
      ls.pushDartFunction((s) {
        final self = _responseArg(s, 1);
        if (self == null) return s.error2('bad Response self');
        return fn(s, self);
      });
      ls.setField(-2, name);
    }

    method('document', (s, b) {
      _pushElement(_parseDocument(b.body), b.url);
      return 1;
    });
    method('body', (s, b) {
      s.pushString(b.body);
      return 1;
    });
    method('text', (s, b) {
      s.pushString(b.body);
      return 1;
    });
    method('code', (s, b) {
      s.pushInteger(b.status);
      return 1;
    });
    method('status', (s, b) {
      s.pushInteger(b.status);
      return 1;
    });
    method('url', (s, b) {
      s.pushString(b.url);
      return 1;
    });
    method('headers', (s, b) {
      _pushValue(b.headers);
      return 1;
    });
    method('header', (s, b) {
      final name = (s.checkString(2) ?? '').toLowerCase();
      s.pushString(b.headers[name] ?? '');
      return 1;
    });
    ls.setField(-2, '__index');
    ls.pushDartFunction((s) {
      s.pushString(_responseArg(s, 1)?.body ?? '');
      return 1;
    });
    ls.setField(-2, '__tostring');
    ls.pushString('response');
    ls.setField(-2, '__metatable');
    ls.setMetatable(-2);
  }

  void _pushElement(dom.Element element, String baseUrl) {
    final ls = _ls;
    final userdata = ls.newUserdata<_ElementBox>();
    userdata.data = _ElementBox(element, baseUrl);
    ls.newTable();
    ls.newTable();
    for (final name in _elementMethods) {
      ls.pushDartFunction((s) {
        final self = _elementArg(s, 1);
        if (self == null) return s.error2('bad Element self');
        return _elementMethod(s, self, name);
      });
      ls.setField(-2, name);
    }
    ls.setField(-2, '__index');
    ls.pushDartFunction((s) {
      s.pushString(_elementArg(s, 1)?.element.outerHtml ?? '');
      return 1;
    });
    ls.setField(-2, '__tostring');
    ls.pushString('element');
    ls.setField(-2, '__metatable');
    ls.setMetatable(-2);
  }

  void _pushElements(List<dom.Element> elements, String baseUrl) {
    final ls = _ls;
    final userdata = ls.newUserdata<_ElementsBox>();
    userdata.data = _ElementsBox(elements, baseUrl);
    ls.newTable();
    // __index as a function: numeric keys are 1-based element
    // access, string keys are methods.
    ls.pushDartFunction((s) {
      final self = _elementsArg(s, 1);
      if (self == null) return s.error2('bad Elements self');
      if (s.isInteger(2)) {
        final i = s.toInteger(2);
        if (i >= 1 && i <= self.elements.length) {
          _pushElement(self.elements[i - 1], self.baseUrl);
        } else {
          s.pushNil();
        }
        return 1;
      }
      final name = s.toStr(2) ?? '';
      if (!_elementsMethods.contains(name)) {
        s.pushNil();
        return 1;
      }
      s.pushDartFunction((inner) {
        final box = _elementsArg(inner, 1);
        if (box == null) return inner.error2('bad Elements self');
        return _elementsMethod(inner, box, name);
      });
      return 1;
    });
    ls.setField(-2, '__index');
    ls.pushDartFunction((s) {
      s.pushInteger(_elementsArg(s, 1)?.elements.length ?? 0);
      return 1;
    });
    ls.setField(-2, '__len');
    ls.pushDartFunction((s) {
      s.pushString(
        _elementsArg(s, 1)?.elements.map((e) => e.outerHtml).join('') ?? '',
      );
      return 1;
    });
    ls.setField(-2, '__tostring');
    ls.pushString('elements');
    ls.setField(-2, '__metatable');
    ls.setMetatable(-2);
  }

  static const List<String> _elementMethods = [
    'select',
    'selectFirst',
    'text',
    'ownText',
    'wholeText',
    'html',
    'outerHtml',
    'attr',
    'hasAttr',
    'id',
    'className',
    'hasClass',
    'tagName',
    'children',
    'child',
    'parent',
    'siblingElements',
    'nextElementSibling',
    'previousElementSibling',
    'firstElementChild',
    'lastElementChild',
    'getElementsByTag',
    'getElementsByClass',
    'getElementById',
    'getElementsByAttribute',
    'data',
    'val',
    'hasText',
    'remove',
    'empty',
    'append',
    'prepend',
    'before',
    'after',
    'clone',
    'baseUri',
    'absUrl',
    'title',
    'body',
    'head',
    'is',
    'eachText',
  ];

  static const List<String> _elementsMethods = [
    'size',
    'isEmpty',
    'first',
    'last',
    'get',
    'eq',
    'text',
    'html',
    'outerHtml',
    'attr',
    'hasAttr',
    'select',
    'each',
    'eachText',
    'remove',
    'hasClass',
  ];

  /// CSS selection with the common Jsoup pseudo-classes the
  /// `html` package does not know (`:contains`, `:containsOwn`,
  /// `:matches`, `:has`, `:eq`, `:lt`, `:gt`, `:first`, `:last`)
  /// handled as a post-filter over the base selector.
  List<dom.Element> _select(dom.Element root, String selector) {
    var base = selector.trim();
    String? pseudo;
    String? pseudoArg;
    final match = RegExp(
      r':(containsOwn|contains|matchesOwn|matches|has|eq|lt|gt|first|last)(?:\((.*)\))?$',
    ).firstMatch(base);
    if (match != null) {
      pseudo = match.group(1);
      pseudoArg = match.group(2)?.trim();
      if (pseudoArg != null &&
          pseudoArg.length >= 2 &&
          ((pseudoArg.startsWith('"') && pseudoArg.endsWith('"')) ||
              (pseudoArg.startsWith("'") && pseudoArg.endsWith("'")))) {
        pseudoArg = pseudoArg.substring(1, pseudoArg.length - 1);
      }
      base = base.substring(0, match.start).trim();
      if (base.isEmpty) base = '*';
    }
    List<dom.Element> found;
    try {
      found = root.querySelectorAll(base);
    } catch (_) {
      throw ShosetsuRuntimeException('Unsupported selector: $selector');
    }
    switch (pseudo) {
      case null:
        return found;
      case 'contains':
        return [
          for (final e in found)
            if (e.text.contains(pseudoArg ?? '')) e,
        ];
      case 'containsOwn':
        return [
          for (final e in found)
            if (e.nodes
                .whereType<dom.Text>()
                .map((t) => t.text)
                .join()
                .contains(pseudoArg ?? ''))
              e,
        ];
      case 'matches':
        final re = RegExp(pseudoArg ?? '');
        return [
          for (final e in found)
            if (re.hasMatch(e.text)) e,
        ];
      case 'matchesOwn':
        final re = RegExp(pseudoArg ?? '');
        return [
          for (final e in found)
            if (re.hasMatch(
              e.nodes.whereType<dom.Text>().map((t) => t.text).join(),
            ))
              e,
        ];
      case 'has':
        return [
          for (final e in found)
            if (_select(e, pseudoArg ?? '*').isNotEmpty) e,
        ];
      case 'eq':
        final i = int.tryParse(pseudoArg ?? '') ?? -1;
        return i >= 0 && i < found.length ? [found[i]] : const [];
      case 'lt':
        final i = int.tryParse(pseudoArg ?? '') ?? 0;
        return found.take(i).toList();
      case 'gt':
        final i = int.tryParse(pseudoArg ?? '') ?? 0;
        return found.skip(i + 1).toList();
      case 'first':
        return found.isEmpty ? const [] : [found.first];
      case 'last':
        return found.isEmpty ? const [] : [found.last];
      default:
        return found;
    }
  }

  int _elementMethod(LuaState s, _ElementBox box, String name) {
    final e = box.element;
    try {
      switch (name) {
        case 'select':
          _pushElements(_select(e, s.checkString(2) ?? ''), box.baseUrl);
        case 'selectFirst':
          final found = _select(e, s.checkString(2) ?? '');
          if (found.isEmpty) {
            s.pushNil();
          } else {
            _pushElement(found.first, box.baseUrl);
          }
        case 'text':
          s.pushString(e.text.trim());
        case 'ownText':
          s.pushString(
            e.nodes.whereType<dom.Text>().map((t) => t.text).join().trim(),
          );
        case 'wholeText':
          s.pushString(e.text);
        case 'html':
          s.pushString(e.innerHtml);
        case 'outerHtml':
          s.pushString(e.outerHtml);
        case 'attr':
          final attrName = s.checkString(2) ?? '';
          if (s.getTop() >= 3 && !s.isNoneOrNil(3)) {
            e.attributes[attrName] = s.checkString(3) ?? '';
            _pushElement(e, box.baseUrl);
          } else {
            s.pushString(e.attributes[attrName] ?? '');
          }
        case 'hasAttr':
          s.pushBoolean(e.attributes.containsKey(s.checkString(2) ?? ''));
        case 'id':
          s.pushString(e.id);
        case 'className':
          s.pushString(e.className);
        case 'hasClass':
          s.pushBoolean(e.classes.contains(s.checkString(2) ?? ''));
        case 'tagName':
          s.pushString(e.localName ?? '');
        case 'children':
          _pushElements(e.children, box.baseUrl);
        case 'child':
          final i = s.checkInteger(2) ?? -1;
          if (i >= 0 && i < e.children.length) {
            _pushElement(e.children[i], box.baseUrl);
          } else {
            s.pushNil();
          }
        case 'parent':
          final parent = e.parent;
          if (parent == null) {
            s.pushNil();
          } else {
            _pushElement(parent, box.baseUrl);
          }
        case 'siblingElements':
          _pushElements(
            e.parent?.children.where((c) => c != e).toList() ?? const [],
            box.baseUrl,
          );
        case 'nextElementSibling':
          final next = e.nextElementSibling;
          if (next == null) {
            s.pushNil();
          } else {
            _pushElement(next, box.baseUrl);
          }
        case 'previousElementSibling':
          final prev = e.previousElementSibling;
          if (prev == null) {
            s.pushNil();
          } else {
            _pushElement(prev, box.baseUrl);
          }
        case 'firstElementChild':
          if (e.children.isEmpty) {
            s.pushNil();
          } else {
            _pushElement(e.children.first, box.baseUrl);
          }
        case 'lastElementChild':
          if (e.children.isEmpty) {
            s.pushNil();
          } else {
            _pushElement(e.children.last, box.baseUrl);
          }
        case 'getElementsByTag':
          _pushElements(
            e.getElementsByTagName(s.checkString(2) ?? ''),
            box.baseUrl,
          );
        case 'getElementsByClass':
          _pushElements(
            e.getElementsByClassName(s.checkString(2) ?? ''),
            box.baseUrl,
          );
        case 'getElementById':
          final found = e.querySelector('#${s.checkString(2) ?? ''}');
          if (found == null) {
            s.pushNil();
          } else {
            _pushElement(found, box.baseUrl);
          }
        case 'getElementsByAttribute':
          final attrName = s.checkString(2) ?? '';
          _pushElements(
            e.querySelectorAll('[$attrName]'),
            box.baseUrl,
          );
        case 'data':
          s.pushString(e.text);
        case 'val':
          s.pushString(e.attributes['value'] ?? '');
        case 'hasText':
          s.pushBoolean(e.text.trim().isNotEmpty);
        case 'remove':
          e.remove();
          _pushElement(e, box.baseUrl);
        case 'empty':
          e.nodes.clear();
          _pushElement(e, box.baseUrl);
        case 'append':
          e.nodes.addAll(
            html_parser.parseFragment(s.checkString(2) ?? '').nodes.toList(),
          );
          _pushElement(e, box.baseUrl);
        case 'prepend':
          final fragment = html_parser.parseFragment(s.checkString(2) ?? '');
          e.nodes.insertAll(0, fragment.nodes.toList());
          _pushElement(e, box.baseUrl);
        case 'before':
          final parent = e.parentNode;
          if (parent != null) {
            final index = parent.nodes.indexOf(e);
            parent.nodes.insertAll(
              index,
              html_parser.parseFragment(s.checkString(2) ?? '').nodes.toList(),
            );
          }
          _pushElement(e, box.baseUrl);
        case 'after':
          final parent = e.parentNode;
          if (parent != null) {
            final index = parent.nodes.indexOf(e);
            parent.nodes.insertAll(
              index + 1,
              html_parser.parseFragment(s.checkString(2) ?? '').nodes.toList(),
            );
          }
          _pushElement(e, box.baseUrl);
        case 'clone':
          _pushElement(e.clone(true), box.baseUrl);
        case 'baseUri':
          s.pushString(box.baseUrl);
        case 'absUrl':
          final raw = e.attributes[s.checkString(2) ?? ''] ?? '';
          final base = Uri.tryParse(box.baseUrl);
          s.pushString(
            raw.isEmpty || base == null ? raw : base.resolve(raw).toString(),
          );
        case 'title':
          s.pushString(e.querySelector('title')?.text.trim() ?? '');
        case 'body':
          final body = e.querySelector('body') ?? e;
          _pushElement(body, box.baseUrl);
        case 'head':
          final head = e.querySelector('head');
          if (head == null) {
            s.pushNil();
          } else {
            _pushElement(head, box.baseUrl);
          }
        case 'is':
          var matched = false;
          try {
            matched = _select(
              e.parent ?? e,
              s.checkString(2) ?? '',
            ).contains(e);
          } catch (_) {}
          s.pushBoolean(matched);
        case 'eachText':
          _pushValue([e.text.trim()]);
        default:
          return s.error2('Element.$name is not supported');
      }
    } on ShosetsuRuntimeException catch (err) {
      return s.error2(err.message);
    }
    return 1;
  }

  int _elementsMethod(LuaState s, _ElementsBox box, String name) {
    final list = box.elements;
    try {
      switch (name) {
        case 'size':
          s.pushInteger(list.length);
        case 'isEmpty':
          s.pushBoolean(list.isEmpty);
        case 'first':
          if (list.isEmpty) {
            s.pushNil();
          } else {
            _pushElement(list.first, box.baseUrl);
          }
        case 'last':
          if (list.isEmpty) {
            s.pushNil();
          } else {
            _pushElement(list.last, box.baseUrl);
          }
        case 'get':
        case 'eq':
          final i = s.checkInteger(2) ?? -1;
          if (i >= 0 && i < list.length) {
            _pushElement(list[i], box.baseUrl);
          } else {
            s.pushNil();
          }
        case 'text':
          s.pushString(list.map((e) => e.text.trim()).join(' '));
        case 'html':
          s.pushString(list.map((e) => e.innerHtml).join(''));
        case 'outerHtml':
          s.pushString(list.map((e) => e.outerHtml).join(''));
        case 'attr':
          final attrName = s.checkString(2) ?? '';
          s.pushString(
            list.isEmpty ? '' : (list.first.attributes[attrName] ?? ''),
          );
        case 'hasAttr':
          final attrName = s.checkString(2) ?? '';
          s.pushBoolean(
            list.any((e) => e.attributes.containsKey(attrName)),
          );
        case 'hasClass':
          final cls = s.checkString(2) ?? '';
          s.pushBoolean(list.any((e) => e.classes.contains(cls)));
        case 'select':
          final selector = s.checkString(2) ?? '';
          _pushElements(
            [for (final e in list) ..._select(e, selector)],
            box.baseUrl,
          );
        case 'each':
          if (!s.isFunction(2)) return s.error2('each expects a function');
          for (var i = 0; i < list.length; i++) {
            s.pushValue(2);
            s.pushInteger(i);
            _pushElement(list[i], box.baseUrl);
            final status = s.pCall(2, 0, 0);
            if (status != ThreadStatus.luaOk) {
              return s.error2(_errorText());
            }
          }
          _pushElements(list, box.baseUrl);
        case 'eachText':
          _pushValue([for (final e in list) e.text.trim()]);
        case 'remove':
          for (final e in list) {
            e.remove();
          }
          _pushElements(list, box.baseUrl);
        default:
          return s.error2('Elements.$name is not supported');
      }
    } on ShosetsuRuntimeException catch (err) {
      return s.error2(err.message);
    }
    return 1;
  }
}
