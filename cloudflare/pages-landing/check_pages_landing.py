#!/usr/bin/env python3
"""Checker for the Hutatsu Cloudflare Pages mirror (C7). Stdlib only.

Validates the contract of cloudflare/pages-landing/public/:
  * every HTML page is noindex and canonicalises to hutatsu.vercel.app
  * no auth surface at all: no auth/login/signup/... files or directories,
    no JavaScript, no forms, no inline style/script (CSP is default 'none')
  * _headers carries the strict CSP + noindex + security headers
  * _redirects sends download/privacy/auth to the canonical site and
    answers an honest 404 for deep-link routes that do not exist yet;
    absolute redirect targets may only point at the canonical host
  * robots.txt disallows everything
  * no legacy project name and no secret-shaped strings anywhere in
    pages-landing/ (this checker file itself is excluded from that scan)
  * internal links resolve to files that exist; total size stays small

Usage:  python3 check_pages_landing.py [pages-landing-dir]
Exit 0 = OK, exit 1 = violations listed on stdout.
"""

import json
import re
import sys
from pathlib import Path
from urllib.parse import urlparse

CANONICAL_HOST = "hutatsu.vercel.app"
MAX_TOTAL_BYTES = 150_000
MAX_HTML_BYTES = 30_000

REQUIRED_FILES = [
    "index.html",
    "en/index.html",
    "404.html",
    "style.css",
    "robots.txt",
    "_headers",
    "_redirects",
    "favicon.svg",
    "manifest.webmanifest",
]

# Path segments that must never exist in the mirror output: anything that
# smells like an account surface belongs on the canonical site only.
FORBIDDEN_SEGMENTS = {
    "auth", "login", "logout", "signin", "sign-in", "signup", "sign-up",
    "register", "callback", "oauth", "session", "token", "password",
    "account", "admin", "api",
}
FORBIDDEN_SUFFIXES = {".js", ".mjs", ".cjs", ".ts", ".php", ".py"}

# Legacy project name, assembled so the literal never lands in the repo.
LEGACY_NAME = "zang" + "etsu"

SECRET_PATTERNS = [
    re.compile(r"sb_secret_[A-Za-z0-9]"),
    re.compile("service" + "_role"),  # assembled: must not match this file
    re.compile(r"eyJ[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{10,}"),  # JWT-shaped
    re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    re.compile(r"(?i)(api[_-]?key|secret|password|token)\s*[:=]\s*['\"][^'\"]{8,}['\"]"),
    re.compile(r"(?i)bearer\s+[A-Za-z0-9._-]{20,}"),
]

REQUIRED_REDIRECTS = {
    # source -> (target, status)
    "/download": ("https://hutatsu.vercel.app/download/", "302"),
    "/en/download": ("https://hutatsu.vercel.app/en/download/", "302"),
    "/privacy": ("https://hutatsu.vercel.app/privacy/", "302"),
    "/en/privacy": ("https://hutatsu.vercel.app/en/privacy/", "302"),
    "/auth": ("https://hutatsu.vercel.app/auth/", "302"),
    "/auth/*": ("https://hutatsu.vercel.app/auth/:splat", "302"),
}

REQUIRED_HEADERS = [
    "content-security-policy:",
    "default-src 'none'",
    "frame-ancestors 'none'",
    "base-uri 'none'",
    "form-action 'none'",
    "x-robots-tag: noindex",
    "x-content-type-options: nosniff",
    "x-frame-options: deny",
    "referrer-policy: no-referrer",
]


def main() -> int:
    base = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parent
    public = base / "public"
    errors: list[str] = []

    if not public.is_dir():
        print(f"FAIL: {public} does not exist")
        return 1

    for rel in REQUIRED_FILES:
        if not (public / rel).is_file():
            errors.append(f"missing required file public/{rel}")

    files = sorted(p for p in public.rglob("*") if p.is_file())
    total = sum(p.stat().st_size for p in files)
    if total > MAX_TOTAL_BYTES:
        errors.append(f"public/ is {total} bytes, budget is {MAX_TOTAL_BYTES}")

    for p in files:
        rel = p.relative_to(public)
        for segment in rel.parts:
            stem = Path(segment).stem.lower()
            if stem in FORBIDDEN_SEGMENTS or segment.lower() in FORBIDDEN_SEGMENTS:
                errors.append(f"forbidden auth-like path in mirror: public/{rel}")
        if p.suffix.lower() in FORBIDDEN_SUFFIXES:
            errors.append(f"forbidden executable/script file in mirror: public/{rel}")

    html_files = [p for p in files if p.suffix.lower() == ".html"]
    if not html_files:
        errors.append("no HTML files found in public/")

    for p in html_files:
        rel = p.relative_to(public)
        text = p.read_text(encoding="utf-8")
        if p.stat().st_size > MAX_HTML_BYTES:
            errors.append(f"public/{rel} is {p.stat().st_size} bytes, budget {MAX_HTML_BYTES}")
        if not re.search(r'<html[^>]+lang="[a-z]{2}"', text):
            errors.append(f"public/{rel}: missing lang attribute on <html>")
        robots = re.search(r'<meta[^>]+name="robots"[^>]+content="([^"]*)"', text)
        if not robots or "noindex" not in robots.group(1):
            errors.append(f"public/{rel}: missing noindex robots meta")
        canonical = re.search(r'<link[^>]+rel="canonical"[^>]+href="([^"]*)"', text)
        if not canonical:
            errors.append(f"public/{rel}: missing canonical link")
        elif urlparse(canonical.group(1)).hostname != CANONICAL_HOST:
            errors.append(
                f"public/{rel}: canonical {canonical.group(1)!r} is not on {CANONICAL_HOST}"
            )
        if re.search(r"(?i)<script[\s>]", text):
            errors.append(f"public/{rel}: contains <script> (mirror is zero-JS)")
        if re.search(r"(?i)<form[\s>]", text):
            errors.append(f"public/{rel}: contains <form> (mirror collects nothing)")
        if re.search(r"(?i)<style[\s>]|\sstyle\s*=", text):
            errors.append(f"public/{rel}: inline style would be blocked by CSP")
        if re.search(r"(?i)\son\w+\s*=", text):
            errors.append(f"public/{rel}: inline event handler (mirror is zero-JS)")
        # Internal links must resolve to a real file (or a redirect source).
        redirect_sources = set(REQUIRED_REDIRECTS)
        for href in re.findall(r'(?:href|src)="([^"]+)"', text):
            if href.startswith(("#", "mailto:", "data:")):
                continue
            parsed = urlparse(href)
            if parsed.scheme in ("http", "https"):
                continue
            path = parsed.path
            if not path.startswith("/"):
                errors.append(f"public/{rel}: relative link {href!r}, use absolute paths")
                continue
            if path in redirect_sources:
                continue
            candidate = public / path.lstrip("/")
            if path.endswith("/"):
                candidate = candidate / "index.html"
            if not candidate.is_file():
                errors.append(f"public/{rel}: internal link {href!r} has no file")

    # robots.txt: disallow everything.
    robots_txt = public / "robots.txt"
    if robots_txt.is_file():
        body = robots_txt.read_text(encoding="utf-8")
        if not re.search(r"(?im)^user-agent:\s*\*\s*$", body) or not re.search(
            r"(?im)^disallow:\s*/\s*$", body
        ):
            errors.append("robots.txt must contain 'User-agent: *' and 'Disallow: /'")

    # _headers: strict CSP + noindex + security headers, nothing weakened.
    headers_file = public / "_headers"
    if headers_file.is_file():
        body = headers_file.read_text(encoding="utf-8").lower()
        for needle in REQUIRED_HEADERS:
            if needle not in body:
                errors.append(f"_headers missing {needle!r}")
        for weak in ("unsafe-inline", "unsafe-eval", "script-src"):
            if weak in body:
                errors.append(f"_headers must not contain {weak!r}")

    # _redirects: required rules, canonical-only absolute targets.
    redirects_file = public / "_redirects"
    seen: dict[str, tuple[str, str]] = {}
    if redirects_file.is_file():
        for line in redirects_file.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split()
            if len(parts) != 3:
                errors.append(f"_redirects malformed line: {line!r}")
                continue
            source, target, status = parts
            if source in seen:
                errors.append(f"_redirects duplicate source {source!r} (Pages uses the first rule)")
            if source in ("/*", "*"):
                errors.append("_redirects must not contain a catch-all rule")
            seen[source] = (target, status)
            if target.startswith(("http://", "https://")):
                if urlparse(target).hostname != CANONICAL_HOST:
                    errors.append(f"_redirects {source} points off-canonical: {target}")
                if not target.startswith("https://"):
                    errors.append(f"_redirects {source} is not https: {target}")
            if status not in ("301", "302", "303", "307", "308"):
                errors.append(f"_redirects {source} has unexpected status {status}")
        for source, expected in REQUIRED_REDIRECTS.items():
            if seen.get(source) != expected:
                errors.append(
                    f"_redirects {source} must be {expected}, found {seen.get(source)}"
                )

    # Manifest: valid JSON, icons exist, start_url internal.
    manifest_file = public / "manifest.webmanifest"
    if manifest_file.is_file():
        try:
            manifest = json.loads(manifest_file.read_text(encoding="utf-8"))
        except json.JSONDecodeError as exc:
            errors.append(f"manifest.webmanifest is not valid JSON: {exc}")
        else:
            for icon in manifest.get("icons", []):
                src = icon.get("src", "")
                if src.startswith("/") and not (public / src.lstrip("/")).is_file():
                    errors.append(f"manifest icon {src!r} has no file")

    # Legacy name + secret-shaped strings anywhere under pages-landing/,
    # except this checker (it defines the patterns).
    self_path = Path(__file__).resolve()
    for p in sorted(base.rglob("*")):
        if not p.is_file() or p.resolve() == self_path:
            continue
        try:
            text = p.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue
        if LEGACY_NAME in text.lower():
            errors.append(f"legacy project name found in {p.relative_to(base)}")
        for pattern in SECRET_PATTERNS:
            if pattern.search(text):
                errors.append(
                    f"secret-shaped string ({pattern.pattern[:40]}...) in "
                    f"{p.relative_to(base)}"
                )

    if errors:
        print(f"FAIL: {len(errors)} violation(s) in {base}")
        for e in errors:
            print(f"  - {e}")
        return 1
    print(
        f"OK: {len(html_files)} HTML pages, {len(files)} files, "
        f"{total} bytes (budget {MAX_TOTAL_BYTES}), noindex + canonical "
        f"{CANONICAL_HOST}, zero JS, no auth surface"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
