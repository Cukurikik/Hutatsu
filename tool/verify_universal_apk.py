#!/usr/bin/env python3
"""Verify a Hutatsu universal Android artifact (APK or AAB).

Universal = ONE package, no ABI splits, carrying every ABI Flutter can
actually run in release: armeabi-v7a + arm64-v8a + x86_64. Flutter ships
no 32-bit x86 release engine, so a lib/x86/ folder is a defect (the
device would pick an incomplete ABI and crash at boot), never a bonus.

Fail-closed: missing ABI, split/arm64-only artifact, lib/x86 present,
or (with --expect-release) a debug certificate / missing apksigner /
fingerprint mismatch all exit non-zero. Fingerprints are compared,
never printed.
"""
import argparse, re, shutil, subprocess, sys, zipfile
from pathlib import Path

REQUIRED_ABIS = ("armeabi-v7a", "arm64-v8a", "x86_64")
FORBIDDEN_ABIS = ("x86",)
REQUIRED_LIBS = ("libapp.so", "libflutter.so")
SPLIT_NAME = re.compile(r"-(armeabi-v7a|arm64-v8a|x86_64|x86)(-release|-debug|-profile)?(\.apk|\.aab)$")

def check_artifact(path: Path) -> list[str]:
    errors = []
    if SPLIT_NAME.search(path.name):
        errors.append(f"split artifact name rejected: {path.name} (universal build must not be per-ABI)")
    if not path.is_file():
        return [f"artifact not found: {path}"]
    try:
        names = zipfile.ZipFile(path).namelist()
    except zipfile.BadZipFile:
        return [f"not a zip/APK/AAB: {path}"]
    prefix = "base/lib/" if path.suffix == ".aab" else "lib/"
    present = {n[len(prefix):].split("/")[0] for n in names
               if n.startswith(prefix) and "/" in n[len(prefix):]}
    for abi in FORBIDDEN_ABIS:
        if abi in present:
            errors.append(f"forbidden lib/{abi}/ present (no Flutter release engine for 32-bit x86)")
    for abi in REQUIRED_ABIS:
        if abi not in present:
            errors.append(f"missing ABI {abi} (split or arm64-only artifact rejected)")
            continue
        for lib in REQUIRED_LIBS:
            if f"{prefix}{abi}/{lib}" not in names:
                errors.append(f"missing {prefix}{abi}/{lib}")
    return errors

def check_release_signature(path: Path, expected_sha256: str | None) -> list[str]:
    apksigner = shutil.which("apksigner")
    if not apksigner:
        return ["--expect-release but apksigner not on PATH (fail-closed)"]
    out = subprocess.run([apksigner, "verify", "--print-certs", str(path)],
                         capture_output=True, text=True)
    text = out.stdout + out.stderr
    if out.returncode != 0:
        return ["apksigner verify failed"]
    if "CN=Android Debug" in text:
        return ["debug certificate on a release artifact (fail-closed)"]
    if expected_sha256:
        m = re.search(r"SHA-256 digest:\s*([0-9a-fA-F:]+)", text)
        got = m.group(1).replace(":", "").lower() if m else ""
        if got != expected_sha256.replace(":", "").lower():
            return ["certificate fingerprint mismatch (value not printed)"]
    return []

def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("artifacts", nargs="+", type=Path)
    ap.add_argument("--expect-release", action="store_true",
                    help="also require a non-debug signing certificate")
    ap.add_argument("--expected-cert-sha256", default=None)
    a = ap.parse_args()
    errors = []
    for p in a.artifacts:
        errors += [f"{p.name}: {e}" for e in check_artifact(p)]
        if a.expect_release and p.suffix == ".apk":
            errors += [f"{p.name}: {e}" for e in check_release_signature(p, a.expected_cert_sha256)]
    if errors:
        print("UNIVERSAL APK VERIFY: FAIL")
        [print(" -", e) for e in errors]
        return 1
    print(f"UNIVERSAL APK VERIFY: PASS ({len(a.artifacts)} artifact(s), ABIs {','.join(REQUIRED_ABIS)})")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
