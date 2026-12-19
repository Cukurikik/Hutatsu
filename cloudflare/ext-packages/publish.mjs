// Hutatsu Ekstensi Terkelola R2.2 — pipeline publish bertanda tangan.
// Server/CI saja. Default DRY-RUN: hanya mencetak rencana unggah.
// --execute wajib kredensial server di env (CLOUDFLARE_API_TOKEN +
// CLOUDFLARE_ACCOUNT_ID) dan kunci privat Ed25519 di file lokal CI
// (EXT_INDEX_SIGNING_KEY_FILE). Tidak ada kredensial di repo/aplikasi.
// Resmi: APK apa adanya ke ext-packages/official/... + index
// bertanda tangan. Komunitas: paket ke ext-quarantine/... (tidak
// disajikan Worker), index komunitas menandai verified:false dan
// quarantineUntil; user tetap memilih sendiri unduh/pasang.
import { createHash, createPrivateKey, createPublicKey, sign as cryptoSign, verify as cryptoVerify } from "node:crypto";
import { readFile } from "node:fs/promises";
import { spawn } from "node:child_process";

export const INDEX_SCHEMA = 2;
export const CHANNELS = new Set(["official", "community"]);
const SITE_RE = /^[a-z0-9][a-z0-9-]{0,63}$/;
const VERSION_RE = /^[0-9]+\.[0-9]+\.[0-9]+(?:[-+][0-9A-Za-z.-]+)?$/;
const FILE_RE = /^[a-z0-9][a-z0-9._-]*\.apk$/;
const SHA_RE = /^[0-9a-f]{64}$/;
const KEY_ID_RE = /^[a-z0-9][a-z0-9-]{0,63}$/;
const BLACKLIST_SITES = new Set(["animeindo", "animeindo-cloud", "myanimeku"]);
const ENTRY_FIELDS = new Set(["channel","siteId","version","fileName","sha256","size","nsfw"]);
const CREDENTIAL_RE = /(api[_-]?key|token|secret|password|credential|account[_-]?id|private)/i;

export function canonicalJson(value) {
  if (value === null || typeof value !== "object") return JSON.stringify(value);
  if (Array.isArray(value)) return `[${value.map(canonicalJson).join(",")}]`;
  const keys = Object.keys(value).sort();
  return `{${keys.map((k) => `${JSON.stringify(k)}:${canonicalJson(value[k])}`).join(",")}}`;
}
export function sha256Hex(bytes) {
  return createHash("sha256").update(bytes).digest("hex");
}
function fail(msg) { throw new Error(`publish: ${msg}`); }

export function validateEntry(raw, index = 0) {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) fail(`entries[${index}] bukan objek`);
  for (const k of Object.keys(raw)) {
    if (CREDENTIAL_RE.test(k)) fail(`entries[${index}] field kredensial "${k}" dilarang`);
    if (!ENTRY_FIELDS.has(k)) fail(`entries[${index}] field tak dikenal "${k}"`);
  }
  for (const k of ENTRY_FIELDS) if (!(k in raw)) fail(`entries[${index}] field wajib "${k}" hilang`);
  const e = { ...raw };
  if (!CHANNELS.has(e.channel)) fail(`entries[${index}] channel tidak dikenal`);
  if (typeof e.siteId !== "string" || !SITE_RE.test(e.siteId)) fail(`entries[${index}] siteId di luar allowlist`);
  if (BLACKLIST_SITES.has(e.siteId)) fail(`entries[${index}] siteId blacklist "${e.siteId}"`);
  if (typeof e.version !== "string" || !VERSION_RE.test(e.version)) fail(`entries[${index}] version bukan semver`);
  if (typeof e.fileName !== "string" || !FILE_RE.test(e.fileName) || e.fileName.includes("..")) fail(`entries[${index}] fileName di luar allowlist`);
  if (typeof e.sha256 !== "string" || !SHA_RE.test(e.sha256)) fail(`entries[${index}] sha256 wajib 64 hex kecil`);
  if (!Number.isSafeInteger(e.size) || e.size <= 0 || e.size > 512 * 1024 * 1024) fail(`entries[${index}] size tidak wajar`);
  if (typeof e.nsfw !== "boolean") fail(`entries[${index}] nsfw wajib boolean eksplisit`);
  return e;
}

export function packageKey(e) {
  // Komunitas masuk karantina: prefix ini sengaja tidak ada di
  // allowlist Worker R2.1, jadi tidak bisa diunduh publik sebelum
  // promosi manual sesudah karantina + cek tanda tangan/hash.
// CF1 prep: --validate-only memeriksa manifest+file lokal tanpa
// kunci/kredensial; --index-only menerbitkan ulang index saja
// (paket sudah di R2, untuk republish mingguan); sesudah index
// naik, cache KV diinvalidasi bila EXT_INDEX_KV_NAMESPACE_ID di
// env server terisi.
  const prefix = e.channel === "official" ? "ext-packages" : "ext-quarantine";
  return `${prefix}/${e.channel}/${e.siteId}/${e.version}/${e.fileName}`;
}

export function buildSignedIndex({ channel, entries, generatedAt, keyId, privateKeyPem, quarantineDays = 7 }) {
  if (!CHANNELS.has(channel)) fail("channel tidak dikenal");
  if (!KEY_ID_RE.test(keyId || "")) fail("keyId di luar allowlist");
  const gen = new Date(generatedAt);
  if (Number.isNaN(gen.getTime())) fail("generatedAt tidak terbaca");
  if (!Array.isArray(entries) || entries.length > 512) fail("entries wajib array maks 512");
  const seen = new Set();
  const clean = entries.map((raw, i) => {
    const e = validateEntry(raw, i);
    if (e.channel !== channel) fail(`entries[${i}] channel tidak cocok index ${channel}`);
    const id = `${e.siteId}@${e.version}`;
    if (seen.has(id)) fail(`entri duplikat ${id}`);
    seen.add(id);
    const quarantineUntil = channel === "community"
      ? new Date(gen.getTime() + quarantineDays * 86400000).toISOString() : null;
    return { ...e, key: packageKey(e), verified: channel === "official", quarantineUntil };
  }).sort((a, b) => `${a.siteId}@${a.version}`.localeCompare(`${b.siteId}@${b.version}`));
  const payload = { schemaVersion: INDEX_SCHEMA, channel, generatedAt: gen.toISOString(), entries: clean };
  const canonical = canonicalJson(payload);
  const key = createPrivateKey(privateKeyPem);
  if (key.asymmetricKeyType !== "ed25519") fail("kunci penandatangan wajib Ed25519");
  const signature = cryptoSign(null, Buffer.from(canonical, "utf8"), key).toString("base64");
  const publicKey = createPublicKey(key).export({ type: "spki", format: "der" });
  // SPKI Ed25519: 12 byte prefix + 32 byte kunci publik mentah.
  const publicKeyRaw = Buffer.from(publicKey).subarray(-32).toString("base64");
  return { ...payload, signature: { alg: "Ed25519", keyId, value: signature, publicKey: publicKeyRaw } };
}

export function verifySignedIndex(index) {
  if (!index || typeof index !== "object") return false;
  const { signature, ...payload } = index;
  if (!signature || signature.alg !== "Ed25519" || !KEY_ID_RE.test(signature.keyId || "")) return false;
  try {
    const spki = Buffer.concat([Buffer.from("302a300506032b6570032100", "hex"),
      Buffer.from(signature.publicKey, "base64")]);
    const pub = createPublicKey({ key: spki, format: "der", type: "spki" });
    return cryptoVerify(null, Buffer.from(canonicalJson(payload), "utf8"), pub,
      Buffer.from(signature.value, "base64"));
  } catch { return false; }
}

export async function validateManifest(manifest, channel, { checkLocalFiles = true } = {}) {
  if (!CHANNELS.has(channel)) fail("channel tidak dikenal");
  if (!manifest || typeof manifest !== "object" || !Array.isArray(manifest.entries)) {
    fail("manifest wajib {entries:[...]}");
  }
  if (manifest.entries.length > 512) fail("entries maks 512");
  const seen = new Set();
  const clean = manifest.entries.map((raw, i) => {
    const e = validateEntry(raw, i);
    if (e.channel !== channel) fail(`entries[${i}] channel tidak cocok index ${channel}`);
    const id = `${e.siteId}@${e.version}`;
    if (seen.has(id)) fail(`entri duplikat ${id}`);
    seen.add(id);
    return e;
  });
  let checkedLocalFiles = 0;
  if (checkLocalFiles) {
    const localFiles = manifest.localFiles || {};
    for (const e of clean) {
      const localPath = localFiles[`${e.siteId}@${e.version}`];
      if (!localPath) continue;
      let bytes;
      try { bytes = await readFile(localPath); }
      catch { fail(`file lokal tidak terbaca untuk ${e.siteId}@${e.version}`); }
      if (bytes.length !== e.size || sha256Hex(bytes) !== e.sha256) {
        fail(`hash/size tidak cocok untuk ${e.siteId}@${e.version}`);
      }
      checkedLocalFiles++;
    }
  }
  return { channel, entries: clean.length, checkedLocalFiles,
    sites: clean.map((e) => `${e.siteId}@${e.version}`) };
}

export function buildPublishPlan({ channel, entries, generatedAt, keyId, privateKeyPem, localFiles = {}, indexOnly = false }) {
  const index = buildSignedIndex({ channel, entries, generatedAt, keyId, privateKeyPem });
  // Republish mingguan: paket sudah di R2 dari publish pertama,
  // hanya index bertanda tangan segar yang naik (generatedAt baru
  // agar tidak basi >30 hari). Publish pertama tetap penuh.
  const uploads = indexOnly ? [] : index.entries.map((e) => ({
    key: e.key, sha256: e.sha256, size: e.size,
    localPath: localFiles[`${e.siteId}@${e.version}`] ?? null,
    immutable: true,
  }));
  uploads.push({ key: `ext-index/${channel}/index.json`,
    sha256: sha256Hex(Buffer.from(canonicalJson(index), "utf8")),
    size: Buffer.byteLength(canonicalJson(index)), localPath: null, immutable: false });
  return { dryRun: true, channel, index, uploads, indexOnly };
}

function run(cmd, args, env) {
  return new Promise((resolve, reject) => {
    const p = spawn(cmd, args, { env, stdio: "inherit" });
    p.on("error", reject);
    p.on("close", (code) => code === 0 ? resolve() : reject(new Error(`${cmd} exit ${code}`)));
  });
}

export async function executePlan(plan, env = process.env) {
  if (!env.CLOUDFLARE_API_TOKEN || !env.CLOUDFLARE_ACCOUNT_ID) {
    fail("--execute butuh kredensial server CLOUDFLARE_API_TOKEN + CLOUDFLARE_ACCOUNT_ID di env CI; tidak deploy tanpa itu");
  }
  for (const up of plan.uploads) {
    if (up.key.endsWith("index.json")) continue;
    if (!up.localPath) fail(`localPath hilang untuk ${up.key}; APK resmi diunggah apa adanya dari file lokal CI`);
    const bytes = await readFile(up.localPath);
    if (bytes.length !== up.size || sha256Hex(bytes) !== up.sha256) {
      fail(`hash/size tidak cocok untuk ${up.key}; unggah dibatalkan sebelum index berubah`);
    }
  }
  // Paket dulu, index terakhir: index tidak pernah menunjuk paket
  // yang belum ada. Wrangler membaca kredensial dari env CI saja.
  for (const up of plan.uploads) {
    if (up.key.endsWith("index.json")) continue;
    await run("npx", ["wrangler", "r2", "object", "put",
      `hutatsu-ext-packages/${up.key}`, "--file", up.localPath,
      "--content-type", "application/vnd.android.package-archive", "--remote"], env);
  }
  const { writeFile, mkdtemp, rm } = await import("node:fs/promises");
  const { tmpdir } = await import("node:os");
  const dir = await mkdtemp(`${tmpdir()}/hutatsu-ext-index-`);
  try {
    const indexPath = `${dir}/index.json`;
    await writeFile(indexPath, canonicalJson(plan.index));
    await run("npx", ["wrangler", "r2", "object", "put",
      `hutatsu-ext-packages/ext-index/${plan.channel}/index.json`,
      "--file", indexPath, "--content-type", "application/json", "--remote"], env);
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
  // Invalidasi cache KV agar index baru tidak tertahan TTL.
  // Opsional: tanpa namespace id di env server, cache basi
  // maksimal TTL Worker (300 dtk) lalu segar sendiri.
  let kvInvalidated = false;
  const kvId = env.EXT_INDEX_KV_NAMESPACE_ID;
  if (kvId) {
    if (!/^[0-9a-f]{32}$/.test(kvId)) fail("EXT_INDEX_KV_NAMESPACE_ID bukan id KV 32 hex");
    await run("npx", ["wrangler", "kv", "key", "delete",
      `--namespace-id=${kvId}`, `index:${plan.channel}`, "--remote"], env);
    kvInvalidated = true;
  }
  return { dryRun: false, uploaded: plan.uploads.length, kvInvalidated };
}

async function main(argv) {
  const args = Object.fromEntries(argv.filter((a) => a.startsWith("--")).map((a) => {
    const [k, v] = a.slice(2).split("="); return [k, v ?? "true"];
  }));
  if (!args.manifest || !args.channel ||
      (args["validate-only"] !== "true" && !args["key-id"])) {
    fail("pakai: node publish.mjs --manifest=manifest.json --channel=official --key-id=hutatsu-ext-2026 [--execute|--index-only] | --validate-only");
  }
  const manifest = JSON.parse(await readFile(args.manifest, "utf8"));
  if (args["validate-only"] === "true") {
    // Tanpa kunci/kredensial: cocok untuk CI/preflight lokal.
    console.log(JSON.stringify({ validateOnly: true,
      ...(await validateManifest(manifest, args.channel)) }, null, 2));
    return;
  }
  const keyFile = process.env.EXT_INDEX_SIGNING_KEY_FILE;
  if (!keyFile) fail("EXT_INDEX_SIGNING_KEY_FILE wajib menunjuk kunci privat Ed25519 di CI/server");
  const privateKeyPem = await readFile(keyFile, "utf8");
  const plan = buildPublishPlan({
    channel: args.channel, entries: manifest.entries,
    generatedAt: args["generated-at"] || new Date().toISOString(),
    keyId: args["key-id"], privateKeyPem, localFiles: manifest.localFiles || {},
    indexOnly: args["index-only"] === "true",
  });
  if (args.execute === "true") {
    console.log(JSON.stringify(await executePlan(plan)));
  } else {
    console.log(JSON.stringify({ dryRun: true, channel: plan.channel,
      uploads: plan.uploads, index: plan.index }, null, 2));
  }
}
if (import.meta.url === `file://${process.argv[1]}`) {
  main(process.argv.slice(2)).catch((e) => { console.error(e.message); process.exit(1); });
}
