#!/usr/bin/env python3
"""Verify Hutatsu split-per-ABI Android artifacts (owner decision
2026-12-26: one APK per ABI, each verified on its own, no universal APK).

Contract: exactly one APK for each runnable Flutter ABI
(armeabi-v7a, arm64-v8a, x86_64), named app-<abi>-<mode>.apk, whose
lib/ tree contains ONLY that ABI (a mixed/universal APK or a lib/x86/
folder is a defect), with libflutter.so present and, in release mode,
libapp.so too. An optional AAB must carry base/lib/<abi>/ for exactly
the same three ABIs. With --aapt2 the package, versionName,
native-code (exactly [abi]) and the split versionCode
(ABI_VERSION_CODE[abi] * 1000 + base versionCode, the Flutter Gradle
plugin formula) are proven from badging. Release mode requires
--apksigner: every APK's signer fingerprint must be identical, match
--expected-cert-sha256 when given, and never be CN=Android Debug.

Fail-closed throughout. Fingerprints are compared, never printed.
"""
import argparse
import re
import subprocess
import sys
import zipfile
from pathlib import Path

REQUIRED_ABIS = ("armeabi-v7a", "arm64-v8a", "x86_64")
# FlutterPlugin ABI version-code offsets (split APK versionCode =
# offset * 1000 + base versionCode from pubspec).
ABI_VERSION_CODE = {"armeabi-v7a": 1, "arm64-v8a": 2, "x86_64": 4}


def expected_version_code(abi: str, base_version_code: int) -> int:
    return ABI_VERSION_CODE[abi] * 1000 + base_version_code


def _zip_names(path: Path):
    try:
        return zipfile.ZipFile(path).namelist()
    except (zipfile.BadZipFile, OSError):
        return None


def check_apk(abi: str, path: Path, mode: str) -> list[str]:
    errors = []
    if not path.name.endswith(f"-{abi}-{mode}.apk"):
        errors.append(
            f"name must end with -{abi}-{mode}.apk (split naming), got {path.name}"
        )
    if not path.is_file():
        return errors + [f"artifact not found: {path}"]
    names = _zip_names(path)
    if names is None:
        return errors + [f"not a zip/APK: {path}"]
    present = {
        n[len("lib/"):].split("/")[0]
        for n in names
        if n.startswith("lib/") and "/" in n[len("lib/"):]
    }
    if present != {abi}:
        errors.append(
            f"lib/ must contain exactly {{{abi}}} (split APK), "
            f"found {sorted(present) or 'none'}"
        )
    if f"lib/{abi}/libflutter.so" not in names:
        errors.append(f"missing lib/{abi}/libflutter.so")
    if mode == "release" and f"lib/{abi}/libapp.so" not in names:
        errors.append(f"missing lib/{abi}/libapp.so (release)")
    # libmpv comes from a Gradle-time jar download; a split without it
    # boots to "Tidak dapat memulai Pemutar media" on the phone while
    # CI stayed green (owner HP 29 Dec). Require it per ABI.
    if f"lib/{abi}/libmpv.so" not in names:
        errors.append(f"missing lib/{abi}/libmpv.so")
    return errors


def check_aab(path: Path) -> list[str]:
    if not path.is_file():
        return [f"AAB not found: {path}"]
    names = _zip_names(path)
    if names is None:
        return [f"not a zip/AAB: {path}"]
    errors = []
    present = {
        n[len("base/lib/"):].split("/")[0]
        for n in names
        if n.startswith("base/lib/") and "/" in n[len("base/lib/"):]
    }
    if present != set(REQUIRED_ABIS):
        errors.append(
            f"AAB base/lib must contain exactly {sorted(REQUIRED_ABIS)}, "
            f"found {sorted(present) or 'none'}"
        )
    for abi in REQUIRED_ABIS:
        for lib in ("libapp.so", "libflutter.so", "libmpv.so"):
            if f"base/lib/{abi}/{lib}" not in names:
                errors.append(f"AAB missing base/lib/{abi}/{lib}")
    return errors


def parse_badging(text: str) -> dict:
    """Parse `aapt2 dump badging` output into the fields we verify."""
    out = {"package": None, "version_code": None, "version_name": None,
           "native_code": []}
    m = re.search(
        r"package:\s+name='([^']*)'\s+versionCode='(\d+)'\s+versionName='([^']*)'",
        text,
    )
    if m:
        out["package"] = m.group(1)
        out["version_code"] = int(m.group(2))
        out["version_name"] = m.group(3)
    m = re.search(r"native-code:\s*(.+)", text)
    if m:
        out["native_code"] = re.findall(r"'([^']*)'", m.group(1))
    return out


def check_badging(abi, path, aapt2, package, version_name, base_vc):
    proc = subprocess.run(
        [aapt2, "dump", "badging", str(path)], capture_output=True, text=True
    )
    if proc.returncode != 0:
        return [f"aapt2 dump badging failed for {path.name} (fail-closed)"]
    info = parse_badging(proc.stdout + proc.stderr)
    errors = []
    if package and info["package"] != package:
        errors.append(f"package {info['package']!r} != expected {package!r}")
    if version_name and info["version_name"] != version_name:
        errors.append(
            f"versionName {info['version_name']!r} != expected {version_name!r}"
        )
    if info["native_code"] != [abi]:
        errors.append(
            f"native-code must be exactly [{abi}], found {info['native_code']}"
        )
    if base_vc is not None:
        want = expected_version_code(abi, base_vc)
        if info["version_code"] != want:
            errors.append(
                f"versionCode {info['version_code']} != split formula "
                f"{ABI_VERSION_CODE[abi]}*1000+{base_vc}={want}"
            )
    return errors


def signer_fingerprint(apksigner: str, path: Path):
    """Return (fingerprint_or_None, errors). Value is never printed."""
    proc = subprocess.run(
        [apksigner, "verify", "--print-certs", str(path)],
        capture_output=True, text=True,
    )
    text = proc.stdout + proc.stderr
    if proc.returncode != 0:
        return None, [f"apksigner verify failed for {path.name}"]
    if "CN=Android Debug" in text:
        return None, [f"{path.name} is signed with CN=Android Debug"]
    m = re.search(r"SHA-256 digest:\s*([0-9a-fA-F:]+)", text)
    if not m:
        return None, [f"no SHA-256 signer digest for {path.name} (fail-closed)"]
    return m.group(1).replace(":", "").lower(), []


def parse_apk_args(values):
    """--apk ABI=PATH pairs -> (dict, errors); exactly the 3 ABIs."""
    apks, errors = {}, []
    for value in values or []:
        if "=" not in value:
            errors.append(f"--apk must be ABI=PATH, got {value!r}")
            continue
        abi, _, raw = value.partition("=")
        if abi not in REQUIRED_ABIS:
            errors.append(f"unknown ABI {abi!r} (expected {list(REQUIRED_ABIS)})")
            continue
        if abi in apks:
            errors.append(f"duplicate --apk for {abi}")
            continue
        apks[abi] = Path(raw)
    for abi in REQUIRED_ABIS:
        if abi not in apks:
            errors.append(f"missing --apk {abi}=PATH")
    return apks, errors


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--apk", action="append", metavar="ABI=PATH",
                    help="split APK per ABI; repeat for all three ABIs")
    ap.add_argument("--mode", required=True, choices=("debug", "release"))
    ap.add_argument("--aab", type=Path, default=None)
    ap.add_argument("--aapt2", default=None, help="path to aapt2 binary")
    ap.add_argument("--apksigner", default=None, help="path to apksigner")
    ap.add_argument("--expected-cert-sha256", default=None)
    ap.add_argument("--package", default=None)
    ap.add_argument("--version-name", default=None)
    ap.add_argument("--version-code", type=int, default=None,
                    help="base versionCode from pubspec (split formula input)")
    a = ap.parse_args(argv)

    apks, errors = parse_apk_args(a.apk)
    if a.mode == "release" and not a.apksigner:
        errors.append("release mode requires --apksigner (fail-closed)")
    for abi in REQUIRED_ABIS:
        if abi not in apks:
            continue
        errors += [f"{abi}: {e}" for e in check_apk(abi, apks[abi], a.mode)]
        if a.aapt2 and apks[abi].is_file():
            errors += [
                f"{abi}: {e}"
                for e in check_badging(
                    abi, apks[abi], a.aapt2, a.package, a.version_name,
                    a.version_code,
                )
            ]
    if a.aab is not None:
        errors += [f"aab: {e}" for e in check_aab(a.aab)]
    if a.apksigner:
        fingerprints = {}
        for abi in REQUIRED_ABIS:
            if abi not in apks or not apks[abi].is_file():
                continue
            fp, errs = signer_fingerprint(a.apksigner, apks[abi])
            errors += errs
            if fp:
                fingerprints[abi] = fp
        if len(set(fingerprints.values())) > 1:
            errors.append("signer fingerprint differs across split APKs")
        if a.expected_cert_sha256 and fingerprints:
            want = a.expected_cert_sha256.replace(":", "").lower()
            if set(fingerprints.values()) != {want}:
                errors.append(
                    "signer fingerprint != --expected-cert-sha256 "
                    "(value not printed)"
                )
    if errors:
        print("SPLIT APK VERIFY: FAIL")
        for e in errors:
            print(" -", e)
        return 1
    print(
        f"SPLIT APK VERIFY: PASS (mode={a.mode}, "
        f"ABIs {','.join(REQUIRED_ABIS)}"
        + (", AAB" if a.aab else "")
        + ")"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
