// Hutatsu CF1 — preflight gerbang deploy/publish Ekstensi
// Terkelola. Read-only, nol jaringan, nol nilai secret dicetak
// (hanya boolean ada/tidak). Menjawab jujur: apa yang sudah siap,
// apa yang masih gerbang owner/server, sebelum deploy Worker
// ext-packages atau publish index v2 pertama.
import { readFile } from "node:fs/promises";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { validateManifest } from "./publish.mjs";
import { checkSigningKey } from "./keygen.mjs";

const scriptDir = dirname(fileURLToPath(import.meta.url));
const KV_ID_RE = /^[0-9a-f]{32}$/;

async function readOrNull(path) {
  try { return await readFile(path, "utf8"); } catch { return null; }
}

export async function runPreflight({ root = scriptDir, env = process.env } = {}) {
  const gates = [];
  const gate = (id, status, detail) => gates.push({ id, status, detail });

  const wrangler = await readOrNull(resolve(root, "wrangler.toml"));
  if (!wrangler) {
    gate("wrangler", "missing", "wrangler.toml tidak ditemukan");
  } else {
    const bucket = /bucket_name\s*=\s*"([^"]+)"/.exec(wrangler)?.[1];
    gate("r2-bucket-binding",
      bucket === "hutatsu-ext-packages" ? "pass" : "blocked",
      `bucket_name=${bucket ?? "(tidak ada)"} (live: privat, r2.dev mati)`);
    const kvId = /\[\[kv_namespaces\]\][\s\S]*?id\s*=\s*"([^"]+)"/.exec(wrangler)?.[1];
    gate("kv-namespace-id",
      kvId && KV_ID_RE.test(kvId) ? "pass" : "blocked",
      kvId && KV_ID_RE.test(kvId)
        ? "KV id asli terisi (HUTATSU_EXT_INDEX live)"
        : "KV id masih placeholder; isi id namespace live");
    const billing = /BILLING_ALERT_CONFIRMED\s*=\s*"([^"]+)"/.exec(wrangler)?.[1];
    gate("billing-alert",
      billing === "true" ? "pass" : "blocked",
      billing === "true"
        ? "flag true; tetap verifikasi alert aktif di dashboard sebelum deploy"
        : "flag false: Worker fail-closed 503. Aktifkan billing alert Cloudflare lalu set true (gerbang owner)");
  }

  const manifestText = await readOrNull(resolve(root, "manifest.official.json"));
  if (!manifestText) {
    gate("manifest-official", "missing",
      "manifest.official.json belum ada; bangun via build-manifest.mjs dari APK resmi");
  } else {
    try {
      const manifest = JSON.parse(manifestText);
      const summary = await validateManifest(manifest, "official", { checkLocalFiles: false });
      gate("manifest-official", summary.entries > 0 ? "pass" : "blocked",
        summary.entries > 0
          ? `${summary.entries} entri resmi valid`
          : "manifest valid tetapi 0 entri: publish pertama hanya membuktikan pipeline, belum ada konten paket");
    } catch (e) {
      gate("manifest-official", "blocked", `manifest tidak valid: ${e.message}`);
    }
  }

  const hasCf = Boolean(env.CLOUDFLARE_API_TOKEN && env.CLOUDFLARE_ACCOUNT_ID);
  gate("cloudflare-server-credentials", hasCf ? "pass" : "blocked",
    hasCf ? "env server terisi (nilai tidak dicetak)"
          : "CLOUDFLARE_API_TOKEN+CLOUDFLARE_ACCOUNT_ID belum di env server/CI (gerbang owner; jangan masuk repo/aplikasi)");

  if (!env.EXT_INDEX_SIGNING_KEY_FILE) {
    gate("signing-key", "blocked",
      "EXT_INDEX_SIGNING_KEY_FILE belum diset; buat sekali via keygen.mjs di luar repo lalu simpan sebagai secret CI (gerbang owner)");
  } else {
    try {
      const check = await checkSigningKey({ keyFile: env.EXT_INDEX_SIGNING_KEY_FILE });
      gate("signing-key", check.modeSafe ? "pass" : "blocked",
        check.modeSafe
          ? `kunci Ed25519 terbaca, mode ${check.mode}, keyId ${check.keyId} (kunci privat tidak dicetak)`
          : `mode file kunci ${check.mode} terlalu terbuka; wajib 0600`);
    } catch (e) {
      gate("signing-key", "blocked", e.message);
    }
  }

  const byId = Object.fromEntries(gates.map((g) => [g.id, g.status]));
  return {
    gates,
    // Deploy Worker butuh binding+billing; publish butuh
    // kredensial server + kunci + manifest (0 entri pun boleh
    // untuk pembuktian pipeline, dicatat di gate manifest).
    readyToDeployWorker: ["r2-bucket-binding", "kv-namespace-id", "billing-alert"]
      .every((id) => byId[id] === "pass"),
    readyToPublish: byId["cloudflare-server-credentials"] === "pass" &&
      byId["signing-key"] === "pass" && byId["manifest-official"] !== "missing" &&
      byId["manifest-official"] !== undefined,
    note: "Deploy Worker dari branch merge (bukan branch ronde); pin kunci publik di aplikasi sesudah publish pertama.",
  };
}

async function main(argv) {
  const strict = argv.includes("--strict");
  const report = await runPreflight();
  console.log(JSON.stringify(report, null, 2));
  if (strict && !(report.readyToDeployWorker && report.readyToPublish)) process.exit(1);
}

if (import.meta.url === `file://${process.argv[1]}`) {
  main(process.argv.slice(2)).catch((e) => { console.error(e.message); process.exit(1); });
}
