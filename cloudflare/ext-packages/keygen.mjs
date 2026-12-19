// Hutatsu CF1 — buat/periksa kunci penandatangan index Ekstensi
// Terkelola (Ed25519). Server/CI/owner saja.
//
// Aturan keras:
// - Kunci PRIVAT hanya ditulis ke file --out di LUAR repo, mode
//   0600, tidak pernah dicetak ke stdout/log/chat.
// - Menolak menimpa file yang sudah ada (rotasi = keyId baru).
// - Yang dicetak hanya kunci PUBLIK + keyId + potongan pin Dart.
// - --check memeriksa file kunci yang ada dan mencetak kunci
//   publiknya saja, untuk verifikasi sebelum publish/pin.
import { generateKeyPairSync, createPrivateKey, createPublicKey } from "node:crypto";
import { writeFile, readFile, stat } from "node:fs/promises";
import { resolve, dirname, sep } from "node:path";
import { fileURLToPath } from "node:url";

const KEY_ID_RE = /^[a-z0-9][a-z0-9-]{0,63}$/;
const scriptDir = dirname(fileURLToPath(import.meta.url));
// cloudflare/ext-packages -> akar repo dua tingkat di atasnya.
export const REPO_ROOT = resolve(scriptDir, "..", "..");

function fail(msg) { throw new Error(`keygen: ${msg}`); }

export function publicKeyRawBase64(privateKey) {
  const spki = createPublicKey(privateKey).export({ type: "spki", format: "der" });
  // SPKI Ed25519: 12 byte prefix + 32 byte kunci publik mentah.
  return Buffer.from(spki).subarray(-32).toString("base64");
}

export function pinReport(keyId, privateKey) {
  if (!KEY_ID_RE.test(keyId || "")) fail("keyId di luar allowlist");
  const publicKey = publicKeyRawBase64(privateKey);
  return {
    keyId,
    publicKey,
    dartPin: [
      `const String hutatsuExtIndexKeyId = '${keyId}';`,
      `const String hutatsuExtIndexPublicKeyBase64 = '${publicKey}';`,
    ].join("\n"),
    nextSteps: [
      "Simpan file kunci privat sebagai secret CI EXT_INDEX_SIGNING_KEY_PEM (jangan commit/chat).",
      "Pin dartPin di aplikasi pada ronde pin (public key + keyId saja).",
      "Publish pertama: publish.mjs --manifest=... --channel=official --key-id=" + keyId + " --execute",
    ],
  };
}

export async function generateSigningKey({ outPath, keyId = "hutatsu-ext-2026", repoRoot = REPO_ROOT }) {
  if (!outPath) fail("--out=<path di luar repo> wajib");
  if (!KEY_ID_RE.test(keyId || "")) fail("keyId di luar allowlist");
  const out = resolve(outPath);
  const root = resolve(repoRoot);
  if (out === root || out.startsWith(root + sep)) {
    fail("kunci privat dilarang di dalam repo; pilih path di luar repo");
  }
  try {
    await stat(out);
    fail("file tujuan sudah ada; menolak menimpa (rotasi pakai keyId + file baru)");
  } catch (e) {
    if (e && /menolak menimpa/.test(e.message)) throw e;
    if (!e || e.code !== "ENOENT") throw e;
  }
  const { privateKey } = generateKeyPairSync("ed25519");
  const pem = privateKey.export({ type: "pkcs8", format: "pem" });
  // wx: gagal bila file muncul di antara cek dan tulis.
  await writeFile(out, pem, { mode: 0o600, flag: "wx" });
  return { ...pinReport(keyId, privateKey), privateKeyFile: out, mode: "0600" };
}

export async function checkSigningKey({ keyFile, keyId = "hutatsu-ext-2026" }) {
  if (!keyFile) fail("--key-file=<path> wajib untuk --check");
  const pem = await readFile(resolve(keyFile), "utf8");
  let key;
  try { key = createPrivateKey(pem); } catch { fail("file kunci tidak terbaca sebagai kunci privat"); }
  if (key.asymmetricKeyType !== "ed25519") fail("kunci penandatangan wajib Ed25519");
  const st = await stat(resolve(keyFile));
  return {
    ...pinReport(keyId, key),
    privateKeyFile: resolve(keyFile),
    mode: (st.mode & 0o777).toString(8).padStart(4, "0"),
    modeSafe: (st.mode & 0o077) === 0,
  };
}

async function main(argv) {
  const args = Object.fromEntries(argv.filter((a) => a.startsWith("--")).map((a) => {
    const [k, v] = a.slice(2).split("=");
    return [k, v ?? "true"];
  }));
  const keyId = args["key-id"] || "hutatsu-ext-2026";
  const report = args.check === "true"
    ? await checkSigningKey({ keyFile: args["key-file"], keyId })
    : await generateSigningKey({ outPath: args.out, keyId });
  console.log(JSON.stringify(report, null, 2));
}

if (import.meta.url === `file://${process.argv[1]}`) {
  main(process.argv.slice(2)).catch((e) => { console.error(e.message); process.exit(1); });
}
