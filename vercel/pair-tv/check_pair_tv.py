#!/usr/bin/env python3
"""Checker paket pairing TV V3 (stdlib saja).

Menjaga invarian keamanan paket merge-aman vercel/pair-tv/:
prefill tidak auto-approve, secret tidak bocor ke browser, error generik
tidak membedakan penyebab, cek Origin wajib, nol analytics/skrip pihak
ketiga di rute pair, header keamanan, env hanya nama publik, fail-closed.
Keluar nonzero + daftar pelanggaran bila ada yang dilanggar.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DEPLOYABLE = [
    "pair/index.html", "pair/en/index.html", "pair/pair.js", "pair/pair.css",
    "api/pair/_lib.js", "api/pair/login.js", "api/pair/logout.js",
    "api/pair/session.js", "api/pair/info.js", "api/pair/approve.js",
    "headers.vercel.json",
]
SECRET_PATTERNS = [
    r"sb_secret_", r"service_role", r"SUPABASE_SECRET", r"tv_secret",
    r"tvSecret", r"app_secret", r"appSecret", r"trackerBlob",
    r"ANILIST", r"SIMKL", r"eyJ[A-Za-z0-9_-]{20,}", r"Bearer\s+[A-Za-z0-9._-]{16,}",
    r"sk-[A-Za-z0-9]{16,}", r"ghp_[A-Za-z0-9]{16,}",
]
ANALYTICS_PATTERNS = [
    r"gtag", r"google-analytics", r"googletagmanager", r"plausible",
    r"umami", r"vercel-insights", r"speed-insights", r"_vercel/insights",
    r"analytics",
]
DISTINGUISHING_ERRORS = [
    r"['\"]expired['\"]", r"['\"]already_used['\"]", r"['\"]not_found['\"]",
    r"['\"]invalid_code['\"]", r"['\"]code_expired['\"]",
]


def main() -> int:
    problems = []
    texts = {}
    for rel in DEPLOYABLE:
        path = ROOT / rel
        if not path.is_file():
            problems.append(f"file hilang: {rel}")
            continue
        texts[rel] = path.read_text(encoding="utf-8")

    def need(rel, needle, why):
        if needle not in texts.get(rel, ""):
            problems.append(f"{rel}: {why} (tidak ada {needle!r})")

    def forbid(rel, pattern, why):
        if re.search(pattern, texts.get(rel, ""), re.IGNORECASE):
            problems.append(f"{rel}: {why} (pola {pattern!r})")

    # Secret / analytics / URL eksternal di semua file deployable.
    for rel in DEPLOYABLE:
        for pattern in SECRET_PATTERNS:
            forbid(rel, pattern, "pola secret terlarang")
        for pattern in ANALYTICS_PATTERNS:
            forbid(rel, pattern, "analytics terlarang di rute pair")
        forbid(rel, r"https?://(?!example)", "URL eksternal terlarang")
        forbid(rel, r"localStorage|sessionStorage|document\.cookie",
               "storage/cookie browser terlarang")

    # Halaman statis id/en.
    for rel, lang, warning in [
        ("pair/index.html", "id", "Hanya setujui bila kode ini tampil di TV Anda"),
        ("pair/en/index.html", "en", "Only approve if this code is shown on your own"),
    ]:
        need(rel, f'<html lang="{lang}">', "lang halaman")
        need(rel, 'name="robots" content="noindex', "noindex wajib")
        need(rel, 'name="referrer" content="no-referrer"', "no-referrer wajib")
        need(rel, "default-src 'none'", "CSP ketat wajib")
        need(rel, "script-src 'self'", "CSP script-src self wajib")
        need(rel, warning, "peringatan hanya TV sendiri wajib")
        need(rel, 'id="approve" type="button"', "tombol approve eksplisit wajib")
        need(rel, 'id="login-submit" type="submit"', "tombol login ber-id wajib (disable M1)")
        need(rel, 'id="check-device" type="submit"', "tombol periksa ber-id wajib (disable M1)")
        # L6: pattern UI = alfabet server (tanpa I/O/0/1), pemisah tunggal
        # spasi/strip di antara karakter diterima seperti normalisasi server.
        # Strip wajib di-escape: browser mengompilasi pattern HTML dengan
        # flag v, hyphen tak ter-escape di kelas karakter invalid di sana
        # dan pattern invalid diam-diam diabaikan browser (tanpa validasi).
        need(rel, 'pattern="[A-HJ-NP-Za-hj-np-z2-9]([ \\-]?[A-HJ-NP-Za-hj-np-z2-9]){7}"',
             "pattern kode UI harus sama dengan alfabet server")
        need(rel, 'maxlength="15"', "maxlength kode harus menampung bentuk berkelompok")
        need(rel, 'id="approve-section" hidden', "approve tersembunyi sebelum info")
        need(rel, 'id="sign-out-after" type="checkbox"', "keluar sesudah approve opsional")
        need(rel, '<script src="/pair/pair.js" defer></script>', "hanya skrip sendiri")
        forbid(rel, r"<script(?![^>]*src=)", "skrip inline terlarang")
        forbid(rel, r"<style", "style inline terlarang")
        forbid(rel, r"\son\w+=", "handler inline terlarang")

    # pair.js: prefill tidak auto-approve; approve hanya dari klik.
    js = texts.get("pair/pair.js", "")
    need("pair/pair.js", "replaceState", "prefill wajib membersihkan URL")
    need("pair/pair.js", "deviceNameEl.textContent", "nama perangkat via textContent")
    forbid("pair/pair.js", r"innerHTML", "innerHTML terlarang")
    approve_calls = [m.start() for m in re.finditer(r"/api/pair/approve", js)]
    click_at = js.find("approveBtn.addEventListener('click'")
    if len(approve_calls) != 1:
        problems.append(f"pair/pair.js: panggilan approve harus tepat 1, ada {len(approve_calls)}")
    elif click_at < 0 or approve_calls[0] < click_at:
        problems.append("pair/pair.js: approve di luar handler klik (auto-approve?)")
    prefill = js[js.find("function prefill"):js.find("codeInput.addEventListener")]
    if "postJson" in prefill or "fetch(" in prefill:
        problems.append("pair/pair.js: prefill memanggil jaringan (auto-approve?)")
    info_calls = [m.start() for m in re.finditer(r"/api/pair/info", js)]
    if len(info_calls) != 1:
        problems.append(f"pair/pair.js: panggilan info harus tepat 1, ada {len(info_calls)}")
    # M1: info/approve terikat snapshot, respons basi diabaikan, tombol
    # nonaktif selama request.
    for needle, why in [
        ("var pendingCode = null;", "snapshot pendingCode wajib"),
        ("postJson('/api/pair/info', { code: snapshot })",
         "info wajib mengirim snapshot, bukan isi kolom hidup"),
        ("postJson('/api/pair/approve', { code: snapshot })",
         "approve wajib mengirim snapshot, bukan isi kolom hidup"),
        ("if (seq !== generation", "respons info basi wajib diabaikan"),
        ("normalizeCode(codeInput.value) !== pendingCode",
         "approve wajib batal bila kolom berbeda dari snapshot"),
        ("approveBtn.disabled = value;", "tombol approve wajib nonaktif selama request"),
        ("checkBtn.disabled = value;", "tombol periksa wajib nonaktif selama request"),
        ("loginBtn.disabled = value;", "tombol login wajib nonaktif selama request"),
        ("logoutBtn.disabled = value;", "tombol keluar wajib nonaktif selama request"),
    ]:
        need("pair/pair.js", needle, why)

    # Server route.
    lib = "api/pair/_lib.js"
    for needle, why in [
        ("originOk(req)", "cek Origin wajib"),
        ("sec-fetch-site", "cek Sec-Fetch-Site wajib"),
        ("'/auth/v1/user'", "validasi getUser server-side wajib"),
        ("'/functions/v1/pair-tv'", "terusan ke Edge Function pair-tv wajib"),
        ("JSON.stringify({ action, code })", "body upstream persis action+code"),
        ("{ error: 'pairing_failed' }", "error generik pairing wajib"),
        ("{ error: 'unavailable' }", "fail-closed env wajib"),
        ("503", "status fail-closed wajib"),
        ("NEXT_PUBLIC_SUPABASE_URL", "env publik URL wajib"),
        ("NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY", "env publik publishable wajib"),
        ("sb_publishable_", "hanya publishable key diterima"),
        ("HttpOnly; Secure; SameSite=Lax", "cookie sesi httpOnly wajib"),
        ("'Cache-Control', 'no-store'", "header no-store wajib"),
        ("'Referrer-Policy', 'no-referrer'", "header no-referrer wajib"),
        ("frame-ancestors 'none'", "frame-ancestors none wajib"),
        ("PAIR_MAX_PER_USER", "rate limit per user wajib"),
        ("PAIR_MAX_PER_IP", "rate limit per IP wajib"),
        ("429", "rate limit 429 wajib"),
        ("sanitizeDeviceName(upstream.data.deviceName)",
         "info hanya meneruskan deviceName tersanitasi"),
        ("'/auth/v1/logout?scope=local'",
         "H1 logout wajib scope=local, bukan global"),
        ("SESSION_MAX_PER_IP", "rate limit IP session wajib"),
        ("rejected: res.status === 401 || res.status === 403",
         "M3 getUser wajib membedakan penolakan tegas vs gangguan"),
        (r"\u202a-\u202e", "L3 sanitasi bidi wajib"),
        (r"\u200b-\u200f", "L3 sanitasi zero-width wajib"),
        ("evictRateBuckets", "L2 eviction bucket tertua wajib"),
    ]:
        need(lib, needle, why)
    for pattern in DISTINGUISHING_ERRORS:
        forbid(lib, pattern, "error membedakan penyebab terlarang")
    forbid(lib, r"console\.", "log buatan sendiri terlarang")
    forbid(lib, r"process\.env\.(?!NEXT_PUBLIC_)", "env non-publik terlarang")
    # originOk harus dipakai login+logout+pair (3 pemanggilan di handler).
    if texts.get(lib, "").count("if (!originOk(req))") < 3:
        problems.append(f"{lib}: cek Origin harus di login, logout, dan pair")
    # getUser sebelum pair-tv di handler pair.
    lib_text = texts.get(lib, "")
    pair_at = lib_text.find("makePairHandler")
    if not (0 <= lib_text.find("getUser(cfg, token", pair_at)
            < lib_text.find("/functions/v1/pair-tv", pair_at)):
        problems.append(f"{lib}: getUser harus mendahului panggilan pair-tv")
    # M3: rate limit IP sebelum getUser di session dan pair.
    session_at = lib_text.find("handleSession")
    if not (0 <= lib_text.find("rateLimited('session-ip:'", session_at)
            < lib_text.find("getUser(cfg, token", session_at)):
        problems.append(f"{lib}: rate limit IP session harus sebelum getUser")
    if not (0 <= lib_text.find("rateLimited('pair-ip:'", pair_at)
            < lib_text.find("getUser(cfg, token", pair_at)):
        problems.append(f"{lib}: rate limit IP pair harus sebelum getUser")
    # L2: clear-all hanya boleh untuk reset test, bukan eviction.
    if lib_text.count("rateBuckets.clear()") != 1:
        problems.append(f"{lib}: rateBuckets.clear() hanya untuk _resetRate")

    # Header snippet merge.
    try:
        headers = json.loads(texts.get("headers.vercel.json", "{}"))
        sources = {h["source"]: {x["key"]: x["value"] for x in h["headers"]}
                   for h in headers.get("headers", [])}
        for source in ("/pair", "/pair/(.*)", "/api/pair/(.*)"):
            got = sources.get(source, {})
            if got.get("Cache-Control") != "no-store":
                problems.append(f"headers {source}: Cache-Control no-store wajib")
            if got.get("Referrer-Policy") != "no-referrer":
                problems.append(f"headers {source}: Referrer-Policy no-referrer wajib")
            if "frame-ancestors 'none'" not in got.get("Content-Security-Policy", ""):
                problems.append(f"headers {source}: CSP frame-ancestors none wajib")
    except (json.JSONDecodeError, KeyError, TypeError) as exc:
        problems.append(f"headers.vercel.json tidak valid: {exc}")

    if problems:
        print("CHECK FAIL")
        for problem in problems:
            print("-", problem)
        return 1
    print("CHECK OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
