import test from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync } from "node:crypto";
import { buildPublishPlan, buildSignedIndex, canonicalJson, executePlan, validateEntry, verifySignedIndex } from "./publish.mjs";

const { privateKey } = generateKeyPairSync("ed25519");
const pem = privateKey.export({ type: "pkcs8", format: "pem" });
const entry = (over = {}) => ({ channel: "official", siteId: "animeku", version: "1.2.3",
  fileName: "animeku-1.2.3.apk", sha256: "a".repeat(64), size: 1234, nsfw: false, ...over });
const base = { generatedAt: "2026-12-19T00:00:00.000Z", keyId: "hutatsu-ext-test", privateKeyPem: pem };

test("index resmi bertanda tangan, kanonik, terverifikasi", () => {
  const idx = buildSignedIndex({ channel: "official", entries: [entry()], ...base });
  assert.equal(idx.entries[0].key, "ext-packages/official/animeku/1.2.3/animeku-1.2.3.apk");
  assert.equal(idx.entries[0].verified, true);
  assert.equal(idx.entries[0].quarantineUntil, null);
  assert.equal(verifySignedIndex(idx), true);
  const tampered = structuredClone(idx); tampered.entries[0].sha256 = "b".repeat(64);
  assert.equal(verifySignedIndex(tampered), false);
  assert.equal(canonicalJson({ b: 1, a: [2, { d: 4, c: 3 }] }), "{\"a\":[2,{\"c\":3,\"d\":4}],\"b\":1}");
});
test("komunitas karantina, tidak verified, prefix tidak disajikan", () => {
  const idx = buildSignedIndex({ channel: "community",
    entries: [entry({ channel: "community" })], ...base });
  assert.match(idx.entries[0].key, /^ext-quarantine\/community\//);
  assert.equal(idx.entries[0].verified, false);
  assert.equal(idx.entries[0].quarantineUntil, "2026-12-26T00:00:00.000Z");
});
test("plan dry-run paket dulu index terakhir", () => {
  const plan = buildPublishPlan({ channel: "official", entries: [entry()], ...base,
    localFiles: { "animeku@1.2.3": "/ci/animeku.apk" } });
  assert.equal(plan.dryRun, true);
  assert.match(plan.uploads[0].key, /^ext-packages\//);
  assert.equal(plan.uploads.at(-1).key, "ext-index/official/index.json");
});
test("execute tanpa kredensial server ditolak", async () => {
  const plan = buildPublishPlan({ channel: "official", entries: [entry()], ...base });
  await assert.rejects(() => executePlan(plan, {}), /kredensial server/);
});
test("validasi fail-closed", () => {
  for (const bad of [entry({ siteId: "../etc" }), entry({ siteId: "animeindo" }),
    entry({ fileName: "a.zip" }), entry({ sha256: "XYZ" }), entry({ size: 0 }),
    entry({ nsfw: "no" }), { ...entry(), apiKey: "x" }, { ...entry(), extra: 1 }]) {
    assert.throws(() => validateEntry(bad), /publish:/);
  }
  assert.throws(() => buildSignedIndex({ channel: "official",
    entries: [entry(), entry()], ...base }), /duplikat/);
  assert.throws(() => buildSignedIndex({ channel: "official",
    entries: [entry({ channel: "community" })], ...base }), /tidak cocok/);
});
