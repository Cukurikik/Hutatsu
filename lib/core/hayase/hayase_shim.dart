import 'dart:convert';

/// Host shim for one Hayase extension runtime (ronde 58).
///
/// Each enabled extension gets its OWN QuickJS engine per
/// profile, so the contract globals can live on that engine's
/// globalThis, locked: the `TorrentSource`/`NZBSource`/
/// `SubtitleSource`/`WebSeedSource` base classes the bundle
/// extends (only torrent extensions are ever registered, but
/// the classes exist so a bundle referencing a sibling class
/// does not crash at load), a standard-shaped `fetch` over the
/// strict public-https polling path, timers over the outbox,
/// and `navigator.isOnline` spelled exactly as the Hayase wiki
/// documents it. Console is dropped (it can carry magnet links
/// and queries); `sendMessage`/`XMLHttpRequest`/`WebSocket`
/// are removed. No Hutatsu credential, setting, or channel
/// exists in this runtime: the only way out is the polled
/// outbox Dart services strictly, whatever identity the payload
/// claims.
String hayaseHardeningJs({required String sourceId}) {
  return '''
(function() {
  function lock(name, value) {
    try {
      Object.defineProperty(globalThis, name, {
        value: value, writable: false, configurable: false
      });
    } catch (e) {}
  }
  lock('__providers', Object.freeze({}));
  lock('__settings', Object.freeze({}));
  lock('__extractors', Object.freeze({}));
  lock('__nuvioScrapers', Object.freeze({}));
  ['__console', '__resolveCrypto', '__rejectCrypto'].forEach(function(name) {
    lock(name, globalThis[name]);
  });
  lock('__hayaseSourceId', ${jsonEncode(sourceId)});

  // Base classes the bundle extends. The host contract is the
  // method set (test/single/batch/movie), not shared behaviour,
  // so these are intentionally empty.
  lock('TorrentSource', class TorrentSource {});
  lock('NZBSource', class NZBSource {});
  lock('SubtitleSource', class SubtitleSource {});
  lock('WebSeedSource', class WebSeedSource {});

  lock('navigator', Object.freeze({
    isOnline: true,
    onLine: true,
    userAgent: 'Hutatsu'
  }));

  if (typeof globalThis.atob !== 'function') {
    var b64chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=';
    lock('atob', function(input) {
      var str = String(input).replace(/=+\\s*\$/, '');
      var out = '';
      var buffer = 0, bits = 0;
      for (var i = 0; i < str.length; i++) {
        var value = b64chars.indexOf(str[i]);
        if (value < 0 || value === 64) continue;
        buffer = (buffer << 6) | value;
        bits += 6;
        if (bits >= 8) {
          bits -= 8;
          out += String.fromCharCode((buffer >> bits) & 0xff);
        }
      }
      return out;
    });
    lock('btoa', function(input) {
      var str = String(input);
      var out = '';
      for (var i = 0; i < str.length; i += 3) {
        var a = str.charCodeAt(i) & 0xff;
        var b = i + 1 < str.length ? str.charCodeAt(i + 1) & 0xff : 0;
        var c = i + 2 < str.length ? str.charCodeAt(i + 2) & 0xff : 0;
        out += b64chars[a >> 2];
        out += b64chars[((a & 3) << 4) | (b >> 4)];
        out += i + 1 < str.length ? b64chars[((b & 15) << 2) | (c >> 6)] : '=';
        out += i + 2 < str.length ? b64chars[c & 63] : '=';
      }
      return out;
    });
  }
  if (typeof globalThis.TextEncoder !== 'function') {
    lock('TextEncoder', class TextEncoder {
      encode(str) {
        var utf8 = unescape(encodeURIComponent(String(str)));
        var bytes = new Uint8Array(utf8.length);
        for (var i = 0; i < utf8.length; i++) bytes[i] = utf8.charCodeAt(i);
        return bytes;
      }
    });
  }
  if (typeof globalThis.TextDecoder !== 'function') {
    lock('TextDecoder', class TextDecoder {
      decode(bytes) {
        var binary = '';
        var view = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
        for (var i = 0; i < view.length; i++) {
          binary += String.fromCharCode(view[i]);
        }
        try { return decodeURIComponent(escape(binary)); }
        catch (e) { return binary; }
      }
    });
  }

  // Own fetch plumbing over the polled outbox. Dart re-validates
  // every hop against the public-https boundary whatever
  // identity the payload claims; the response is the standard
  // shape bundles expect (status/ok/headers/text/json).
  var pendingFetches = {};
  var fetchSeq = 0;
  lock('__resolveFetch', function(id, responseJson) {
    var p = pendingFetches[id];
    if (!p) return;
    delete pendingFetches[id];
    try { p.resolve(JSON.parse(responseJson)); }
    catch (e) { p.reject(String(e)); }
  });
  lock('__rejectFetch', function(id, reason) {
    var p = pendingFetches[id];
    if (!p) return;
    delete pendingFetches[id];
    p.reject(new Error(String(reason)));
  });
  function headerMap(raw) {
    var map = {};
    if (!raw) return map;
    if (Array.isArray(raw)) {
      raw.forEach(function(pair) {
        if (Array.isArray(pair) && pair.length >= 2) {
          map[String(pair[0])] = String(pair[1]);
        }
      });
    } else if (typeof raw.forEach === 'function') {
      try {
        raw.forEach(function(value, key) { map[String(key)] = String(value); });
      } catch (e) {}
    } else if (typeof raw === 'object') {
      Object.keys(raw).forEach(function(key) {
        map[key] = String(raw[key]);
      });
    }
    return map;
  }
  lock('fetch', function(url, opts) {
    opts = opts || {};
    var id = 'f' + (++fetchSeq);
    var payload = {
      __src: __hayaseSourceId,
      id: id,
      url: String(url),
      method: String(opts.method || 'GET').toUpperCase(),
      headers: headerMap(opts.headers),
      body: opts.body == null ? null
        : (typeof opts.body === 'string' ? opts.body : String(opts.body)),
      followRedirects: opts.redirect === 'manual' ||
          opts.redirect === 'error' ? false : true
    };
    var promise = new Promise(function(resolve, reject) {
      pendingFetches[id] = {
        resolve: function(raw) {
          var headers = raw.headers || {};
          resolve({
            status: raw.status,
            statusText: raw.statusText || '',
            ok: raw.status >= 200 && raw.status < 300,
            url: raw.url || payload.url,
            redirected: !!raw.redirected,
            headers: {
              get: function(name) {
                var wanted = String(name).toLowerCase();
                var keys = Object.keys(headers);
                for (var i = 0; i < keys.length; i++) {
                  if (keys[i].toLowerCase() === wanted) {
                    return headers[keys[i]];
                  }
                }
                return null;
              },
              has: function(name) { return this.get(name) !== null; },
              forEach: function(fn) {
                Object.keys(headers).forEach(function(k) {
                  fn(headers[k], k);
                });
              }
            },
            text: function() { return Promise.resolve(raw.body || ''); },
            json: function() {
              return Promise.resolve().then(function() {
                return JSON.parse(raw.body || 'null');
              });
            }
          });
        },
        reject: reject
      };
    });
    globalThis.__nativeRequests.push({ channel: 'fetch', payload: payload });
    return promise;
  });

  var timers = {};
  var timerSeq = 0;
  lock('__fireTimer', function(id) {
    var fn = timers[id];
    if (!fn) return;
    delete timers[id];
    try { fn(); } catch (e) {}
  });
  lock('setTimeout', function(fn, ms) {
    var id = 't' + (++timerSeq);
    timers[id] = fn;
    var wait = typeof ms === 'number' && ms > 0 ? Math.min(ms, 60000) : 0;
    globalThis.__nativeRequests.push({
      channel: 'timer', payload: { id: id, ms: wait }
    });
    return id;
  });
  lock('clearTimeout', function(id) { delete timers[id]; });
  var intervals = {};
  var intervalSeq = 0;
  lock('setInterval', function(fn, ms) {
    var iid = ++intervalSeq;
    var tick = function() {
      if (!intervals[iid]) return;
      try { fn(); } catch (e) {}
      if (intervals[iid]) intervals[iid] = setTimeout(tick, ms || 0);
    };
    intervals[iid] = setTimeout(tick, ms || 0);
    return iid;
  });
  lock('clearInterval', function(iid) {
    if (intervals[iid]) clearTimeout(intervals[iid]);
    delete intervals[iid];
  });

  var noop = function() {};
  lock('console', Object.freeze({
    log: noop, info: noop, warn: noop, error: noop, debug: noop,
    trace: noop, dir: noop, table: noop, group: noop,
    groupEnd: noop, time: noop, timeEnd: noop, assert: noop,
    count: noop, clear: noop
  }));
  lock('sendMessage', undefined);
  lock('XMLHttpRequest', undefined);
  lock('WebSocket', undefined);
})();
''';
}

/// Call bridge: resolves the registered extension instance,
/// injects the host `fetch` into the query (the contract's
/// CORS fetch is the same strict fetch), and serialises the
/// result — `Date` values become ISO strings, `undefined`
/// (method not implemented) becomes null.
const String hayaseCallJs = r'''
globalThis.__providerResults = globalThis.__providerResults || {};
globalThis.__callHayaseExtension = async function(method, argsJson, timeoutMs) {
  var instance = globalThis.__hayaseExtension;
  if (!instance || typeof instance[method] !== 'function') return 'null';
  var args = JSON.parse(argsJson);
  if (args.length > 0 && args[0] && typeof args[0] === 'object') {
    args[0].fetch = globalThis.fetch;
  }
  var timer = null;
  var timeout = new Promise(function(_, reject) {
    timer = setTimeout(function() {
      reject(new Error(method + ' timed out'));
    }, timeoutMs);
  });
  try {
    var value = await Promise.race([
      Promise.resolve().then(function() {
        return instance[method].apply(instance, args);
      }),
      timeout
    ]);
    if (value === undefined) return 'null';
    var text = JSON.stringify(value, function(key, v) {
      return v instanceof Date ? v.toISOString() : v;
    });
    return text === undefined ? 'null' : text;
  } finally {
    if (timer !== null) clearTimeout(timer);
  }
};
''';

/// Rewrites a bundled ESM extension into a script the engine
/// can evaluate: `export default <instance>` becomes the
/// registration assignment, other export statements are
/// stripped. Returns null when there is no default export —
/// that bundle does not follow the contract and must fail at
/// enable time, not at play time.
String? hayaseTransformCode(String code) {
  final defaultExport = RegExp(
    r'^[ \t]*export[ \t]+default[ \t]+',
    multiLine: true,
  );
  if (!defaultExport.hasMatch(code)) return null;
  var out = code.replaceFirst(
    defaultExport,
    'globalThis.__hayaseExtension = ',
  );
  out = out.replaceAll(
    RegExp(r'^[ \t]*export[ \t]*\{[^}]*\}[ \t]*;?', multiLine: true),
    '',
  );
  out = out.replaceAllMapped(
    RegExp(
      r'^([ \t]*)export[ \t]+(const|let|var|class|function|async)[ \t]+',
      multiLine: true,
    ),
    (m) => '${m.group(1)}${m.group(2)} ',
  );
  return out;
}
