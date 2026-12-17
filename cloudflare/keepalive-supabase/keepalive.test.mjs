import assert from 'node:assert/strict';
import { test } from 'node:test';
import worker, { ping } from './src/index.js';

const NOW = Date.parse('2026-12-18T00:00:00Z');
const env = {
  SUPABASE_URL: 'https://example.supabase.co',
  SUPABASE_ANON_KEY: 'sb_publishable_testkey123',
  KEEPALIVE_TOKEN: 't'.repeat(40),
};
const fresh = () => Response.json(new Date(NOW).toISOString());

test('ping posts the secret token to the keepalive RPC', async () => {
  let seen = null;
  const result = await ping(env, async (input, init) => {
    seen = { input, init };
    return fresh();
  }, NOW);
  assert.equal(result, new Date(NOW).toISOString());
  assert.equal(seen.input, 'https://example.supabase.co/rest/v1/rpc/keepalive_ping');
  assert.equal(seen.init.method, 'POST');
  assert.deepEqual(JSON.parse(seen.init.body), { p_token: env.KEEPALIVE_TOKEN });
  assert.equal(seen.init.headers.apikey, 'sb_publishable_testkey123');
  assert.equal(seen.init.headers.Authorization, 'Bearer sb_publishable_testkey123');
});

test('ping trims a trailing slash on the project URL', async () => {
  let seen = null;
  await ping({ ...env, SUPABASE_URL: 'https://example.supabase.co///' }, async (input) => {
    seen = input;
    return fresh();
  }, NOW);
  assert.equal(seen, 'https://example.supabase.co/rest/v1/rpc/keepalive_ping');
});

test('ping throws on a non-2xx answer so the cron run fails visibly', async () => {
  await assert.rejects(
    () => ping(env, async () => new Response('nope', { status: 404 }), NOW),
    /HTTP 404/,
  );
});

test('ping throws when no timestamp was recorded (bad token / missing row)', async () => {
  await assert.rejects(() => ping(env, async () => Response.json(null), NOW), /no timestamp/);
  await assert.rejects(
    () => ping(env, async () => Response.json('not-a-date'), NOW),
    /no timestamp/,
  );
});

test('ping throws on a stale or future recorded timestamp', async () => {
  const stale = new Date(NOW - 2 * 60 * 60 * 1000).toISOString();
  await assert.rejects(() => ping(env, async () => Response.json(stale), NOW), /stale/);
  const future = new Date(NOW + 60 * 60 * 1000).toISOString();
  await assert.rejects(() => ping(env, async () => Response.json(future), NOW), /future/);
  // Within the hourly guard window is fine.
  const recent = new Date(NOW - 30 * 60 * 1000).toISOString();
  assert.equal(await ping(env, async () => Response.json(recent), NOW), recent);
});

test('ping throws without bindings and never calls fetch', async () => {
  let called = false;
  const fetchFn = async () => {
    called = true;
    return fresh();
  };
  await assert.rejects(() => ping({}, fetchFn, NOW), /not configured/);
  await assert.rejects(
    () => ping({ ...env, SUPABASE_URL: 'https://evil.example' }, fetchFn, NOW),
    /not configured/,
  );
  await assert.rejects(
    () => ping({ ...env, KEEPALIVE_TOKEN: 'short' }, fetchFn, NOW),
    /not configured/,
  );
  assert.equal(called, false);
});

test('a secret key in the publishable-key var is refused', async () => {
  let called = false;
  await assert.rejects(
    () =>
      ping({ ...env, SUPABASE_ANON_KEY: 'sb_secret_should_never_ship' }, async () => {
        called = true;
        return fresh();
      }, NOW),
    /not configured/,
  );
  assert.equal(called, false);
});

test('scheduled handler pings, and a failed ping throws out of it', async () => {
  const original = globalThis.fetch;
  let calls = 0;
  globalThis.fetch = async () => {
    calls += 1;
    return Response.json(new Date().toISOString());
  };
  try {
    await worker.scheduled({ cron: '17 */6 * * *' }, env, {});
    assert.equal(calls, 1);
    globalThis.fetch = async () => new Response('down', { status: 503 });
    await assert.rejects(() => worker.scheduled({ cron: '17 */6 * * *' }, env, {}), /HTTP 503/);
  } finally {
    globalThis.fetch = original;
  }
});

test('/health is 200 configured, 503 unconfigured, and never pings', async () => {
  const original = globalThis.fetch;
  let calls = 0;
  globalThis.fetch = async () => {
    calls += 1;
    return fresh();
  };
  try {
    const res = await worker.fetch(new Request('https://w.example/health'), env);
    assert.equal(res.status, 200);
    assert.equal((await res.json()).configured, true);
    const head = await worker.fetch(
      new Request('https://w.example/health', { method: 'HEAD' }),
      env,
    );
    assert.equal(head.status, 200);
    const bare = await worker.fetch(new Request('https://w.example/health'), {});
    assert.equal(bare.status, 503);
    assert.equal((await bare.json()).ok, false);
  } finally {
    globalThis.fetch = original;
  }
  assert.equal(calls, 0);
});

test('every other route is 404, including a manual ping attempt', async () => {
  for (const [method, path] of [['GET', '/'], ['POST', '/ping'], ['POST', '/health']]) {
    const res = await worker.fetch(new Request(`https://w.example${path}`, { method }), env);
    assert.equal(res.status, 404, `${method} ${path}`);
  }
});

test('legacy JWT keys and plain http are refused', async () => {
  let called = false;
  const fetchFn = async () => {
    called = true;
    return fresh();
  };
  // anon and service_role legacy JWTs share the eyJ prefix; both refused.
  await assert.rejects(
    () => ping({ ...env, SUPABASE_ANON_KEY: 'eyJhbGciOiJIUzI1NiJ9.eyJyb2xlIjoic2VydmljZV9yb2xlIn0.sig' }, fetchFn, NOW),
    /not configured/,
  );
  await assert.rejects(
    () => ping({ ...env, SUPABASE_URL: 'http://example.supabase.co' }, fetchFn, NOW),
    /not configured/,
  );
  assert.equal(called, false);
});

test('wrangler.toml reproduces the live worker (cron, bindings, observability)', async () => {
  const { readFile } = await import('node:fs/promises');
  const toml = await readFile(new URL('./wrangler.toml', import.meta.url), 'utf8');
  assert.ok(toml.length > 500, 'wrangler.toml must not be empty');
  for (const needle of [
    'name = "hutatsu-keepalive"',
    'main = "src/index.js"',
    'account_id = ',
    'crons = ["17 */6 * * *"]',
    '[observability]',
    'SUPABASE_URL = "https://',
    'SUPABASE_ANON_KEY = "sb_publishable_',
  ]) {
    assert.ok(toml.includes(needle), `wrangler.toml missing: ${needle}`);
  }
  assert.ok(!toml.includes('KEEPALIVE_TOKEN ='), 'token must stay a secret, not a var');
});
