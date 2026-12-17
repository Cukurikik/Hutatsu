#!/usr/bin/env python3
"""Checker stdlib paket observabilitas V6. Exit 1 bila ada pelanggaran."""
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from make_health import validate  # noqa: E402

REQUIRED_DENY = ["/reset-password", "/confirm-email", "/pair", "/admin", "/api/"]
REQUIRED_GUARD = REQUIRED_DENY + ["doNotTrack", "globalPrivacyControl",
                                  "noindex", "preview", "sampleRate"]
REQUIRED_README = [
    "50.000", "custom event", "UTM",            # Web Analytics Hobby
    "10.000", "30 hari", "RES",                 # Speed Insights Hobby
    "100 GB", "1.000.000", "100/hari", "1 jam",  # transfer/CDN+function/deploy/logs
    "pause", "non-komersial",                   # perilaku cap + aturan Hobby
    "dashboard", "CSP", "privasi", "health.json",
    "Vercel Authentication", "noindex", "rollback", "auto-assign",
    "/download/", "bukan unduhan selesai", "Better Stack",
]
TOKEN_PATTERNS = [
    re.compile(r"gh[pousr]_[A-Za-z0-9]{20,}"),
    re.compile(r"sk-[A-Za-z0-9]{20,}"),
    re.compile(r"Bearer\s+[A-Za-z0-9._-]{20,}"),
    re.compile(r"(?i)(password|secret|token)\s*[:=]\s*['\"][^'\"]{8,}['\"]"),
]


def check(root):
    root = Path(root)
    errors = []

    health_path = root / "health.json"
    try:
        payload = json.loads(health_path.read_text(encoding="utf-8"))
        validate(payload)  # skema persis + tolak kunci rahasia
    except (OSError, ValueError, json.JSONDecodeError) as e:
        errors.append(f"health.json: {e}")

    guard = ""
    try:
        guard = (root / "analytics-guard.js").read_text(encoding="utf-8")
    except OSError as e:
        errors.append(f"analytics-guard.js: {e}")
    for needle in REQUIRED_GUARD:
        if needle not in guard:
            errors.append(f"analytics-guard.js: denylist/sinyal hilang: {needle}")
    if "document.cookie" in guard or "localStorage" in guard:
        errors.append("analytics-guard.js: dilarang cookie/localStorage")

    readme = ""
    try:
        readme = (root / "README.md").read_text(encoding="utf-8")
    except OSError as e:
        errors.append(f"README.md: {e}")
    for needle in REQUIRED_README:
        if needle not in readme:
            errors.append(f"README.md: angka/istilah kuota hilang: {needle}")

    for path in sorted(root.rglob("*")):
        if path.is_file() and path.suffix in {".py", ".js", ".json", ".md"}:
            text = path.read_text(encoding="utf-8", errors="ignore")
            for pat in TOKEN_PATTERNS:
                if pat.search(text):
                    errors.append(f"{path.name}: pola token/rahasia terdeteksi")
    return errors


def main(argv=None):
    root = Path(argv[0]) if argv else Path(__file__).resolve().parent
    errors = check(root)
    if errors:
        for e in errors:
            print(f"FAIL {e}", file=sys.stderr)
        return 1
    print(f"OK observability check: {root}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
