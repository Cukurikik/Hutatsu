#!/usr/bin/env python3
"""Compare APP test fixtures against the hutatsu-extensions repo.

Usage: python3 tool/check_ext_fixture_sync.py [path-to-hutatsu-extensions]
Default EXT path: ../hutatsu-extensions relative to the APP repo.
Prints every difference; exit 1 when fixtures are stale. No network:
run it manually / in a job that checks out both repos, never in the
main test suite.
"""
import json
import pathlib
import sys

APP = pathlib.Path(__file__).resolve().parent.parent
EXT = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else APP.parent / "hutatsu-extensions"

diffs = []

fixture_index = APP / "test/fixtures/hutatsu_extensions_index.json"
ext_index = EXT / "index.json"
if not ext_index.exists():
    print(f"EXT index not found: {ext_index}")
    sys.exit(2)
a = json.loads(fixture_index.read_text())
b = json.loads(ext_index.read_text())
if a != b:
    a_ids = [e.get("id") for e in a]
    b_ids = [e.get("id") for e in b]
    diffs.append(f"index.json differs: fixture ids={a_ids} ext ids={b_ids}")
    for ea, eb in zip(a, b):
        if ea != eb:
            diffs.append(f"  entry differs: fixture={ea} ext={eb}")

for name in ("tailwind.js", "toroflix.js"):
    fixture = APP / "test/fixtures/providers" / name
    ext_file = EXT / "providers" / name
    if not ext_file.exists():
        diffs.append(f"{name}: missing in EXT ({ext_file})")
    elif fixture.read_bytes() != ext_file.read_bytes():
        diffs.append(f"{name}: fixture copy differs from EXT providers/{name}")

if diffs:
    print("Fixture sync STALE:")
    for d in diffs:
        print(" -", d)
    sys.exit(1)
print("Fixture sync OK: index.json + tailwind.js + toroflix.js identical.")
