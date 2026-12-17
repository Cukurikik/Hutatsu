'use strict';
const test = require('node:test');
const assert = require('node:assert');
const guard = require('../analytics-guard.js');

const PROD = 'hutatsu.vercel.app';

function fakeWin(metaContents, navExtra, winExtra, locationExtra) {
  const children = [];
  const byName = Array.isArray(metaContents)
    ? { robots: metaContents }
    : (metaContents || {});
  const metasFor = (name) => (byName[name] || []).map((c) => ({
    getAttribute: (k) => (k === 'content' ? c : null),
  }));
  const metas = metasFor('robots');
  const doc = {
    head: { children, appendChild(s) { children.push(s); } },
    documentElement: { dataset: {} },
    createElement() {
      return {
        dataset: {}, attrs: {},
        setAttribute(k, v) { this.attrs[k] = v; },
      };
    },
    querySelectorAll(sel) {
      const m = /meta\[name="([^"]+)"/.exec(sel || '');
      return m ? metasFor(m[1].toLowerCase()) : metas;
    },
    querySelector(sel) {
      const m = /data-hutatsu-obs="([^"]+)"/.exec(sel || '');
      if (m) {
        return children.find(
          (s) => s.dataset && s.dataset.hutatsuObs === m[1]) || null;
      }
      const mm = /meta\[name="([^"]+)"/.exec(sel || '');
      if (mm) return metasFor(mm[1].toLowerCase())[0] || null;
      return metas[0] || null;
    },
    getElementById(id) { return children.find((s) => s.id === id) || null; },
  };
  const win = {
    document: doc,
    navigator: Object.assign({}, navExtra || {}),
    location: Object.assign(
      { pathname: '/', hostname: PROD }, locationExtra || {}),
  };
  Object.assign(win, winExtra || {});
  return { win, children };
}

test('path publik lolos', () => {
  for (const p of ['/', '/en/', '/privacy/', '/download/',
    '/pairing-guide', '/open-source', '/settings-guide', '/auth-guide',
    '/administrator', '/apiary', '/opening', '/login-help']) {
    const d = guard.decide({ pathname: p, hostname: PROD });
    assert.strictEqual(d.loadAnalytics, true, p);
    assert.strictEqual(d.loadSpeedInsights, true, p);
    assert.ok(d.sampleRate < 1 && d.sampleRate > 0);
  }
});

test('path sensitif ditolak termasuk subpath dan kapital', () => {
  for (const p of ['/reset-password', '/reset-password/', '/confirm-email?x=1',
    '/pair', '/pair/abc', '/admin', '/admin/users', '/api', '/api/',
    '/api/health', '/API/Health', '/Reset-Password',
    '/auth', '/auth/callback', '/login', '/login/2fa',
    '/forgot-password', '/verify-email', '/verify-email/abc',
    '/tv-connect', '/tv-connect/x', '/open', '/open/abc',
    '/settings', '/settings/profile', '/en/admin', '/en/login']) {
    const d = guard.decide({ pathname: p, hostname: PROD });
    assert.strictEqual(d.loadAnalytics, false, p);
    assert.strictEqual(d.loadSpeedInsights, false, p);
  }
});

test('bypass normalisasi ditolak (H1)', () => {
  for (const p of ['//reset-password', '/%72eset-password', '//admin',
    '/%61dmin', '/admin%2fusers', '//api/health', '/%61pi/health',
    '/pair%2fabc', '/reset-password.', '/reset-password;',
    '/reset-password;x=1', '///admin', '/admin//users',
    '\\admin', '/admin\\users', '/%5cadmin', '/./admin',
    '/x/../admin', '/admin/./users', '/%2e%2e/admin',
    '/admin;foo/users', '/admin./users', '/login.', '/settings;',
    '/%252fadmin', '/admin%252fusers', '/%2525252fadmin',
    '/auth%2fcallback', '/open%2fabc', ' /admin ', '/admin ',
    '/reset-password%3ftoken', '/pair%23abc']) {
    const d = guard.decide({ pathname: p, hostname: PROD });
    assert.strictEqual(d.loadAnalytics, false, p);
    assert.strictEqual(d.loadSpeedInsights, false, p);
  }
});

test('persen malformed ditolak fail-closed', () => {
  for (const p of ['/reset-password%', '/reset-password%zz', '/%ff',
    '/admin%2', '/%2', '/download/%zz']) {
    assert.strictEqual(guard.normalizePath(p), null, p);
    assert.strictEqual(
      guard.decide({ pathname: p, hostname: PROD }).loadAnalytics,
      false, p);
  }
  assert.strictEqual(guard.normalizePath('//download//'), '/download/');
  assert.strictEqual(guard.normalizePath('/en/./download/'), '/en/download/');
});

test('decide kosong / pathname kosong ditolak fail-closed', () => {
  for (const input of [{}, undefined, null,
    { pathname: '' }, { pathname: '   ' }, { pathname: null },
    { pathname: 42 }, { hostname: PROD }]) {
    const d = guard.decide(input);
    assert.strictEqual(d.loadAnalytics, false, JSON.stringify(input));
    assert.strictEqual(d.loadSpeedInsights, false, JSON.stringify(input));
  }
});

test('preview varian string/kapital/1 dan titik ekor ditolak', () => {
  for (const input of [
    { isPreview: true }, { isPreview: 1 }, { isPreview: '1' },
    { isPreview: 'true' }, { isPreview: 'TRUE' }, { isPreview: 'yes' },
    { isPreview: 'on' }, { environment: 'preview' },
    { environment: 'Preview' }, { environment: ' PREVIEW ' },
    { environment: 1 }, { environment: 'development' },
    { hostname: 'hutatsu-git-x-scope.vercel.app' },
    { hostname: 'hutatsu-git-x-scope.vercel.app.' },
    { hostname: 'HUTATSU-GIT-X-SCOPE.VERCEL.APP.' },
    { hostname: 'hutatsu-abc123-scope.vercel.app.' },
  ]) {
    const d = guard.decide(Object.assign({ pathname: '/' }, input));
    assert.strictEqual(d.loadAnalytics, false, JSON.stringify(input));
  }
  assert.strictEqual(guard.decide(
    { pathname: '/', hostname: 'hutatsu.vercel.app.' }).loadAnalytics, true);
  assert.strictEqual(guard.decide(
    { pathname: '/', hostname: PROD, environment: 'production' })
    .loadAnalytics, true);
});

test('localhost dan loopback ditolak', () => {
  for (const hostname of ['localhost', 'localhost.', 'sub.localhost',
    '127.0.0.1', '127.0.0.1.', '127.1.2.3', '[::1]', '::1', '0.0.0.0',
    '', '   ', '::', '[::]', '::ffff:7f00:1', '::ffff:7f00:0001',
    '::ffff:127.0.0.1', '0:0:0:0:0:ffff:7f00:1', '::ffff:0a00:0001',
    '::ffff:c0a8:0101', '10.0.0.5', '10.255.255.1', '172.16.0.1',
    '172.31.255.1', '192.168.0.1', '192.168.1.20', '169.254.1.1',
    'fe80::1', 'fe80::1%25en0', '[fe80::1]', 'febf::1', 'fd00::1']) {
    const d = guard.decide({ pathname: '/', hostname });
    assert.strictEqual(d.loadAnalytics, false, hostname);
    assert.strictEqual(guard.isPreview({ hostname }), true, hostname);
  }
  // Hostname kosong/hilang fail-closed, IP publik tetap lolos.
  assert.strictEqual(guard.decide({ pathname: '/' }).loadAnalytics, false);
  assert.strictEqual(guard.decide(
    { pathname: '/', hostname: '' }).reason, 'missing-hostname');
  for (const hostname of ['172.32.0.1', '192.169.0.1', '8.8.8.8',
    '2606:4700::1', '::ffff:808:808']) {
    assert.strictEqual(guard.decide(
      { pathname: '/', hostname }).loadAnalytics, true, hostname);
  }
});

test('noindex varian string/1/none ditolak', () => {
  for (const v of [true, 1, '1', 'true', 'TRUE', 'yes', 'on',
    'noindex', 'none', 'noindex, nofollow', ' NONE ', 'nofollow,none']) {
    assert.strictEqual(
      guard.decide({ pathname: '/', hostname: PROD, noindex: v }).loadAnalytics,
      false, JSON.stringify(v));
  }
  for (const v of [false, 0, '0', 'false', 'index,follow', '']) {
    assert.strictEqual(
      guard.decide({ pathname: '/', hostname: PROD, noindex: v }).loadAnalytics,
      true, JSON.stringify(v));
  }
  assert.strictEqual(guard.decide(
    { pathname: '/', hostname: PROD, robots: 'none' }).loadAnalytics, false);
});

test('semua meta robots diperiksa, bukan hanya yang pertama', () => {
  for (const metas of [['noindex'], ['index,follow', 'none'],
    ['index,follow', 'noindex, nofollow'], ['NONE']]) {
    const { win, children } = fakeWin(metas);
    guard.loadInBrowser(win, { sampleRate: 1 });
    assert.strictEqual(children.length, 0, metas.join('|'));
  }
  const ok = fakeWin(['index,follow']);
  guard.loadInBrowser(ok.win, { sampleRate: 1 });
  assert.strictEqual(ok.children.length, 2);
});

test('Do Not Track varian dan alias dihormati', () => {
  for (const v of ['1', ' 1', 'Yes', 'TRUE', 'on', 'yes', true, 1]) {
    for (const key of ['doNotTrack', 'msDoNotTrack', 'windowDoNotTrack']) {
      const input = { pathname: '/', hostname: PROD };
      input[key] = v;
      assert.strictEqual(guard.decide(input).loadAnalytics, false,
        key + '=' + JSON.stringify(v));
    }
  }
  assert.strictEqual(guard.decide(
    { pathname: '/', hostname: PROD, globalPrivacyControl: true })
    .loadAnalytics, false);
  assert.strictEqual(guard.decide(
    { pathname: '/', hostname: PROD, doNotTrack: '0' }).loadAnalytics, true);
  const a = fakeWin([], { msDoNotTrack: '1' });
  guard.loadInBrowser(a.win, { sampleRate: 1 });
  assert.strictEqual(a.children.length, 0);
  const b = fakeWin([], {}, { doNotTrack: 'yes' });
  guard.loadInBrowser(b.win, { sampleRate: 1 });
  assert.strictEqual(b.children.length, 0);
  const c = fakeWin([], { doNotTrack: ' 1' });
  guard.loadInBrowser(c.win, { sampleRate: 1 });
  assert.strictEqual(c.children.length, 0);
});

test('sampleRate dapat diatur, di-clamp, tak hingga jadi 0', () => {
  assert.strictEqual(guard.decide({ pathname: '/', hostname: PROD, sampleRate: 0.25 }).sampleRate, 0.25);
  assert.strictEqual(guard.decide({ pathname: '/', hostname: PROD, sampleRate: 5 }).sampleRate, 1);
  const off = guard.decide({ pathname: '/', hostname: PROD, sampleRate: 0 });
  assert.strictEqual(off.loadSpeedInsights, false);
  assert.strictEqual(off.loadAnalytics, true);
  for (const v of [NaN, Infinity, -Infinity, 'NaN', 'Infinity',
    '-Infinity', 'bukan-angka', null]) {
    const d = guard.decide({ pathname: '/', hostname: PROD, sampleRate: v });
    assert.strictEqual(d.sampleRate, 0, String(v));
    assert.strictEqual(d.loadSpeedInsights, false, String(v));
    assert.strictEqual(guard.clampSampleRate(v), 0, String(v));
  }
  assert.strictEqual(guard.shouldSample(0.1, 0.5), true);
  assert.strictEqual(guard.shouldSample(0.9, 0.5), false);
  assert.strictEqual(guard.shouldSample(0.9, 1), true);
  assert.strictEqual(guard.shouldSample(0.1, 0), false);
  assert.strictEqual(guard.shouldSample(NaN, 0.5), false);
  assert.strictEqual(guard.shouldSample(0.1, NaN), false);
  assert.strictEqual(guard.shouldSample(NaN, 1), false);
  assert.strictEqual(guard.shouldSample(Infinity, 1), false);
  assert.strictEqual(guard.shouldSample(0.1, Infinity), false);
});

test('injeksi idempoten: panggilan ganda total 2 skrip berpenanda', () => {
  const { win, children } = fakeWin(['index,follow']);
  guard.loadInBrowser(win, { sampleRate: 1 });
  guard.loadInBrowser(win, { sampleRate: 1 });
  guard.loadInBrowser(win, { sampleRate: 1 });
  assert.strictEqual(children.length, 2);
  const kinds = children.map((s) => s.dataset.hutatsuObs).sort();
  assert.deepStrictEqual(kinds, ['analytics', 'speed-insights']);
  for (const s of children) {
    assert.ok(s.id.indexOf('hutatsu-obs-') === 0, s.id);
    assert.strictEqual(s.attrs['data-hutatsu-obs'], s.dataset.hutatsuObs);
    // Sampling sekali: tanpa atribut sampling tambahan di skrip.
    assert.ok(!('data-sample-rate' in s.attrs));
  }
  assert.deepStrictEqual(children.map((s) => s.src).sort(), [
    '/_vercel/insights/script.js',
    '/_vercel/speed-insights/script.js',
  ]);
});

test('sampling sekali: panggilan kedua tidak mengundi ulang', () => {
  const seq = [0.9, 0.1];
  const realRandom = Math.random;
  Math.random = () => (seq.length ? seq.shift() : 0.1);
  try {
    const { win, children } = fakeWin([]);
    guard.loadInBrowser(win, { sampleRate: 0.5 });
    guard.loadInBrowser(win, { sampleRate: 0.5 });
    assert.strictEqual(children.length, 1);
    assert.strictEqual(children[0].dataset.hutatsuObs, 'analytics');
  } finally {
    Math.random = realRandom;
  }
});

test('loadInBrowser menolak path sensitif dan preview', () => {
  const a = fakeWin([], {}, {}, { pathname: '//admin' });
  guard.loadInBrowser(a.win, { sampleRate: 1 });
  assert.strictEqual(a.children.length, 0);
  const b = fakeWin([], {}, {}, { hostname: 'localhost' });
  guard.loadInBrowser(b.win, { sampleRate: 1 });
  assert.strictEqual(b.children.length, 0);
  const c = fakeWin([], {}, {}, { pathname: '/open-source' });
  guard.loadInBrowser(c.win, { sampleRate: 1 });
  assert.strictEqual(c.children.length, 2);
});

test('homoglyph Cyrillic/Greek/fullwidth/zero-width ditolak', () => {
  for (const p of ['/\u0430dmin', '/\u03b1dmin', '/\uff41\uff44\uff4d\uff49\uff4e',
    '\uff0fadmin', '/admin\uff0fusers', '/adm\u200bin', '/adm\ufeffin',
    '/admin\uff1bx=1', '/admin\u3002', '/login\uff0e', '/\u03bfpen',
    '/\u0440\u0430ir', '/s\u0435ttings', '/\u0455ettings',
    '/reset\u2011password', '/admin\u2044users']) {
    const d = guard.decide({ pathname: p, hostname: PROD });
    assert.strictEqual(d.loadAnalytics, false, JSON.stringify(p));
    assert.strictEqual(d.loadSpeedInsights, false, JSON.stringify(p));
  }
  // café (NFKC tetap café) dan path publik lain tetap lolos.
  for (const p of ['/caf\u00e9/', '/cafe\u0301/', '/download/']) {
    assert.strictEqual(guard.decide(
      { pathname: p, hostname: PROD }).loadAnalytics, true, p);
  }
  assert.strictEqual(guard.normalizePath('/caf\u00e9/'), '/caf\u00e9/');
});

test('meta googlebot noindex ditolak', () => {
  for (const metas of [{ googlebot: ['noindex'] },
    { robots: ['index,follow'], googlebot: ['none'] },
    { googlebot: ['index,follow', 'noindex, nofollow'] }]) {
    const { win, children } = fakeWin(metas);
    guard.loadInBrowser(win, { sampleRate: 1 });
    assert.strictEqual(children.length, 0, JSON.stringify(metas));
  }
  const ok = fakeWin({ robots: ['index,follow'], googlebot: ['index'] });
  guard.loadInBrowser(ok.win, { sampleRate: 1 });
  assert.strictEqual(ok.children.length, 2);
});

test('appendChild melempar ditangkap fail-closed', () => {
  const { win, children } = fakeWin(['index,follow']);
  win.document.head.appendChild = () => { throw new Error('dom rusak'); };
  let decision;
  assert.doesNotThrow(() => {
    decision = guard.loadInBrowser(win, { sampleRate: 1 });
  });
  assert.strictEqual(children.length, 0);
  assert.strictEqual(decision.loadAnalytics, false);
  assert.strictEqual(decision.loadSpeedInsights, false);
  assert.strictEqual(decision.reason, 'inject-failed');
  // Panggilan ulang juga tidak melempar dan tidak menyuntik.
  assert.doesNotThrow(() => guard.loadInBrowser(win, { sampleRate: 1 }));
  assert.strictEqual(children.length, 0);
});
