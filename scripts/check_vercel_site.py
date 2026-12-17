#!/usr/bin/env python3
"""Pemeriksa situs statis Vercel Hutatsu (ronde V1).

Memvalidasi: anggaran ukuran, HTML dasar, tautan internal, header keamanan
di vercel.json, noindex halaman auth, dan kejujuran release.json.
Jalankan dari root repo: python3 scripts/check_vercel_site.py
"""
import json
import os
import re
import sys
from html.parser import HTMLParser

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "site")
ROOT = os.path.normpath(ROOT)
BUDGET = 150 * 1024
errors = []


def check(cond, msg):
    if not cond:
        errors.append(msg)


class P(HTMLParser):
    def __init__(self):
        super().__init__()
        self.tags = []
        self.links = []
        self.metas = []

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        self.tags.append(tag)
        if tag == "a" and a.get("href"):
            self.links.append(a["href"])
        if tag == "link" and a.get("href"):
            self.links.append(a["href"])
        if tag == "meta":
            self.metas.append(a)
        if tag == "img":
            check("alt" in a, f"img tanpa alt: {a}")


total = 0
html_files = []
for dp, _dn, fn in os.walk(ROOT):
    for f in fn:
        p = os.path.join(dp, f)
        total += os.path.getsize(p)
        if f.endswith(".html"):
            html_files.append(p)
check(total <= BUDGET, f"anggaran terlampaui: {total} > {BUDGET}")
check(len(html_files) >= 8, f"halaman HTML terlalu sedikit: {len(html_files)}")

for p in html_files:
    rel = os.path.relpath(p, ROOT)
    text = open(p, encoding="utf-8").read()
    check(text.lstrip().lower().startswith("<!doctype html>"), f"{rel}: tanpa doctype")
    check("<script" not in text.lower(), f"{rel}: JavaScript tidak diizinkan di V1")
    check('lang="' in text, f"{rel}: tanpa atribut lang")
    parser = P()
    parser.feed(text)
    check("title" in parser.tags, f"{rel}: tanpa title")
    check(any(m.get("name") == "description" for m in parser.metas), f"{rel}: tanpa meta description")
    check(any(m.get("name") == "viewport" for m in parser.metas), f"{rel}: tanpa viewport")
    if rel.startswith(("reset-password", "confirm-email")):
        check(any(m.get("name") == "robots" and "noindex" in m.get("content", "")
                  for m in parser.metas), f"{rel}: halaman auth wajib noindex")
    for href in parser.links:
        if href.startswith("/") and not href.startswith("//"):
            target = href.split("#")[0].split("?")[0]
            cand = [os.path.join(ROOT, target.lstrip("/")),
                    os.path.join(ROOT, target.lstrip("/"), "index.html")]
            check(any(os.path.isfile(c) for c in cand), f"{rel}: tautan internal mati {href}")

vj = json.load(open(os.path.join(ROOT, "vercel.json"), encoding="utf-8"))
blob = json.dumps(vj)
for needle in ["Content-Security-Policy", "script-src 'none'", "frame-ancestors 'none'",
               "X-Content-Type-Options", "Referrer-Policy", "no-store", "no-referrer",
               "X-Robots-Tag"]:
    check(needle in blob, f"vercel.json: header {needle} hilang")
check("Strict-Transport-Security" not in blob, "vercel.json: HSTS bawaan Vercel jangan ditimpa")

rel_json = json.load(open(os.path.join(ROOT, "release.json"), encoding="utf-8"))
if rel_json.get("status") == "no-stable-release-published":
    check(rel_json.get("sha256") is None and rel_json.get("download_url") is None,
          "release.json: tanpa rilis tidak boleh ada checksum/tautan karangan")
else:
    check(re.fullmatch(r"[0-9a-f]{64}", rel_json.get("sha256") or "") is not None,
          "release.json: sha256 rilis harus 64 hex")

for name in ["robots.txt", "sitemap.xml", "manifest.webmanifest", "icon.svg", "og.png"]:
    check(os.path.isfile(os.path.join(ROOT, name)), f"{name} hilang")
robots = open(os.path.join(ROOT, "robots.txt"), encoding="utf-8").read()
check("Disallow: /reset-password/" in robots, "robots.txt: reset-password wajib disallow")

if errors:
    print("GAGAL:")
    for e in errors:
        print(" -", e)
    sys.exit(1)
print(f"OK: {len(html_files)} halaman HTML, total {total} byte (anggaran {BUDGET}), "
      "tautan internal hidup, header lengkap, auth noindex.")
