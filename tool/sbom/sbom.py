#!/usr/bin/env python3
"""D13: SBOM (CycloneDX) + audit lisensi/kerentanan dependensi Hutatsu.

Sumber kebenaran: pubspec.lock (versi ter-resolve persis) + berkas LICENSE
di pub-cache lokal (hasil `flutter pub get`). Nol dependency Python baru:
parser lockfile ditulis untuk subset YAML yang dihasilkan pub.

Subcommand:
  generate  Tulis SBOM CycloneDX 1.5 deterministik (urut nama, tanpa
            timestamp) untuk dependensi yang ikut rilis (bukan dev).
  audit     Gerbang rilis: lisensi tidak dikenal / copyleft kuat pada
            dependensi rilis dan kerentanan OSV (api.osv.dev, ekosistem
            Pub) menggagalkan audit kecuali ada entri allowlist beralasan
            dan belum kedaluwarsa. Jaringan OSV gagal = audit gagal
            (fail-closed), kecuali --offline yang menandai kerentanan
            TIDAK diperiksa secara eksplisit di laporan.

Tidak ada kredensial yang dibaca/ditulis. Query OSV hanya berisi nama
paket publik + versi dari lockfile.
"""

from __future__ import annotations

import argparse
import datetime
import hashlib
import json
import os
import re
import shutil
import sys
import urllib.error
import urllib.request

COPYLEFT_STRONG = {"GPL-2.0", "GPL-3.0", "AGPL-3.0", "LGPL-2.1", "LGPL-3.0"}
COPYLEFT_WEAK = {"MPL-2.0", "EPL-2.0", "EUPL-1.2"}

# Urutan penting: teks LGPL/GPL memuat frasa lisensi lain; periksa yang
# paling spesifik/kuat dulu. Pencocokan pada teks ternormalisasi huruf kecil.
_LICENSE_PATTERNS = [
    ("AGPL-3.0", ["gnu affero general public license", "agpl"]),
    ("LGPL-3.0", ["gnu lesser general public license", "version 3"]),
    ("LGPL-2.1", ["gnu lesser general public license"]),
    ("GPL-3.0", ["gnu general public license", "version 3"]),
    ("GPL-2.0", ["gnu general public license"]),
    ("MPL-2.0", ["mozilla public license"]),
    ("EPL-2.0", ["eclipse public license"]),
    ("Apache-2.0", ["apache license", "version 2.0"]),
    ("BSD-3-Clause", ["redistribution and use", "neither the name"]),
    ("BSD-2-Clause", ["redistribution and use"]),
    ("MIT", ["permission is hereby granted, free of charge"]),
    ("ISC", ["permission to use, copy, modify, and/or distribute"]),
    ("Unlicense", ["this is free and unencumbered software"]),
    ("Zlib", ["this software is provided 'as-is'"]),
    ("BSL-1.0", ["boost software license"]),
]


_TITLE_PATTERNS = [
    ("AGPL-3.0", "gnu affero general public license"),
    ("LGPL-3.0", "gnu lesser general public license"),
    ("GPL-3.0", "gnu general public license"),
    ("MPL-2.0", "mozilla public license"),
    ("EPL-2.0", "eclipse public license"),
    ("Apache-2.0", "apache license"),
    ("MIT", "mit license"),
    ("BSL-1.0", "boost software license"),
]


def detect_license(text: str) -> str:
    """Kembalikan id SPDX hasil heuristik, atau 'UNKNOWN' bila tidak yakin.

    Judul di awal berkas menang atas penyebutan lisensi lain di badan teks
    (teks MPL-2.0 menyebut GPL/LGPL/AGPL di definisinya — bukan berarti
    paketnya berlisensi itu). Versi GNU dibaca dari baris versi dekat
    judul; tanpa versi jelas, pola badan teks yang memutuskan.
    """
    head = " ".join(text.lower().split())[:600]
    # Judul yang muncul paling awal menang.
    titled = sorted(
        ((head.find(title), spdx) for spdx, title in _TITLE_PATTERNS
         if title in head))
    for _, spdx in titled[:1]:
        if True:
            if spdx == "LGPL-3.0" and "version 2.1" in head:
                return "LGPL-2.1"
            if spdx == "GPL-3.0" and "version 2" in head \
                    and "version 3" not in head:
                return "GPL-2.0"
            return spdx
    low = " ".join(text.lower().split())[:8000]
    for spdx, needles in _LICENSE_PATTERNS:
        if all(n in low for n in needles):
            return spdx
    return "UNKNOWN"


def parse_lockfile(text: str) -> list[dict]:
    """Parse subset pubspec.lock: nama, dependency, source, version, sha256,
    url git/path. Gagal keras pada entri yang tidak lengkap."""
    packages: list[dict] = []
    current: dict | None = None
    in_packages = False
    for raw in text.splitlines():
        if raw == "packages:":
            in_packages = True
            continue
        if not in_packages:
            continue
        if raw and not raw.startswith(" "):
            break  # seksi berikutnya (sdks:)
        m = re.match(r"^  ([A-Za-z0-9_]+):$", raw)
        if m:
            if current is not None:
                packages.append(current)
            current = {"name": m.group(1)}
            continue
        if current is None:
            continue
        m = re.match(r'^    dependency: "?([^"\n]+)"?$', raw)
        if m:
            current["dependency"] = m.group(1)
            continue
        m = re.match(r"^    source: (\w+)$", raw)
        if m:
            current["source"] = m.group(1)
            continue
        m = re.match(r'^    version: "?([^"\n]+)"?$', raw)
        if m:
            current["version"] = m.group(1)
            continue
        m = re.match(r'^      sha256: "?([0-9a-f]{64})"?$', raw)
        if m:
            current["sha256"] = m.group(1)
            continue
        m = re.match(r'^      url: "?([^"\n]+)"?$', raw)
        if m:
            current["url"] = m.group(1)
            continue
        m = re.match(r'^      path: "?([^"\n]+)"?$', raw)
        if m:
            current["path"] = m.group(1)
            continue
        m = re.match(r'^      resolved-ref: "?([^"\n]+)"?$', raw)
        if m:
            current["resolved_ref"] = m.group(1)
    if current is not None:
        packages.append(current)
    for pkg in packages:
        for field in ("dependency", "source", "version"):
            if field not in pkg:
                raise ValueError(f"lockfile entri {pkg['name']} tanpa {field}")
    return sorted(packages, key=lambda p: p["name"])


def _license_file_in(directory: str) -> str | None:
    if not os.path.isdir(directory):
        return None
    for entry in sorted(os.listdir(directory)):
        path = os.path.join(directory, entry)
        if entry.lower() == "licenses" and os.path.isdir(path):
            for sub in sorted(os.listdir(path)):
                sub_path = os.path.join(path, sub)
                if os.path.isfile(sub_path):
                    return sub_path
        if entry.lower().startswith("licen") and os.path.isfile(path):
            return path
    return None


def _license_file_upwards(directory: str, stop_at: str) -> str | None:
    """Cari LICENSE di direktori lalu induknya sampai stop_at (inklusif).
    Paket git subpath (media_kit_libs_ohos) lisensinya di root repo."""
    current = os.path.abspath(directory)
    stop_at = os.path.abspath(stop_at)
    while True:
        found = _license_file_in(current)
        if found:
            return found
        if current == stop_at or not current.startswith(stop_at):
            return None
        parent = os.path.dirname(current)
        if parent == current:
            return None
        current = parent


def find_license(pkg: dict, repo_root: str, pub_cache: str) -> tuple[str, str]:
    """(SPDX, asal bukti). UNKNOWN jujur bila berkas tidak ditemukan."""
    # (direktori mulai, batas naik) — hosted/sdk persis, git/path boleh
    # naik ke root checkout/repo karena lisensi subpaket sering di sana.
    candidates: list[tuple[str, str]] = []
    if pkg["source"] == "hosted":
        exact = os.path.join(pub_cache, "hosted", "pub.dev",
                             f"{pkg['name']}-{pkg['version']}")
        candidates.append((exact, exact))
    elif pkg["source"] == "git":
        git_root = os.path.join(pub_cache, "git")
        if os.path.isdir(git_root):
            repo_name = os.path.basename(
                pkg.get("url", "").rstrip("/")).removesuffix(".git")
            for entry in sorted(os.listdir(git_root)):
                if entry == "cache":
                    continue
                # Hanya checkout repo+ref paket ini; checkout lain yang
                # kebetulan punya LICENSE bukan bukti lisensi paket ini.
                if pkg.get("resolved_ref") and \
                        not entry.endswith(pkg["resolved_ref"]):
                    continue
                if repo_name and not entry.lower().startswith(
                        repo_name.lower()):
                    continue
                base = os.path.join(git_root, entry)
                sub = pkg.get("path", ".")
                candidates.append(
                    (os.path.normpath(os.path.join(base, sub)), base))
    elif pkg["source"] == "path":
        candidates.append((os.path.normpath(
            os.path.join(repo_root, pkg.get("path", "."))), repo_root))
    elif pkg["source"] == "sdk":
        # FLUTTER_ROOT tidak selalu ter-set (CI flutter-action mengesetnya,
        # shell lokal sering tidak) — tanpa fallback, 6 paket SDK Flutter
        # jadi UNKNOWN dan audit gagal palsu. Turunkan root dari biner
        # flutter di PATH, lalu lokasi konvensional ~/flutter.
        roots = [os.environ.get("FLUTTER_ROOT", "")]
        flutter_bin = shutil.which("flutter")
        if flutter_bin:
            roots.append(os.path.dirname(os.path.dirname(
                os.path.realpath(flutter_bin))))
        roots.append(os.path.expanduser("~/flutter"))
        for flutter_root in roots:
            if flutter_root and os.path.isdir(flutter_root):
                candidates.append((flutter_root, flutter_root))
                break
    for start, stop in candidates:
        lic = _license_file_upwards(start, stop)
        if lic:
            with open(lic, encoding="utf-8", errors="replace") as fh:
                return detect_license(fh.read()), os.path.basename(lic)
    return "UNKNOWN", "tidak ditemukan"


def is_shipped(pkg: dict) -> bool:
    return pkg["dependency"] != "direct dev"


def build_components(packages, repo_root, pub_cache, include_dev=False):
    components = []
    for pkg in packages:
        if not include_dev and not is_shipped(pkg):
            continue
        spdx, evidence = find_license(pkg, repo_root, pub_cache)
        comp = {
            "type": "library",
            "bom-ref": f"pkg:pub/{pkg['name']}@{pkg['version']}",
            "name": pkg["name"],
            "version": pkg["version"],
            "purl": f"pkg:pub/{pkg['name']}@{pkg['version']}",
            "licenses": [{"license": {"id": spdx}}] if spdx != "UNKNOWN"
            else [{"license": {"name": "UNKNOWN"}}],
            "properties": [
                {"name": "hutatsu:dependency", "value": pkg["dependency"]},
                {"name": "hutatsu:source", "value": pkg["source"]},
                {"name": "hutatsu:license-evidence", "value": evidence},
            ],
        }
        if pkg.get("sha256"):
            comp["hashes"] = [{"alg": "SHA-256", "content": pkg["sha256"]}]
        if pkg["source"] == "git" and pkg.get("url"):
            comp["externalReferences"] = [
                {"type": "vcs", "url": pkg["url"]}]
            comp["properties"].append(
                {"name": "hutatsu:resolved-ref",
                 "value": pkg.get("resolved_ref", "")})
        components.append(comp)
    return components


def build_sbom(packages, repo_root, pub_cache, app_version):
    components = build_components(packages, repo_root, pub_cache)
    digest = hashlib.sha256(
        json.dumps(components, sort_keys=True).encode()).hexdigest()
    return {
        "bomFormat": "CycloneDX",
        "specVersion": "1.5",
        "serialNumber": f"urn:uuid:{digest[:8]}-{digest[8:12]}-"
                        f"5{digest[13:16]}-a{digest[17:20]}-{digest[20:32]}",
        "version": 1,
        "metadata": {
            "component": {
                "type": "application",
                "name": "Hutatsu",
                "version": app_version,
                "bom-ref": "pkg:generic/hutatsu",
            },
            "tools": [{"vendor": "Hutatsu", "name": "tool/sbom/sbom.py",
                       "version": "1"}],
        },
        "components": components,
    }


def load_allowlist(path: str, today: datetime.date) -> list[dict]:
    if not os.path.exists(path):
        return []
    with open(path, encoding="utf-8") as fh:
        data = json.load(fh)
    entries = data.get("allow", [])
    for entry in entries:
        for field in ("kind", "package", "reason", "expires"):
            if not entry.get(field):
                raise ValueError(f"allowlist entri tanpa {field}: {entry}")
        expiry = datetime.date.fromisoformat(entry["expires"])
        entry["_expired"] = expiry < today
    return entries


def _allowed(entries, kind, package, key=None):
    for entry in entries:
        if entry["_expired"] or entry["kind"] != kind:
            continue
        if entry["package"] not in (package, "*"):
            continue
        if key is not None and entry.get("id") != key:
            continue
        return entry
    return None


def query_osv(packages, timeout=30):
    """POST querybatch OSV. Kembalikan {nama: [id kerentanan]}.
    Melempar OSError/URLError bila jaringan gagal (fail-closed di audit)."""
    queries = [
        {"package": {"name": p["name"], "ecosystem": "Pub"},
         "version": p["version"]}
        for p in packages if p["source"] == "hosted"
    ]
    findings: dict[str, list[str]] = {}
    # OSV querybatch menerima maks 1000 query; potong 500 demi aman.
    hosted = [p for p in packages if p["source"] == "hosted"]
    for start in range(0, len(queries), 500):
        chunk_q = queries[start:start + 500]
        chunk_p = hosted[start:start + 500]
        body = json.dumps({"queries": chunk_q}).encode()
        req = urllib.request.Request(
            "https://api.osv.dev/v1/querybatch", data=body,
            headers={"Content-Type": "application/json",
                     "User-Agent": "hutatsu-sbom-audit/1"})
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            payload = json.load(resp)
        results = payload.get("results", [])
        if len(results) != len(chunk_q):
            raise OSError("OSV mengembalikan jumlah hasil tidak cocok")
        for pkg, result in zip(chunk_p, results):
            vulns = [v["id"] for v in result.get("vulns", []) if v.get("id")]
            if vulns:
                findings[pkg["name"]] = sorted(vulns)
    return findings


def audit(packages, repo_root, pub_cache, allowlist, offline=False,
          osv_query=query_osv):
    shipped = [p for p in packages if is_shipped(p)]
    failures: list[str] = []
    warnings: list[str] = []
    license_counts: dict[str, int] = {}
    for pkg in shipped:
        spdx, _ = find_license(pkg, repo_root, pub_cache)
        license_counts[spdx] = license_counts.get(spdx, 0) + 1
        if spdx == "UNKNOWN":
            if not _allowed(allowlist, "license-unknown", pkg["name"]):
                failures.append(
                    f"lisensi tidak dikenal: {pkg['name']} {pkg['version']}")
        elif spdx in COPYLEFT_STRONG:
            if not _allowed(allowlist, "license-copyleft", pkg["name"]):
                failures.append(
                    f"copyleft kuat {spdx}: {pkg['name']} {pkg['version']}")
        elif spdx in COPYLEFT_WEAK:
            warnings.append(
                f"copyleft lemah {spdx}: {pkg['name']} {pkg['version']}")
    expired = [e for e in allowlist if e["_expired"]]
    for entry in expired:
        failures.append(
            f"allowlist kedaluwarsa {entry['expires']}: "
            f"{entry['kind']} {entry['package']}")
    vuln_checked = False
    vuln_findings: dict[str, list[str]] = {}
    if offline:
        warnings.append(
            "kerentanan OSV TIDAK diperiksa (--offline); "
            "bukan bukti bersih")
    else:
        try:
            vuln_findings = osv_query(shipped)
            vuln_checked = True
        except (OSError, urllib.error.URLError, ValueError) as exc:
            failures.append(f"query OSV gagal (fail-closed): {exc}")
        for name, ids in sorted(vuln_findings.items()):
            for vid in ids:
                if not _allowed(allowlist, "vulnerability", name, vid):
                    failures.append(f"kerentanan {vid}: {name}")
    report = {
        "shipped": len(shipped),
        "dev_excluded": len(packages) - len(shipped),
        "licenses": dict(sorted(license_counts.items())),
        "vulnerabilities_checked": vuln_checked,
        "vulnerabilities": vuln_findings,
        "warnings": warnings,
        "failures": failures,
    }
    return report


def _app_version(repo_root: str) -> str:
    with open(os.path.join(repo_root, "pubspec.yaml"),
              encoding="utf-8") as fh:
        for line in fh:
            m = re.match(r"^version:\s*(\S+)", line)
            if m:
                # Buang +build (version code): naik tiap ronde internal,
                # memasukkannya membuat SBOM basi di setiap ronde dan
                # gerbang kesegaran CI gagal walau lockfile tidak berubah
                # (run SBOM 50609453406, vc23830). Kesegaran SBOM hanya
                # soal dependensi + version name rilis.
                return m.group(1).split("+", 1)[0]
    return "unknown"


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", default=".")
    parser.add_argument("--pub-cache",
                        default=os.path.expanduser("~/.pub-cache"))
    sub = parser.add_subparsers(dest="command", required=True)
    gen = sub.add_parser("generate")
    gen.add_argument("--out", default="tool/sbom/sbom.cdx.json")
    aud = sub.add_parser("audit")
    aud.add_argument("--allowlist", default="tool/sbom/allowlist.json")
    aud.add_argument("--offline", action="store_true")
    aud.add_argument("--report", default="")
    args = parser.parse_args(argv)

    repo_root = os.path.abspath(args.repo)
    with open(os.path.join(repo_root, "pubspec.lock"),
              encoding="utf-8") as fh:
        packages = parse_lockfile(fh.read())

    if args.command == "generate":
        sbom = build_sbom(packages, repo_root, args.pub_cache,
                          _app_version(repo_root))
        out_path = os.path.join(repo_root, args.out)
        os.makedirs(os.path.dirname(out_path), exist_ok=True)
        with open(out_path, "w", encoding="utf-8") as fh:
            json.dump(sbom, fh, indent=2, sort_keys=False)
            fh.write("\n")
        print(f"SBOM: {len(sbom['components'])} komponen rilis "
              f"-> {args.out}")
        return 0

    allowlist = load_allowlist(
        os.path.join(repo_root, args.allowlist), datetime.date.today())
    report = audit(packages, repo_root, args.pub_cache, allowlist,
                   offline=args.offline)
    print(json.dumps(report, indent=2))
    if args.report:
        with open(os.path.join(repo_root, args.report), "w",
                  encoding="utf-8") as fh:
            json.dump(report, fh, indent=2)
            fh.write("\n")
    return 1 if report["failures"] else 0


if __name__ == "__main__":
    sys.exit(main())
