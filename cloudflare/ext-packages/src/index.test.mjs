import test from "node:test";
import assert from "node:assert/strict";
import worker, { parseRoute, signedIndexShapeOk } from "./index.js";

const SIGNED_INDEX = JSON.stringify({ schemaVersion: 2, channel: "official",
  generatedAt: "2026-12-19T00:00:00.000Z", entries: [],
  signature: { alg: "Ed25519", keyId: "hutatsu-ext-test",
    value: Buffer.alloc(64, 1).toString("base64"),
    publicKey: Buffer.alloc(32, 2).toString("base64") } });
function mockEnv() {
  const store = new Map([
    ["ext-index/official/index.json", { body: SIGNED_INDEX, size: SIGNED_INDEX.length, etag: "idx1", httpEtag: '"idx1"' }],
    ["ext-packages/official/animeku/1.2.3/animeku-1.2.3.apk", { body: "APKDATA123", size: 10, etag: "apk1", httpEtag: '"apk1"' }],
  ]);
  const kv = new Map();
  return {
    BILLING_ALERT_CONFIRMED: "true",
    EXT_INDEX_KV: {
      async get(k) { return kv.get(k) ?? null; },
      async put(k, v) { kv.set(k, v); },
    },
    EXT_PACKAGES: {
      async get(key, opts) {
        const o = store.get(key); if (!o) return null;
        let body = o.body;
        if (opts?.range) {
          const { offset, length } = opts.range;
          body = o.body.slice(offset, length === undefined ? undefined : offset + length);
        }
        return { ...o, body, text: async () => o.body };
      },
    },
    _kv: kv,
  };
}
const req = (p, init) => new Request(`https://ext.example${p}`, init);

test("route allowlist ketat", () => {
  assert.equal(parseRoute("/ext-index/official/index.json").kind, "index");
  assert.equal(parseRoute("/ext-packages/community/a-b/0.1.0/a.apk").channel, "community");
  for (const p of ["/ext-packages/official/../1.0.0/a.apk", "/ext-index/official/other.json",
    "/ext-packages/official/Site/1.0.0/a.apk", "/ext-packages/official/s/1.0/a.apk",
    "/ext-packages/official/s/1.0.0/a.zip", "/avatar/x.png", "/ext-index//index.json",
    "/ext-index/official/index%2ejson", "/ext-packages/official/s/1.0.0/..apk"]) {
    assert.equal(parseRoute(p), null, p);
  }
});
test("index miss lalu KV hit + 304", async () => {
  const env = mockEnv();
  let r = await worker.fetch(req("/ext-index/official/index.json"), env);
  assert.equal(r.status, 200); assert.equal(r.headers.get("x-index-cache"), "miss");
  assert.equal(await r.text(), SIGNED_INDEX);
  r = await worker.fetch(req("/ext-index/official/index.json"), env);
  assert.equal(r.headers.get("x-index-cache"), "hit");
  r = await worker.fetch(req("/ext-index/official/index.json",
    { headers: { "if-none-match": '"idx1"' } }), env);
  assert.equal(r.status, 304);
});
test("paket apk immutable, range, head, method", async () => {
  const env = mockEnv();
  const p = "/ext-packages/official/animeku/1.2.3/animeku-1.2.3.apk";
  let r = await worker.fetch(req(p), env);
  assert.equal(r.status, 200);
  assert.match(r.headers.get("cache-control"), /immutable/);
  assert.equal(await r.text(), "APKDATA123");
  r = await worker.fetch(req(p, { headers: { range: "bytes=3-6" } }), env);
  assert.equal(r.status, 206); assert.equal(await r.text(), "DATA");
  assert.equal(r.headers.get("content-range"), "bytes 3-6/10");
  r = await worker.fetch(req(p, { method: "HEAD" }), env);
  assert.equal(r.status, 200); assert.equal(await r.text(), "");
  r = await worker.fetch(req(p, { method: "POST" }), env);
  assert.equal(r.status, 405);
  r = await worker.fetch(req("/ext-packages/official/animeku/9.9.9/x.apk"), env);
  assert.equal(r.status, 404);
});
test("belum terkonfigurasi jujur 503, query ditolak", async () => {
  let r = await worker.fetch(req("/health"), {});
  assert.equal(r.status, 503);
  r = await worker.fetch(req("/ext-index/official/index.json?x=1"), mockEnv());
  assert.equal(r.status, 404);
});

test("KV beracun tidak disajikan, jatuh ke R2", async () => {
  const env = mockEnv();
  env._kv.set("index:official", JSON.stringify({ body: "bukan json", etag: '"x"' }));
  const r = await worker.fetch(req("/ext-index/official/index.json"), env);
  assert.equal(r.status, 200);
  assert.equal(r.headers.get("x-index-cache"), "miss");
  assert.equal(await r.text(), SIGNED_INDEX);
});

test("index tak bertanda tangan tidak disajikan", async () => {
  assert.equal(signedIndexShapeOk(SIGNED_INDEX, "official"), true);
  assert.equal(signedIndexShapeOk('{"v":1}', "official"), false);
  assert.equal(signedIndexShapeOk(SIGNED_INDEX, "community"), false);
  const env = mockEnv();
  env.EXT_PACKAGES.get = async () => ({ body: '{"v":1}', size: 7,
    etag: "x", httpEtag: '"x"', text: async () => '{"v":1}' });
  const r = await worker.fetch(req("/ext-index/official/index.json"), env);
  assert.equal(r.status, 502);
});
