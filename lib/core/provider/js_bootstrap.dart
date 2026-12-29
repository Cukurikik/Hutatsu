import 'dart:convert';

import 'package:hutatsu/core/types/id_url_types.dart';
/// Shared JS bootstrap loaded once into a single QuickJS runtime that hosts
/// every provider as `__providers[sourceId]` and every extractor as
/// `__extractors[host]`. flutter_js binds each message channel to one
/// runtime (last writer wins), so this design uses ONE runtime and routes
/// by sourceId / host inside the payload.
const String kJsBootstrap = r'''
var __pendingFetches = {};
var __fetchSeq = 0;
// Physical tvOS cannot invoke Dart through JavaScriptCore's FFI callback while
// evaluate() is active. In polling mode requests are drained by Dart instead.
globalThis.__usePollingBridge = false;
globalThis.__nativeRequests = [];
globalThis.__providerResults = {};
globalThis.__providers = globalThis.__providers || {};
globalThis.__nuvioScrapers = globalThis.__nuvioScrapers || {};
globalThis.__extractors = globalThis.__extractors || {};
globalThis.__settings = globalThis.__settings || {};

function __nextFetchId() { __fetchSeq += 1; return 'f' + __fetchSeq; }

globalThis.__resolveFetch = function(id, responseJson) {
  var p = __pendingFetches[id]; if (!p) return;
  delete __pendingFetches[id];
  try { p.resolve(JSON.parse(responseJson)); }
  catch (e) { p.reject('Invalid fetch response JSON: ' + e); }
};

globalThis.__rejectFetch = function(id, reason) {
  var p = __pendingFetches[id]; if (!p) return;
  delete __pendingFetches[id]; p.reject(reason);
};

var __pendingCrypto = {};
var __cryptoSeq = 0;
function __nextCryptoId() { __cryptoSeq += 1; return 'c' + __cryptoSeq; }
globalThis.__resolveCrypto = function(id, value) {
  var p = __pendingCrypto[id]; if (!p) return;
  delete __pendingCrypto[id]; p.resolve(value);
};
globalThis.__rejectCrypto = function(id, reason) {
  var p = __pendingCrypto[id]; if (!p) return;
  delete __pendingCrypto[id]; p.reject(reason);
};
function __crypto(op, payload) {
  var id = __nextCryptoId();
  var msg = { id: id, op: op };
  for (var k in payload) { if (payload.hasOwnProperty(k)) msg[k] = payload[k]; }
  var promise = new Promise(function(resolve, reject) {
    __pendingCrypto[id] = { resolve: resolve, reject: reject };
  });
  if (globalThis.__usePollingBridge) {
    globalThis.__nativeRequests.push({ channel: 'crypto', payload: msg });
  } else {
    sendMessage('crypto', JSON.stringify(msg));
  }
  return promise;
}
globalThis.sha256Hex = function(message) { return __crypto('sha256', { message: String(message) }); };
globalThis.aesCtrDecrypt = function(opts) {
  return __crypto('aesCtrDecrypt', { keyHex: opts.keyHex, counterHex: opts.counterHex, dataB64: opts.dataB64 });
};
globalThis.base64ToBytes = function(b64) {
  var chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  var lookup = {}; for (var i = 0; i < chars.length; i++) lookup[chars.charAt(i)] = i;
  var s = String(b64).replace(/[^A-Za-z0-9+/]/g, '');
  var out = []; var n = s.length;
  for (var j = 0; j < n; j += 4) {
    var e1 = lookup[s.charAt(j)], e2 = lookup[s.charAt(j + 1)];
    var e3 = lookup[s.charAt(j + 2)], e4 = lookup[s.charAt(j + 3)];
    out.push((e1 << 2) | (e2 >> 4));
    if (j + 2 < n) out.push(((e2 & 15) << 4) | (e3 >> 2));
    if (j + 3 < n) out.push(((e3 & 3) << 6) | e4);
  }
  return out;
};
globalThis.bytesToHex = function(bytes) {
  var h = ''; for (var i = 0; i < bytes.length; i++) { var x = (bytes[i] & 255).toString(16); h += x.length === 1 ? '0' + x : x; } return h;
};
globalThis.bytesToB64 = function(bytes) {
  var chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  var out = '', i = 0;
  while (i < bytes.length) {
    var c1 = bytes[i++] & 255, c2 = i < bytes.length ? bytes[i++] & 255 : NaN, c3 = i < bytes.length ? bytes[i++] & 255 : NaN;
    out += chars.charAt(c1 >> 2) + chars.charAt(((c1 & 3) << 4) | (c2 >> 4))
        + (isNaN(c2) ? '=' : chars.charAt(((c2 & 15) << 2) | (c3 >> 6)))
        + (isNaN(c3) ? '=' : chars.charAt(c3 & 63));
  }
  return out;
};

globalThis.__fetch = function(src, url, opts) {
  opts = opts || {};
  var id = __nextFetchId();
  var payload = {
    __src: src, id: id, url: url,
    method: (opts.method || 'GET').toUpperCase(),
    headers: opts.headers || {},
    body: opts.body == null ? null : (typeof opts.body === 'string' ? opts.body : JSON.stringify(opts.body)),
    responseType: opts.responseType || 'text',
    timeoutMs: (typeof opts.timeoutMs === 'number' && opts.timeoutMs > 0) ? opts.timeoutMs : 0,
    followRedirects: opts.followRedirects === false ? false : true,
    // Opt into the native Cloudflare solver for this request (cf_clearance
    // cookie + matching UA attached by the Dart fetch handler). Use for
    // CF-gated sources like AnimePahe: fetch(url, { browser: true }).
    browser: opts.browser === true || opts.cf === true
  };
  var promise = new Promise(function(resolve, reject) {
    __pendingFetches[id] = { resolve: resolve, reject: reject };
  });
  if (globalThis.__usePollingBridge) {
    globalThis.__nativeRequests.push({ channel: 'fetch', payload: payload });
  } else {
    sendMessage('fetch', JSON.stringify(payload));
  }
  return promise.then(function(res) {
    return {
      ok: res.status >= 200 && res.status < 300,
      status: res.status, statusText: res.statusText || '',
      headers: res.headers || {}, url: res.url || url,
      text: function() { return Promise.resolve(res.body || ''); },
      json: function() {
        try { return Promise.resolve(JSON.parse(res.body || 'null')); }
        catch (e) { return Promise.reject('Invalid JSON: ' + e); }
      },
      body: res.body || ''
    };
  });
};

globalThis.__console = function(src, level, args) {
  try {
    var parts = [];
    for (var i = 0; i < args.length; i++) {
      var a = args[i];
      parts.push(typeof a === 'string' ? a : JSON.stringify(a));
    }
    var payload = { __src: src, level: level, message: parts.join(' ') };
    if (globalThis.__usePollingBridge) {
      globalThis.__nativeRequests.push({ channel: 'console', payload: payload });
    } else {
      sendMessage('console', JSON.stringify(payload));
    }
  } catch (e) {}
};

// Shared extractor dispatcher. Parses the host from `embedUrl` and routes
// to the registered extractor's extract(url, opts).
globalThis.extractVideo = function(embedUrl, opts) {
  var m = String(embedUrl).match(/^https?:\/\/([^\/]+)/i);
  var host = m ? m[1].toLowerCase().replace(/^www\./, '') : '';
  var ex = globalThis.__extractors[host];
  if (!ex) return Promise.reject('No extractor for host: ' + host);
  try { return Promise.resolve(ex.extract(embedUrl, opts || {})); }
  catch (e) { return Promise.reject(String((e && e.message) || e)); }
};

globalThis.__callProvider = function(sourceId, method, argsJson) {
  var args;
  try { args = JSON.parse(argsJson || '[]'); }
  catch (e) { return Promise.reject('Bad argsJson: ' + e); }
  var ns = globalThis.__providers[sourceId];
  if (!ns) return Promise.reject('Provider not loaded: ' + sourceId);
  var fn = ns[method];
  if (typeof fn !== 'function') return Promise.reject('Provider ' + sourceId + ' missing method: ' + method);
  function stringifyErr(e) {
    if (!e) return 'unknown error';
    if (typeof e === 'string') return e;
    if (e instanceof Error) return e.message || String(e);
    if (typeof e === 'object' && e.message) return String(e.message);
    try { return JSON.stringify(e); } catch (_) { return String(e); }
  }
  try {
    var r = fn.apply(null, args);
    return Promise.resolve(r)
      .then(function(v) { return JSON.stringify(v == null ? null : v); })
      .catch(function(e) { return Promise.reject(stringifyErr(e)); });
  } catch (e) { return Promise.reject(stringifyErr(e)); }
};

// Same call as __callProvider, but guaranteed to settle within `ms` even when a
// dead/hung source never resolves. Without this the host's promise poller keeps
// spinning QuickJS forever on a stuck call (the outer Dart timeout only stops
// the *waiting*, not the poll loop). Racing against a setTimeout reject makes the
// promise settle, so the poller sees it done and stops. Resolves with the exact
// same value as __callProvider on success; ms<=0 skips the deadline entirely.
globalThis.__callProviderT = function(sourceId, method, argsJson, ms) {
  var call = __callProvider(sourceId, method, argsJson);
  if (!(ms > 0)) return call;
  var timer = null;
  var deadline = new Promise(function(_res, rej) {
    timer = setTimeout(function() { rej(method + ' timed out'); }, ms);
  });
  function clear() { if (timer != null) { clearTimeout(timer); timer = null; } }
  return Promise.race([call, deadline]).then(
    function(v) { clear(); return v; },
    function(e) { clear(); return Promise.reject(e); }
  );
};


// Nuvio scraper twin of __callProviderT: own namespace, fixed
// getStreams method, JS-side deadline so a hung scraper settles.
globalThis.__callNuvioScraper = function(sourceId, argsJson, ms) {
  var args;
  try { args = JSON.parse(argsJson || "[]"); }
  catch (e) { return Promise.reject("Bad argsJson: " + e); }
  var ns = globalThis.__nuvioScrapers[sourceId];
  if (!ns) return Promise.reject("Nuvio scraper not loaded: " + sourceId);
  if (typeof ns.getStreams !== "function") {
    return Promise.reject("Nuvio scraper " + sourceId + " does not export getStreams");
  }
  function stringifyErr(e) {
    if (!e) return "unknown error";
    if (typeof e === "string") return e;
    if (e instanceof Error) return e.message || String(e);
    if (typeof e === "object" && e.message) return String(e.message);
    try { return JSON.stringify(e); } catch (_) { return String(e); }
  }
  var call;
  try {
    call = Promise.resolve(ns.getStreams.apply(null, args))
      .then(function(v) { return JSON.stringify(v == null ? null : v); })
      .catch(function(e) { return Promise.reject(stringifyErr(e)); });
  } catch (e) {
    return Promise.reject(stringifyErr(e));
  }
  if (!(ms > 0)) return call;
  var timer = null;
  var deadline = new Promise(function(_res, rej) {
    timer = setTimeout(function() { rej("getStreams timed out"); }, ms);
  });
  function clear() { if (timer != null) { clearTimeout(timer); timer = null; } }
  return Promise.race([call, deadline]).then(
    function(v) { clear(); return v; },
    function(e) { clear(); return Promise.reject(e); }
  );
};

globalThis.htmlText = function(html) {
  if (!html) return '';
  return String(html)
    .replace(/<[^>]*>/g, '')
    // numeric + hex character references (e.g. &#8212; &#x2014;)
    .replace(/&#x([0-9a-fA-F]+);/g, function(_, h) { return String.fromCodePoint(parseInt(h, 16)); })
    .replace(/&#(\d+);/g, function(_, d) { return String.fromCodePoint(parseInt(d, 10)); })
    .replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&').replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#39;/g, "'")
    .replace(/&apos;/g, "'")
    .replace(/\s+/g, ' ')
    .trim();
};

globalThis.absUrl = function(href, base) {
  if (!href) return '';
  if (/^https?:\/\//i.test(href)) return href;
  if (href.startsWith('//')) return 'https:' + href;
  if (!base) return href;
  if (href.startsWith('/')) {
    var m = base.match(/^(https?:\/\/[^\/]+)/i);
    return m ? m[1] + href : href;
  }
  return base.replace(/\/$/, '') + '/' + href;
};

var __timers = {};
var __timerSeq = 0;
function __nextTimerId() { __timerSeq += 1; return 't' + __timerSeq; }
globalThis.__fireTimer = function(id) {
  var fn = __timers[id];
  if (!fn) return;
  delete __timers[id];
  try { fn(); } catch (e) {}
};
if (typeof globalThis.setTimeout !== 'function') {
  globalThis.setTimeout = function(fn, ms) {
    var id = __nextTimerId();
    __timers[id] = fn;
    var payload = { id: id, ms: ms || 0 };
    if (globalThis.__usePollingBridge) {
      globalThis.__nativeRequests.push({ channel: 'timer', payload: payload });
    } else {
      sendMessage('timer', JSON.stringify(payload));
    }
    return id;
  };
  globalThis.clearTimeout = function(id) { delete __timers[id]; };
}

globalThis.unpackJs = function(source) {
  var s = String(source);
  // Every marker the slicing below needs, checked before slicing with it.
  // The guard used to accept `}(` plus `.split('|')`, which are far wider than
  // the exact markers used here: an unpacked page carrying a `}(jQuery));`
  // IIFE next to any `.split('|')` got in, indexOf returned -1, and the
  // negative indices truncated the source instead of returning it whole.
  var open = s.indexOf("}('");
  var close = s.indexOf(".split('|'),0,{}))");
  if (open === -1 || close <= open) return s;
  var body = s.slice(open + 3, close);
  // The payload is a single-quoted literal, so the quotes the script itself
  // contains arrive escaped. Splitting on `',` after unescaping the whole body
  // ended the payload at one of those, and the radix, the word list and the
  // rest of the script were then read out of the payload's middle.
  var end = 0;
  while (end < body.length && body.charAt(end) !== "'") {
    end += (body.charAt(end) === '\\') ? 2 : 1;
  }
  if (body.charAt(end + 1) !== ',') return s;
  var payload = body.slice(0, end).replace(/\\'/g, "'");
  var tail = body.slice(end + 2);
  // The words are numbered in the base the packer passed as `a` — often 36
  // (the `c.toString(a)` variant), not always 62.
  var radix = parseInt(tail, 10);
  if (!(radix >= 2 && radix <= 62)) radix = 62;
  var dictStart = tail.indexOf("'");
  var dictEnd = tail.lastIndexOf("'");
  if (dictStart === -1 || dictEnd <= dictStart) return s;
  var dict = tail.slice(dictStart + 1, dictEnd).split('|');
  function unbase(t){ var a=0; for (var i=0;i<t.length;i++){ var c=t.charCodeAt(i); var d = c<=57 ? c-48 : c>=97 ? c-87 : c-29; if (d >= radix) return -1; a = a*radix + d; } return a; }
  return payload.replace(/[0-9A-Za-z]+/g, function(k){ var i=unbase(k); return (i>=0 && i<dict.length && dict[i]!=='') ? dict[i] : k; });
};
''';

/// Wraps a provider's JS so it lives in its own namespace with a local
/// `fetch`/`console`/`extractVideo` carrying its sourceId.
String wrapProviderSource(SourceId sourceId, String providerJs) {
  final src = sourceId.replaceAll("'", r"\'");
  return '''
(function(){
  var __SOURCE_ID = '$src';
  var fetch = function(url, opts) { return globalThis.__fetch(__SOURCE_ID, url, opts); };
  var extractVideo = function(url, opts) { return globalThis.extractVideo(url, opts); };
  var console = {
    log:   function() { globalThis.__console(__SOURCE_ID, 'log', arguments); },
    warn:  function() { globalThis.__console(__SOURCE_ID, 'warn', arguments); },
    error: function() { globalThis.__console(__SOURCE_ID, 'error', arguments); },
    info:  function() { globalThis.__console(__SOURCE_ID, 'info', arguments); },
    debug: function() { globalThis.__console(__SOURCE_ID, 'debug', arguments); }
  };
  $providerJs
  globalThis.__providers['$src'] = {
    getInfo:         typeof getInfo === 'function' ? getInfo : null,
    getHome:         typeof getHome === 'function' ? getHome : null,
    getHomePage:     typeof getHomePage === 'function' ? getHomePage : null,
    popular:         typeof popular === 'function' ? popular : null,
    search:          typeof search === 'function' ? search : null,
    getDetail:       typeof getDetail === 'function' ? getDetail : null,
    getEpisodes:     typeof getEpisodes === 'function' ? getEpisodes : null,
    getVideoSources: typeof getVideoSources === 'function' ? getVideoSources : null,
    getSettings:     typeof getSettings === 'function' ? getSettings : null,
    // Manga/novel leaf + Sozo Read compat names (Task E4). No anime/movie
    // provider's JS defines any of these, so they're always null there —
    // purely additive, zero behavior change for existing video sources.
    getPages:          typeof getPages === 'function' ? getPages : null,
    getText:           typeof getText === 'function' ? getText : null,
    getChapters:       typeof getChapters === 'function' ? getChapters : null,
    getChapterContent: typeof getChapterContent === 'function' ? getChapterContent : null
  };
})();
''';
}

/// Wraps an extractor's JS and registers it under every host in its
/// getInfo().hosts list as `__extractors[host]`.
String wrapExtractorSource(ExtractorId extractorId, String extractorJs) {
  final src = extractorId.replaceAll("'", r"\'");
  return '''
(function(){
  var __EX_ID = '$src';
  var fetch = function(url, opts) { return globalThis.__fetch('ex:' + __EX_ID, url, opts); };
  var extractVideo = function(url, opts) { return globalThis.extractVideo(url, opts); };
  var console = {
    log:   function() { globalThis.__console('ex:' + __EX_ID, 'log', arguments); },
    warn:  function() { globalThis.__console('ex:' + __EX_ID, 'warn', arguments); },
    error: function() { globalThis.__console('ex:' + __EX_ID, 'error', arguments); }
  };
  $extractorJs
  var __info = (typeof getInfo === 'function') ? getInfo() : { hosts: [] };
  var __hosts = (__info && __info.hosts) ? __info.hosts : [];
  for (var i = 0; i < __hosts.length; i++) {
    var __h = String(__hosts[i]).toLowerCase().replace(/^www\\./, '');
    // First registration wins: bundled extractors load before any
    // repo extractor, so repo code can never shadow a bundled host
    // even if its declared hosts differ from getInfo().hosts.
    if (globalThis.__extractors[__h]) continue;
    globalThis.__extractors[__h] = { info: __info, extract: (typeof extract === 'function' ? extract : null) };
  }
})();
''';
}

/// Wraps one Nuvio scraper's JS with the CommonJS-shaped host it
/// expects, registering it in its own `__nuvioScrapers` namespace.
/// This only ever evaluates in the separate Nuvio runtime (see
/// ProviderManager): `window`/`self`/`global` below are that
/// runtime's global, which holds no provider code, no user
/// settings, and no channel a scraper could impersonate a
/// provider on.
///
/// The subset provided is explicit, because which globals a given
/// scraper needs is not officially documented: `module`/`exports`,
/// `require` for `cheerio`/`cheerio-without-node-native` (the
/// bundle already shipped for LNReader, loaded lazily by the
/// manager), `axios`, and a small `crypto`; browser-shaped
/// `fetch` over the host channel; `console`; `window`/`self`/
/// `global`; `SCRAPER_ID`; empty `SCRAPER_SETTINGS` (settings
/// forms are not rendered yet); `TMDB_API_KEY` as an empty string
/// — Hutatsu's own key is never handed to third-party code, so a
/// scraper that needs one fails in isolation instead of leaking
/// it; `process.env`; a minimal `Buffer`; `setInterval`;
/// `AbortController`; `URL`/`URLSearchParams` when the runtime
/// lacks them. Anything else (`fs`, sibling-file `require`,
/// `crypto-js`, Node `http`) throws a clear error at load or call
/// time, isolated to that scraper.
String wrapNuvioScraperSource(
  SourceId sourceId,
  String scraperJs, {
  required String scraperId,
  required String platform,
}) {
  // jsonEncode, not quote-escaping: a scraper id carrying a
  // backslash or newline must not break (or bend) the wrapper.
  final src = jsonEncode(sourceId);
  final id = jsonEncode(scraperId);
  final plat = jsonEncode(platform);
  return '''
(function(){
  var __SOURCE_ID = $src;
  var __rawFetch = function(url, opts) {
    return globalThis.__fetch(__SOURCE_ID, String(url), opts || {});
  };
  var fetch = function(url, opts) {
    return __rawFetch(url, opts).then(function(res) {
      var headers = res.headers || {};
      if (typeof headers.get !== 'function') {
        headers.get = function(name) {
          var wanted = String(name).toLowerCase();
          for (var k in headers) {
            if (k.toLowerCase() === wanted) return headers[k];
          }
          return null;
        };
      }
      res.headers = headers;
      return res;
    });
  };
  var console = {
    log:   function() { globalThis.__console(__SOURCE_ID, 'log', arguments); },
    warn:  function() { globalThis.__console(__SOURCE_ID, 'warn', arguments); },
    error: function() { globalThis.__console(__SOURCE_ID, 'error', arguments); },
    info:  function() { globalThis.__console(__SOURCE_ID, 'info', arguments); },
    debug: function() { globalThis.__console(__SOURCE_ID, 'debug', arguments); }
  };
  var module = { exports: {} };
  var exports = module.exports;
  var window = globalThis;
  var self = globalThis;
  var global = globalThis;
  var SCRAPER_ID = $id;
  var SCRAPER_SETTINGS = {};
  var TMDB_API_KEY = '';
  var process = { env: {}, platform: $plat };
  var __intervals = {};
  var __intervalSeq = 0;
  var setInterval = function(fn, ms) {
    var iid = ++__intervalSeq;
    var tick = function() {
      if (!__intervals[iid]) return;
      try { fn(); } catch (e) {}
      if (__intervals[iid]) __intervals[iid] = setTimeout(tick, ms || 0);
    };
    __intervals[iid] = setTimeout(tick, ms || 0);
    return iid;
  };
  var clearInterval = function(iid) {
    if (__intervals[iid]) clearTimeout(__intervals[iid]);
    delete __intervals[iid];
  };
  var AbortController = globalThis.AbortController || function() {
    this.signal = { aborted: false, addEventListener: function() {} };
    this.abort = function() { this.signal.aborted = true; };
  };
  var Buffer = {
    from: function(input, encoding) {
      var bytes;
      if (typeof input === 'string') {
        if (encoding === 'base64') bytes = globalThis.base64ToBytes(input);
        else if (encoding === 'hex') {
          bytes = [];
          for (var i = 0; i + 1 < input.length; i += 2) {
            bytes.push(parseInt(input.substr(i, 2), 16));
          }
        } else {
          var utf8 = unescape(encodeURIComponent(input));
          bytes = [];
          for (var j = 0; j < utf8.length; j++) bytes.push(utf8.charCodeAt(j));
        }
      } else {
        bytes = Array.prototype.slice.call(input || []);
      }
      bytes.toString = function(enc) {
        if (enc === 'base64') return globalThis.bytesToB64(bytes);
        if (enc === 'hex') return globalThis.bytesToHex(bytes);
        var s = '';
        for (var k = 0; k < bytes.length; k++) s += String.fromCharCode(bytes[k]);
        try { return decodeURIComponent(escape(s)); } catch (e) { return s; }
      };
      return bytes;
    },
    isBuffer: function() { return false; },
    byteLength: function(s) { return unescape(encodeURIComponent(String(s))).length; },
    concat: function(list) {
      var out = [];
      for (var i = 0; i < list.length; i++) out = out.concat(Array.prototype.slice.call(list[i]));
      return Buffer.from(out);
    }
  };
  var URLSearchParams = globalThis.URLSearchParams || function(init) {
    this._pairs = [];
    if (typeof init === 'string') {
      var q = init.replace(/^\\?/, '');
      if (q) {
        var parts = q.split('&');
        for (var i = 0; i < parts.length; i++) {
          var eq = parts[i].indexOf('=');
          this._pairs.push(eq < 0
            ? [decodeURIComponent(parts[i]), '']
            : [decodeURIComponent(parts[i].slice(0, eq)),
               decodeURIComponent(parts[i].slice(eq + 1).replace(/\\+/g, ' '))]);
        }
      }
    } else if (init && typeof init === 'object') {
      for (var k in init) this._pairs.push([k, String(init[k])]);
    }
    this.get = function(name) {
      for (var i = 0; i < this._pairs.length; i++) {
        if (this._pairs[i][0] === name) return this._pairs[i][1];
      }
      return null;
    };
    this.has = function(name) { return this.get(name) !== null; };
    this.set = function(name, value) {
      this.delete(name);
      this._pairs.push([name, String(value)]);
    };
    this.append = function(name, value) { this._pairs.push([name, String(value)]); };
    this.delete = function(name) {
      this._pairs = this._pairs.filter(function(p) { return p[0] !== name; });
    };
    this.toString = function() {
      return this._pairs.map(function(p) {
        return encodeURIComponent(p[0]) + '=' + encodeURIComponent(p[1]);
      }).join('&');
    };
  };
  var URL = globalThis.URL || function(input, base) {
    var href = String(input);
    if (base && !/^[a-z][a-z0-9+.-]*:/i.test(href)) {
      href = globalThis.absUrl(href, String(base));
    }
    var m = href.match(/^([a-z][a-z0-9+.-]*:)\\/\\/([^\\/?#]*)([^?#]*)(\\?[^#]*)?(#.*)?\$/i);
    if (!m) throw new Error('Invalid URL: ' + href);
    this.href = href;
    this.protocol = m[1].toLowerCase();
    this.host = m[2];
    var colon = m[2].lastIndexOf(':');
    this.hostname = colon > 0 ? m[2].slice(0, colon) : m[2];
    this.port = colon > 0 ? m[2].slice(colon + 1) : '';
    this.pathname = m[3] || '/';
    this.search = m[4] || '';
    this.hash = m[5] || '';
    this.origin = this.protocol + '//' + this.host;
    this.searchParams = new URLSearchParams(this.search);
    this.toString = function() { return this.href; };
  };
  var axios = function(config) {
    config = config || {};
    var url = String(config.url || '');
    if (config.params) {
      var qs = new URLSearchParams(config.params).toString();
      if (qs) url += (url.indexOf('?') < 0 ? '?' : '&') + qs;
    }
    var headers = config.headers || {};
    var body = config.data;
    if (body != null && typeof body !== 'string') {
      body = JSON.stringify(body);
      if (!headers['Content-Type'] && !headers['content-type']) {
        headers['Content-Type'] = 'application/json';
      }
    }
    return fetch(url, {
      method: (config.method || 'get').toUpperCase(),
      headers: headers,
      body: body,
      timeoutMs: config.timeout || 0
    }).then(function(res) {
      return res.text().then(function(text) {
        var data = text;
        try { data = JSON.parse(text); } catch (e) {}
        var response = {
          data: data, status: res.status, statusText: res.statusText,
          headers: res.headers, config: config
        };
        if (res.status >= 400) {
          var err = new Error('Request failed with status code ' + res.status);
          err.response = response;
          throw err;
        }
        return response;
      });
    });
  };
  ['get', 'delete', 'head', 'options'].forEach(function(method) {
    axios[method] = function(url, config) {
      config = config || {};
      config.url = url;
      config.method = method;
      return axios(config);
    };
  });
  ['post', 'put', 'patch'].forEach(function(method) {
    axios[method] = function(url, data, config) {
      config = config || {};
      config.url = url;
      config.method = method;
      config.data = data;
      return axios(config);
    };
  });
  var require = function(name) {
    if (name === 'cheerio' || name === 'cheerio-without-node-native') {
      if (!globalThis.__cheerio) {
        throw new Error('cheerio is not available in this runtime');
      }
      return globalThis.__cheerio;
    }
    if (name === 'axios') return axios;
    if (name === 'crypto') {
      return {
        randomUUID: function() {
          return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, function(c) {
            var r = Math.random() * 16 | 0;
            return (c === 'x' ? r : (r & 0x3 | 0x8)).toString(16);
          });
        }
      };
    }
    throw new Error("require('" + name + "') is not available for Nuvio scrapers");
  };
$scraperJs
  var __fn = null;
  var __exp = module.exports;
  if (typeof __exp === 'function') __fn = __exp;
  else if (__exp && typeof __exp.getStreams === 'function') __fn = __exp.getStreams;
  else if (__exp && typeof __exp.default === 'function') __fn = __exp.default;
  else if (__exp && __exp.default && typeof __exp.default.getStreams === 'function') {
    __fn = __exp.default.getStreams;
  }
  if (!__fn && typeof getStreams === 'function') __fn = getStreams;
  if (!globalThis.__nuvioScrapers ||
      typeof globalThis.__nuvioScrapers !== 'object') {
    globalThis.__nuvioScrapers = {};
  }
  // Non-writable entry, frozen value: another scraper cannot
  // overwrite this registration or swap its getStreams. It stays
  // configurable so Dart's unload (delete) still works on
  // disable/remove/refresh.
  Object.defineProperty(globalThis.__nuvioScrapers, $src, {
    value: Object.freeze({ getStreams: __fn }),
    writable: false,
    configurable: true
  });
})();
''';
}
