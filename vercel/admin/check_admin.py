#!/usr/bin/env python3
"""Checker paket panel admin V5 C1 read-only (stdlib saja).

Menjaga invarian: gate aal2 + allowlist JWT user sebelum secret dipakai
membaca data, secret hanya env server Production (absen = 503), data
termasking kolom eksplisit tanpa kolom secret pairing, audit insert-only
termasuk denied tanpa IP mentah, nol analytics/skrip pihak ketiga/
storage di rute admin, header keamanan, nol mutasi C2.
Keluar nonzero + daftar pelanggaran bila ada yang dilanggar.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DEPLOYABLE = [
    "admin/index.html", "admin/en/index.html", "admin/admin.js",
    "admin/admin.css", "api/admin/_lib.js", "api/admin/login.js",
    "api/admin/mfa.js", "api/admin/logout.js", "api/admin/session.js",
    "api/admin/overview.js", "api/admin/users.js", "api/admin/pairings.js",
    "api/admin/audit.js", "headers.vercel.json",
    "sql/20261218_admin_users_audit.sql",
]
# Nilai secret nyata tidak pernah ada di paket; nama env secret hanya
# boleh di server _lib.js + SQL/README, tidak di file browser.
SECRET_VALUE_PATTERNS = [
    r"sb_secret_[A-Za-z0-9_-]{8,}", r"sb_publishable_[A-Za-z0-9_-]{8,}",
    r"eyJ[A-Za-z0-9_-]{20,}", r"Bearer\s+[A-Za-z0-9._-]{16,}",
    r"sk-[A-Za-z0-9]{16,}", r"ghp_[A-Za-z0-9]{16,}",
]
BROWSER_FILES = ["admin/index.html", "admin/en/index.html",
                 "admin/admin.js", "admin/admin.css"]
ANALYTICS_PATTERNS = [
    r"gtag", r"google-analytics", r"googletagmanager", r"plausible",
    r"umami", r"vercel-insights", r"speed-insights", r"_vercel/insights",
    r"analytics",
]
# Kolom secret pairing tidak boleh di-select/disebut di kode server;
# penyebutan di komentar larangan SQL/README tidak termasuk deployable JS.
PAIRING_SECRET_COLUMNS = [r"tv_secret", r"app_secret", r"tracker_blob",
                          r"tvSecret", r"appSecret", r"trackerBlob"]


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

    for rel in DEPLOYABLE:
        for pattern in SECRET_VALUE_PATTERNS:
            forbid(rel, pattern, "nilai secret terlarang di paket")
        for pattern in ANALYTICS_PATTERNS:
            forbid(rel, pattern, "analytics terlarang di rute admin")
        forbid(rel, r"https?://(?!example)", "URL eksternal terlarang")
        forbid(rel, r"localStorage|sessionStorage|document\.cookie",
               "storage/cookie browser terlarang")
    for rel in BROWSER_FILES:
        forbid(rel, r"SUPABASE_SECRET|sb_secret|service_role|admin_users|admin_audit_log",
               "nama secret/tabel admin terlarang di file browser")
        forbid(rel, r"access_token|refresh_token",
               "token terlarang di file browser")

    for rel, lang in [("admin/index.html", "id"), ("admin/en/index.html", "en")]:
        need(rel, f'<html lang="{lang}">', "lang halaman")
        need(rel, 'name="robots" content="noindex', "noindex wajib")
        need(rel, 'name="referrer" content="no-referrer"', "no-referrer wajib")
        need(rel, "default-src 'none'", "CSP ketat wajib")
        need(rel, "script-src 'self'", "CSP script-src self wajib")
        need(rel, '<script src="/admin/admin.js" defer></script>',
             "hanya skrip sendiri")
        need(rel, 'id="login-submit" type="submit"', "tombol login ber-id wajib")
        need(rel, 'id="mfa-submit" type="submit"', "tombol MFA ber-id wajib")
        need(rel, 'pattern="[0-9]{6}"', "pattern kode MFA 6 digit wajib")
        forbid(rel, r"<script(?![^>]*src=)", "skrip inline terlarang")
        forbid(rel, r"<style", "style inline terlarang")
        forbid(rel, r"\son\w+=", "handler inline terlarang")
        # C1 read-only: tidak ada kontrol mutasi di UI.
        forbid(rel, r"ban|unban|hapus user|delete user|impersonat",
               "kontrol mutasi C2 terlarang di C1")

    js = texts.get("admin/admin.js", "")
    need("admin/admin.js", "textContent", "data tampil via textContent")
    forbid("admin/admin.js", r"innerHTML", "innerHTML terlarang")
    for path in ("/api/admin/login", "/api/admin/mfa", "/api/admin/logout",
                 "/api/admin/session", "/api/admin/overview",
                 "/api/admin/users", "/api/admin/pairings", "/api/admin/audit"):
        if js.count(path) != 1:
            problems.append(f"admin/admin.js: panggilan {path} harus tepat 1")

    lib = "api/admin/_lib.js"
    for needle, why in [
        ("originOk(req)", "cek Origin wajib"),
        ("sec-fetch-site", "cek Sec-Fetch-Site wajib"),
        ("'/auth/v1/user'", "validasi getUser server-side wajib"),
        ("claims.aal !== 'aal2'", "gate aal2 wajib"),
        ("verifiedTotpFactor(user)", "faktor TOTP terverifikasi wajib"),
        ("'/rest/v1/admin_users?select=user_id&user_id=eq.'",
         "cek allowlist admin_users wajib"),
        ("apikey: cfg.key, Authorization: 'Bearer ' + token",
         "allowlist wajib memakai JWT user sendiri"),
        ("SUPABASE_SECRET_KEY", "env secret server wajib"),
        ("NEXT_PUBLIC_SUPABASE_URL", "env publik URL wajib"),
        ("NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY", "env publik publishable wajib"),
        ("sb_publishable_", "hanya publishable key diterima di nama publik"),
        ("if (!secret.startsWith('sb_secret_') || secret.length <= 20) return null;",
         "secret wajib ada + hanya bentuk sb_secret_ (absen = 503)"),
        ("NEXT_PUBLIC_SUPABASE_SECRET_KEY", "secret di nama publik wajib ditolak"),
        ("HttpOnly; Secure; SameSite=Lax", "cookie sesi httpOnly wajib"),
        ("'Cache-Control', 'no-store'", "header no-store wajib"),
        ("'Referrer-Policy', 'no-referrer'", "header no-referrer wajib"),
        ("frame-ancestors 'none'", "frame-ancestors none wajib"),
        ("'/rest/v1/admin_audit_log'", "audit log wajib"),
        ("action: 'denied'", "audit denied wajib"),
        ("createHmac('sha256', cfg.secret)", "IP wajib di-HMAC, bukan mentah"),
        ("maskEmail(u && u.email)", "email wajib termasking"),
        ("maskUuid(u && u.id)", "UUID user wajib termasking"),
        ("maskName(p && p.display_name)", "nama profil wajib termasking"),
        ("select=id,status,device_name,app_user_id,created_at,expires_at",
         "pairing kolom eksplisit tanpa secret wajib"),
        ("select=id,display_name,created_at", "profil kolom eksplisit wajib"),
        ("'/auth/v1/logout?scope=local'", "logout wajib scope=local"),
        ("'/challenge'", "MFA challenge wajib"),
        ("'/verify'", "MFA verify wajib"),
        ("nextClaims.aal !== 'aal2'", "token sesudah MFA wajib benar aal2"),
        ("DATA_MAX_PER_USER", "rate limit data per user wajib"),
        ("DATA_MAX_PER_IP", "rate limit data per IP wajib"),
        ("MFA_MAX_PER_USER", "rate limit MFA per user wajib"),
        ("429", "rate limit 429 wajib"),
        ("503", "fail-closed 503 wajib"),
        ("evictRateBuckets", "eviction bucket tertua wajib"),
        (r"\u202a-\u202e", "sanitasi bidi wajib"),
    ]:
        need(lib, needle, why)
    for pattern in PAIRING_SECRET_COLUMNS:
        # Komentar larangan di kepala file menyebut nama kolom; yang
        # dilarang adalah pemakaian di query/kode. Cek baris select saja.
        for line in texts.get(lib, "").splitlines():
            if "select=" in line and re.search(pattern, line):
                problems.append(f"{lib}: kolom secret pairing di-select ({pattern!r})")
    forbid(lib, r"select=\*", "select * terlarang")
    forbid(lib, r"console\.", "log buatan sendiri terlarang")
    forbid(lib, r"method: '(PUT|PATCH|DELETE)'",
           "mutasi upstream terlarang di C1 read-only")
    forbid(lib, r"/auth/v1/admin/users/[^']*ban|ban_duration",
           "mutasi ban C2 terlarang di C1")
    # Env non-publik selain SUPABASE_SECRET_KEY terlarang.
    for name in re.findall(r"env\.([A-Z_]+)|e\.([A-Z_]+)", texts.get(lib, "")):
        var = name[0] or name[1]
        if var and not var.startswith("NEXT_PUBLIC_") and var != "SUPABASE_SECRET_KEY":
            problems.append(f"{lib}: env non-publik terlarang {var}")
    lib_text = texts.get(lib, "")
    # Urutan gate di adminGate: getUser -> aal2 -> allowlist.
    gate_at = lib_text.find("async function adminGate")
    order = [lib_text.find("getUser(cfg, token", gate_at),
             lib_text.find("claims.aal !== 'aal2'", gate_at),
             lib_text.find("/rest/v1/admin_users", gate_at)]
    if not (gate_at >= 0 and order[0] >= 0 and order[0] < order[1] < order[2]):
        problems.append(f"{lib}: urutan gate harus getUser -> aal2 -> allowlist")
    # Secret dipakai membaca data hanya di secretGet/secretCount, yang
    # dipanggil sesudah gate di makeDataHandler.
    handler_at = lib_text.find("function makeDataHandler")
    if not (0 <= lib_text.find("adminGate(cfg, sessionToken(req)", handler_at)
            < lib_text.find("load(cfg, fetchImpl, page)", handler_at)):
        problems.append(f"{lib}: gate harus mendahului pembacaan data")
    if not (0 <= lib_text.find("writeAudit(cfg, fetchImpl, req", handler_at)
            < lib_text.find("load(cfg, fetchImpl, page)", handler_at)):
        problems.append(f"{lib}: audit harus mendahului pemberian data")
    # Rate limit IP sebelum gate di endpoint data.
    if not (0 <= lib_text.find("rateLimited('admin-data-ip:'", handler_at)
            < lib_text.find("adminGate(cfg, sessionToken(req)", handler_at)):
        problems.append(f"{lib}: rate limit IP data harus sebelum gate")
    # Allowlist spesifik di adminGate: JWT user, secret tidak muncul di
    # segmen panggilan allowlist (needle global bisa dipenuhi getUser).
    allow_at = lib_text.find("/rest/v1/admin_users", gate_at)
    allow_segment = lib_text[allow_at:allow_at + 400] if allow_at >= 0 else ""
    if "apikey: cfg.key" not in allow_segment or "cfg.secret" in allow_segment:
        problems.append(f"{lib}: allowlist wajib JWT user sendiri, bukan secret")
    # Audit denied di semua jalur: login, mfa (3), gate data = 5.
    if lib_text.count("action: 'denied'") < 5:
        problems.append(f"{lib}: audit denied wajib di login/mfa/gate data")
    if lib_text.count("rateBuckets.clear()") != 1:
        problems.append(f"{lib}: rateBuckets.clear() hanya untuk _resetRate")
    if lib_text.count("if (!originOk(req))") < 3:
        problems.append(f"{lib}: cek Origin harus di login, mfa, logout")

    sql = "sql/20261218_admin_users_audit.sql"
    for needle, why in [
        ("create table if not exists public.admin_users", "tabel admin_users wajib"),
        ("create table if not exists public.admin_audit_log", "tabel audit wajib"),
        ("enable row level security", "RLS wajib"),
        ("as restrictive", "policy restrictive aal2 wajib"),
        ("auth.jwt()->>'aal') = 'aal2'", "RLS aal2 wajib"),
        ("user_id = (select auth.uid())", "select baris sendiri wajib"),
        ("revoke all on public.admin_audit_log from anon, authenticated",
         "audit nol grant klien wajib"),
        ("revoke update, delete, truncate on public.admin_audit_log from service_role",
         "audit insert-only wajib"),
        ("grant insert, select on public.admin_audit_log to service_role",
         "grant audit server wajib"),
        ("GERBANG CUTOVER", "gerbang cutover SQL wajib dinyatakan"),
    ]:
        need(sql, needle, why)
    if texts.get(sql, "").count("enable row level security") < 2:
        problems.append(f"{sql}: RLS wajib di kedua tabel")
    forbid(sql, r"create policy[^;]*for (insert|update|delete|all) to (anon|authenticated)",
           "policy tulis klien terlarang")
    forbid(sql, r"using \(true\)", "policy terbuka terlarang")

    try:
        headers = json.loads(texts.get("headers.vercel.json", "{}"))
        sources = {h["source"]: {x["key"]: x["value"] for x in h["headers"]}
                   for h in headers.get("headers", [])}
        for source in ("/admin", "/admin/(.*)", "/api/admin/(.*)"):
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
