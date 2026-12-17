'use strict';
/**
 * Guard murni Vercel Web Analytics + Speed Insights (V6).
 *
 * Aturan: hanya path publik. Dilarang keras di halaman auth/admin/api
 * (token di URL reset/confirm/pair tidak boleh bocor lewat analytics),
 * di preview deployment, dan di halaman noindex. Hormati Do Not Track
 * dan Global Privacy Control. Tanpa cookie: guard ini tidak pernah
 * menulis cookie/storage apa pun.
 *
 * Pasang HANYA sesudah owner mengaktifkan Analytics + Speed Insights
 * di dashboard Vercel dan CSP/privasi diperbarui (lihat README.md).
 */
var DENY_PATHS = ['/reset-password', '/confirm-email', '/pair', '/admin', '/api/'];
var DEFAULT_SAMPLE_RATE = 0.5; // Speed Insights Hobby 10rb/30 hari: sampling <1 hemat kuota.

function normalizePath(pathname) {
  var p = String(pathname == null ? '/' : pathname).split('?')[0].split('#')[0].toLowerCase();
  if (p.charAt(0) !== '/') p = '/' + p;
  return p;
}

function isDeniedPath(pathname) {
  var p = normalizePath(pathname);
  for (var i = 0; i < DENY_PATHS.length; i++) {
    var deny = DENY_PATHS[i];
    if (deny.slice(-1) === '/') {
      if (p === deny.slice(0, -1) || p.indexOf(deny) === 0) return deny;
    } else if (p === deny || p.indexOf(deny + '/') === 0) {
      return deny;
    }
  }
  return null;
}

function isPreview(input) {
  if (!input) return false;
  if (input.isPreview === true || input.environment === 'preview') return true;
  var host = String(input.hostname || '').toLowerCase();
  // URL preview Vercel berbentuk <project>-git-<branch>-<scope>.vercel.app
  // atau <project>-<hash>-<scope>.vercel.app; production hutatsu.vercel.app lolos.
  if (host && host !== 'hutatsu.vercel.app' && host.slice(-11) === '.vercel.app') return true;
  return false;
}

function truthySignal(v) {
  return v === true || v === 1 || v === '1' || v === 'yes' || v === 'true';
}

function clampSampleRate(v) {
  var n = typeof v === 'number' ? v : parseFloat(v);
  if (!isFinite(n)) return DEFAULT_SAMPLE_RATE;
  if (n <= 0) return 0;
  if (n > 1) return 1;
  return n;
}

/**
 * Keputusan murni. input: {pathname, hostname, environment, isPreview,
 * noindex, doNotTrack, globalPrivacyControl, sampleRate}
 * -> {loadAnalytics, loadSpeedInsights, sampleRate, reason}
 */
function decide(input) {
  input = input || {};
  var sampleRate = clampSampleRate(
    input.sampleRate === undefined ? DEFAULT_SAMPLE_RATE : input.sampleRate);
  function deny(reason) {
    return { loadAnalytics: false, loadSpeedInsights: false, sampleRate: sampleRate, reason: reason };
  }
  var denied = isDeniedPath(input.pathname);
  if (denied) return deny('denied-path:' + denied);
  if (isPreview(input)) return deny('preview');
  if (input.noindex === true) return deny('noindex');
  if (truthySignal(input.doNotTrack)) return deny('do-not-track');
  if (truthySignal(input.globalPrivacyControl)) return deny('global-privacy-control');
  return {
    loadAnalytics: true,
    loadSpeedInsights: sampleRate > 0,
    sampleRate: sampleRate,
    reason: 'public',
  };
}

/** Sampling deterministik dari nilai acak [0,1) yang disuntikkan pemanggil. */
function shouldSample(randomValue, sampleRate) {
  var rate = clampSampleRate(sampleRate);
  if (rate <= 0) return false;
  if (rate >= 1) return true;
  return typeof randomValue === 'number' && randomValue >= 0 && randomValue < rate;
}

/* Glue browser: hanya berjalan bila window/document ada (bukan di Node/test). */
function loadInBrowser(win, options) {
  options = options || {};
  var doc = win.document;
  var nav = win.navigator || {};
  var meta = doc.querySelector ? doc.querySelector('meta[name="robots"]') : null;
  var robots = meta && meta.getAttribute ? String(meta.getAttribute('content') || '') : '';
  var decision = decide({
    pathname: win.location && win.location.pathname,
    hostname: win.location && win.location.hostname,
    environment: options.environment,
    isPreview: options.isPreview,
    noindex: /noindex/i.test(robots),
    doNotTrack: nav.doNotTrack,
    globalPrivacyControl: nav.globalPrivacyControl,
    sampleRate: options.sampleRate,
  });
  if (!decision.loadAnalytics && !decision.loadSpeedInsights) return decision;
  function inject(src, attrs) {
    var s = doc.createElement('script');
    s.defer = true;
    s.src = src;
    if (attrs) for (var k in attrs) s.setAttribute(k, attrs[k]);
    doc.head.appendChild(s);
  }
  if (decision.loadAnalytics) inject('/_vercel/insights/script.js');
  if (decision.loadSpeedInsights && shouldSample(Math.random(), decision.sampleRate)) {
    inject('/_vercel/speed-insights/script.js',
      { 'data-sample-rate': String(decision.sampleRate) });
  }
  return decision;
}

if (typeof window !== 'undefined' && typeof document !== 'undefined') {
  loadInBrowser(window, (typeof window !== 'undefined' && window.__HUTATSU_OBS__) || {});
}

if (typeof module !== 'undefined' && module.exports) {
  module.exports = {
    DENY_PATHS: DENY_PATHS,
    DEFAULT_SAMPLE_RATE: DEFAULT_SAMPLE_RATE,
    normalizePath: normalizePath,
    isDeniedPath: isDeniedPath,
    isPreview: isPreview,
    clampSampleRate: clampSampleRate,
    decide: decide,
    shouldSample: shouldSample,
    loadInBrowser: loadInBrowser,
  };
}
