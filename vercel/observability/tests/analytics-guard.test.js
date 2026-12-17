'use strict';
const test = require('node:test');
const assert = require('node:assert');
const guard = require('../analytics-guard.js');

test('path publik lolos', () => {
  for (const p of ['/', '/en/', '/privacy/', '/download/']) {
    const d = guard.decide({ pathname: p, hostname: 'hutatsu.vercel.app' });
    assert.strictEqual(d.loadAnalytics, true, p);
    assert.strictEqual(d.loadSpeedInsights, true, p);
    assert.ok(d.sampleRate < 1 && d.sampleRate > 0);
  }
});

test('path sensitif ditolak termasuk subpath dan kapital', () => {
  for (const p of ['/reset-password', '/reset-password/', '/confirm-email?x=1',
    '/pair', '/pair/abc', '/admin', '/admin/users', '/api/', '/api/health',
    '/API/Health', '/Reset-Password']) {
    const d = guard.decide({ pathname: p, hostname: 'hutatsu.vercel.app' });
    assert.strictEqual(d.loadAnalytics, false, p);
    assert.strictEqual(d.loadSpeedInsights, false, p);
  }
});

test('mirip tapi bukan denylist tidak ikut tertolak', () => {
  for (const p of ['/pairing-guide', '/administrator', '/apiary']) {
    assert.strictEqual(guard.decide({ pathname: p }).loadAnalytics, true, p);
  }
});

test('preview dan noindex ditolak', () => {
  assert.strictEqual(guard.decide({ pathname: '/', isPreview: true }).loadAnalytics, false);
  assert.strictEqual(guard.decide({ pathname: '/', environment: 'preview' }).loadAnalytics, false);
  assert.strictEqual(guard.decide({
    pathname: '/', hostname: 'hutatsu-git-x-scope.vercel.app',
  }).loadAnalytics, false);
  assert.strictEqual(guard.decide({ pathname: '/', noindex: true }).loadAnalytics, false);
});

test('Do Not Track dan Global Privacy Control dihormati', () => {
  for (const input of [{ doNotTrack: '1' }, { doNotTrack: true },
    { globalPrivacyControl: true }]) {
    const d = guard.decide(Object.assign({ pathname: '/' }, input));
    assert.strictEqual(d.loadAnalytics, false);
    assert.strictEqual(d.loadSpeedInsights, false);
  }
});

test('sampleRate dapat diatur dan di-clamp', () => {
  assert.strictEqual(guard.decide({ pathname: '/', sampleRate: 0.25 }).sampleRate, 0.25);
  assert.strictEqual(guard.decide({ pathname: '/', sampleRate: 5 }).sampleRate, 1);
  const off = guard.decide({ pathname: '/', sampleRate: 0 });
  assert.strictEqual(off.loadSpeedInsights, false);
  assert.strictEqual(off.loadAnalytics, true);
  assert.strictEqual(guard.shouldSample(0.1, 0.5), true);
  assert.strictEqual(guard.shouldSample(0.9, 0.5), false);
  assert.strictEqual(guard.shouldSample(0.9, 1), true);
  assert.strictEqual(guard.shouldSample(0.1, 0), false);
});
