#!/usr/bin/env python3
"""Checker paket panel admin V5 C1 read-only (stdlib saja).

Menjaga invarian: gate aal2 + allowlist JWT user sebelum secret dipakai
membaca data, secret hanya env server Production (absen = 503), data
termasking kolom eksplisit tanpa kolom secret pairing, audit insert-only
termasuk denied tanpa IP mentah, nol analytics/skrip pihak ketiga/
storage di rute admin, header keamanan, nol mutasi C2.
Direktori dipindai allowlist file persis (file ekstra = gagal), isi
route delegasi persis, sink DOM/eval terlarang, SQL grant/policy
persis + RLS tidak boleh dimatikan, CSP header utuh persis, README dan
tests ikut dipindai pola secret, env dot+bracket sama-sama dicek.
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
# Allowlist file persis seluruh paket: file ekstra/hilang = gagal.
# __pycache__/*.pyc hasil menjalankan test dikecualikan eksplisit.
EXPECTED_FILES = {
    "README.md", "check_admin.py", "headers.vercel.json",
    "admin/index.html", "admin/en/index.html", "admin/admin.js",
    "admin/admin.css", "api/admin/_lib.js", "api/admin/login.js",
    "api/admin/mfa.js", "api/admin/logout.js", "api/admin/session.js",
    "api/admin/overview.js", "api/admin/users.js", "api/admin/pairings.js",
    "api/admin/audit.js", "sql/20261218_admin_users_audit.sql",
    "tests/test_admin.mjs", "tests/test_checker_mutations.py",
}
ROUTE_HANDLERS = {
    "api/admin/login.js": "handleLogin", "api/admin/mfa.js": "handleMfa",
    "api/admin/logout.js": "handleLogout",
    "api/admin/session.js": "handleSession",
    "api/admin/overview.js": "handleOverview",
    "api/admin/users.js": "handleUsers",
    "api/admin/pairings.js": "handlePairings",
    "api/admin/audit.js": "handleAudit",
}
# Fixture palsu probe yang dikenal persis; secret-shaped lain di
# README/tests tetap gagal. Fixture ini hanya boleh di test_admin.mjs.
FAKE_FIXTURES = ["sb_publishable_testkey123456",
                 "sb_secret_testkey123456789", "sb_secret_x123456789"]
SINK_PATTERNS = [r"innerHTML", r"insertAdjacentHTML", r"outerHTML",
                 r"document\.write", r"document\.writeln", r"\beval\s*\(",
                 r"new\s+Function\s*\("]
ALLOWED_ENV_NAMES = {
    "NEXT_PUBLIC_SUPABASE_URL", "NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY",
    "SUPABASE_SECRET_KEY", "VERCEL_ENV", "HUTATSU_ADMIN_ALLOW_NONPROD",
}
ADMIN_CSP = ("default-src 'none'; script-src 'self'; style-src 'self'; "
             "connect-src 'self'; img-src 'self' data:; base-uri 'none'; "
             "form-action 'self'; frame-ancestors 'none'")
API_CSP = ("default-src 'none'; frame-ancestors 'none'; "
           "base-uri 'none'; form-action 'none'")
def _headers(csp):
    return {"Cache-Control": "no-store", "Referrer-Policy": "no-referrer",
            "X-Content-Type-Options": "nosniff", "X-Frame-Options": "DENY",
            "Content-Security-Policy": csp,
            "Permissions-Policy":
                "camera=(), microphone=(), geolocation=(), payment=()"}
EXPECTED_HEADERS = {"/admin": _headers(ADMIN_CSP),
                    "/admin/(.*)": _headers(ADMIN_CSP),
                    "/api/admin/(.*)": _headers(API_CSP)}
EXPECTED_SQL_GRANTS = {
    "grant select on public.admin_users to authenticated",
    "grant select on public.admin_users to service_role",
    "grant insert, select on public.admin_audit_log to service_role",
    "grant usage, select on sequence public.admin_audit_log_id_seq to service_role",
}
EXPECTED_SQL_REVOKES = {
    "revoke all on public.admin_users from anon, authenticated",
    "revoke insert, update, delete, truncate on public.admin_users from service_role",
    "revoke all on public.admin_audit_log from anon, authenticated",
    "revoke update, delete, truncate on public.admin_audit_log from service_role",
}
EXPECTED_SQL_POLICIES = {
    "create policy admin_users_select_own on public.admin_users "
    "for select to authenticated using (user_id = (select auth.uid()))",
    "create policy admin_users_require_aal2 on public.admin_users "
    "as restrictive for select to authenticated "
    "using ((select auth.jwt()->>'aal') = 'aal2')",
}
EXPECTED_SQL_DROP_POLICIES = {
    "drop policy if exists admin_users_select_own on public.admin_users",
    "drop policy if exists admin_users_require_aal2 on public.admin_users",
}


def main() -> int:
    problems = []
    texts = {}
    # Pindai direktori: allowlist file persis, ekstra = gagal.
    found = set()
    for path in ROOT.rglob("*"):
        rel = path.relative_to(ROOT).as_posix()
        if "__pycache__" in path.parts or path.suffix == ".pyc":
            continue
        if path.is_symlink():
            problems.append(f"symlink terlarang di paket: {rel}")
            continue
        if path.is_file():
            found.add(rel)
    for rel in sorted(found - EXPECTED_FILES):
        problems.append(f"file ekstra di luar allowlist: {rel}")
    for rel in sorted(EXPECTED_FILES - found):
        problems.append(f"file hilang: {rel}")
    for rel in sorted(EXPECTED_FILES - {"check_admin.py"}):
        path = ROOT / rel
        if path.is_file():
            texts[rel] = path.read_text(encoding="utf-8")

    def need(rel, needle, why):
        if needle not in texts.get(rel, ""):
            problems.append(f"{rel}: {why} (tidak ada {needle!r})")

    def forbid(rel, pattern, why):
        if re.search(pattern, texts.get(rel, ""), re.IGNORECASE):
            problems.append(f"{rel}: {why} (pola {pattern!r})")

    def forbid_text(rel, text, pattern, why):
        if re.search(pattern, text, re.IGNORECASE):
            problems.append(f"{rel}: {why} (pola {pattern!r})")

    # Pola secret dipindai di SEMUA file paket kecuali checker ini
    # (yang memuat polanya sendiri), termasuk README dan tests.
    for rel in sorted(EXPECTED_FILES - {"check_admin.py"}):
        text = texts.get(rel, "")
        if rel == "tests/test_admin.mjs":
            for fake in FAKE_FIXTURES:
                text = text.replace(fake, "")
        for pattern in SECRET_VALUE_PATTERNS:
            forbid_text(rel, text, pattern, "nilai secret terlarang di paket")
    for rel in DEPLOYABLE:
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

    # Sink DOM/eval terlarang di semua JS/HTML deployable.
    for rel in BROWSER_FILES + ["api/admin/_lib.js"] + sorted(ROUTE_HANDLERS):
        for pattern in SINK_PATTERNS:
            forbid(rel, pattern, "sink DOM/eval terlarang")
    # Isi route delegasi persis: tidak ada logika tambahan di route.
    for rel, handler in sorted(ROUTE_HANDLERS.items()):
        expected = (f"'use strict';\nconst {{ {handler} }} = "
                    f"require('./_lib');\nmodule.exports = (req, res) => "
                    f"{handler}(req, res);\n")
        if texts.get(rel, "") != expected:
            problems.append(f"{rel}: isi route delegasi harus persis {handler}")

    for rel, lang in [("admin/index.html", "id"), ("admin/en/index.html", "en")]:
        need(rel, f'<html lang="{lang}">', "lang halaman")
        need(rel, 'name="robots" content="noindex', "noindex wajib")
        need(rel, 'name="referrer" content="no-referrer"', "no-referrer wajib")
        need(rel, "default-src 'none'", "CSP ketat wajib")
        need(rel, "script-src 'self'", "CSP script-src self wajib")
        need(rel, 'content="' + ADMIN_CSP.replace(
            "; frame-ancestors 'none'", "") + '"',
            "meta CSP halaman harus utuh persis")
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
    # Bersihkan DOM/password/kode MFA sesudah logout/gagal/bukan-ready.
    for needle, why in [
        ("el('password').value = '';", "password wajib dibersihkan client"),
        ("el('mfa-code').value = '';", "kode MFA wajib dibersihkan client"),
        ("el('email').value = '';", "email wajib dibersihkan sesudah logout"),
        ("'overview', 'users-body', 'profiles-body', 'pairings-body'",
         "DOM data wajib dibersihkan client"),
        ("'audit-body'].forEach(clearNode)", "DOM audit wajib dibersihkan"),
    ]:
        need("admin/admin.js", needle, why)
    if js.count("clearSensitive();") < 8:
        problems.append("admin/admin.js: clearSensitive wajib di semua jalur gagal/logout")
    if js.count("clearAllClient();") < 2:
        problems.append("admin/admin.js: clearAllClient wajib di logout sukses+gagal")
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
        ("name.startsWith('NEXT_PUBLIC_')",
         "semua NEXT_PUBLIC_* wajib dipindai secret-shaped"),
        ("SECRET_SHAPED_NAME_RE.test(name)",
         "nama NEXT_PUBLIC berbentuk secret wajib ditolak"),
        ("SECRET_SHAPED_VALUE_RE.test(value)",
         "nilai NEXT_PUBLIC berbentuk secret wajib ditolak"),
        ("value === secret", "nilai publik sama dengan secret wajib ditolak"),
        ("e.VERCEL_ENV !== 'production'",
         "fail-closed kecuali VERCEL_ENV=production wajib"),
        ("e.HUTATSU_ADMIN_ALLOW_NONPROD === '1'",
         "flag probe nonprod eksplisit wajib"),
        (r"/\s/.test(url) || /\s/.test(key) || /\s/.test(secret)",
         "whitespace URL/kedua kunci wajib ditolak"),
        ("HttpOnly; Secure; SameSite=Strict", "cookie sesi httpOnly Strict wajib"),
        ("const AUDIT_DENIED_UNAUTH_MAX_PER_IP = 5;",
         "bucket audit denied unauth lebih ketat wajib"),
        ("admin-audit-denied-unauth-ip:",
         "bucket audit denied unauth terpisah wajib"),
        ("admin-logout-ip:", "rate limit logout wajib"),
        ("action: 'logout'", "audit logout wajib"),
        ("bucket.hits.length < bucket.max",
         "eviction hanya bucket tidak terkunci wajib"),
        ("if (!makeRateRoom(now)) return true;",
         "cap bucket keras fail-closed 429 wajib"),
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
        ("makeRateRoom(now)", "eviction bucket kedaluwarsa/tidak terkunci wajib"),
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
    # Env hanya allowlist persis, notasi dot MAUPUN bracket sama dicek.
    for match in re.finditer(
            r"\b(?:process\.env|env|e)\s*(?:\.\s*([A-Za-z_][A-Za-z0-9_]*)"
            r"|\[\s*(['\x22])([A-Za-z_][A-Za-z0-9_]*)\2\s*\])",
            texts.get(lib, "")):
        var = match.group(1) or match.group(3)
        if var not in ALLOWED_ENV_NAMES:
            problems.append(f"{lib}: env di luar allowlist {var}")
    # Akses env dinamis terlarang; satu-satunya enumerasi yang boleh
    # adalah pindai NEXT_PUBLIC_* di readEnv.
    forbid(lib, r"\b(?:process\.env|env|e)\s*\[(?!\s*['\x22])",
           "akses env bracket dinamis terlarang")
    forbid(lib, r"Object\.(?:keys|values)\s*\(\s*(?:process\.env|env|e)\b",
           "enumerasi env terlarang")
    forbid(lib, r"\.\.\.\s*(?:process\.env|env|e)\b",
           "spread env terlarang")
    if texts.get(lib, "").count("Object.entries(e)") != 1:
        problems.append(f"{lib}: Object.entries(e) hanya pindai NEXT_PUBLIC")
    forbid(lib, r"\}\s*=\s*(?:process\.env|env|e)\b",
           "destructuring env terlarang")
    forbid(lib, r"=\s*(?:process\.env|env|e)\s*;",
           "alias env terlarang")
    need(lib, "net.isIP(first)", "validasi IP header wajib ketat")
    if texts.get(lib, "").count("process.env") != 1:
        problems.append(f"{lib}: process.env hanya default depsOf")
    forbid(lib, r"SameSite=Lax", "SameSite=Lax terlarang, wajib Strict")
    # Urutan header IP: platform Vercel, lalu x-real-ip, baru xff.
    ip_at = texts.get(lib, "").find("function clientIp")
    ip_order = [texts.get(lib, "").find(name, ip_at) for name in
                ("x-vercel-forwarded-for", "x-real-ip", "x-forwarded-for")]
    if not (ip_at >= 0 and 0 <= ip_order[0] < ip_order[1] < ip_order[2]):
        problems.append(f"{lib}: clientIp wajib dahulukan x-vercel/x-real-ip")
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
        ("'login', 'mfa_verify', 'logout',", "aksi audit logout wajib di SQL"),
    ]:
        need(sql, needle, why)
    if texts.get(sql, "").count("enable row level security") < 2:
        problems.append(f"{sql}: RLS wajib di kedua tabel")
    forbid(sql, r"create policy[^;]*for (insert|update|delete|all) to (anon|authenticated)",
           "policy tulis klien terlarang")
    forbid(sql, r"using \(true\)", "policy terbuka terlarang")
    forbid(sql, r"disable\s+row\s+level\s+security",
           "mematikan RLS terlarang")
    # Grant/revoke/policy persis: tambahan apa pun = gagal. Komentar
    # SQL dibuang dulu agar contoh manual di komentar tidak terhitung.
    sql_code = "\n".join(
        line.split("--", 1)[0] for line in texts.get(sql, "").splitlines())
    statements = [" ".join(stmt.split()).lower()
                  for stmt in sql_code.split(";") if stmt.strip()]
    for label, prefix, expected in [
            ("grant", "grant ", EXPECTED_SQL_GRANTS),
            ("revoke", "revoke ", EXPECTED_SQL_REVOKES),
            ("create policy", "create policy ", EXPECTED_SQL_POLICIES),
            ("drop policy", "drop policy ", EXPECTED_SQL_DROP_POLICIES)]:
        got = [stmt for stmt in statements if stmt.startswith(prefix)]
        if set(got) != expected or len(got) != len(expected):
            problems.append(
                f"{sql}: {label} harus persis allowlist, dapat {got}")

    # Header/CSP utuh persis per source: nilai dilemahkan, header
    # hilang/tambahan, source tambahan/duplikat semua gagal.
    try:
        headers = json.loads(texts.get("headers.vercel.json", "{}"))
        if set(headers) != {"_comment", "headers"}:
            problems.append("headers.vercel.json: kunci atas harus persis")
        sources = {}
        for entry in headers.get("headers", []):
            if set(entry) != {"source", "headers"}:
                problems.append("headers.vercel.json: entri harus source+headers")
                continue
            if entry["source"] in sources:
                problems.append(f"headers {entry['source']}: source duplikat")
            got = {}
            for item in entry["headers"]:
                if set(item) != {"key", "value"} or item["key"] in got:
                    problems.append(
                        f"headers {entry['source']}: header duplikat/cacat")
                got[item["key"]] = item["value"]
            sources[entry["source"]] = got
        if sources != EXPECTED_HEADERS:
            problems.append(
                f"headers.vercel.json: header/CSP harus utuh persis, "
                f"dapat {sources}")
    except (json.JSONDecodeError, KeyError, TypeError, AttributeError) as exc:
        problems.append(f"headers.vercel.json tidak valid: {exc}")
    need(lib, '"' + API_CSP + '"', "CSP respons API harus utuh persis")
    for rel in ("README.md", "admin/admin.js"):
        forbid(rel, r"SameSite=Lax", "SameSite=Lax terlarang, wajib Strict")
    # Caveat jujur wajib dinyatakan di README, bukan diklaim selesai.
    for needle, why in [
        ("VERCEL_ENV=production", "gerbang production wajib dinyatakan"),
        ("HUTATSU_ADMIN_ALLOW_NONPROD", "flag probe wajib dinyatakan"),
        ("belum terdistribusi", "rate limit belum terdistribusi wajib jujur"),
        ("SameSite=Strict", "cookie Strict wajib dinyatakan"),
    ]:
        need("README.md", needle, why)

    if problems:
        print("CHECK FAIL")
        for problem in problems:
            print("-", problem)
        return 1
    print("CHECK OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
