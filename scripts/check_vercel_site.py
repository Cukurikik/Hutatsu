#!/usr/bin/env python3
"""Pemeriksa situs statis Vercel Hutatsu (ronde V1).

Memvalidasi: anggaran ukuran, HTML dasar, tautan internal, hreflang
(target ada dan bahasanya cocok), header keamanan di vercel.json,
noindex halaman auth yang tetap boleh di-crawl, kejujuran klaim
sinkronisasi, dan kejujuran release.json.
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
        self.alternates = []

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        self.tags.append(tag)
        if tag == "a" and a.get("href"):
            self.links.append(a["href"])
        if tag == "link" and a.get("href"):
            self.links.append(a["href"])
            if a.get("hreflang"):
                self.alternates.append((a["hreflang"], a["href"]))
        if tag == "meta":
            self.metas.append(a)
        if tag == "img":
            check("alt" in a, f"img tanpa alt: {a}")


total = 0
html_files = []
for dp, _dn, fn in os.walk(ROOT):
    # Kode fungsi API (V4) tidak dikirim ke browser; anggaran 150 KB
    # hanya untuk permukaan statis. Ukuran API dilaporkan terpisah.
    if os.path.relpath(dp, ROOT).split(os.sep)[0] == "api":
        continue
    for f in fn:
        if f == "package.json":
            continue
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
    if rel == os.path.join("open", "index.html"):
        # Satu-satunya halaman ber-JS: forwarding deep link /open/
        # butuh membaca query dan membuka hutatsu://open. Script
        # wajib berkas sendiri (CSP script-src 'self'), tanpa inline.
        check(text.count("<script") == 1
              and '<script src="/open/open.js" defer></script>' in text,
              f"{rel}: script wajib tepat satu, src=/open/open.js defer")
    else:
        check("<script" not in text.lower(),
              f"{rel}: JavaScript tidak diizinkan di V1")
    check('lang="' in text, f"{rel}: tanpa atribut lang")
    parser = P()
    parser.feed(text)
    check("title" in parser.tags, f"{rel}: tanpa title")
    check(any(m.get("name") == "description" for m in parser.metas), f"{rel}: tanpa meta description")
    check(any(m.get("name") == "viewport" for m in parser.metas), f"{rel}: tanpa viewport")
    if rel.startswith(("reset-password", "confirm-email", "open")):
        check(any(m.get("name") == "robots" and "noindex" in m.get("content", "")
                  for m in parser.metas), f"{rel}: halaman auth wajib noindex")
    for href in parser.links:
        if href.startswith("/") and not href.startswith("//"):
            target = href.split("#")[0].split("?")[0]
            cand = [os.path.join(ROOT, target.lstrip("/")),
                    os.path.join(ROOT, target.lstrip("/"), "index.html")]
            check(any(os.path.isfile(c) for c in cand), f"{rel}: tautan internal mati {href}")
    for lang, href in parser.alternates:
        prefix = "https://hutatsu.vercel.app"
        check(href.startswith(prefix),
              f"{rel}: hreflang {lang} bukan URL situs ini: {href}")
        if not href.startswith(prefix):
            continue
        target = href[len(prefix):] or "/"
        cand = [os.path.join(ROOT, target.lstrip("/")),
                os.path.join(ROOT, target.lstrip("/"), "index.html")]
        found = next((c for c in cand if os.path.isfile(c)), None)
        check(found is not None,
              f"{rel}: hreflang {lang} menunjuk halaman tidak ada {href}")
        if found is not None and lang in ("id", "en"):
            m = re.search(r'<html lang="([a-z-]+)"',
                          open(found, encoding="utf-8").read())
            check(m is not None and m.group(1) == lang,
                  f"{rel}: hreflang {lang} menunjuk halaman berlang "
                  f"{m.group(1) if m else '?'}: {href}")

vj = json.load(open(os.path.join(ROOT, "vercel.json"), encoding="utf-8"))
blob = json.dumps(vj)
for needle in ["Content-Security-Policy", "script-src 'none'", "frame-ancestors 'none'",
               "X-Content-Type-Options", "Referrer-Policy", "no-store", "no-referrer",
               "X-Robots-Tag"]:
    check(needle in blob, f"vercel.json: header {needle} hilang")
check("Strict-Transport-Security" not in blob, "vercel.json: HSTS bawaan Vercel jangan ditimpa")
# API tidak boleh kena 308 trailingSlash: kunci trailingSlash wajib
# TIDAK ADA sama sekali (assert tepat, bukan sekadar bukan True, karena
# False pun memaksa redirect slash statis berlawanan arah).
check("trailingSlash" not in vj,
      "vercel.json: kunci trailingSlash wajib tidak ada sama sekali")
# Redirect slash statis di-assert persis: tidak kurang, tidak lebih,
# tidak ada redirect untuk /api/*.
expected_redirects = {
    d: d + "/" for d in ("/download", "/privacy", "/reset-password",
                         "/confirm-email", "/en", "/en/download",
                         "/en/privacy", "/open")
}
actual_redirects = {r.get("source"): r.get("destination")
                    for r in vj.get("redirects", [])}
check(actual_redirects == expected_redirects,
      f"vercel.json: redirect wajib persis {expected_redirects}, "
      f"aktual {actual_redirects}")
check(all(r.get("permanent") is True for r in vj.get("redirects", [])),
      "vercel.json: semua redirect slash statis wajib permanent")

# Forwarding /open/: allowlist parameter deep link wajib utuh,
# termasuk pin episode se/ep/eid dan bukti dewasa ad; halaman dan
# script-nya wajib ada supaya tautan berbagi https tidak 404.
open_js_path = os.path.join(ROOT, "open", "open.js")
check(os.path.isfile(open_js_path), "open/open.js hilang")
if os.path.isfile(open_js_path):
    open_js = open(open_js_path, encoding="utf-8").read()
    for param in ("'s'", "'u'", "'t'", "'y'", "'c'", "'p'",
                  "'se'", "'ep'", "'eid'", "'ad'"):
        check(param in open_js,
              f"open/open.js: parameter {param} hilang dari allowlist")
    check("hutatsu://open?" in open_js,
          "open/open.js: target hutatsu://open hilang")
    check("innerHTML" not in open_js,
          "open/open.js: innerHTML dilarang (judul dari query)")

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
# Halaman auth wajib boleh di-crawl agar meta noindex-nya terbaca;
# Disallow justru menyembunyikan noindex itu dari mesin pencari.
check("Allow: /" in robots, "robots.txt: Allow: / hilang")
for auth in ("/reset-password/", "/confirm-email/"):
    check(f"Disallow: {auth}" not in robots,
          f"robots.txt: {auth} jangan di-disallow, noindex harus terbaca")
# Klaim sinkronisasi wajib jujur: sync lewat akun Hutatsu belum aktif
# penuh (cloudSyncAvailable mati secara bawaan, data di perangkat), jadi
# landing+privasi id/en wajib menyebut kualifikasinya dan tidak boleh
# memakai klaim lama tanpa kualifikasi.
for rel, qualifier in [("index.html", "belum aktif penuh"),
                       ("privacy/index.html", "belum aktif penuh"),
                       ("en/index.html", "not fully active yet"),
                       ("en/privacy/index.html", "not fully active yet")]:
    text = open(os.path.join(ROOT, rel), encoding="utf-8").read()
    check(qualifier in text,
          f"{rel}: kualifikasi sinkronisasi '{qualifier}' hilang")
for phrase in ["tersimpan di akunmu", "stored with your account",
               "menyinkronkan data antarperangkat", "sync across devices"]:
    for rel in ["index.html", "en/index.html",
                "privacy/index.html", "en/privacy/index.html"]:
        text = open(os.path.join(ROOT, rel), encoding="utf-8").read()
        check(phrase not in text,
              f"{rel}: klaim sinkronisasi tanpa kualifikasi: {phrase}")

if errors:
    print("GAGAL:")
    for e in errors:
        print(" -", e)
    sys.exit(1)
print(f"OK: {len(html_files)} halaman HTML, total {total} byte (anggaran {BUDGET}), "
      "tautan internal+hreflang hidup, header lengkap, auth noindex "
      "boleh di-crawl, klaim sinkronisasi jujur.")
