import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  alwaysKeep,
  axiomSink,
  buildEvent,
  emit,
  ipFingerprint,
  logMode,
  observe,
  sampleRateFor,
  sinkCapFor,
} from './log.mjs';

// Pure node tests, no network: fetch/console/ctx are fakes.

function req(url = 'https://door.example/ext-index/index-v7.json?secret=leak', headers = {}, cf) {
  const r = new Request(url, { headers });
  if (cf) Object.defineProperty(r, 'cf', { value: cf });
  return r;
}

function captureConsole(fn) {
  const lines = [];
  const origLog = console.log;
  const origWarn = console.warn;
  console.log = (s) => lines.push(['log', s]);
  console.warn = (s) => lines.push(['warn', s]);
  return Promise.resolve()
    .then(fn)
    .finally(() => {
      console.log = origLog;
      console.warn = origWarn;
    })
    .then(() => lines);
}

test('sampleRateFor defaults and clamps', () => {
  assert.equal(sampleRateFor({}), 0.1);
  assert.equal(sampleRateFor({ LOG_SUCCESS_SAMPLE: '0.5' }), 0.5);
  assert.equal(sampleRateFor({ LOG_SUCCESS_SAMPLE: '7' }), 1);
  assert.equal(sampleRateFor({ LOG_SUCCESS_SAMPLE: '-1' }), 0);
  assert.equal(sampleRateFor({ LOG_SUCCESS_SAMPLE: 'junk' }), 0.1);
});

test('alwaysKeep covers errors and abuse-signal routes', () => {
  assert.equal(alwaysKeep('asset', 200), false);
  assert.equal(alwaysKeep('asset', 429), true);
  assert.equal(alwaysKeep('asset', 502), true);
  assert.equal(alwaysKeep('index', 200), true);
  assert.equal(alwaysKeep('health', 200), true);
  assert.equal(alwaysKeep('invalid', 404), true);
});

test('axiomSink is console-only until token+dataset are set', () => {
  assert.equal(axiomSink({}), null);
  assert.equal(axiomSink({ AXIOM_DATASET: 'hutatsu-worker' }), null);
  assert.equal(axiomSink({ AXIOM_TOKEN: 'x' }), null);
  assert.equal(logMode({}), 'console-only');
  const sink = axiomSink({ AXIOM_TOKEN: 'tok', AXIOM_DATASET: 'hutatsu-worker' });
  assert.equal(sink.url, 'https://us-east-1.aws.edge.axiom.co/v1/ingest/hutatsu-worker');
  assert.equal(logMode({ AXIOM_TOKEN: 'tok', AXIOM_DATASET: 'hutatsu-worker' }), 'axiom');
});

test('axiomSink refuses non-Axiom edge hosts (token exfil guard)', () => {
  const base = { AXIOM_TOKEN: 'tok', AXIOM_DATASET: 'hutatsu-worker' };
  assert.equal(axiomSink({ ...base, AXIOM_EDGE: 'https://evil.example' }), null);
  assert.equal(axiomSink({ ...base, AXIOM_EDGE: 'http://us-east-1.aws.edge.axiom.co' }), null);
  assert.equal(axiomSink({ ...base, AXIOM_EDGE: 'not a url' }), null);
  assert.equal(
    axiomSink({ ...base, AXIOM_EDGE: 'https://eu-central-1.aws.edge.axiom.co' }).url,
    'https://eu-central-1.aws.edge.axiom.co/v1/ingest/hutatsu-worker',
  );
  assert.equal(axiomSink({ AXIOM_TOKEN: 'tok', AXIOM_DATASET: '../escape' }), null);
});

test('buildEvent carries abuse fields and no leaks', () => {
  const request = req('https://door.example/ext-index/index-v7.json?token=leak', {
    'CF-Connecting-IP': '203.0.113.9',
    'User-Agent': 'SecretAgent/1.0',
    Cookie: 'session=leak',
  }, { country: 'JP', colo: 'NRT', asn: 12345 });
  const response = new Response('{}', {
    status: 429,
    headers: { 'Retry-After': '60', 'X-Hutatsu-Transform': 'original' },
  });
  const event = buildEvent({
    worker: 'hutatsu-assets',
    build: 'test',
    request,
    response,
    routeClass: 'index',
    key: 'ext-index/index-v7.json',
    durationMs: 12.6,
  });
  assert.equal(event.routeClass, 'index');
  assert.equal(event.status, 429);
  assert.equal(event.retryAfter, '60');
  assert.equal(event.country, 'JP');
  assert.equal(event.asn, 12345);
  assert.equal(event.durationMs, 13);
  const serialized = JSON.stringify(event);
  for (const leak of ['203.0.113.9', 'SecretAgent', 'session=leak', 'token=leak', '?']) {
    assert.ok(!serialized.includes(leak), `event leaked ${leak}`);
  }
  assert.ok(!('ipHash' in event));
});

test('ipFingerprint needs salt + CF IP, is stable and opaque', async () => {
  const request = req('https://door.example/', { 'CF-Connecting-IP': '203.0.113.9' });
  assert.equal(await ipFingerprint(request, {}), null);
  assert.equal(await ipFingerprint(req('https://door.example/'), { LOG_IP_SALT: 's' }), null);
  const a = await ipFingerprint(request, { LOG_IP_SALT: 'salt-a' });
  const b = await ipFingerprint(request, { LOG_IP_SALT: 'salt-a' });
  const c = await ipFingerprint(request, { LOG_IP_SALT: 'salt-b' });
  assert.match(a, /^[0-9a-f]{16}$/);
  assert.equal(a, b);
  assert.notEqual(a, c);
  assert.ok(!a.includes('203'));
  // Spoofed forwarding headers never become the fingerprint source.
  const spoof = req('https://door.example/', { 'X-Forwarded-For': '198.51.100.1' });
  assert.equal(await ipFingerprint(spoof, { LOG_IP_SALT: 'salt-a' }), null);
});

test('emit samples plain successes, always keeps abuse signal', async () => {
  const okAsset = buildEvent({
    worker: 'w', build: 'b', request: req(), response: new Response('x'),
    routeClass: 'asset', sampleRate: 0.1,
  });
  let lines = await captureConsole(() => {
    assert.equal(emit({}, null, okAsset, { random: () => 0.99 }), false);
  });
  assert.equal(lines.length, 0);
  lines = await captureConsole(() => {
    assert.equal(emit({}, null, okAsset, { random: () => 0.01 }), true);
  });
  assert.equal(lines.length, 1);

  const abuse = buildEvent({
    worker: 'w', build: 'b', request: req(), response: new Response('x', { status: 429 }),
    routeClass: 'index', sampleRate: 1,
  });
  lines = await captureConsole(() => {
    assert.equal(emit({}, null, abuse, { random: () => 0.99 }), true);
  });
  assert.equal(lines.length, 1);
  assert.equal(JSON.parse(lines[0][1]).status, 429);
});

test('emit posts to Axiom via waitUntil and swallows sink failure', async () => {
  const env = { AXIOM_TOKEN: 'tok', AXIOM_DATASET: 'hutatsu-worker' };
  const event = buildEvent({
    worker: 'w', build: 'b', request: req(), response: new Response('x', { status: 500 }),
    routeClass: 'asset',
  });
  const calls = [];
  const waited = [];
  const lines = await captureConsole(async () => {
    const kept = emit(env, { waitUntil: (p) => waited.push(p) }, event, {
      fetchImpl: async (url, init) => {
        calls.push([url, init]);
        return { ok: false, status: 403 };
      },
    });
    assert.equal(kept, true);
    await Promise.all(waited);
  });
  assert.equal(calls.length, 1);
  assert.equal(calls[0][0], 'https://us-east-1.aws.edge.axiom.co/v1/ingest/hutatsu-worker');
  assert.equal(calls[0][1].headers.Authorization, 'Bearer tok');
  assert.equal(JSON.parse(calls[0][1].body)[0].status, 500);
  assert.ok(lines.some(([kind, s]) => kind === 'warn' && s.includes('log_sink_failed')));

  // A throwing sink still resolves; serving is unaffected.
  const waited2 = [];
  await captureConsole(async () => {
    emit(env, { waitUntil: (p) => waited2.push(p) }, event, {
      fetchImpl: async () => { throw new Error('down'); },
    });
    await Promise.all(waited2);
  });
});

test('observe wraps handler, classifies, never changes response', async () => {
  const handler = async () => new Response('body', { status: 404 });
  const fetchFn = observe('hutatsu-assets', 'test', handler, (url) => ({
    routeClass: url.pathname.startsWith('/ext-index/') ? 'index' : 'invalid',
    key: null,
  }));
  const waited = [];
  const lines = await captureConsole(async () => {
    const res = await fetchFn(req('https://door.example/wp-admin?x=1'), {},
      { waitUntil: (p) => waited.push(p) });
    assert.equal(res.status, 404);
    assert.equal(await res.text(), 'body');
    await Promise.all(waited);
  });
  const event = JSON.parse(lines[0][1]);
  assert.equal(event.routeClass, 'invalid');
  assert.equal(event.worker, 'hutatsu-assets');
  assert.ok(!('key' in event));

  // A throwing classifier still returns the handler response.
  const broken = observe('w', 'b', handler, () => { throw new Error('boom'); });
  const res = await broken(req(), {}, null);
  assert.equal(res.status, 404);
});

test('emit sink cap bounds a flood, one dropped marker per window', async () => {
  assert.equal(sinkCapFor({}), 600);
  assert.equal(sinkCapFor({ LOG_MAX_PER_MIN: '5' }), 60);
  assert.equal(sinkCapFor({ LOG_MAX_PER_MIN: '99999' }), 6000);
  const event = buildEvent({
    worker: 'w', build: 'b', request: req(), response: new Response('x', { status: 404 }),
    routeClass: 'invalid',
  });
  const t0 = Date.now() + 120000; // fresh window, after earlier tests
  const lines = await captureConsole(() => {
    let kept = 0;
    for (let i = 0; i < 70; i++) {
      if (emit({ LOG_MAX_PER_MIN: '60' }, null, event, { nowMs: t0 })) kept++;
    }
    assert.equal(kept, 60);
  });
  assert.equal(lines.filter(([k]) => k === 'log').length, 60);
  assert.equal(lines.filter(([, s]) => s.includes('log_sink_capped')).length, 1);
});
