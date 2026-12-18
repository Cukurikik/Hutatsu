#!/usr/bin/env python3
"""Checker paket panel admin V5 C1 read-only (stdlib saja).

Menjaga invarian: gate aal2 + allowlist JWT user sebelum secret dipakai
membaca data, secret hanya env server Production (absen = 503), data
termasking kolom eksplisit tanpa kolom secret pairing, audit insert-only
termasuk denied tanpa IP mentah, nol analytics/skrip pihak ketiga/
storage di rute admin, header keamanan, nol mutasi C2.
Direktori dipindai allowlist file persis (file ekstra = gagal), isi
route delegasi persis, sink DOM/eval terlarang (termasuk bracket/
konkatenasi/DOMParser/setTimeout-string/Function), statement SQL
allowlist persis utuh (insert/update/delete/alter policy/do/execute
terlarang), CSP header utuh persis, README dan tests ikut dipindai
pola secret (fixture test persis, bukan prefix), env dot+bracket
sama-sama dicek (process['env']/konkatenasi/assign/stringify
terlarang), tag script HTML persis satu-satunya yang diizinkan,
__pycache__ hanya tests/__pycache__/*.pyc.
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
# Fixture palsu probe yang dikenal persis (token utuh + jumlah persis);
# fixture sebagai prefix token lebih panjang BUKAN fixture dan tetap
# gagal pola secret. Hanya boleh di tests/test_admin.mjs.
FAKE_FIXTURE_COUNTS = {"sb_publishable_testkey123456": 1,
                       "sb_secret_testkey123456789": 1,
                       "sb_secret_x123456789": 2}
SINK_PATTERNS = [r"innerHTML", r"insertAdjacentHTML", r"outerHTML",
                 r"document\.write", r"document\.writeln", r"\beval\s*\(",
                 r"new\s+Function\s*\(", r"DOMParser"]
# Sink sesudah deobfuscation ringan (spasi/kutip/backtick/+ dibuang,
# '[' menjadi '.', ']' dibuang): menangkap node['inner' + 'HTML'],
# node["outerHTML"], document['write'], window['Function'](...),
# .constructor, ['eval'](, DOMParser bracket, dst. Case-sensitive:
# properti DOM/Function memang case-sensitive, `function` kecil aman.
SINK_DEOBFUSCATED = [
    r"(?<![A-Za-z0-9_$])innerHTML", r"(?<![A-Za-z0-9_$])outerHTML",
    r"(?<![A-Za-z0-9_$])insertAdjacentHTML",
    r"(?<![A-Za-z0-9_$])document\.write",
    r"(?<![A-Za-z0-9_$])document\.writeln",
    r"(?<![A-Za-z0-9_$])DOMParser",
    r"(?<![A-Za-z0-9_$])eval\(",
    r"(?<![A-Za-z0-9_$])Function\(",
    r"\.constructor(?![A-Za-z0-9_$])",
    # setTimeout/Interval hanya boleh callback fungsi panah langsung:
    # string (termasuk konkatenasi/bracket) sesudah deobfuscation
    # tampak sebagai argumen bukan '('.
    r"(?<![A-Za-z0-9_$])set(?:Timeout|Interval)\((?!\()",
]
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
# Allowlist statement SQL persis utuh berurutan: statement tambahan/
# diubah/dihapus apa pun (termasuk insert/update/delete/alter policy/
# do/execute/create function/trigger) = gagal.
EXPECTED_SQL_STATEMENTS = [
    "create table if not exists public.admin_users ( user_id uuid primary key references auth.users(id) on delete cascade, note text not null default '', created_at timestamptz not null default now() )",
    'alter table public.admin_users enable row level security',
    'drop policy if exists admin_users_select_own on public.admin_users',
    'create policy admin_users_select_own on public.admin_users for select to authenticated using (user_id = (select auth.uid()))',
    'drop policy if exists admin_users_require_aal2 on public.admin_users',
    "create policy admin_users_require_aal2 on public.admin_users as restrictive for select to authenticated using ((select auth.jwt()->>'aal') = 'aal2')",
    'revoke all on public.admin_users from anon, authenticated',
    'grant select on public.admin_users to authenticated',
    'revoke insert, update, delete, truncate on public.admin_users from service_role',
    'grant select on public.admin_users to service_role',
    "create table if not exists public.admin_audit_log ( id bigint generated always as identity primary key, actor_user_id uuid references auth.users(id) on delete set null, action text not null check (action in ( 'login', 'mfa_verify', 'logout', 'overview_read', 'users_read', 'pairings_read', 'audit_read', 'denied' )), target_type text check (target_type is null or target_type in ( 'login', 'mfa', 'allowlist' )), target_id uuid, reason text, result text not null check (result in ('ok', 'denied', 'error')), ip_hash text check (ip_hash is null or length(ip_hash) = 64), user_agent text check (user_agent is null or length(user_agent) <= 160), created_at timestamptz not null default now() )",
    'create index if not exists idx_admin_audit_log_created on public.admin_audit_log (created_at desc)',
    'create index if not exists idx_admin_audit_log_actor on public.admin_audit_log (actor_user_id, created_at desc)',
    'alter table public.admin_audit_log enable row level security',
    'revoke all on public.admin_audit_log from anon, authenticated',
    'revoke update, delete, truncate on public.admin_audit_log from service_role',
    'grant insert, select on public.admin_audit_log to service_role',
    'grant usage, select on sequence public.admin_audit_log_id_seq to service_role',
]


def main() -> int:
    problems = []
    texts = {}
    # Pindai direktori: allowlist file+direktori persis, ekstra = gagal.
    # Satu-satunya pengecualian: tests/__pycache__/*.pyc hasil test.
    # __pycache__/.pyc di tempat lain, symlink di mana pun = gagal.
    expected_dirs = {"admin", "admin/en", "api", "api/admin", "sql",
                     "tests", "tests/__pycache__"}
    found = set()
    for path in ROOT.rglob("*"):
        rel = path.relative_to(ROOT).as_posix()
        if path.is_symlink():
            problems.append(f"symlink terlarang di paket: {rel}")
            continue
        if path.is_dir():
            if rel not in expected_dirs:
                problems.append(f"direktori ekstra di luar allowlist: {rel}")
            continue
        if re.fullmatch(r"tests/__pycache__/[^/]+\.pyc", rel):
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
            for fake, expected_count in FAKE_FIXTURE_COUNTS.items():
                bounded = (r"(?<![A-Za-z0-9_-])" + re.escape(fake) +
                           r"(?![A-Za-z0-9_-])")
                if len(re.findall(bounded, text)) != expected_count:
                    problems.append(
                        f"{rel}: fixture {fake} harus token persis "
                        f"x{expected_count}, bukan prefix/salinan ekstra")
                text = re.sub(bounded, "", text)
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

    # Sink DOM/eval terlarang di semua JS/HTML deployable, termasuk
    # bentuk bracket/konkatenasi string dan setTimeout/Interval string.
    for rel in BROWSER_FILES + ["api/admin/_lib.js"] + sorted(ROUTE_HANDLERS):
        for pattern in SINK_PATTERNS:
            forbid(rel, pattern, "sink DOM/eval terlarang")
        deobfuscated = re.sub(
            r"[\s'\"\`+\]]", "",
            texts.get(rel, "").replace("[", "."))
        for pattern in SINK_DEOBFUSCATED:
            if re.search(pattern, deobfuscated):
                problems.append(
                    f"{rel}: sink bracket/konkatenasi terlarang "
                    f"(pola {pattern!r})")
        forbid(rel, r"\bset(?:Timeout|Interval)\s*\(\s*['\"\`]",
               "setTimeout/setInterval string terlarang")
        forbid(rel,
               r"\[\s*['\"\`]set(?:Timeout|Interval)['\"\`]\s*\]"
               r"\s*\(\s*['\"\`]",
               "setTimeout/setInterval bracket string terlarang")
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
        # Tag script persis satu-satunya yang diizinkan: tag tambahan/
        # atribut tambahan/urutan atribut lain/kutip lain = gagal.
        script_tags = re.findall(r"<script\b[^>]*>", texts.get(rel, ""),
                                 re.IGNORECASE)
        if script_tags != ['<script src="/admin/admin.js" defer>']:
            problems.append(
                f"{rel}: tag script harus persis satu yang diizinkan, "
                f"dapat {script_tags}")
        if texts.get(rel, "").lower().count("</script>") != 1:
            problems.append(f"{rel}: penutup script harus tepat satu")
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
    if js.count("clearSensitive();") < 6:
        problems.append("admin/admin.js: clearSensitive wajib di semua jalur gagal/logout")
    # Email ikut dibersihkan: login sukses+gagal, MFA sukses+gagal,
    # logout sukses+gagal = 6 pemanggilan clearAllClient.
    if js.count("clearAllClient();") < 6:
        problems.append("admin/admin.js: clearAllClient (email) wajib di login/MFA/logout sukses+gagal")
    # Busy MFA wajib dilepas sebelum refreshStage: loadData() di
    # dalamnya no-op bila busy masih true (data tidak pernah termuat).
    need("admin/admin.js",
         "setBusy(false);\n          return refreshStage();",
         "busy MFA wajib dilepas sebelum refreshStage/loadData")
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
        ("sk_live_", "nilai NEXT_PUBLIC sk_live_ wajib ditolak"),
        ("sk-proj-", "nilai NEXT_PUBLIC sk-proj- wajib ditolak"),
        ("sk-ant-", "nilai NEXT_PUBLIC sk-ant- wajib ditolak"),
        ("sbp_[A-Za-z0-9]{4,}", "nilai NEXT_PUBLIC sbp_ wajib ditolak"),
        ("SERVICE[_-]?ROLE|PRIVATE|PASSWORD|PASSWD|TOKEN",
         "nama NEXT_PUBLIC PRIVATE/TOKEN wajib ditolak"),
        ("CREDENTIAL|ENCRYPTION|API[_-]?KEY|AUTH",
         "nama NEXT_PUBLIC CREDENTIAL/ENCRYPTION/API_KEY/AUTH wajib ditolak"),
        (r"const CONTROL_CHAR_RE = /[\u0000-\u001f\u007f]/;",
         "karakter kontrol URL/kunci wajib ditolak"),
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
        ("const AUDIT_DENIED_AUTH_MAX = 5;",
         "bucket audit denied terautentikasi ketat wajib"),
        ("admin-audit-denied-auth-user:",
         "bucket audit denied auth per user wajib"),
        ("admin-audit-denied-auth-ip:",
         "bucket audit denied auth per IP wajib"),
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
    forbid(lib,
           r"Object\s*\.\s*(?:keys|values)\s*\(\s*(?:process\.env|env|e)\b",
           "enumerasi env terlarang")
    forbid(lib,
           r"Object\s*\.\s*entries\s*\(\s*(?:process\.env|env)\b",
           "enumerasi env terlarang")
    forbid(lib, r"\.\.\.\s*(?:process\.env|env|e)\b",
           "spread env terlarang")
    if len(re.findall(r"Object\s*\.\s*entries\s*\(\s*e\s*\)",
                      texts.get(lib, ""))) != 1:
        problems.append(f"{lib}: Object.entries(e) hanya pindai NEXT_PUBLIC")
    # process['env'] dan alias global terlarang; process.env dot hanya
    # default depsOf tepat satu kali.
    forbid(lib, r"process\s*\[\s*['\"\`]env['\"\`]\s*\]",
           "process['env'] terlarang")
    forbid(lib, r"\bprocess\s*\[", "akses bracket process terlarang")
    forbid(lib, r"\bprocess\s*\?\.", "process?. terlarang")
    forbid(lib,
           r"\b(?:globalThis|global|window|self)\s*"
           r"(?:\.\s*process|\[\s*['\"\`]process['\"\`]\s*\])",
           "alias global process terlarang")
    if len(re.findall(r"\bprocess\s*\.\s*env\b",
                      texts.get(lib, ""))) != 1:
        problems.append(f"{lib}: process.env hanya default depsOf")
    # Nama env hasil konkatenasi string/template terlarang.
    forbid(lib, r"\b(?:process\.env|env|e)\s*\[\s*['\x22][^'\x22]*['\x22]\s*\+",
           "akses env konkatenasi string terlarang")
    forbid(lib, r"\b(?:process\.env|env|e)\s*\[\s*\`",
           "akses env template literal terlarang")
    forbid(lib, r"['\x22][A-Z][A-Z0-9_]{2,}['\x22]\s*\+",
           "konkatenasi nama env huruf besar terlarang")
    forbid(lib, r"\b(?:process\.env|env|e)\s*\?\.",
           "akses env optional chaining terlarang")
    # Salinan env utuh terlarang: assign/stringify/clone/reflect.
    forbid(lib,
           r"Object\s*\.\s*assign\s*\([^;]*\b(?:process\.env|env|e)\b",
           "Object.assign env terlarang")
    forbid(lib,
           r"JSON\s*\.\s*stringify\s*\(\s*(?:process\.env|env|e)\b",
           "JSON.stringify env terlarang")
    forbid(lib, r"structuredClone\s*\(\s*(?:process\.env|env|e)\b",
           "structuredClone env terlarang")
    forbid(lib,
           r"Reflect\s*\.\s*get\s*\(\s*(?:process|env|e)\b",
           "Reflect.get env/process terlarang")
    forbid(lib, r"\}\s*=\s*(?:process\.env|env|e)\b",
           "destructuring env terlarang")
    forbid(lib, r"=\s*(?:process\.env|env|e)\s*;",
           "alias env terlarang")
    need(lib, "net.isIP(first)", "validasi IP header wajib ketat")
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
    # Denied terautentikasi (MFA x3 + gate data) wajib lewat bucket
    # ketat writeAuthDeniedAudit, bukan writeAudit langsung.
    if lib_text.count("writeAuthDeniedAudit(cfg") < 5:
        problems.append(
            f"{lib}: writeAuthDeniedAudit wajib di MFA x3 + gate data")
    if re.search(r"writeAudit\(cfg, fetchImpl, req,\s*\{[^}]*"
                 r"action: 'denied'", lib_text):
        problems.append(
            f"{lib}: audit denied langsung tanpa bucket ketat terlarang")
    if lib_text.count("CONTROL_CHAR_RE.test(") != 3:
        problems.append(
            f"{lib}: cek karakter kontrol wajib di URL + kedua kunci")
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
    # Allowlist statement persis utuh: tambahan/ubahan/hilangan apa
    # pun = gagal. Komentar SQL dibuang dulu agar contoh manual di
    # komentar tidak terhitung; komentar blok tidak dibuang sehingga
    # statement berkomentar blok pun tidak cocok allowlist.
    sql_code = "\n".join(
        line.split("--", 1)[0] for line in texts.get(sql, "").splitlines())
    statements = [" ".join(stmt.split()).lower()
                  for stmt in sql_code.split(";") if stmt.strip()]
    if statements != EXPECTED_SQL_STATEMENTS:
        problems.append(
            f"{sql}: statement harus persis allowlist "
            f"{len(EXPECTED_SQL_STATEMENTS)}, dapat {statements}")
    for stmt in statements:
        if re.match(r"(insert|update|delete|alter\s+policy|do|execute)\b",
                    stmt):
            problems.append(
                f"{sql}: statement terlarang di migrasi: {stmt[:80]}")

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
