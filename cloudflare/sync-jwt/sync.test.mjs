import assert from 'node:assert/strict';
import { test, beforeEach } from 'node:test';
import worker, { handleRequest, _resetJwksCache } from './src/index.js';

const NOW = Date.parse('2026-12-18T00:00:00Z');
const NOW_S = Math.floor(NOW / 1000);
const SUB = '11111111-2222-4333-8444-555555555555';
const env = {
  SUPABASE_URL: 'https://example.supabase.co',
  SUPABASE_ANON_KEY: 'sb_publishable_testkey123',
};

const pair = await crypto.subtle.generateKey(
  { name: 'ECDSA', namedCurve: 'P-256' },
  true,
  ['sign', 'verify'],
);
const publicJwk = await crypto.subtle.exportKey('jwk', pair.publicKey);
publicJwk.kid = 'test-kid-1';
publicJwk.alg = 'ES256';
publicJwk.use = 'sig';

function b64url(bytes) {
  return Buffer.from(bytes).toString('base64url');
}

async function makeToken(claimOverrides = {}, headerOverrides = {}, key = pair.privateKey) {
  const header = { alg: 'ES256', typ: 'JWT', kid: 'test-kid-1', ...headerOverrides };
  const claims = {
    iss: 'https://example.supabase.co/auth/v1',
    aud: 'authenticated',
    role: 'authenticated',
    sub: SUB,
    iat: NOW_S - 60,
    exp: NOW_S + 3600,
    ...claimOverrides,
  };
  const head = b64url(new TextEncoder().encode(JSON.stringify(header)));
  const body = b64url(new TextEncoder().encode(JSON.stringify(claims)));
  const sig = await crypto.subtle.sign(
    { name: 'ECDSA', hash: 'SHA-256' },
    key,
    new TextEncoder().encode(`${head}.${body}`),
  );
  return `${head}.${body}.${b64url(new Uint8Array(sig))}`;
}

let jwksFetches = 0;
let rpcCalls = [];
function mockFetch(rpcResponder) {
  return async (input, init) => {
    const url = String(input);
    if (url.endsWith('/auth/v1/.well-known/jwks.json')) {
      jwksFetches++;
      return Response.json({ keys: [publicJwk] });
    }
    rpcCalls.push({ url, init });
    if (rpcResponder) return rpcResponder(url, init);
    return Response.json({ accepted: 1 });
  };
}

function req(path, { method = 'POST', token, body } = {}) {
  const headers = { 'content-type': 'application/json' };
  if (token) headers.authorization = `Bearer ${token}`;
  return new Request(`https://hutatsu-sync.example${path}`, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
}

const goodMutation = {
  client_mutation_id: 'm-1',
  collection: 'watch_progress',
  item_id: 'ep-1',
  base_version: 3,
  payload: { position_s: 120 },
};

beforeEach(() => {
  _resetJwksCache();
  jwksFetches = 0;
  rpcCalls = [];
});

test('health is honest: configured but sync unavailable until C3 RPCs set', async () => {
  const res = await handleRequest(req('/health', { method: 'GET' }), env, {
    fetch: mockFetch(),
    now: NOW,
  });
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.configured, true);
  assert.equal(body.rpc_configured, false);
  assert.equal(body.sync_available, false);
});

test('health 503 when a secret key is configured instead of publishable', async () => {
  const bad = { ...env, SUPABASE_ANON_KEY: 'sb_secret_nope' };
  const res = await handleRequest(req('/health', { method: 'GET' }), bad, {
    fetch: mockFetch(),
    now: NOW,
  });
  assert.equal(res.status, 503);
});

test('no token, garbage token, wrong method, unknown route', async () => {
  const deps = { fetch: mockFetch(), now: NOW };
  assert.equal((await handleRequest(req('/sync/push', { body: {} }), env, deps)).status, 401);
  assert.equal(
    (await handleRequest(req('/sync/push', { token: 'not-a-jwt', body: {} }), env, deps)).status,
    401,
  );
  assert.equal((await handleRequest(req('/sync/push', { method: 'GET' }), env, deps)).status, 405);
  assert.equal((await handleRequest(req('/nope', { method: 'GET' }), env, deps)).status, 404);
});

test('HS256 legacy and none alg are rejected before any JWKS fetch', async () => {
  const deps = { fetch: mockFetch(), now: NOW };
  for (const alg of ['HS256', 'none']) {
    const token = await makeToken({}, { alg });
    const res = await handleRequest(
      req('/sync/push', { token, body: { mutations: [goodMutation] } }),
      env,
      deps,
    );
    assert.equal(res.status, 401, alg);
  }
  assert.equal(jwksFetches, 0);
});

test('valid token but RPC not configured: structured 503, nothing forwarded', async () => {
  const token = await makeToken();
  const res = await handleRequest(
    req('/sync/push', { token, body: { mutations: [goodMutation] } }),
    env,
    { fetch: mockFetch(), now: NOW },
  );
  assert.equal(res.status, 503);
  const body = await res.json();
  assert.equal(body.error, 'sync_unavailable');
  assert.equal(body.reason, 'rpc_not_configured');
  assert.equal(rpcCalls.length, 0);
});

test('expired, wrong iss, wrong aud, wrong role, bad sub, future iat: 401', async () => {
  const deps = { fetch: mockFetch(), now: NOW };
  const cases = [
    { exp: NOW_S - 3600 },
    { iss: 'https://other.supabase.co/auth/v1' },
    { aud: 'anon' },
    { role: 'service_role' },
    { sub: 'not-a-uuid' },
    { iat: NOW_S + 3600 },
  ];
  for (const overrides of cases) {
    const token = await makeToken(overrides);
    const res = await handleRequest(
      req('/sync/pull', { token, body: { since_seq: 0 } }),
      env,
      deps,
    );
    assert.equal(res.status, 401, JSON.stringify(overrides));
  }
});

test('tampered signature and unknown kid: 401', async () => {
  const deps = { fetch: mockFetch(), now: NOW };
  const other = await crypto.subtle.generateKey(
    { name: 'ECDSA', namedCurve: 'P-256' },
    true,
    ['sign', 'verify'],
  );
  const forged = await makeToken({}, {}, other.privateKey);
  assert.equal(
    (await handleRequest(req('/sync/pull', { token: forged, body: { since_seq: 0 } }), env, deps)).status,
    401,
  );
  const unknownKid = await makeToken({}, { kid: 'no-such-kid' });
  assert.equal(
    (await handleRequest(req('/sync/pull', { token: unknownKid, body: { since_seq: 0 } }), env, deps)).status,
    401,
  );
});

test('JWKS is cached across requests in the isolate', async () => {
  const deps = { fetch: mockFetch(), now: NOW };
  const token = await makeToken();
  for (let i = 0; i < 3; i++) {
    const res = await handleRequest(
      req('/sync/pull', { token, body: { since_seq: 0 } }),
      env,
      deps,
    );
    assert.equal(res.status, 503); // auth passed, RPC not configured
  }
  assert.equal(jwksFetches, 1);
});

test('configured RPC: user JWT forwarded, publishable apikey, batch wrapped', async () => {
  const full = { ...env, SYNC_RPC_PUSH: 'sync_push', SYNC_RPC_PULL: 'sync_pull' };
  const token = await makeToken();
  const res = await handleRequest(
    req('/sync/push', { token, body: { mutations: [goodMutation] } }),
    full,
    { fetch: mockFetch(), now: NOW },
  );
  assert.equal(res.status, 200);
  assert.equal(rpcCalls.length, 1);
  assert.equal(rpcCalls[0].url, 'https://example.supabase.co/rest/v1/rpc/sync_push');
  assert.equal(rpcCalls[0].init.headers.Authorization, `Bearer ${token}`);
  assert.equal(rpcCalls[0].init.headers.apikey, 'sb_publishable_testkey123');
  assert.deepEqual(JSON.parse(rpcCalls[0].init.body), {
    p_batch: { mutations: [goodMutation] },
  });
});

test('pull forwards cursor args and validates limit/cursor/collection', async () => {
  const full = { ...env, SYNC_RPC_PUSH: 'sync_push', SYNC_RPC_PULL: 'sync_pull' };
  const deps = { fetch: mockFetch(), now: NOW };
  const token = await makeToken();
  const ok = await handleRequest(
    req('/sync/pull', { token, body: { since_seq: 42, limit: 10, collection: 'library' } }),
    full,
    deps,
  );
  assert.equal(ok.status, 200);
  assert.deepEqual(JSON.parse(rpcCalls[0].init.body), {
    p_since_seq: 42,
    p_limit: 10,
    p_collection: 'library',
  });
  for (const body of [
    { since_seq: -1 },
    { since_seq: 0, limit: 101 },
    { since_seq: 0, limit: 0 },
    { since_seq: 0, collection: 'Bad Name!' },
  ]) {
    const res = await handleRequest(req('/sync/pull', { token, body }), full, deps);
    assert.equal(res.status, 400, JSON.stringify(body));
  }
});

test('batch caps: >50 mutations 413 with chunk hint, bad mutation 400', async () => {
  const full = { ...env, SYNC_RPC_PUSH: 'sync_push', SYNC_RPC_PULL: 'sync_pull' };
  const deps = { fetch: mockFetch(), now: NOW };
  const token = await makeToken();
  const big = Array.from({ length: 51 }, (_, i) => ({
    ...goodMutation,
    client_mutation_id: `m-${i}`,
  }));
  const res = await handleRequest(req('/sync/push', { token, body: { mutations: big } }), full, deps);
  assert.equal(res.status, 413);
  assert.equal((await res.json()).max_mutations, 50);
  for (const mutation of [
    { ...goodMutation, collection: 'DROP TABLE' },
    { ...goodMutation, payload: undefined },
    { ...goodMutation, base_version: -1 },
    { collection: 'x', item_id: 'y', payload: {} },
  ]) {
    const r = await handleRequest(
      req('/sync/push', { token, body: { mutations: [mutation] } }),
      full,
      deps,
    );
    assert.equal(r.status, 400, JSON.stringify(mutation));
  }
  assert.equal(rpcCalls.length, 0);
});

test('body user_id differing from sub is rejected, matching is fine', async () => {
  const full = { ...env, SYNC_RPC_PUSH: 'sync_push', SYNC_RPC_PULL: 'sync_pull' };
  const deps = { fetch: mockFetch(), now: NOW };
  const token = await makeToken();
  const mismatch = await handleRequest(
    req('/sync/push', {
      token,
      body: { user_id: '99999999-8888-4777-8666-555555555555', mutations: [goodMutation] },
    }),
    full,
    deps,
  );
  assert.equal(mismatch.status, 403);
  const match = await handleRequest(
    req('/sync/push', { token, body: { user_id: SUB, mutations: [goodMutation] } }),
    full,
    deps,
  );
  assert.equal(match.status, 200);
});

test('upstream RPC missing (PGRST202) maps to honest 503, body not leaked', async () => {
  const full = { ...env, SYNC_RPC_PUSH: 'sync_push', SYNC_RPC_PULL: 'sync_pull' };
  const token = await makeToken();
  const fetchImpl = mockFetch(async () =>
    Response.json({ code: 'PGRST202', message: 'secret detail' }, { status: 404 }),
  );
  const res = await handleRequest(
    req('/sync/push', { token, body: { mutations: [goodMutation] } }),
    full,
    { fetch: fetchImpl, now: NOW },
  );
  assert.equal(res.status, 503);
  const text = await res.text();
  assert.ok(!text.includes('secret detail'));
});

test('default export serves health', async () => {
  const res = await worker.fetch(req('/health', { method: 'GET' }), env);
  assert.equal(res.status, 200);
});

test('JWKS unreachable is honest 503, not a fake 401', async () => {
  const token = await makeToken();
  const fetchImpl = async () => { throw new Error('network down'); };
  const res = await handleRequest(
    req('/sync/pull', { token, body: { since_seq: 0 } }),
    env,
    { fetch: fetchImpl, now: NOW },
  );
  assert.equal(res.status, 503);
  assert.equal((await res.json()).reason, 'jwks_unavailable');
});

test('duplicate client_mutation_id in one batch is rejected', async () => {
  const full = { ...env, SYNC_RPC_PUSH: 'sync_push', SYNC_RPC_PULL: 'sync_pull' };
  const token = await makeToken();
  const res = await handleRequest(
    req('/sync/push', { token, body: { mutations: [goodMutation, goodMutation] } }),
    full,
    { fetch: mockFetch(), now: NOW },
  );
  assert.equal(res.status, 400);
  assert.equal(rpcCalls.length, 0);
});

test('oversized body is rejected without forwarding', async () => {
  const full = { ...env, SYNC_RPC_PUSH: 'sync_push', SYNC_RPC_PULL: 'sync_pull' };
  const token = await makeToken();
  const huge = { ...goodMutation, payload: { blob: 'x'.repeat(300 * 1024) } };
  const res = await handleRequest(
    req('/sync/push', { token, body: { mutations: [huge] } }),
    full,
    { fetch: mockFetch(), now: NOW },
  );
  assert.equal(res.status, 400);
  assert.equal(rpcCalls.length, 0);
});
