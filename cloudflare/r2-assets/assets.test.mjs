import assert from 'node:assert/strict';
import { test } from 'node:test';
import worker, {
  cacheControlFor,
  chooseOutputFormat,
  configured,
  isVersioned,
  validateKey,
} from './src/index.js';

// Pure node tests, no network: the R2 binding is a fake Map.
function fakeBucket(objects) {
  return {
    async get(key) {
      const o = objects[key];
      if (!o) return null;
      return { ...o, body: o.body ?? 'bytes' };
    },
    async head(key) {
      const o = objects[key];
      if (!o) return null;
      const { body, ...rest } = o;
      return rest;
    },
  };
}

const objects = {
  'og/landing-v2.png': {
    size: 1234,
    httpEtag: '"abc123"',
    httpMetadata: { contentType: 'image/png' },
  },
  'icons/ext-foo.webp': { size: 99, httpMetadata: { contentType: 'image/webp' } },
  'ext-index/index-v7.json': {
    size: 42,
    httpMetadata: { contentType: 'application/json; charset=utf-8' },
  },
  'release/release.json': { size: 10, httpMetadata: { contentType: 'application/json' } },
  'placeholder/cover.svg': { size: 5, httpMetadata: { contentType: 'image/svg+xml' } },
  'og/mislabelled.png': { size: 5, httpMetadata: { contentType: 'text/html' } },
};
const env = {
  ASSETS: fakeBucket(objects),
  BILLING_ALERT_CONFIRMED: 'true',
};
// Fake Images binding: records the transform, returns fixed bytes.
function fakeImages({ fail = false } = {}) {
  const calls = [];
  return {
    calls,
    input(stream) {
      const call = { stream };
      calls.push(call);
      return {
        transform(opts) { call.transform = opts; return this; },
        async output(opts) {
          call.output = opts;
          if (fail) throw new Error('9422 quota');
          return {
            response({ headers }) {
              return new Response('transformed', { status: 200, headers });
            },
          };
        },
      };
    },
  };
}
const get = (path, e = env, init = {}) =>
  worker.fetch(new Request(`https://assets.example${path}`, init), e);

test('unconfigured (no bucket or no billing alert) degrades honestly', async () => {
  for (const e of [{}, { ASSETS: env.ASSETS }, { BILLING_ALERT_CONFIRMED: 'true' },
                   { ...env, BILLING_ALERT_CONFIRMED: 'yes' }]) {
    assert.equal(configured(e), false);
    const res = await get('/og/landing-v2.png', e);
    assert.equal(res.status, 503);
    assert.equal((await res.json()).configured, false);
    const h = await get('/health', e);
    assert.equal(h.status, 503);
    assert.equal((await h.json()).configured, false);
  }
  const h = await get('/health');
  assert.equal(h.status, 200);
  const body = await h.json();
  assert.equal(body.configured, true);
  assert.equal(body.images, 'fallback-original'); // no IMAGES binding in env
});

test('only GET/HEAD', async () => {
  for (const method of ['POST', 'PUT', 'DELETE', 'OPTIONS']) {
    const res = await get('/og/landing-v2.png', env, { method });
    assert.equal(res.status, 405);
    assert.equal(res.headers.get('Allow'), 'GET, HEAD');
  }
});

test('serves allowlisted assets with type, cache, etag; HEAD has no body', async () => {
  const res = await get('/og/landing-v2.png');
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('Content-Type'), 'image/png');
  assert.equal(res.headers.get('Cache-Control'), 'public, max-age=31536000, immutable');
  assert.equal(res.headers.get('ETag'), '"abc123"');
  assert.equal(res.headers.get('X-Content-Type-Options'), 'nosniff');
  assert.equal(await res.text(), 'bytes');

  const head = await get('/og/landing-v2.png', env, { method: 'HEAD' });
  assert.equal(head.status, 200);
  assert.equal(head.headers.get('Content-Length'), '1234');
  assert.equal(await head.text(), '');

  const cond = await get('/og/landing-v2.png', env, {
    headers: { 'If-None-Match': '"abc123"' },
  });
  assert.equal(cond.status, 304);

  const idx = await get('/ext-index/index-v7.json');
  assert.equal(idx.status, 200);
  assert.equal(idx.headers.get('Content-Type'), 'application/json');

  const rel = await get('/release/release.json');
  assert.equal(rel.headers.get('Cache-Control'), 'public, max-age=300, must-revalidate');

  const svg = await get('/placeholder/cover.svg');
  assert.equal(svg.headers.get('Content-Security-Policy'), "default-src 'none'; sandbox");
});

test('missing object and mislabelled upload', async () => {
  assert.equal((await get('/og/nope.png')).status, 404);
  assert.equal((await get('/og/mislabelled.png')).status, 502);
});

test('traversal / encoded / backslash / off-allowlist paths are refused', async () => {
  const bad = [
    '/../secret.png',
    '/og/../icons/x.png',
    '/og/%2e%2e/secret.png',
    '/og/%252e%252e/secret.png',
    '/og/x%2f..%2fsecret.png',
    '/og\\x.png',
    '/og/x%5c.png',
    '/og//x.png',
    '/og/.hidden.png',
    '/og/',
    '/private/x.png',
    '/avatar/user1.png',
    '/og/page.html',
    '/og/script.js',
    '/og/noext',
    '/ext-index/icon.png',
    '/og/data.json',
    '/OG/x.png',
  ];
  for (const path of bad) {
    assert.equal(validateKey(path), null, path);
    assert.equal((await get(path)).status, 404, path);
  }
  for (const path of ['/og/a.png', '/icons/a-b_c.webp', '/release/release.json',
                      '/placeholder/p.avif', '/ext-index/i.json']) {
    assert.ok(validateKey(path), path);
  }
});

test('variant rules: only w320/w640, only raster, no other query', async () => {
  assert.equal((await get('/og/landing-v2.png?v=w800')).status, 400);
  assert.equal((await get('/og/landing-v2.png?v=w320&x=1')).status, 400);
  assert.equal((await get('/og/landing-v2.png?x=1')).status, 400);
  assert.equal((await get('/release/release.json?v=w320')).status, 400);
  assert.equal((await get('/placeholder/cover.svg?v=w320')).status, 400);
});

test('no Images binding: variant falls back to original bytes', async () => {
  const res = await get('/icons/ext-foo.webp?v=w320');
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('X-Hutatsu-Transform'), 'fallback-original');
  assert.equal(await res.text(), 'bytes');
});

test('Images binding: fixed width, Accept-negotiated format', async () => {
  const images = fakeImages();
  const e = { ...env, IMAGES: images };
  const res = await get('/og/landing-v2.png?v=w640', e, {
    headers: { Accept: 'image/avif,image/webp,*/*' },
  });
  assert.equal(res.status, 200);
  assert.equal(await res.text(), 'transformed');
  assert.equal(res.headers.get('Content-Type'), 'image/avif');
  assert.equal(res.headers.get('X-Hutatsu-Transform'), 'w640');
  assert.equal(res.headers.get('ETag'), '"abc123-w640-avif"');
  assert.deepEqual(images.calls[0].transform, { width: 640 });
  assert.deepEqual(images.calls[0].output, { format: 'image/avif' });
  const h = await (await get('/health', e)).json();
  assert.equal(h.images, 'binding');
});

test('transform failure (quota 9422) falls back to original bytes', async () => {
  const e = { ...env, IMAGES: fakeImages({ fail: true }) };
  const res = await get('/icons/ext-foo.webp?v=w320', e);
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('X-Hutatsu-Transform'), 'fallback-original');
  assert.equal(await res.text(), 'bytes');
});

test('HEAD variant never burns a transform', async () => {
  const images = fakeImages();
  const res = await get('/og/landing-v2.png?v=w320', { ...env, IMAGES: images },
    { method: 'HEAD', headers: { Accept: 'image/webp' } });
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('Content-Type'), 'image/webp');
  assert.equal(images.calls.length, 0);
});

test('output format negotiation is deterministic', () => {
  assert.equal(chooseOutputFormat('image/avif,*/*'), 'image/avif');
  assert.equal(chooseOutputFormat('image/webp'), 'image/webp');
  assert.equal(chooseOutputFormat('*/*'), 'image/jpeg');
  assert.equal(chooseOutputFormat(null), 'image/jpeg');
});

test('versioned detection drives immutable cache', () => {
  assert.equal(isVersioned('og/landing-v2.png'), true);
  assert.equal(isVersioned('ext-index/v7/index.json'), true);
  assert.equal(isVersioned('icons/foo-deadbeef12.png'), true);
  assert.equal(isVersioned('release/release-1.2.3.json'), true);
  assert.equal(isVersioned('og/landing.png'), false);
  assert.equal(isVersioned('release/release.json'), false);
  assert.match(cacheControlFor('og/landing.png', 'png'), /max-age=3600/);
  assert.match(cacheControlFor('ext-index/index.json', 'json'), /max-age=300/);
});

test('storage failure is a 502, not a crash or a fake 404', async () => {
  const broken = {
    ...env,
    ASSETS: {
      async get() { throw new Error('boom'); },
      async head() { throw new Error('boom'); },
    },
  };
  assert.equal((await get('/og/landing-v2.png', broken)).status, 502);
});
