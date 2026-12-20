import 'dart:convert';

/// Host shim for one Seanime extension runtime (ronde 51).
///
/// Each enabled extension gets its OWN QuickJS engine (separate
/// from the provider host, from Nuvio, and from every other
/// Seanime extension), so the contract globals can live on that
/// engine's globalThis, locked: `fetch` over the strict
/// public-https polling path, `LoadDoc` over the bundled cheerio,
/// `CryptoJS` (see seanime_crypto_js.dart), `$store` private to
/// the extension, `$getUserPreference`, a limited `Buffer`, and
/// small utilities. The plugin/UI surface (`$ui`, `$app`,
/// `$anilist`, `$storage`, `ChromeDP`, `$habari`) is NOT
/// provided — stubs throw a clear error so a payload needing it
/// fails in isolation instead of silently doing nothing. No
/// Hutatsu credential, setting, or channel exists in this
/// runtime: `sendMessage`/`XMLHttpRequest`/`WebSocket` are
/// removed and the only way out is the polled outbox Dart
/// services strictly, whatever identity the payload claims.

/// Locks the provider-shaped globals and the plumbing, installs
/// timers over the outbox, and removes every channel-shaped
/// global. [prefsJson] is this extension's merged userConfig
/// values (defaults + the user's, for the active profile);
/// [storeJson] is its persisted `$store` contents.
String seanimeHardeningJs({
  required String sourceId,
  required Map<String, String> prefs,
  required Map<String, dynamic> store,
}) {
  return '''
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
  lock('__nuvioScrapers', Object.freeze({}));
  ['__console', '__resolveCrypto', '__rejectCrypto'].forEach(function(name) {
    lock(name, globalThis[name]);
  });
  // Own fetch plumbing instead of the bootstrap's: its response
  // mapping drops rawHeaders/cookies/redirected/contentType,
  // which the Seanime contract carries. Same outbox shape, same
  // strict Dart service whatever identity is claimed.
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
    p.reject(reason);
  });
  lock('__fetch', function(src, url, opts) {
    opts = opts || {};
    var id = 'f' + (++fetchSeq);
    var payload = {
      __src: src, id: id, url: url,
      method: (opts.method || 'GET').toUpperCase(),
      headers: opts.headers || {},
      body: opts.body == null ? null
        : (typeof opts.body === 'string' ? opts.body : JSON.stringify(opts.body)),
      timeoutMs: (typeof opts.timeoutMs === 'number' && opts.timeoutMs > 0)
        ? opts.timeoutMs : 0,
      followRedirects: opts.followRedirects === false ? false : true
    };
    var promise = new Promise(function(resolve, reject) {
      pendingFetches[id] = { resolve: resolve, reject: reject };
    });
    globalThis.__nativeRequests.push({ channel: 'fetch', payload: payload });
    return promise;
  });
  lock('__seanimeSourceId', ${jsonEncode(sourceId)});
  lock('__seanimePrefs', Object.freeze(${jsonEncode(prefs)}));
  globalThis.__seanimeStoreData = ${jsonEncode(store)};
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
      try { fn(); } catch (e) { /* interval callback error must not kill later ticks */ }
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
    log: noop, warn: noop, error: noop, info: noop, debug: noop
  }));
  lock('sendMessage', undefined);
  lock('XMLHttpRequest', undefined);
  lock('WebSocket', undefined);
  lock('require', function(name) {
    throw new Error("require('" + name + "') is not available for Seanime extensions");
  });
  lock('process', Object.freeze({ env: Object.freeze({}) }));
  lock('__isOffline__', false);
  function unsupported(name) {
    var stub = function() {
      throw new Error(name + ' is not supported in Hutatsu (online-stream and manga providers only)');
    };
    return new Proxy(stub, {
      get: function(target, prop) {
        if (prop === Symbol.toPrimitive) return undefined;
        return function() {
          throw new Error(name + ' is not supported in Hutatsu (online-stream and manga providers only)');
        };
      },
      apply: function() {
        throw new Error(name + ' is not supported in Hutatsu (online-stream and manga providers only)');
      }
    });
  }
  lock('\$ui', unsupported('\$ui'));
  lock('\$app', unsupported('\$app'));
  lock('\$anilist', unsupported('\$anilist'));
  lock('\$storage', unsupported('\$storage'));
  lock('\$habari', unsupported('\$habari'));
  lock('ChromeDP', unsupported('ChromeDP'));
})();
''';
}

/// The contract globals proper. Evaluated after the cheerio
/// bundle (LoadDoc needs it) and before the payload.
const String seanimeShimJs = r'''
(function() {
  function lock(name, value) {
    try {
      Object.defineProperty(globalThis, name, {
        value: value, writable: false, configurable: false
      });
    } catch (e) { /* lock best-effort: already non-configurable stays locked */ }
  }
  var SOURCE_ID = globalThis.__seanimeSourceId;

  // ---- fetch: Seanime options/response over the strict path ----
  // text()/json() are thenable AND usable synchronously (the
  // guide's examples await them; core.d.ts declares them sync),
  // so both call styles work: text() is a String object carrying
  // a then(), json() the parsed value carrying one when it is an
  // object/array.
  function thenableString(body) {
    var s = new String(body);
    s.then = function(onF, onR) { return Promise.resolve(body).then(onF, onR); };
    return s;
  }
  function thenableJson(body) {
    var parsed;
    try { parsed = JSON.parse(body || 'null'); }
    catch (e) {
      var p = Promise.reject('Invalid JSON: ' + e);
      p.then = p.then.bind(p);
      return p;
    }
    if (parsed && typeof parsed === 'object') {
      try {
        Object.defineProperty(parsed, 'then', {
          // Delete the then before resolving: resolving a
          // promise WITH this same thenable would assimilate
          // it again, forever.
          value: function(onF, onR) {
            try { delete parsed.then; } catch (e) { /* thenable guard: delete best-effort, assimilation check follows */ }
            try {
              return Promise.resolve(onF ? onF(parsed) : parsed);
            } catch (e) {
              return onR ? Promise.resolve(onR(e)) : Promise.reject(e);
            }
          },
          enumerable: false, configurable: true
        });
      } catch (e) { /* thenable guard best-effort; resolve path still settles */ }
      return parsed;
    }
    return Promise.resolve(parsed);
  }
  function normalizeHeaders(headers) {
    var out = {};
    if (!headers) return out;
    if (Array.isArray(headers)) {
      headers.forEach(function(pair) {
        if (pair && pair.length >= 2) out[String(pair[0])] = String(pair[1]);
      });
      return out;
    }
    if (typeof headers.forEach === 'function') {
      try {
        headers.forEach(function(value, key) { out[String(key)] = String(value); });
        return out;
      } catch (e) { /* headers forEach failed: fall through to for-in copy below */ }
    }
    for (var k in headers) {
      if (Object.prototype.hasOwnProperty.call(headers, k)) {
        out[k] = String(headers[k]);
      }
    }
    return out;
  }
  lock('fetch', function(url, opts) {
    opts = opts || {};
    var method = (opts.method || 'GET').toUpperCase();
    var body = opts.body == null ? null
      : (typeof opts.body === 'string' ? opts.body : String(opts.body));
    var redirect = opts.redirect || 'follow';
    var timeoutMs = typeof opts.timeout === 'number' && opts.timeout > 0
      ? Math.round(opts.timeout * 1000)
      : (typeof opts.timeoutMs === 'number' ? opts.timeoutMs : 0);
    return globalThis.__fetch(SOURCE_ID, String(url), {
      method: method,
      headers: normalizeHeaders(opts.headers),
      body: body,
      timeoutMs: timeoutMs,
      followRedirects: redirect === 'follow'
    }).then(function(res) {
      if (redirect === 'error' && res.status >= 300 && res.status < 400) {
        throw new Error('fetch: redirect not allowed');
      }
      var headers = res.headers || {};
      var rawHeaders = res.rawHeaders || {};
      var cookies = res.cookies || {};
      var headerView = {};
      for (var k in headers) headerView[k] = headers[k];
      headerView.get = function(name) {
        var wanted = String(name).toLowerCase();
        for (var key in headers) {
          if (key.toLowerCase() === wanted) return headers[key];
        }
        return null;
      };
      headerView.has = function(name) { return headerView.get(name) !== null; };
      var text = res.body || '';
      return {
        status: res.status,
        statusText: res.statusText || '',
        method: method,
        ok: res.status >= 200 && res.status < 300,
        url: res.url || String(url),
        redirected: !!res.redirected,
        headers: headerView,
        rawHeaders: rawHeaders,
        cookies: cookies,
        contentType: res.contentType || headerView.get('content-type') || '',
        contentLength: typeof res.contentLength === 'number'
          ? res.contentLength : text.length,
        body: text,
        text: function() { return thenableString(text); },
        json: function() { return thenableJson(text); }
      };
    });
  });

  // ---- $getUserPreference / $store ----
  lock('$getUserPreference', function(key) {
    var prefs = globalThis.__seanimePrefs || {};
    return Object.prototype.hasOwnProperty.call(prefs, key)
      ? prefs[key] : undefined;
  });
  var storeData = globalThis.__seanimeStoreData || {};
  var STORE_MAX_KEYS = 100;
  var STORE_MAX_VALUE = 65536;
  var STORE_MAX_TOTAL = 262144;
  function storePersist(key, value, deleted) {
    try {
      globalThis.__nativeRequests.push({
        channel: 'seanimeStore',
        payload: deleted
          ? { op: 'delete', key: key }
          : { op: 'set', key: key, value: value }
      });
    } catch (e) { /* store persist best-effort: in-memory store already updated */ }
  }
  function storeCheck(key, value) {
    var encoded;
    try { encoded = JSON.stringify(value); } catch (e) {
      throw new Error('$store: value is not serialisable');
    }
    if (encoded == null || encoded.length > STORE_MAX_VALUE) {
      throw new Error('$store: value too large');
    }
    var keys = Object.keys(storeData);
    if (!Object.prototype.hasOwnProperty.call(storeData, key) &&
        keys.length >= STORE_MAX_KEYS) {
      throw new Error('$store: too many keys');
    }
    var total = encoded.length + JSON.stringify(key).length;
    for (var i = 0; i < keys.length; i++) {
      if (keys[i] !== key) {
        total += JSON.stringify(keys[i]).length +
          (JSON.stringify(storeData[keys[i]]) || '').length;
      }
    }
    if (total > STORE_MAX_TOTAL) throw new Error('$store: store full');
  }
  var store = {
    set: function(key, value) {
      key = String(key);
      storeCheck(key, value);
      storeData[key] = value;
      storePersist(key, value, false);
    },
    get: function(key) { return storeData[String(key)]; },
    getUnsafe: function(key) { return storeData[String(key)]; },
    has: function(key) {
      return Object.prototype.hasOwnProperty.call(storeData, String(key));
    },
    getOrSet: function(key, fallback) {
      key = String(key);
      if (store.has(key)) return storeData[key];
      var value = typeof fallback === 'function' ? fallback() : fallback;
      store.set(key, value);
      return value;
    },
    setIfLessThanLimit: function(key, value, limit) {
      key = String(key);
      var current = storeData[key];
      if (typeof current === 'number' && typeof limit === 'number' &&
          current >= limit) {
        return false;
      }
      store.set(key, value);
      return true;
    },
    delete: function(key) {
      key = String(key);
      delete storeData[key];
      storePersist(key, null, true);
    },
    remove: function(key) { store.delete(key); },
    reset: function() {
      Object.keys(storeData).forEach(function(k) { store.delete(k); });
    },
    marshalJSON: function() { return JSON.stringify(storeData); },
    unmarshalJSON: function(json) {
      var parsed = JSON.parse(String(json));
      if (!parsed || typeof parsed !== 'object') return;
      store.reset();
      Object.keys(parsed).forEach(function(k) { store.set(k, parsed[k]); });
    }
  };
  lock('$store', Object.freeze(store));

  // ---- small utilities ----
  lock('$sleep', function(ms) {
    var wait = typeof ms === 'number' && ms > 0 ? Math.min(ms, 10000) : 0;
    return new Promise(function(resolve) { setTimeout(resolve, wait); });
  });
  lock('$clone', function(value) {
    return value == null ? value : JSON.parse(JSON.stringify(value));
  });
  lock('$replace', function(str, from, to) {
    return String(str).split(String(from)).join(String(to));
  });
  lock('$toString', function(value) { return String(value); });
  lock('$toBytes', function(str) {
    var s = unescape(encodeURIComponent(String(str)));
    var out = [];
    for (var i = 0; i < s.length; i++) out.push(s.charCodeAt(i) & 255);
    return out;
  });
  if (typeof globalThis.atob !== 'function') {
    lock('atob', function(s) {
      var chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
      var clean = String(s).replace(/[^A-Za-z0-9+/=]/g, '');
      var out = '';
      for (var i = 0; i < clean.length; i += 4) {
        var e1 = chars.indexOf(clean.charAt(i));
        var e2 = chars.indexOf(clean.charAt(i + 1));
        var e3 = clean.charAt(i + 2) === '=' ? -1 : chars.indexOf(clean.charAt(i + 2));
        var e4 = clean.charAt(i + 3) === '=' ? -1 : chars.indexOf(clean.charAt(i + 3));
        out += String.fromCharCode(((e1 << 2) | (e2 >> 4)) & 255);
        if (e3 >= 0) out += String.fromCharCode((((e2 & 15) << 4) | (e3 >> 2)) & 255);
        if (e4 >= 0) out += String.fromCharCode((((e3 & 3) << 6) | e4) & 255);
      }
      return out;
    });
  }
  if (typeof globalThis.btoa !== 'function') {
    lock('btoa', function(s) {
      var chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
      var str = String(s);
      var out = '';
      for (var i = 0; i < str.length; i += 3) {
        var a = str.charCodeAt(i) & 255;
        var b = i + 1 < str.length ? str.charCodeAt(i + 1) & 255 : 0;
        var c = i + 2 < str.length ? str.charCodeAt(i + 2) & 255 : 0;
        out += chars.charAt(a >> 2) + chars.charAt(((a & 3) << 4) | (b >> 4)) +
          (i + 1 < str.length ? chars.charAt(((b & 15) << 2) | (c >> 6)) : '=') +
          (i + 2 < str.length ? chars.charAt(c & 63) : '=');
      }
      return out;
    });
  }
  if (typeof globalThis.TextEncoder !== 'function') {
    lock('TextEncoder', function() {
      this.encode = function(str) {
        var s = unescape(encodeURIComponent(String(str)));
        var out = new Uint8Array(s.length);
        for (var i = 0; i < s.length; i++) out[i] = s.charCodeAt(i) & 255;
        return out;
      };
    });
  }
  if (typeof globalThis.TextDecoder !== 'function') {
    lock('TextDecoder', function() {
      this.decode = function(bytes) {
        var s = '';
        var arr = bytes instanceof ArrayBuffer ? new Uint8Array(bytes) : bytes;
        for (var i = 0; i < arr.length; i++) s += String.fromCharCode(arr[i] & 255);
        try { return decodeURIComponent(escape(s)); } catch (e) { return s; }
      };
    });
  }
  if (typeof globalThis.URLSearchParams !== 'function') {
    lock('URLSearchParams', function(init) {
      this._pairs = [];
      if (typeof init === 'string') {
        var q = init.replace(/^\?/, '');
        if (q) {
          var parts = q.split('&');
          for (var i = 0; i < parts.length; i++) {
            var eq = parts[i].indexOf('=');
            this._pairs.push(eq < 0
              ? [decodeURIComponent(parts[i]), '']
              : [decodeURIComponent(parts[i].slice(0, eq)),
                 decodeURIComponent(parts[i].slice(eq + 1).replace(/\+/g, ' '))]);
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
    });
  }
  if (typeof globalThis.URL !== 'function') {
    lock('URL', function(input, base) {
      var href = String(input);
      if (base && !/^[a-z][a-z0-9+.-]*:/i.test(href)) {
        href = globalThis.absUrl(href, String(base));
      }
      var m = href.match(/^([a-z][a-z0-9+.-]*:)\/\/([^\/?#]*)([^?#]*)(\?[^#]*)?(#.*)?$/i);
      if (!m) throw new Error('Invalid URL');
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
    });
  }

  // ---- limited Buffer ----
  var BufferShim = {
    from: function(input, encoding) {
      var bytes;
      if (typeof input === 'string') {
        if (encoding === 'base64') {
          var bin = atob(input);
          bytes = [];
          for (var i = 0; i < bin.length; i++) bytes.push(bin.charCodeAt(i));
        } else if (encoding === 'hex') {
          bytes = [];
          for (var j = 0; j + 1 < input.length; j += 2) {
            bytes.push(parseInt(input.substr(j, 2), 16));
          }
        } else {
          bytes = $toBytes(input);
        }
      } else {
        bytes = Array.prototype.slice.call(input || []);
      }
      bytes.toString = function(enc) {
        if (enc === 'base64') {
          var s = '';
          for (var k = 0; k < bytes.length; k++) s += String.fromCharCode(bytes[k]);
          return btoa(s);
        }
        if (enc === 'hex') {
          return bytes.map(function(b) {
            var h = (b & 255).toString(16);
            return h.length === 1 ? '0' + h : h;
          }).join('');
        }
        var raw = '';
        for (var m = 0; m < bytes.length; m++) raw += String.fromCharCode(bytes[m]);
        try { return decodeURIComponent(escape(raw)); } catch (e) { return raw; }
      };
      return bytes;
    },
    alloc: function(size) {
      var out = [];
      for (var i = 0; i < size; i++) out.push(0);
      return BufferShim.from(out);
    },
    isBuffer: function() { return false; },
    byteLength: function(s) { return $toBytes(String(s)).length; },
    concat: function(list) {
      var out = [];
      for (var i = 0; i < list.length; i++) {
        out = out.concat(Array.prototype.slice.call(list[i]));
      }
      return BufferShim.from(out);
    }
  };
  lock('Buffer', Object.freeze(BufferShim));

  // ---- LoadDoc: goquery-like selections over cheerio ----
  // The contract's callback receives (index, DocSelection) and
  // length is a method — cheerio differs on both, hence the
  // adapter. Selector semantics are cheerio's; goquery edge
  // cases may differ and fail in isolation.
  function wrapSelection($, sel, previous) {
    function wrap(next) { return wrapSelection($, next, wrapped); }
    var wrapped = {
      length: function() { return sel.length; },
      each: function(fn) {
        sel.each(function(index, el) {
          var one = wrapSelection($, $(el), wrapped);
          fn.call(one, index, one);
        });
        return wrapped;
      },
      map: function(fn) {
        var out = [];
        sel.each(function(index, el) {
          var one = wrapSelection($, $(el), wrapped);
          out.push(fn.call(one, index, one));
        });
        return out;
      },
      attr: function(name, value) {
        if (value === undefined) {
          var v = sel.attr(name);
          return v === undefined ? '' : v;
        }
        sel.attr(name, value);
        return wrapped;
      },
      attrs: function() {
        var el = sel.get(0);
        return (el && el.attribs) ? Object.assign({}, el.attribs) : {};
      },
      data: function(name) {
        var v = sel.attr('data-' + name);
        return v === undefined ? '' : v;
      },
      text: function() { return sel.text(); },
      html: function() {
        var h = sel.html();
        return h == null ? '' : h;
      },
      find: function(selector) { return wrap(sel.find(selector)); },
      children: function(selector) {
        return wrap(selector ? sel.children(selector) : sel.children());
      },
      contents: function() { return wrap(sel.contents()); },
      contentsFiltered: function(selector) {
        return wrap(sel.contents().filter(selector));
      },
      parent: function(selector) {
        return wrap(selector ? sel.parent(selector) : sel.parent());
      },
      parents: function(selector) {
        return wrap(selector ? sel.parents(selector) : sel.parents());
      },
      parentsUntil: function(selector) { return wrap(sel.parentsUntil(selector)); },
      closest: function(selector) { return wrap(sel.closest(selector)); },
      next: function(selector) {
        return wrap(selector ? sel.next(selector) : sel.next());
      },
      nextAll: function(selector) {
        return wrap(selector ? sel.nextAll(selector) : sel.nextAll());
      },
      nextUntil: function(selector) { return wrap(sel.nextUntil(selector)); },
      prev: function(selector) {
        return wrap(selector ? sel.prev(selector) : sel.prev());
      },
      prevAll: function(selector) {
        return wrap(selector ? sel.prevAll(selector) : sel.prevAll());
      },
      prevUntil: function(selector) { return wrap(sel.prevUntil(selector)); },
      siblings: function(selector) {
        return wrap(selector ? sel.siblings(selector) : sel.siblings());
      },
      filter: function(selector) {
        if (typeof selector === 'function') {
          return wrap(sel.filter(function(index, el) {
            var one = wrapSelection($, $(el), wrapped);
            return !!selector.call(one, index, one);
          }));
        }
        return wrap(sel.filter(selector));
      },
      not: function(selector) { return wrap(sel.not(selector)); },
      has: function(selector) { return wrap(sel.has(selector)); },
      is: function(selector) { return sel.is(selector); },
      eq: function(index) { return wrap(sel.eq(index)); },
      first: function() { return wrap(sel.first()); },
      last: function() { return wrap(sel.last()); },
      end: function() { return previous || wrapped; }
    };
    return wrapped;
  }
  lock('LoadDoc', function(html) {
    if (!globalThis.__cheerio) {
      throw new Error('LoadDoc is not available in this runtime');
    }
    var $ = globalThis.__cheerio.load(String(html == null ? '' : html));
    var root = function(selector) {
      return wrapSelection($, $(selector), null);
    };
    root.html = function() { return $.html(); };
    return root;
  });

  // ---- provider call dispatch (Dart-side entry point) ----
  lock('__callSeanimeProvider', function(method, argsJson, ms) {
    var instance = globalThis.__seanimeProvider;
    if (!instance) return Promise.reject('Seanime provider not loaded');
    var fn = instance[method];
    if (typeof fn !== 'function') {
      return Promise.reject('Seanime provider missing method: ' + method);
    }
    var args;
    try { args = JSON.parse(argsJson || '[]'); }
    catch (e) { return Promise.reject('Bad argsJson'); }
    function stringifyErr(e) {
      if (!e) return 'unknown error';
      if (typeof e === 'string') return e;
      if (e instanceof Error) return e.message || String(e);
      if (typeof e === 'object' && e.message) return String(e.message);
      try { return JSON.stringify(e); } catch (_) { return String(e); }
    }
    var call;
    try {
      call = Promise.resolve(fn.apply(instance, args))
        .then(function(v) { return JSON.stringify(v == null ? null : v); })
        .catch(function(e) { return Promise.reject(stringifyErr(e)); });
    } catch (e) {
      return Promise.reject(stringifyErr(e));
    }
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
  });
})();
''';

/// Appended to the payload in the SAME evaluation, so the
/// payload's `class Provider` is in scope. The instance is
/// locked non-configurable: unload disposes the whole
/// per-extension engine, so nothing needs to delete it, and the
/// payload cannot swap its own registration afterwards.
const String seanimeRegistrationJs = r'''
;
(function() {
  if (typeof Provider !== 'function') {
    throw new Error('Seanime extension does not define class Provider');
  }
  var instance = new Provider();
  Object.defineProperty(globalThis, '__seanimeProvider', {
    value: instance, writable: false, configurable: false
  });
})();
''';

/// Escapes a userConfig value for `{{key}}` substitution inside
/// the payload source. The placeholder lives inside a string
/// literal in the contract's examples; escaping backslash, both
/// quotes, backtick, `$` (template interpolation), and newlines
/// keeps a value containing quotes or `${...}` from breaking
/// out of that literal — substitution must never become code
/// injection by the user's own cookie/token.
String seanimeEscapeConfigValue(String value) {
  final out = StringBuffer();
  for (final rune in value.runes) {
    switch (rune) {
      case 0x5C: // backslash
        out.write(r'\\');
      case 0x27: // '
        out.write(r"\'");
      case 0x22: // "
        out.write(r'\"');
      case 0x60: // `
        out.write(r'\`');
      case 0x24: // $
        out.write(r'\$');
      case 0x0A:
        out.write(r'\n');
      case 0x0D:
        out.write(r'\r');
      default:
        out.writeCharCode(rune);
    }
  }
  return out.toString();
}

/// Substitutes `{{key}}` placeholders with escaped values.
/// Unknown keys are left untouched (the host would too — the
/// provider then fails in isolation if it needed them).
String seanimeSubstituteConfig(String js, Map<String, String> values) {
  var out = js;
  for (final entry in values.entries) {
    out = out.replaceAll(
      '{{${entry.key}}}',
      seanimeEscapeConfigValue(entry.value),
    );
  }
  return out;
}
