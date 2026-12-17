#!/usr/bin/env python3
"""Generator/validator health.json statis Hutatsu Web (V6).

Statis = nol Vercel Function, nol kuota function. Membuktikan CDN+deploy
hidup, BUKAN membuktikan Supabase/backend hidup (itu monitor Better Stack).
Output deterministik: kunci terurut, indent 2, newline akhir.
"""
import argparse
import json
import re
import sys
from pathlib import Path

SERVICE = "hutatsu-web"
STATUS = "ok"
# ASCII saja + \A..\Z: \d menerima digit Unicode dan $ menerima
# newline ekor, keduanya harus ditolak.
VERSION_RE = re.compile(r"\A[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+\Z")
SECRET_KEY_PARTS = ("token", "password", "secret", "api_key", "apikey",
                    "credential", "private", "auth", "key")
ALLOWED_KEYS = {"status", "service", "version"}


def _reject_secret_keys(obj, path="$"):
    if isinstance(obj, dict):
        for k, v in obj.items():
            low = str(k).lower()
            if any(part in low for part in SECRET_KEY_PARTS):
                raise ValueError(f"kunci rahasia dilarang di health.json: {path}.{k}")
            _reject_secret_keys(v, f"{path}.{k}")
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            _reject_secret_keys(v, f"{path}[{i}]")


def _object_no_duplicates(pairs):
    obj = {}
    for key, value in pairs:
        if key in obj:
            raise ValueError(f"kunci JSON duplikat dilarang: {key!r}")
        obj[key] = value
    return obj


def loads_health(text):
    """Parse health.json menolak kunci duplikat di level mana pun."""
    return json.loads(text, object_pairs_hook=_object_no_duplicates)


def validate(payload):
    """Validasi skema persis; raise ValueError bila tidak sah."""
    if not isinstance(payload, dict):
        raise ValueError("health harus objek JSON")
    _reject_secret_keys(payload)
    if set(payload) != ALLOWED_KEYS:
        raise ValueError(f"kunci harus persis {sorted(ALLOWED_KEYS)}, dapat {sorted(payload)}")
    if payload["status"] != STATUS:
        raise ValueError(f"status harus {STATUS!r}")
    if payload["service"] != SERVICE:
        raise ValueError(f"service harus {SERVICE!r}")
    if not isinstance(payload["version"], str) or not VERSION_RE.match(payload["version"]):
        raise ValueError("version harus format x.y.z+build, mis. 2.3.7+23717")
    return payload


def build_health(version, extra=None):
    payload = {"status": STATUS, "service": SERVICE, "version": version}
    if extra:
        _reject_secret_keys(extra)
        payload.update(extra)
    return validate(payload)


def render(payload):
    return json.dumps(validate(payload), sort_keys=True, indent=2,
                      ensure_ascii=False) + "\n"


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--version", required=True, help="mis. 2.3.7+23717")
    ap.add_argument("--output", default=str(Path(__file__).with_name("health.json")))
    ap.add_argument("--check", action="store_true",
                    help="hanya validasi file output yang ada, jangan tulis")
    args = ap.parse_args(argv)
    try:
        if args.check:
            payload = loads_health(Path(args.output).read_text(encoding="utf-8"))
            validate(payload)
            if payload["version"] != args.version:
                raise ValueError(f"versi file {payload['version']} != {args.version}")
            print(f"OK {args.output} version={payload['version']}")
        else:
            text = render(build_health(args.version))
            Path(args.output).write_text(text, encoding="utf-8")
            print(f"wrote {args.output} version={args.version}")
    except (ValueError, OSError, json.JSONDecodeError) as e:
        print(f"ERROR: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
