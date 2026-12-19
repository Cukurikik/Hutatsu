#!/usr/bin/env python3
"""Synthetic-artifact tests for verify_universal_apk (no SDK needed)."""
import sys, tempfile, zipfile
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from verify_universal_apk import check_artifact, check_release_signature

def make(dirpath, name, abis, libs=("libapp.so", "libflutter.so")):
    p = Path(dirpath) / name
    pre = "base/lib/" if name.endswith(".aab") else "lib/"
    with zipfile.ZipFile(p, "w") as z:
        for abi in abis:
            for lib in libs:
                z.writestr(f"{pre}{abi}/{lib}", b"\x7fELF")
    return p

ALL = ["armeabi-v7a", "arm64-v8a", "x86_64"]
with tempfile.TemporaryDirectory() as d:
    assert check_artifact(make(d, "app-release.apk", ALL)) == []
    assert check_artifact(make(d, "app-release.aab", ALL)) == []
    assert any("arm64" in e or "missing ABI" in e for e in check_artifact(make(d, "app.apk", ["arm64-v8a"])))
    assert check_artifact(make(d, "app-arm64-v8a-release.apk", ALL)) != []
    assert any("forbidden" in e for e in check_artifact(make(d, "app2.apk", ALL + ["x86"])))
    assert any("libflutter" in e for e in check_artifact(make(d, "app3.apk", ALL, libs=("libapp.so",))))
    assert check_artifact(Path(d) / "nope.apk") != []
    bad = Path(d) / "bad.apk"; bad.write_bytes(b"not zip")
    assert check_artifact(bad) != []
    # Release signature is fail-closed without apksigner / on unsigned zip.
    assert check_release_signature(make(d, "app-release.apk", ALL), None) != []
print("verify_universal_apk synthetic tests: 9/9 PASS")
