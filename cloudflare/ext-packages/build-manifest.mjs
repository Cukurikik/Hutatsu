// Hutatsu CF1 — bangun manifest publish dari file APK lokal.
//
// Input spec: {entries:[{channel,siteId,version,fileName,nsfw,
// localPath}]}. sha256+size DIHITUNG dari file (bukan diketik
// tangan), APK wajib berawalan magic ZIP (PK\x03\x04), entri
// divalidasi fail-closed oleh validateEntry publish.mjs
// (allowlist site/version/file, blacklist, field kredensial
// ditolak). Output manifest siap publish.mjs:
// {entries:[...sha256,size], localFiles:{"site@version":path}}.
// Nol jaringan, nol kredensial.
import { readFile, writeFile } from "node:fs/promises";
import { resolve } from "node:path";
import { sha256Hex, validateEntry } from "./publish.mjs";

function fail(msg) { throw new Error(`build-manifest: ${msg}`); }

export async function buildManifest(spec, readBytes = (p) => readFile(p)) {
  if (!spec || typeof spec !== "object" || !Array.isArray(spec.entries)) {
    fail("spec wajib {entries:[...]}");
  }
  if (spec.entries.length > 512) fail("entries maks 512");
  const seen = new Set();
  const entries = [];
  const localFiles = {};
  for (let i = 0; i < spec.entries.length; i++) {
    const raw = spec.entries[i];
    if (!raw || typeof raw !== "object" || Array.isArray(raw)) fail(`entries[${i}] bukan objek`);
    const { localPath, ...rest } = raw;
    if (typeof localPath !== "string" || !localPath) fail(`entries[${i}] localPath wajib`);
    const id = `${rest.siteId}@${rest.version}`;
    if (seen.has(id)) fail(`entri duplikat ${id}`);
    seen.add(id);
    let bytes;
    try { bytes = await readBytes(resolve(localPath)); }
    catch { fail(`entries[${i}] file tidak terbaca: ${localPath}`); }
    if (bytes.length < 4 || bytes[0] !== 0x50 || bytes[1] !== 0x4b ||
        bytes[2] !== 0x03 || bytes[3] !== 0x04) {
      fail(`entries[${i}] bukan APK/ZIP (magic PK hilang): ${localPath}`);
    }
    const entry = validateEntry({ ...rest, sha256: sha256Hex(bytes), size: bytes.length }, i);
    entries.push(entry);
    localFiles[id] = localPath;
  }
  entries.sort((a, b) => `${a.siteId}@${a.version}`.localeCompare(`${b.siteId}@${b.version}`));
  return { entries, localFiles };
}

async function main(argv) {
  const args = Object.fromEntries(argv.filter((a) => a.startsWith("--")).map((a) => {
    const [k, v] = a.slice(2).split("=");
    return [k, v ?? "true"];
  }));
  if (!args.spec || !args.out) fail("pakai: node build-manifest.mjs --spec=spec.json --out=manifest.official.json [--force]");
  const spec = JSON.parse(await readFile(args.spec, "utf8"));
  const manifest = await buildManifest(spec);
  await writeFile(args.out, JSON.stringify(manifest, null, 2) + "\n",
    { flag: args.force === "true" ? "w" : "wx" });
  console.log(JSON.stringify({
    out: args.out, entries: manifest.entries.length,
    sites: manifest.entries.map((e) => `${e.siteId}@${e.version}`),
  }, null, 2));
}

if (import.meta.url === `file://${process.argv[1]}`) {
  main(process.argv.slice(2)).catch((e) => { console.error(e.message); process.exit(1); });
}
