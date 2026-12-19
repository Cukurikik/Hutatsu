'use strict';
/* Test forwarding halaman /open/ (deep link se/ep/eid/ad).
 * Jalankan: node --test tests-web/
 * Tanpa jaringan: buildOpenLink murni dari site/open/open.js. */
const test = require('node:test');
const assert = require('node:assert/strict');
const { buildOpenLink } = require('../site/open/open.js');

function q(obj) {
  return '?' + new URLSearchParams(obj).toString();
}

test('judul saja diteruskan persis seperti tautan lama', () => {
  const link = buildOpenLink(q({
    s: 'cs:contoh', u: 'https://sumber.example/judul/1',
    t: 'Judul Contoh', y: 'a', c: 'https://img.example/c.jpg', p: 'tmdb',
  }));
  const uri = new URL(link);
  assert.equal(uri.protocol, 'hutatsu:');
  assert.equal(uri.host, 'open');
  assert.equal(uri.searchParams.get('s'), 'cs:contoh');
  assert.equal(uri.searchParams.get('u'), 'https://sumber.example/judul/1');
  assert.equal(uri.searchParams.get('t'), 'Judul Contoh');
  assert.equal(uri.searchParams.get('y'), 'a');
  assert.equal(uri.searchParams.get('c'), 'https://img.example/c.jpg');
  assert.equal(uri.searchParams.get('p'), 'tmdb');
});

test('se/ep/eid/ad diteruskan utuh ke aplikasi', () => {
  const link = buildOpenLink(q({
    s: 'ani:123', u: '/anime/abc', t: 'Pin Episode', y: 'g',
    se: '2', ep: '7', eid: 'ep-xyz-7', ad: '1',
  }));
  const uri = new URL(link);
  assert.equal(uri.searchParams.get('se'), '2');
  assert.equal(uri.searchParams.get('ep'), '7');
  assert.equal(uri.searchParams.get('eid'), 'ep-xyz-7');
  assert.equal(uri.searchParams.get('ad'), '1');
  assert.equal(uri.searchParams.get('y'), 'g');
});

test('ep desimal spesial dan se nol sah', () => {
  const uri = new URL(buildOpenLink(q({
    s: 'x', u: 'zm://judul/1', se: '0', ep: '7.5',
  })));
  assert.equal(uri.searchParams.get('se'), '0');
  assert.equal(uri.searchParams.get('ep'), '7.5');
});

test('ad selain 1 dibuang, bukan diteruskan sebagai bukti', () => {
  for (const ad of ['0', 'true', 'yes', '']) {
    const uri = new URL(buildOpenLink(q({ s: 'x', u: '/a', ad })));
    assert.equal(uri.searchParams.get('ad'), null, `ad=${ad}`);
  }
});

test('parameter identitas ganda menolak seluruh tautan', () => {
  for (const key of ['s', 'u', 'se', 'ep', 'eid', 'ad']) {
    const search = `?s=x&u=/a&${key}=1&${key}=2`;
    assert.equal(buildOpenLink(search), null, key);
  }
});

test('identitas hilang atau URL berbahaya ditolak', () => {
  assert.equal(buildOpenLink(''), null);
  assert.equal(buildOpenLink(q({ u: '/a' })), null);
  assert.equal(buildOpenLink(q({ s: 'x' })), null);
  for (const u of ['javascript:alert(1)', 'file:///etc/passwd',
    'intent://x#Intent;end', '//jahat.example/a', 'data:text/html,x']) {
    assert.equal(buildOpenLink(q({ s: 'x', u })), null, u);
  }
});

test('se/ep di luar bentuk ditolak, bukan ditebak', () => {
  for (const bad of [{ se: '-1' }, { se: '1000' }, { se: 'dua' },
    { ep: '0' }, { ep: '-3' }, { ep: 'tujuh' }, { ep: '1e3' }]) {
    assert.equal(buildOpenLink(q({ s: 'x', u: '/a', ...bad })), null,
      JSON.stringify(bad));
  }
});

test('parameter di luar allowlist tidak pernah diteruskan', () => {
  const uri = new URL(buildOpenLink(
    '?s=x&u=/a&utm_source=spam&token=rahasia&next=https://jahat.example'));
  assert.deepEqual([...uri.searchParams.keys()].sort(), ['s', 'u']);
});

test('kosmetik rusak dibuang, judul tetap diteruskan', () => {
  const uri = new URL(buildOpenLink(q({
    s: 'x', u: '/a', t: 'x'.repeat(600), y: 'z', c: '',
  })));
  assert.equal(uri.searchParams.get('t'), null);
  assert.equal(uri.searchParams.get('y'), null);
  assert.equal(uri.searchParams.get('s'), 'x');
});

test('eid kepanjangan menolak (identitas, bukan kosmetik)', () => {
  assert.equal(buildOpenLink(q({
    s: 'x', u: '/a', eid: 'e'.repeat(513),
  })), null);
});
