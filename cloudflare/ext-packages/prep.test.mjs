// CF1 prep tests: keygen aman, build-manifest, preflight,
// publish --validate-only/--index-only + invalidasi KV.
// Semua lokal/temp; nol jaringan, nol kredensial sungguhan.
import test from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync } from "node:crypto";
import { mkdtemp, writeFile, readFile, stat, mkdir, chmod } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { generateSigningKey, checkSigningKey } from "./keygen.mjs";
import { buildManifest } from "./build-manifest.mjs";
import { runPreflight } from "./preflight.mjs";
import {
  buildPublishPlan, executePlan, validateManifest, verifySignedIndex,
} from "./publish.mjs";

const apkBytes = Buffer.concat([Buffer.from([0x50, 0x4b, 0x03, 0x04]), Buffer.from("fake-apk-body")]);

test("keygen: privat di luar repo mode 0600, laporan hanya publik", async () => {
  const dir = await mkdtemp(join(tmpdir(), "hutatsu-cf1-key-"));
  const out = join(dir, "ext-signing-key.pem");
  const report = await generateSigningKey({ outPath: out, keyId: "hutatsu-ext-2026", repoRoot: "/repo" });
  assert.equal(report.mode, "0600");
  assert.equal((await stat(out)).mode & 0o777, 0o600);
  assert.equal(Buffer.from(report.publicKey, "base64").length, 32);
  assert.match(report.dartPin, /hutatsuExtIndexPublicKeyBase64/);
  assert.doesNotMatch(JSON.stringify(report), /PRIVATE KEY/);
  await assert.rejects(
    () => generateSigningKey({ outPath: out, repoRoot: "/repo" }), /menolak menimpa/);
  await assert.rejects(
    () => generateSigningKey({ outPath: "/repo/key.pem", repoRoot: "/repo" }), /di dalam repo/);
  const check = await checkSigningKey({ keyFile: out, keyId: "hutatsu-ext-2026" });
  assert.equal(check.publicKey, report.publicKey);
  assert.equal(check.modeSafe, true);
});

test("build-manifest: hash/size dari file, tolak bukan APK + duplikat", async () => {
  const dir = await mkdtemp(join(tmpdir(), "hutatsu-cf1-apk-"));
  const apk = join(dir, "animeku-1.2.3.apk");
  await writeFile(apk, apkBytes);
  const spec = { entries: [{ channel: "official", siteId: "animeku", version: "1.2.3",
    fileName: "animeku-1.2.3.apk", nsfw: false, localPath: apk }] };
  const manifest = await buildManifest(spec);
  assert.equal(manifest.entries[0].size, apkBytes.length);
  assert.match(manifest.entries[0].sha256, /^[0-9a-f]{64}$/);
  assert.equal(manifest.localFiles["animeku@1.2.3"], apk);
  const summary = await validateManifest(manifest, "official");
  assert.equal(summary.checkedLocalFiles, 1);
  const bad = join(dir, "bad.apk");
  await writeFile(bad, "bukan zip");
  await assert.rejects(() => buildManifest({ entries: [{ ...spec.entries[0], localPath: bad }] }),
    /bukan APK\/ZIP/);
  await assert.rejects(() => buildManifest({ entries: [spec.entries[0], spec.entries[0]] }),
    /duplikat/);
  await assert.rejects(() => validateManifest(
    { entries: [{ ...manifest.entries[0], sha256: "b".repeat(64) }], localFiles: manifest.localFiles },
    "official"), /hash\/size tidak cocok/);
});

test("index-only: hanya index naik, tanda tangan tetap valid", () => {
  const { privateKey } = generateKeyPairSync("ed25519");
  const pem = privateKey.export({ type: "pkcs8", format: "pem" });
  const entry = { channel: "official", siteId: "animeku", version: "1.2.3",
    fileName: "animeku-1.2.3.apk", sha256: "a".repeat(64), size: 1234, nsfw: false };
  const plan = buildPublishPlan({ channel: "official", entries: [entry],
    generatedAt: "2026-12-20T00:00:00.000Z", keyId: "hutatsu-ext-test",
    privateKeyPem: pem, indexOnly: true });
  assert.equal(plan.uploads.length, 1);
  assert.equal(plan.uploads[0].key, "ext-index/official/index.json");
  assert.equal(verifySignedIndex(plan.index), true);
  const empty = buildPublishPlan({ channel: "official", entries: [],
    generatedAt: "2026-12-20T00:00:00.000Z", keyId: "hutatsu-ext-test",
    privateKeyPem: pem, indexOnly: true });
  assert.equal(empty.index.entries.length, 0);
  assert.equal(verifySignedIndex(empty.index), true);
});

test("executePlan: invalidasi KV sesudah index, temp dibersihkan", async () => {
  const dir = await mkdtemp(join(tmpdir(), "hutatsu-cf1-bin-"));
  const log = join(dir, "npx.log");
  const fakeNpx = join(dir, "npx");
  await writeFile(fakeNpx, `#!/bin/sh\necho "$@" >> "${log}"\n`);
  await chmod(fakeNpx, 0o755);
  const { privateKey } = generateKeyPairSync("ed25519");
  const pem = privateKey.export({ type: "pkcs8", format: "pem" });
  const plan = buildPublishPlan({ channel: "official", entries: [],
    generatedAt: "2026-12-20T00:00:00.000Z", keyId: "hutatsu-ext-test",
    privateKeyPem: pem, indexOnly: true });
  const result = await executePlan(plan, {
    PATH: `${dir}:${process.env.PATH}`,
    CLOUDFLARE_API_TOKEN: "test-token-not-real",
    CLOUDFLARE_ACCOUNT_ID: "test-account-not-real",
    EXT_INDEX_KV_NAMESPACE_ID: "f".repeat(32),
  });
  assert.equal(result.kvInvalidated, true);
  const calls = await readFile(log, "utf8");
  assert.match(calls, /r2 object put hutatsu-ext-packages\/ext-index\/official\/index\.json/);
  assert.match(calls, /kv key delete --namespace-id=f{32} index:official --remote/);
  assert.ok(calls.indexOf("r2 object put") < calls.indexOf("kv key delete"));
});

test("preflight: gerbang jujur tanpa secret", async () => {
  const root = await mkdtemp(join(tmpdir(), "hutatsu-cf1-pre-"));
  await writeFile(join(root, "wrangler.toml"), [
    'name = "hutatsu-ext-packages"',
    "[[r2_buckets]]", 'binding = "EXT_PACKAGES"', 'bucket_name = "hutatsu-ext-packages"',
    "[[kv_namespaces]]", 'binding = "EXT_INDEX_KV"', `id = "${"a".repeat(32)}"`,
    "[vars]", 'BILLING_ALERT_CONFIRMED = "false"',
  ].join("\n"));
  await writeFile(join(root, "manifest.official.json"),
    JSON.stringify({ entries: [], localFiles: {} }));
  const report = await runPreflight({ root, env: {} });
  const byId = Object.fromEntries(report.gates.map((g) => [g.id, g.status]));
  assert.equal(byId["r2-bucket-binding"], "pass");
  assert.equal(byId["kv-namespace-id"], "pass");
  assert.equal(byId["billing-alert"], "blocked");
  assert.equal(byId["manifest-official"], "blocked"); // 0 entri, jujur
  assert.equal(byId["cloudflare-server-credentials"], "blocked");
  assert.equal(byId["signing-key"], "blocked");
  assert.equal(report.readyToDeployWorker, false);
  assert.equal(report.readyToPublish, false);
  assert.doesNotMatch(JSON.stringify(report), /PRIVATE KEY|test-token/);
});
