#!/usr/bin/env python3
"""Synthetic tests for tool/verify_split_apk.py (no Android SDK needed).

Builds fake split APKs/AAB as zips and fake aapt2/apksigner scripts,
then proves the verifier accepts the real contract and rejects every
way back to a universal/mixed/wrongly-signed artifact. Run:
    python3 tool/test_verify_split_apk.py
"""
import os
import stat
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import verify_split_apk as v

ABIS = v.REQUIRED_ABIS
PASS = 0


def ok(cond, label):
    global PASS
    if not cond:
        print(f"FAIL: {label}")
        raise SystemExit(1)
    PASS += 1


def make_apk(path: Path, abis, libs=("libflutter.so", "libapp.so", "libmpv.so")):
    with zipfile.ZipFile(path, "w") as z:
        z.writestr("AndroidManifest.xml", "<manifest/>")
        for abi in abis:
            for lib in libs:
                z.writestr(f"lib/{abi}/{lib}", b"\x7fELF fake")


def make_aab(path: Path, abis):
    with zipfile.ZipFile(path, "w") as z:
        for abi in abis:
            for lib in ("libflutter.so", "libapp.so", "libmpv.so"):
                z.writestr(f"base/lib/{abi}/{lib}", b"\x7fELF fake")


def fake_tool(path: Path, body: str):
    path.write_text("#!/bin/sh\n" + body)
    path.chmod(path.stat().st_mode | stat.S_IEXEC)


def run_cli(args):
    return subprocess.run(
        [sys.executable, str(Path(__file__).with_name("verify_split_apk.py"))]
        + args,
        capture_output=True, text=True,
    )


with tempfile.TemporaryDirectory() as td:
    d = Path(td)
    # Happy path: 3 split APKs, debug and release shapes.
    for mode in ("debug", "release"):
        for abi in ABIS:
            make_apk(d / f"app-{abi}-{mode}.apk", [abi])
            ok(v.check_apk(abi, d / f"app-{abi}-{mode}.apk", mode) == [],
               f"happy {abi} {mode}")
    # Universal / mixed APK rejected for every claimed ABI.
    make_apk(d / "app-arm64-v8a-debug.apk", list(ABIS))
    ok(v.check_apk("arm64-v8a", d / "app-arm64-v8a-debug.apk", "debug"),
       "universal mixed rejected")
    make_apk(d / "app-arm64-v8a-debug.apk", ["arm64-v8a"])
    # lib/x86 folder rejected.
    make_apk(d / "app-armeabi-v7a-debug.apk", ["armeabi-v7a", "x86"])
    ok(v.check_apk("armeabi-v7a", d / "app-armeabi-v7a-debug.apk", "debug"),
       "lib/x86 rejected")
    make_apk(d / "app-armeabi-v7a-debug.apk", ["armeabi-v7a"])
    # Wrong ABI inside, universal name, missing libs, missing file, not zip.
    ok(v.check_apk("x86_64", d / "app-arm64-v8a-debug.apk", "debug"),
       "wrong ABI/name rejected")
    make_apk(d / "app-debug.apk", ["arm64-v8a"])
    ok(v.check_apk("arm64-v8a", d / "app-debug.apk", "debug"),
       "universal name rejected")
    make_apk(d / "app-x86_64-release.apk", ["x86_64"], libs=("libflutter.so",))
    ok(v.check_apk("x86_64", d / "app-x86_64-release.apk", "release"),
       "release without libapp rejected")
    make_apk(d / "app-x86_64-release.apk", ["x86_64"])
    ok(v.check_apk("x86_64", d / "app-x86_64-debug.apk", "debug") == [],
       "debug without libapp ok")
    make_apk(d / "app-x86_64-debug.apk", ["x86_64"], libs=("libapp.so",))
    ok(v.check_apk("x86_64", d / "app-x86_64-debug.apk", "debug"),
       "missing libflutter rejected")
    make_apk(d / "app-x86_64-debug.apk", ["x86_64"])
    ok(v.check_apk("arm64-v8a", d / "app-arm64-v8a-debug.apk.missing", "debug"),
       "missing file rejected")
    (d / "app-arm64-v8a-release.apk").write_bytes(b"not a zip")
    ok(v.check_apk("arm64-v8a", d / "app-arm64-v8a-release.apk", "release"),
       "not-a-zip rejected")
    make_apk(d / "app-arm64-v8a-release.apk", ["arm64-v8a"])
    # AAB: exactly 3 ABIs passes, 2 or +x86 fails.
    make_aab(d / "app-release.aab", list(ABIS))
    ok(v.check_aab(d / "app-release.aab") == [], "aab 3 ABI ok")
    make_aab(d / "bad.aab", ["arm64-v8a", "armeabi-v7a"])
    ok(v.check_aab(d / "bad.aab"), "aab missing ABI rejected")
    make_aab(d / "bad2.aab", list(ABIS) + ["x86"])
    ok(v.check_aab(d / "bad2.aab"), "aab lib/x86 rejected")
    # Badging parse + split versionCode formula (base 23923).
    info = v.parse_badging(
        "package: name='com.hutatsu.app' versionCode='25923' "
        "versionName='2.3.7'\nnative-code: 'arm64-v8a'\n"
    )
    ok(info == {"package": "com.hutatsu.app", "version_code": 25923,
                "version_name": "2.3.7", "native_code": ["arm64-v8a"]},
       "badging parse")
    ok([v.expected_version_code(a, 23923) for a in ABIS]
       == [24923, 25923, 27923], "split vc formula")
    # CLI fail-closed: missing ABI, unknown ABI, duplicate, release w/o signer.
    base = ["--mode", "debug"] + [
        f"--apk={a}={d}/app-{a}-debug.apk" for a in ABIS]
    ok(run_cli(base).returncode == 0, "CLI debug happy")
    ok(run_cli(base[:-1]).returncode != 0, "CLI missing ABI rejected")
    ok(run_cli(base + [f"--apk=x86={d}/app-debug.apk"]).returncode != 0,
       "CLI unknown ABI rejected")
    ok(run_cli(base + [base[-1]]).returncode != 0, "CLI duplicate rejected")
    rel = ["--mode", "release"] + [
        f"--apk={a}={d}/app-{a}-release.apk" for a in ABIS]
    ok(run_cli(rel).returncode != 0, "CLI release without apksigner rejected")
    ok(run_cli(["--mode", "profile"]).returncode != 0,
       "CLI unknown mode rejected")
    # Fake apksigner: same fingerprint passes, debug cert + mismatch fail.
    signer = d / "apksigner"
    fake_tool(signer, "echo 'Signer #1 certificate DN: CN=Hutatsu'\n"
                      "echo 'Signer #1 certificate SHA-256 digest: "
                      + "ab" * 32 + "'\n")
    ok(run_cli(rel + [f"--apksigner={signer}",
                      "--expected-cert-sha256=" + "ab" * 32]).returncode == 0,
       "CLI release signed happy")
    ok(run_cli(rel + [f"--apksigner={signer}",
                      "--expected-cert-sha256=" + "cd" * 32]).returncode != 0,
       "CLI fingerprint mismatch rejected")
    fake_tool(signer, "echo 'Signer #1 certificate DN: CN=Android Debug'\n"
                      "echo 'Signer #1 certificate SHA-256 digest: "
                      + "ab" * 32 + "'\n")
    ok(run_cli(rel + [f"--apksigner={signer}"]).returncode != 0,
       "CLI debug cert rejected")
    # Fake aapt2 emitting badging derived from the APK filename.
    aapt2 = d / "aapt2"
    fake_tool(aapt2, """
case "$3" in
  *armeabi-v7a*) abi=armeabi-v7a; vc=24923;;
  *arm64-v8a*) abi=arm64-v8a; vc=25923;;
  *x86_64*) abi=x86_64; vc=27923;;
esac
echo "package: name='com.hutatsu.app' versionCode='$vc' versionName='2.3.7'"
echo "native-code: '$abi'"
""")
    ok(run_cli(base + [f"--aapt2={aapt2}", "--package=com.hutatsu.app",
                       "--version-name=2.3.7",
                       "--version-code=23923"]).returncode == 0,
       "CLI aapt2 badging happy")
    ok(run_cli(base + [f"--aapt2={aapt2}", "--package=com.hutatsu.app",
                       "--version-name=2.3.7",
                       "--version-code=23917"]).returncode != 0,
       "CLI wrong base vc rejected")

print(f"verify_split_apk synthetic tests {PASS}/{PASS} PASS")
