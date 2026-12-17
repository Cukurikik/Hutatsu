'use strict';
/**
 * Guard murni Vercel Web Analytics + Speed Insights (V6).
 *
 * Aturan: hanya path publik yang jelas. Dilarang keras di halaman
 * auth/admin/api/open/settings dan sejenisnya (kredensial di URL
 * reset/confirm/pair tidak boleh bocor lewat analytics), di preview
 * deployment / localhost, dan di halaman noindex. Hormati Do Not Track
 * dan Global Privacy Control. Guard ini tidak pernah menulis cookie
 * atau penyimpanan browser apa pun.
 *
 * Sampling Speed Insights dilakukan SEKALI saja, oleh undian guard ini;
 * skrip Speed Insights yang disuntikkan tidak diberi atribut sampling
 * tambahan, jadi laju efektif tidak terkuadratkan.
 *
 * Pasang HANYA sesudah owner mengaktifkan Analytics + Speed Insights
 * di dashboard Vercel dan CSP/privasi diperbarui (lihat README.md).
 */
var DENY_PATHS = [
  '/reset-password', '/confirm-email', '/pair', '/admin', '/api',
  '/auth', '/login', '/forgot-password', '/verify-email',
  '/tv-connect', '/open', '/settings',
];
var DENY_SEGMENTS = {};
for (var di = 0; di < DENY_PATHS.length; di++) {
  DENY_SEGMENTS[DENY_PATHS[di].slice(1)] = DENY_PATHS[di];
}
var DEFAULT_SAMPLE_RATE = 0.5; // Speed Insights Hobby 10rb data point/30 hari.

// Homoglyph Cyrillic/Greek yang menyerupai huruf Latin pada segmen
// terlarang dipetakan ke Latin sebelum perbandingan (fail-closed).
// Kunci ditulis sebagai escape supaya sumber tetap terbaca ASCII.
var CONFUSABLES = {
  '\u0430': 'a', '\u0432': 'b', '\u0435': 'e', '\u043a': 'k',
  '\u043c': 'm', '\u043d': 'h', '\u043e': 'o', '\u0440': 'p',
  '\u0441': 'c', '\u0442': 't', '\u0445': 'x', '\u0443': 'y',
  '\u0454': 'e', '\u0455': 's', '\u0456': 'i', '\u0458': 'j',
  '\u04bb': 'h', '\u0501': 'd',
  '\u03b1': 'a', '\u03b2': 'b', '\u03b5': 'e', '\u03b7': 'n',
  '\u03b9': 'i', '\u03ba': 'k', '\u03bc': 'u', '\u03bd': 'v',
  '\u03bf': 'o', '\u03c1': 'p', '\u03c2': 's', '\u03c3': 's',
  '\u03c4': 't', '\u03c5': 'u', '\u03c7': 'x', '\u03c9': 'w',
  '\u03f2': 'c', '\u0131': 'i', '\u017f': 's', '\u0251': 'a'
};

/**
 * Normalisasi path fail-closed. Mengembalikan null bila path kosong,
 * bukan string, persen-encoding malformed, over-encoded, atau memuat
 * karakter kontrol. Dekode persen diulang (double-encoding ikut
 * terbuka), backslash jadi slash, slash ganda runtuh, parameter
 * semicolon per segmen dibuang, titik ekor per segmen dibuang, dan
 * dot-segment (. / ..) diselesaikan. Hasil selalu diawali '/'.
 */
function normalizePath(pathname) {
  if (typeof pathname !== 'string') return null;
  var p = pathname.replace(/^\s+|\s+$/g, '');
  if (!p) return null;
  p = p.split('?')[0].split('#')[0];
  if (!p) return null;
  for (var round = 0; round < 8; round++) {
    if (p.indexOf('%') === -1) break;
    if (/%(?![0-9A-Fa-f]{2})/.test(p)) return null;
    var decoded;
    try {
      decoded = decodeURIComponent(p);
    } catch (e) {
      return null;
    }
    if (decoded === p) break;
    p = decoded;
    if (round === 7 && /%[0-9A-Fa-f]{2}/.test(p)) return null;
  }
  if (/[\u0000-\u001f\u007f]/.test(p)) return null;
  p = p.split('?')[0].split('#')[0];
  // Homoglyph: NFKC melipat fullwidth/kompatibilitas (termasuk slash,
  // titik, semicolon fullwidth) ke ASCII; café tetap café, bukan deny.
  if (typeof p.normalize === 'function') p = p.normalize('NFKC');
  // Buang karakter format Cf (zero-width, bidi, BOM, soft hyphen, dll)
  // dan variation selector supaya adm<ZWSP>in tidak lolos.
  p = p.replace(/[\u00ad\u034f\u061c\u180e\u200b-\u200f\u202a-\u202e\u2060-\u2064\u2066-\u206f\ufe00-\ufe0f\ufeff\ufff9-\ufffb]/g, '');
  // Varian slash/titik/semicolon/hyphen non-ASCII -> ASCII.
  p = p.replace(/[\u2044\u2215\u29f5\u29f8\u29f9\ufe68\uff3c]/g, '/');
  p = p.replace(/[\u3002\u2024\ufe52\uff0e]/g, '.');
  p = p.replace(/[\u037e\u061b\ufe54\uff1b]/g, ';');
  p = p.replace(/[\u2010-\u2015\u2212\ufe58\ufe63\uff0d]/g, '-');
  p = p.replace(/\\/g, '/').toLowerCase();
  p = p.replace(/[\u0131\u017f\u0251\u03b1-\u03c9\u03f2\u0430\u0432\u0435\u043a\u043c\u043d\u043e\u0440\u0441\u0442\u0445\u0443\u0454\u0455\u0456\u0458\u04bb\u0501]/g,
    function (ch) { return CONFUSABLES[ch] || ch; });
  var rawSegments = p.split('/');
  var segments = [];
  for (var i = 0; i < rawSegments.length; i++) {
    var seg = rawSegments[i].split(';')[0];
    seg = seg.replace(/^\s+|\s+$/g, '');
    if (seg === '' || seg === '.') continue;
    if (seg === '..') {
      segments.pop();
      continue;
    }
    seg = seg.replace(/\.+$/, '');
    if (seg === '') continue;
    segments.push(seg);
  }
  var out = '/' + segments.join('/');
  if (segments.length && p.slice(-1) === '/') out += '/';
  return out;
}

/**
 * Mengembalikan path terlarang yang cocok, 'malformed-path' bila path
 * tidak bisa dinormalisasi (fail-closed), atau null bila publik.
 * Pencocokan segmen persis di posisi mana pun: /open-source dan
 * /pairing-guide lolos, /en/admin dan /open/abc ditolak.
 */
function isDeniedPath(pathname) {
  var p = normalizePath(pathname);
  if (p === null) return 'malformed-path';
  var segments = p.split('/');
  for (var i = 0; i < segments.length; i++) {
    if (segments[i] && DENY_SEGMENTS[segments[i]]) {
      return DENY_SEGMENTS[segments[i]];
    }
  }
  return null;
}

function truthySignal(v) {
  if (v === true || v === 1) return true;
  if (typeof v === 'string') {
    var s = v.replace(/^\s+|\s+$/g, '').toLowerCase();
    return s === '1' || s === 'true' || s === 'yes' || s === 'on';
  }
  return false;
}

function normalizeHostname(hostname) {
  var host = String(hostname == null ? '' : hostname)
    .replace(/^\s+|\s+$/g, '').toLowerCase();
  if (host.charAt(0) === '[') {
    var close = host.indexOf(']');
    if (close !== -1) host = host.slice(1, close);
  } else if (host.indexOf(':') !== -1 && host.indexOf('::') === -1) {
    host = host.split(':')[0];
  }
  host = host.split('%')[0]; // buang zone id IPv6, mis. fe80::1%25en0
  host = host.replace(/\.+$/, '');
  return host;
}

function isNonPublicIpv4(a, b) {
  return a === 0 || a === 10 || a === 127 ||
    (a === 172 && b >= 16 && b <= 31) ||
    (a === 192 && b === 168) ||
    (a === 169 && b === 254) ||
    (a === 100 && b >= 64 && b <= 127);
}

function isNonPublicIpv6(host) {
  if (host.indexOf(':') === -1) return false;
  var halves = host.split('::');
  if (halves.length > 2) return true; // bentuk rusak: fail-closed
  var head = halves[0] ? halves[0].split(':') : [];
  var tail = halves.length === 2 && halves[1] ? halves[1].split(':') : [];
  // Ekor dotted-quad (mis. ::ffff:127.0.0.1) jadi dua grup heksa.
  var lastParts = (tail.length ? tail : head);
  var last = lastParts[lastParts.length - 1] || '';
  if (last.indexOf('.') !== -1) {
    var quad = last.split('.');
    if (quad.length !== 4) return true;
    var nums = [];
    for (var q = 0; q < 4; q++) {
      if (!/^[0-9]{1,3}$/.test(quad[q])) return true;
      nums.push(parseInt(quad[q], 10));
    }
    lastParts[lastParts.length - 1] =
      ((nums[0] << 8) | nums[1]).toString(16);
    lastParts.push(((nums[2] << 8) | nums[3]).toString(16));
  }
  var groups = head.concat(tail);
  if (halves.length === 2) {
    var missing = 8 - groups.length;
    if (missing < 0) return true;
    var zeros = [];
    for (var z = 0; z < missing; z++) zeros.push('0');
    groups = head.concat(zeros, tail);
  }
  if (groups.length !== 8) return true;
  var values = [];
  for (var i = 0; i < 8; i++) {
    if (!/^[0-9a-f]{1,4}$/.test(groups[i])) return true;
    values.push(parseInt(groups[i], 16));
  }
  var allZero = values.every(function (v) { return v === 0; });
  if (allZero) return true; // ::
  var loopback = values.slice(0, 7).every(function (v) { return v === 0; }) &&
    values[7] === 1;
  if (loopback) return true; // ::1
  // IPv4-mapped ::ffff:a.b.c.d termasuk bentuk heksa ::ffff:7f00:1.
  var mapped = values.slice(0, 5).every(function (v) { return v === 0; }) &&
    values[5] === 0xffff;
  if (mapped) return isNonPublicIpv4(values[6] >> 8, values[6] & 255) ||
    (values[6] === 0 && values[7] === 0);
  if ((values[0] & 0xffc0) === 0xfe80) return true; // fe80::/10 link-local
  if ((values[0] & 0xfe00) === 0xfc00) return true; // fc00::/7 unique-local
  return false;
}

/**
 * Hostname non-publik fail-closed: kosong, localhost, loopback,
 * IP privat LAN (10/8, 172.16/12, 192.168/16), link-local, dan
 * bentuk IPv6/mapped-nya semua ditolak.
 */
function isLocalHost(hostname) {
  var host = normalizeHostname(hostname);
  if (!host) return true;
  if (host === 'localhost' || host.slice(-10) === '.localhost') return true;
  if (host.indexOf(':') !== -1) return isNonPublicIpv6(host);
  if (/^(?:0x[0-9a-f]+|[0-9]+)$/.test(host)) return true;
  var m = /^([0-9]{1,3})\.([0-9]{1,3})\.[0-9]{1,3}\.[0-9]{1,3}$/.exec(host);
  if (m) return isNonPublicIpv4(parseInt(m[1], 10), parseInt(m[2], 10));
  return false;
}

function isPreview(input) {
  if (!input) return false;
  if (truthySignal(input.isPreview)) return true;
  if (truthySignal(input.environment)) return true;
  if (typeof input.environment === 'string') {
    var env = input.environment.replace(/^\s+|\s+$/g, '').toLowerCase();
    if (env === 'preview' || env === 'development' || env === 'dev' ||
        env === 'local' || env === 'staging' || env === 'test') return true;
  }
  var host = normalizeHostname(input.hostname);
  if (isLocalHost(host)) return true;
  // URL preview Vercel: <project>-git-<branch>-<scope>.vercel.app atau
  // <project>-<hash>-<scope>.vercel.app (titik ekor hostname sudah
  // dibuang); production hutatsu.vercel.app lolos.
  if (host && host !== 'hutatsu.vercel.app' &&
      host.slice(-11) === '.vercel.app') return true;
  return false;
}

/** noindex dari boolean/angka/string sinyal atau isi meta robots. */
function isNoindexSignal(v) {
  if (truthySignal(v)) return true;
  if (typeof v === 'string') {
    var tokens = v.toLowerCase().split(/[\s,;]+/);
    for (var i = 0; i < tokens.length; i++) {
      if (tokens[i] === 'noindex' || tokens[i] === 'none') return true;
    }
  }
  return false;
}

/**
 * Laju sampling fail-closed: NaN/Infinity/-Infinity/string tak valid
 * menjadi 0 (Speed Insights mati), bukan kembali ke bawaan.
 */
function clampSampleRate(v) {
  var n;
  if (typeof v === 'number') n = v;
  else if (typeof v === 'string' && v.replace(/^\s+|\s+$/g, '') !== '') n = Number(v);
  else n = NaN;
  if (!isFinite(n)) return 0;
  if (n <= 0) return 0;
  if (n > 1) return 1;
  return n;
}

/**
 * Keputusan murni. input: {pathname, hostname, environment, isPreview,
 * noindex, robots, doNotTrack, msDoNotTrack, windowDoNotTrack,
 * globalPrivacyControl, sampleRate}
 * -> {loadAnalytics, loadSpeedInsights, sampleRate, reason}
 * Path kosong/hilang/malformed ditolak (fail-closed).
 */
function decide(input) {
  input = (input && typeof input === 'object') ? input : {};
  var sampleRate = clampSampleRate(
    input.sampleRate === undefined ? DEFAULT_SAMPLE_RATE : input.sampleRate);
  function deny(reason) {
    return { loadAnalytics: false, loadSpeedInsights: false, sampleRate: sampleRate, reason: reason };
  }
  if (typeof input.pathname !== 'string' ||
      input.pathname.replace(/^\s+|\s+$/g, '') === '') {
    return deny('missing-path');
  }
  var denied = isDeniedPath(input.pathname);
  if (denied) return deny('denied-path:' + denied);
  if (typeof input.hostname !== 'string' ||
      input.hostname.replace(/^\s+|\s+$/g, '') === '') {
    return deny('missing-hostname');
  }
  if (isLocalHost(input.hostname)) return deny('localhost');
  if (isPreview(input)) return deny('preview');
  if (isNoindexSignal(input.noindex) || isNoindexSignal(input.robots) ||
      isNoindexSignal(input.metaRobots)) return deny('noindex');
  if (truthySignal(input.doNotTrack) || truthySignal(input.msDoNotTrack) ||
      truthySignal(input.windowDoNotTrack)) return deny('do-not-track');
  if (truthySignal(input.globalPrivacyControl)) return deny('global-privacy-control');
  return {
    loadAnalytics: true,
    loadSpeedInsights: sampleRate > 0,
    sampleRate: sampleRate,
    reason: 'public',
  };
}

/** Undian sampling sekali: nilai acak [0,1) dari pemanggil. NaN = tidak. */
function shouldSample(randomValue, sampleRate) {
  var rate = clampSampleRate(sampleRate);
  if (rate <= 0) return false;
  if (typeof randomValue !== 'number' || !isFinite(randomValue)) return false;
  if (randomValue < 0 || randomValue >= 1) return false;
  return randomValue < rate;
}

function robotsContents(doc) {
  var contents = [];
  // robots DAN googlebot: noindex khusus googlebot tetap menolak.
  var names = ['robots', 'googlebot'];
  for (var n = 0; n < names.length; n++) {
    var metas = null;
    if (doc.querySelectorAll) {
      try {
        metas = doc.querySelectorAll('meta[name="' + names[n] + '" i]');
      } catch (e) {
        metas = null;
      }
      if (!metas || !metas.length) {
        try {
          metas = doc.querySelectorAll('meta[name="' + names[n] + '"]');
        } catch (e2) {
          metas = null;
        }
      }
    }
    if (metas && metas.length) {
      for (var i = 0; i < metas.length; i++) {
        var meta = metas[i];
        var content = '';
        if (meta && meta.getAttribute) {
          content = meta.getAttribute('content') || '';
        } else if (meta && typeof meta.content === 'string') {
          content = meta.content;
        }
        contents.push(String(content));
      }
      continue;
    }
    if (doc.querySelector) {
      var single = null;
      try {
        single = doc.querySelector('meta[name="' + names[n] + '"]');
      } catch (e3) {
        single = null;
      }
      if (single && single.getAttribute) {
        contents.push(String(single.getAttribute('content') || ''));
      }
    }
  }
  return contents;
}

function scriptAlreadyInDom(doc, id, kind) {
  if (doc.getElementById && doc.getElementById(id)) return true;
  if (doc.querySelector) {
    try {
      if (doc.querySelector('script[data-hutatsu-obs="' + kind + '"]')) return true;
    } catch (e) { /* penanda dataset di bawah tetap diperiksa */ }
  }
  var head = doc.head;
  var children = head && (head.children || head.childNodes);
  if (children) {
    for (var i = 0; i < children.length; i++) {
      var child = children[i];
      if (!child) continue;
      if (child.id === id) return true;
      if (child.dataset && child.dataset.hutatsuObs === kind) return true;
      if (child.getAttribute &&
          child.getAttribute('data-hutatsu-obs') === kind) return true;
    }
  }
  return false;
}

/* Glue browser: hanya berjalan bila window/document ada (bukan di Node/test). */
function loadInBrowser(win, options) {
  options = options || {};
  if (!win || !win.document) return decide({});
  var doc = win.document;
  var nav = win.navigator || {};
  var robots = robotsContents(doc);
  var noindex = false;
  for (var i = 0; i < robots.length; i++) {
    if (isNoindexSignal(robots[i])) noindex = true;
  }
  var decision = decide({
    pathname: win.location && win.location.pathname,
    hostname: win.location && win.location.hostname,
    environment: options.environment,
    isPreview: options.isPreview,
    noindex: noindex,
    doNotTrack: nav.doNotTrack,
    msDoNotTrack: nav.msDoNotTrack,
    windowDoNotTrack: win.doNotTrack,
    globalPrivacyControl: nav.globalPrivacyControl,
    sampleRate: options.sampleRate,
  });
  if (!decision.loadAnalytics && !decision.loadSpeedInsights) return decision;

  // Idempoten: penanda di window + id/dataset skrip di DOM. Panggilan
  // ganda menghasilkan total maksimal 2 skrip dan tidak mengundi ulang.
  var state = null;
  try {
    if (!win.__hutatsuObsState || typeof win.__hutatsuObsState !== 'object') {
      win.__hutatsuObsState = {};
    }
    state = win.__hutatsuObsState;
  } catch (e) {
    state = null;
  }
  var rootDataset = null;
  try {
    rootDataset = doc.documentElement && doc.documentElement.dataset;
  } catch (e2) {
    rootDataset = null;
  }

  var injectFailed = false;
  function inject(kind, src) {
    var id = 'hutatsu-obs-' + kind;
    try {
      if (state && state[kind]) return false;
      if (scriptAlreadyInDom(doc, id, kind)) {
        if (state) state[kind] = true;
        return false;
      }
      var s = doc.createElement('script');
      s.id = id;
      s.defer = true;
      s.src = src;
      if (s.dataset) s.dataset.hutatsuObs = kind;
      if (s.setAttribute) {
        s.setAttribute('id', id);
        s.setAttribute('data-hutatsu-obs', kind);
      }
      var parent = doc.head || doc.documentElement || doc.body;
      parent.appendChild(s);
    } catch (e) {
      // appendChild/createElement melempar: fail-closed, jangan
      // propagasikan dan jangan tandai berhasil.
      injectFailed = true;
      return false;
    }
    if (state) state[kind] = true;
    return true;
  }

  if (decision.loadAnalytics) inject('analytics', '/_vercel/insights/script.js');
  if (injectFailed) {
    return {
      loadAnalytics: false, loadSpeedInsights: false,
      sampleRate: decision.sampleRate, reason: 'inject-failed',
    };
  }
  if (decision.loadSpeedInsights) {
    var attempted = (state && state.speedInsightsAttempted) ||
      (rootDataset && rootDataset.hutatsuObsSpeedAttempted === '1');
    if (!attempted) {
      if (state) state.speedInsightsAttempted = true;
      if (rootDataset) {
        try { rootDataset.hutatsuObsSpeedAttempted = '1'; } catch (e3) { /* abaikan */ }
      }
      // Sampling sekali saja di sini; tanpa atribut sampling tambahan.
      if (shouldSample(Math.random(), decision.sampleRate)) {
        inject('speed-insights', '/_vercel/speed-insights/script.js');
      }
    }
  }
  if (injectFailed) {
    return {
      loadAnalytics: false, loadSpeedInsights: false,
      sampleRate: decision.sampleRate, reason: 'inject-failed',
    };
  }
  return decision;
}

if (typeof window !== 'undefined' && typeof document !== 'undefined') {
  loadInBrowser(window, window.__HUTATSU_OBS__ || {});
}

if (typeof module !== 'undefined' && module.exports) {
  module.exports = {
    DENY_PATHS: DENY_PATHS,
    DEFAULT_SAMPLE_RATE: DEFAULT_SAMPLE_RATE,
    normalizePath: normalizePath,
    isDeniedPath: isDeniedPath,
    isPreview: isPreview,
    isLocalHost: isLocalHost,
    truthySignal: truthySignal,
    isNoindexSignal: isNoindexSignal,
    clampSampleRate: clampSampleRate,
    decide: decide,
    shouldSample: shouldSample,
    loadInBrowser: loadInBrowser,
  };
}
