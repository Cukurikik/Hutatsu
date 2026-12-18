#!/usr/bin/env python3
"""Test mutasi negatif checker panel admin V5: tiap mutasi berbahaya
harus membuat checker gagal. Paket asli harus lolos. Meliputi M1
(allowlist file, route persis, sink, SQL grant/policy/RLS, CSP utuh,
secret README/tests, env bracket), M2 (production/secret-shaped/
whitespace), M3 (urutan IP, eviction terkunci, cap fail-closed,
bucket audit unauth), LOW (Strict, logout, bersihkan client) dan
re-review 14:41 (M-1 statement SQL persis, M-2 env/sink/script/
pycache, M-3 secret-shaped/control, LOW bucket audit auth/email/
busy MFA/fixture persis) dan re-review 14:50 (normalisasi JS:
kurung/escape/komentar/bracket/konkatenasi env, alias/spread/
Object/JSON/Reflect env, eval/Function/setTimeout alias, Reflect
properti string, atob/fromCharCode, daftar secret bersama
diperluas, nama/kontrol NEXT_PUBLIC, pyc nama persis+byte, HTML
svg/meta-refresh/iframe-srcdoc/javascript/base/object/embed) dan
re-review 15:09 (M1 computed member bracket hanya literal/allowlist
item[key]/}[lang], join/reverse/replace/regex-source/Buffer.from/
TextDecoder/defineProperty nama dinamis; M2 pandangan terlipat URL
eksternal/analytics/cookie/script-src; M3 JWT dua segmen/GOCSPX-/
npm_/pypi-/webhook Slack/blok PGP/URL kredensial skema apa pun;
M4 NEXT_PUBLIC NFKD+buang spasi/invisible luas+tolak spasi publik;
LOW HTML type input-button/src hanya script/meta tepat satu, pyc
UTF-16/NUL) dan re-review 15:22 (bracket template+?. terlipat,
URL userinfo/backslash/protocol-relative tanpa TLD, storage/
worker/beacon, CSS @import/url(), Buffer hanya JWT persis/
TextDecoder/.reverse(), kredensial user kosong, invisible tag/
variation astral+Mn/Me/Cf, defineGetter/Setter/lookup, secret
Discord/Telegram/shpat_/dop_v1_/lin_api_/ntn_/hvs./xapp-/glrt-/
AccountKey=/api_key=/Basic/SK_LIVE case-insensitive, analytics
mixpanel/posthog) dan re-review 15:42 (serviceWorker/navigator/
storage/OPFS/BroadcastChannel/WebTransport/RTCPeerConnection/
worklet/XMLHttpRequest/WebAssembly/Proxy/btoa, NFKD sebelum strip
Mn/Me/Cf runtime+checker, URL kredensial skema 0-1 slash,
apikey=/apiKey=, provider re_/sq0atp-/AGE-SECRET-KEY-/Twilio
SK+32hex/Notion secret_, analytics segment/amplitude).
Konstruksi secret palsu memakai join agar compiler
tidak melipatnya
menjadi byte secret-shaped di pyc test ini sendiri."""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def run_checker(root: Path) -> int:
    return subprocess.run(
        [sys.executable, str(root / "check_admin.py")],
        capture_output=True, text=True, timeout=60,
    ).returncode


def _link_or_copy(src, dst):
    try:
        os.link(src, dst)
    except OSError:
        shutil.copy2(src, dst)


class CheckerMutations(unittest.TestCase):
    def _copy(self, tmp: str) -> Path:
        dst = Path(tmp) / "admin"
        shutil.copytree(ROOT, dst,
                        ignore=shutil.ignore_patterns("__pycache__"),
                        copy_function=_link_or_copy)
        return dst

    def mutate(self, rel: str, old: str, new: str) -> int:
        with tempfile.TemporaryDirectory() as tmp:
            dst = self._copy(tmp)
            path = dst / rel
            text = path.read_text(encoding="utf-8")
            self.assertIn(old, text, f"needle mutasi tidak ada di {rel}")
            path.unlink()  # putus hardlink sebelum menulis
            path.write_text(text.replace(old, new, 1), encoding="utf-8")
            return run_checker(dst)

    def add_file(self, rel: str, content: str) -> int:
        with tempfile.TemporaryDirectory() as tmp:
            dst = self._copy(tmp)
            path = dst / rel
            path.parent.mkdir(parents=True, exist_ok=True)
            if path.exists():
                path.unlink()
            path.write_text(content, encoding="utf-8")
            return run_checker(dst)

    def add_bytes(self, rel: str, content: bytes) -> int:
        with tempfile.TemporaryDirectory() as tmp:
            dst = self._copy(tmp)
            path = dst / rel
            path.parent.mkdir(parents=True, exist_ok=True)
            if path.exists():
                path.unlink()
            path.write_bytes(content)
            return run_checker(dst)

    def append(self, rel: str, content: str) -> int:
        with tempfile.TemporaryDirectory() as tmp:
            dst = self._copy(tmp)
            path = dst / rel
            text = path.read_text(encoding="utf-8")
            path.unlink()
            path.write_text(text + content, encoding="utf-8")
            return run_checker(dst)

    def test_paket_asli_lolos(self):
        self.assertEqual(run_checker(ROOT), 0)

    def test_gate_aal2_dihapus_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js", "claims.aal !== 'aal2'", "claims.aal !== 'aal1'"), 0)

    def test_allowlist_pakai_secret_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js",
            "headers: { apikey: cfg.key, Authorization: 'Bearer ' + token },\n    });\n  if (!allow.ok",
            "headers: { apikey: cfg.secret, Authorization: 'Bearer ' + cfg.secret },\n    });\n  if (!allow.ok"), 0)

    def test_secret_absen_tidak_fail_closed_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js",
            "if (!secret.startsWith('sb_secret_') || secret.length <= 20) return null;",
            "if (secret && !secret.startsWith('sb_secret_')) return null;"), 0)

    def test_kolom_secret_pairing_di_select_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js",
            "select=id,status,device_name,app_user_id,created_at,expires_at",
            "select=id,status,device_name,app_user_id,created_at,expires_at,tv_secret"), 0)

    def test_email_tidak_termasking_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js", "maskEmail(u && u.email)", "(u && u.email)"), 0)

    def test_audit_denied_dihapus_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js", "action: 'denied'", "action: 'login'"), 0)

    def test_ip_mentah_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js",
            "createHmac('sha256', cfg.secret)",
            "createHash('sha256')"), 0)

    def test_analytics_di_admin_gagal(self):
        self.assertNotEqual(self.mutate(
            "admin/index.html", "</body>",
            '<script src="/_vercel/insights/script.js"></script></body>'), 0)

    def test_innerhtml_gagal(self):
        self.assertNotEqual(self.mutate(
            "admin/admin.js", "td.textContent =", "td.innerHTML ="), 0)

    def test_mutasi_upstream_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js",
            "method: 'GET',\n    headers: { apikey: cfg.secret, Authorization: 'Bearer ' + cfg.secret },",
            "method: 'DELETE',\n    headers: { apikey: cfg.secret, Authorization: 'Bearer ' + cfg.secret },"), 0)

    def test_rls_audit_dilemahkan_gagal(self):
        self.assertNotEqual(self.mutate(
            "sql/20261218_admin_users_audit.sql",
            "revoke all on public.admin_audit_log from anon, authenticated;",
            "grant select on public.admin_audit_log to authenticated;"), 0)

    def test_noindex_dihapus_gagal(self):
        self.assertNotEqual(self.mutate(
            "admin/en/index.html", 'content="noindex, nofollow"',
            'content="index, follow"'), 0)


    # ── M1: checker false-negative ──────────────────────────────────
    def test_file_ekstra_gagal(self):
        self.assertNotEqual(self.add_file("api/admin/evil.js", "'use strict';\n"), 0)
        self.assertNotEqual(self.add_file("admin/extra.html", "<p>x</p>\n"), 0)

    def test_route_delegasi_diubah_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/login.js", "handleLogin(req, res)",
            "handleOverview(req, res)"), 0)
        self.assertNotEqual(self.append(
            "api/admin/users.js", "module.exports.extra = 1;\n"), 0)

    def test_sink_dom_eval_gagal(self):
        for sink in ("node.insertAdjacentHTML('beforeend', x);",
                     "node.outerHTML = x;",
                     "document.write(x);",
                     "eval(x);"):
            with self.subTest(sink=sink):
                self.assertNotEqual(self.mutate(
                    "admin/admin.js", "td.textContent =",
                    sink + " td.textContent ="), 0)

    def test_sql_disable_rls_gagal(self):
        self.assertNotEqual(self.append(
            "sql/20261218_admin_users_audit.sql",
            "\nalter table public.admin_users disable row level security;\n"), 0)

    def test_sql_grant_tambahan_gagal(self):
        self.assertNotEqual(self.append(
            "sql/20261218_admin_users_audit.sql",
            "\ngrant select on public.admin_audit_log to authenticated;\n"), 0)
        self.assertNotEqual(self.append(
            "sql/20261218_admin_users_audit.sql",
            "\ngrant all on public.admin_users to anon;\n"), 0)

    def test_sql_policy_tambahan_gagal(self):
        self.assertNotEqual(self.append(
            "sql/20261218_admin_users_audit.sql",
            "\ncreate policy evil on public.admin_audit_log "
            "for select to authenticated using (true);\n"), 0)

    def test_csp_header_dilemahkan_gagal(self):
        self.assertNotEqual(self.mutate(
            "headers.vercel.json", "script-src 'self'",
            "script-src 'self' 'unsafe-inline'"), 0)
        self.assertNotEqual(self.mutate(
            "headers.vercel.json", "frame-ancestors 'none'",
            "frame-ancestors 'self'"), 0)
        self.assertNotEqual(self.mutate(
            "headers.vercel.json", '"value": "no-store"',
            '"value": "public"'), 0)

    def test_secret_di_readme_dan_tests_gagal(self):
        fake = "_".join(["sb", "secret", "mutasi123456789"])
        self.assertNotEqual(self.append("README.md", "\n" + fake + "\n"), 0)
        self.assertNotEqual(self.append(
            "tests/test_admin.mjs", "\n// " + fake + "\n"), 0)
        self.assertNotEqual(self.append(
            "tests/test_checker_mutations.py", "\n# " + fake + "\n"), 0)

    def test_env_bracket_notation_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js",
            "const secret = e.SUPABASE_SECRET_KEY;",
            "const secret = e.SUPABASE_SECRET_KEY;\n"
            "  const evil = e['SUPABASE_SERVICE_ROLE_KEY'];"), 0)
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js",
            "const secret = e.SUPABASE_SECRET_KEY;",
            "const secret = e.SUPABASE_SECRET_KEY;\n"
            "  const evil = e[process.argv[2]];"), 0)
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js",
            "const secret = e.SUPABASE_SECRET_KEY;",
            "const secret = e.SUPABASE_SECRET_KEY;\n"
            "  const { SUPABASE_SERVICE_ROLE_KEY: evil } = e;"), 0)

    # ── M2: guard env ───────────────────────────────────────────────
    def test_gerbang_production_dilemahkan_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js", "e.VERCEL_ENV !== 'production'",
            "e.VERCEL_ENV === 'preview'"), 0)
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js", "e.HUTATSU_ADMIN_ALLOW_NONPROD === '1'",
            "e.HUTATSU_ADMIN_ALLOW_NONPROD !== '0'"), 0)

    def test_pindai_next_public_dilemahkan_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js",
            "normalizedName.startsWith('NEXT_PUBLIC_')",
            "normalizedName.startsWith('NEXT_PUBLIC_SUPABASE_')"), 0)
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js",
            "SECRET_SHAPED_VALUE_RE.test(normalizedValue)",
            "false"), 0)

    def test_whitespace_kunci_dilemahkan_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js",
            r"/\s/.test(url) || /\s/.test(key) || /\s/.test(secret)",
            r"/\s/.test(secret)"), 0)

    # ── M3: IP / eviction / audit unauth ────────────────────────────
    def test_urutan_header_ip_dibalik_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js", "req.headers['x-vercel-forwarded-for']",
            "req.headers['x-forwarded-for']"), 0)

    def test_eviction_bucket_terkunci_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js", "bucket.hits.length < bucket.max",
            "true"), 0)
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js", "if (!makeRateRoom(now)) return true;",
            "if (!makeRateRoom(now)) return false;"), 0)

    def test_bucket_audit_unauth_dihapus_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js", "const AUDIT_DENIED_UNAUTH_MAX_PER_IP = 5;",
            "const AUDIT_DENIED_UNAUTH_MAX_PER_IP = 60;"), 0)
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js", "admin-audit-denied-unauth-ip:",
            "admin-login-ip:"), 0)

    # ── LOW: Strict / logout / bersihkan client ─────────────────────
    def test_cookie_strict_dilemahkan_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js", "SameSite=Strict; Max-Age=",
            "SameSite=Lax; Max-Age="), 0)

    def test_logout_rate_audit_dihapus_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js", "admin-logout-ip:", "admin-session-ip:"), 0)
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js", "action: 'logout'", "action: 'login'"), 0)

    def test_bersihkan_client_dihapus_gagal(self):
        self.assertNotEqual(self.mutate(
            "admin/admin.js", "el('password').value = '';", ""), 0)
        self.assertNotEqual(self.mutate(
            "admin/admin.js", "clearAllClient();", ""), 0)
        self.assertNotEqual(self.mutate(
            "admin/admin.js",
            "'overview', 'users-body', 'profiles-body', 'pairings-body'",
            "'overview'"), 0)

    # ── Re-review M-1: statement SQL allowlist persis ───────────────
    def test_sql_statement_terlarang_gagal(self):
        sql = "sql/20261218_admin_users_audit.sql"
        for stmt in (
                "\ninsert into public.admin_users (user_id) values "
                "('00000000-0000-0000-0000-000000000000');\n",
                "\nupdate public.admin_users set note = 'x';\n",
                "\ndelete from public.admin_users;\n",
                "\nalter policy admin_users_select_own on "
                "public.admin_users using (true);\n",
                "\ndo $$ begin end $$;\n",
                "\nexecute 'grant select on public.admin_audit_log "
                "to authenticated';\n",
                "\ncreate function public.evil() returns void "
                "language sql as 'select 1';\n",
                "\nalter table public.admin_users owner to anon;\n",
                "\n/*x*/ insert into public.admin_users (user_id) "
                "values ('00000000-0000-0000-0000-000000000000');\n"):
            with self.subTest(stmt=stmt.strip()[:40]):
                self.assertNotEqual(self.append(sql, stmt), 0)

    def test_sql_statement_diubah_gagal(self):
        self.assertNotEqual(self.mutate(
            "sql/20261218_admin_users_audit.sql",
            "note text not null default ''",
            "note text not null default '', evil boolean default true"), 0)
        self.assertNotEqual(self.mutate(
            "sql/20261218_admin_users_audit.sql",
            "create index if not exists idx_admin_audit_log_created",
            "create unique index if not exists idx_admin_audit_log_created"), 0)

    # ── Re-review M-2: env / sink / script / pycache ────────────────
    def test_env_process_bracket_concat_assign_stringify_gagal(self):
        lib = "api/admin/_lib.js"
        for code in ("\nconst evilA = process['env'];\n",
                     '\nconst evilB = process["env"];\n',
                     "\nconst evilC = e['SUPABASE_' + 'SECRET_KEY'];\n",
                     "\nconst evilD = 'SUPABASE_' + 'SECRET_KEY';\n",
                     "\nconst evilE = Object.assign({}, process.env);\n",
                     "\nconst evilF = Object.assign({}, e);\n",
                     "\nconst evilG = JSON.stringify(process.env);\n",
                     "\nconst evilH = JSON.stringify(e);\n",
                     "\nconst evilI = e?.SUPABASE_SECRET_KEY;\n",
                     "\nconst evilJ = process['en' + 'v'];\n",
                     "\nconst evilK = Object.assign(\n{}, e);\n"):
            with self.subTest(code=code.strip()[:40]):
                self.assertNotEqual(self.append(lib, code), 0)

    def test_sink_bracket_domparser_settimeout_function_gagal(self):
        for sink in ("td['inner' + 'HTML'] = x;",
                     'td["outerHTML"] = x;',
                     "td['insertAdjacent' + 'HTML']('beforeend', x);",
                     "document['write'](x);",
                     "var d = new DOMParser().parseFromString(x, 'text/html');",
                     "var d2 = new window['DOM' + 'Parser']();",
                     "setTimeout('evil()', 0);",
                     'setInterval("evil()", 0);',
                     "var f = Function('return 1')();",
                     "var g = window['Function']('return 1');",
                     "var h = (async function () {}).constructor('return 1');"):
            with self.subTest(sink=sink[:40]):
                self.assertNotEqual(self.mutate(
                    "admin/admin.js", "td.textContent =",
                    sink + " td.textContent ="), 0)
        self.assertNotEqual(self.append(
            "api/admin/_lib.js", "\nsetTimeout('evil()', 0);\n"), 0)

    def test_pycache_hanya_tests_pyc(self):
        exact = "tests/__pycache__/test_checker_mutations.cpython-312.pyc"
        self.assertEqual(self.add_file(exact, "x"), 0)
        secret = "_".join(["sb", "secret", "pycbyte123456789"])
        self.assertNotEqual(self.add_file(exact, secret), 0)
        bearer = "".join(["Bear", "er ", "a" * 20])
        self.assertNotEqual(self.add_file(exact, bearer), 0)
        for rel in ("__pycache__/evil.pyc", "api/admin/__pycache__/evil.pyc",
                    "admin/__pycache__/evil.pyc", "tests/evil.pyc",
                    "tests/__pycache__/evil.py",
                    "tests/__pycache__/sub/evil.pyc",
                    "tests/__pycache__/probe.cpython-312.pyc",
                    "tests/__pycache__/test_checker_mutations.cpython-311.pyc"):
            with self.subTest(rel=rel):
                self.assertNotEqual(self.add_file(rel, "x"), 0)

    def test_script_tag_html_persis(self):
        self.assertNotEqual(self.mutate(
            "admin/index.html", '<script src="/admin/admin.js" defer>',
            '<script src="/admin/admin.js" defer data-x="1">'), 0)
        self.assertNotEqual(self.mutate(
            "admin/index.html", "</body>",
            '<script src="/admin/evil.js"></script></body>'), 0)
        self.assertNotEqual(self.mutate(
            "admin/en/index.html", '<script src="/admin/admin.js" defer>',
            "<script src='/admin/admin.js' defer>"), 0)
        self.assertNotEqual(self.mutate(
            "admin/index.html", '<script src="/admin/admin.js" defer>',
            '<SCRIPT SRC="/admin/admin.js" DEFER>'), 0)

    # ── Re-review M-3: secret-shaped / karakter kontrol ─────────────
    def test_secret_shaped_dilemahkan_gagal(self):
        lib = "api/admin/_lib.js"
        for old, new in (("sk_live_", "sk_test_"), ("sk-proj-", "sk-prox-"),
                         ("sk-ant-", "sk-anx-"),
                         ("sbp_[A-Za-z0-9]{4,}", "sbx_[A-Za-z0-9]{4,}"),
                         ("PASSWD|TOKEN", "PASSWD"),
                         ("CREDENTIAL|ENCRYPTION|API[_-]?KEY|AUTH",
                          "CREDENTIAL"),
                         ("SERVICE[_-]?ROLE|PRIVATE|PASSWORD",
                          "SERVICE[_-]?ROLE|PASSWORD")):
            with self.subTest(old=old):
                self.assertNotEqual(self.mutate(lib, old, new), 0)
        # Daftar bersama: menghapus alternatif nilai apa pun gagal.
        for frag in (r"sb_publishable_[A-Za-z0-9_-]{8,}|",
                     r"[Bb][Ee][Aa][Rr][Ee][Rr]\s+[A-Za-z0-9._-]{16,}|",
                     r"sk_test_[A-Za-z0-9]{4,}|",
                     r"rk_live_[A-Za-z0-9]{4,}|",
                     r"rk_test_[A-Za-z0-9]{4,}|",
                     r"whsec_[A-Za-z0-9]{4,}|",
                     r"gh[ousr]_[A-Za-z0-9]{16,}|",
                     r"ASIA[0-9A-Z]{16}|",
                     r"postgres(?:ql)?:\/\/[^\s\/:@]+:[^\s\/@]+@|",
                     r"mongodb(?:\+srv)?:\/\/[^\s\/:@]+:[^\s\/@]+@|",
                     r"rediss?:\/\/[^\s\/:@]+:[^\s\/@]+@|",
                     r"AIza[0-9A-Za-z_-]{10,}|",
                     r"xai-[A-Za-z0-9]{8,}|",
                     r"hf_[A-Za-z0-9]{16,}|",
                     r"glpat-[A-Za-z0-9_-]{10,}|",
                     r"SG\.[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{16,}|",
                     r"ya29\.[A-Za-z0-9_-]{10,}|"):
            with self.subTest(frag=frag[:24]):
                self.assertNotEqual(self.mutate(lib, frag, ""), 0)
        # Nama NEXT_PUBLIC: menghapus token apa pun gagal.
        for frag in ("AUTH|KEY|", "|DSN|", "|WEBHOOK|", "|SIGNING|",
                     "|JWT|", "|SESSION|", "|BEARER|", "|PWD|",
                     "|PASS|", "|CERT|", "|SALT|", "|SEED|",
                     "|SERVICE|", "|ACCESS|", "|ADMIN|",
                     "|CONNECTION|", r"|DB[_-]?URL|", "|BOT|",
                     "|MASTER"):
            with self.subTest(frag=frag):
                replacement = "AUTH|" if frag == "AUTH|KEY|" else \
                    "" if frag == "|MASTER" else "||"
                self.assertNotEqual(
                    self.mutate(lib, frag, replacement), 0)
        self.assertNotEqual(self.mutate(
            lib, "normalizedName.endsWith('_PUBLISHABLE_KEY')",
            "normalizedName.includes('PUBLISHABLE_KEY')"), 0)
        self.assertNotEqual(self.mutate(
            lib, "'NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY' &&",
            "'NEXT_PUBLIC_FOO' &&"), 0)

    def test_karakter_kontrol_dilemahkan_gagal(self):
        lib = "api/admin/_lib.js"
        for frag in (r"\u007f-\u009f", r"\u00ad", r"\u200b-\u200f",
                     r"\u202a-\u202e", r"\u2060", r"\u2066-\u2069",
                     r"\ufeff"):
            with self.subTest(frag=frag):
                self.assertNotEqual(self.mutate(lib, frag, ""), 0)
        for needle in ("CONTROL_CHAR_RE.test(name)",
                       "CONTROL_CHAR_RE.test(value)",
                       "CONTROL_CHAR_RE.test(key)",
                       "CONTROL_CHAR_RE.test(secret)"):
            with self.subTest(needle=needle):
                self.assertNotEqual(self.mutate(lib, needle, "false"), 0)

    # ── Re-review LOW ───────────────────────────────────────────────
    def test_bucket_audit_auth_dilemahkan_gagal(self):
        lib = "api/admin/_lib.js"
        self.assertNotEqual(self.mutate(
            lib, "const AUDIT_DENIED_AUTH_MAX = 5;",
            "const AUDIT_DENIED_AUTH_MAX = 60;"), 0)
        self.assertNotEqual(self.mutate(
            lib, "admin-audit-denied-auth-user:", "admin-login-ip:"), 0)
        self.assertNotEqual(self.mutate(
            lib, "admin-audit-denied-auth-ip:", "admin-login-ip:"), 0)
        self.assertNotEqual(self.mutate(
            lib,
            "await writeAuthDeniedAudit(cfg, fetchImpl, req, now,\n"
            "      { actorId: user.id, action: 'denied', "
            "targetType: 'mfa', result: 'denied' });",
            "await writeAudit(cfg, fetchImpl, req,\n"
            "      { actorId: user.id, action: 'denied', "
            "targetType: 'mfa', result: 'denied' });"), 0)

    def test_email_dan_busy_mfa_dilemahkan_gagal(self):
        self.assertNotEqual(self.mutate(
            "admin/admin.js", "el('email').value = '';", ""), 0)
        self.assertNotEqual(self.mutate(
            "admin/admin.js",
            "setBusy(false);\n          return refreshStage();",
            "return refreshStage();"), 0)

    def test_fixture_test_persis_bukan_prefix(self):
        fake = "_".join(["sb", "secret", "testkey123456789"])
        self.assertNotEqual(self.append(
            "tests/test_admin.mjs", "\n// " + fake + "EXTRA\n"), 0)
        self.assertNotEqual(self.append(
            "tests/test_admin.mjs", "\n// " + fake + "\n"), 0)
        pub = "_".join(["sb", "publishable", "testkey123456"])
        self.assertNotEqual(self.append(
            "tests/test_admin.mjs", "\n// " + pub + "EXTRA\n"), 0)

    # ── Re-review 14:50: normalisasi JS ─────────────────────────────
    def test_env_normalisasi_kurung_escape_komentar_gagal(self):
        lib = "api/admin/_lib.js"
        for code in (
                "\nconst evilA = (e).SUPABASE_SERVICE_ROLE_KEY;\n",
                "\nconst evilB = ((env)).EVIL;\n",
                "\nconst evilC = e.SUPABASE_\\u0053ERVICE_ROLE_KEY;\n",
                "\nconst evilD = \\u0065.SUPABASE_SERVICE_ROLE_KEY;\n",
                "\nconst evilE = proc\\u0065ss.env;\n",
                "\nconst evilF = process.\\u0065nv;\n",
                "\nconst evilG = e['\\u0053UPABASE_SERVICE_ROLE_KEY'];\n",
                "\nconst evilH = e['\\x53UPABASE_SERVICE_ROLE_KEY'];\n",
                "\nconst evilI = e[`SUPABASE_SERVICE_ROLE_KEY`];\n",
                "\nconst evilJ = e['SUPABASE_SERVICE_ROLE_KEY '];\n",
                "\nconst evilK = e /*c*/ . /*c*/ SUPABASE_SERVICE_ROLE_KEY;\n",
                "\nconst evilL = e?.SUPABASE_SECRET_KEY;\n",
                "\nconst evilM = e[atob('U1VQ')];\n",
                "\nconst evilN = e[String.fromCharCode(83)];\n",
                "\nconst evilO = globalThis.process.env;\n",
                "\nconst evilP = globalThis['process']['env'];\n",
                "\nconst evilQ = window.process.env;\n",
                "\nconst evilR = require('node:process').env;\n",
                "\nconst evilS = require('fs');\n",
                "\nimport('node:process');\n",
                "\nconst evilT = process.env.SUPABASE_SECRET_KEY;\n",
                "\nconst evilU = deps.env;\n",
                "\nconst { env: evilV } = depsOf(deps);\n"):
            with self.subTest(code=code.strip()[:40]):
                self.assertNotEqual(self.append(lib, code), 0)

    def test_env_alias_spread_object_json_reflect_gagal(self):
        lib = "api/admin/_lib.js"
        for code in (
                "\nconst aliasA = e;\n",
                "\nconst aliasB = env;\n",
                "\nconst aliasC = (e);\n",
                "\nlet aliasD; aliasD = e;\n",
                "\nconst aliasE = e || {};\n",
                "\nconst { SUPABASE_SECRET_KEY: aliasF } = e;\n",
                "\nconst { ...aliasG } = e;\n",
                "\nconst aliasH = { ...e };\n",
                "\nconst aliasI = [...Object.values(e)];\n",
                "\nObject.keys(e);\n",
                "\nObject.values(env);\n",
                "\nObject.entries(env);\n",
                "\nObject.assign({}, env);\n",
                "\nJSON.stringify(env);\n",
                "\nJSON.stringify(((e)));\n",
                "\nReflect.get(e, 'SUPABASE_SECRET_KEY');\n",
                "\nReflect.set(e, 'X', 1);\n",
                "\nReflect.ownKeys(e);\n",
                "\nstructuredClone(e);\n",
                "\nObject.freeze(e);\n",
                "\nconst aliasJ = { env: e };\n",
                "\nfunction leak(x) { return x; } leak(e);\n",
                "\nconst O = Object; O.keys(e);\n"):
            with self.subTest(code=code.strip()[:40]):
                self.assertNotEqual(self.append(lib, code), 0)

    def test_eval_function_settimeout_alias_reflect_atob_gagal(self):
        lib = "api/admin/_lib.js"
        for code in (
                "\nev\\u0061l(x);\n",
                "\n(eval)(x);\n",
                "\nconst fA = eval;\n",
                "\nwindow['eval'](x);\n",
                "\nx['ev' + 'al'](x);\n",
                "\nconst kA = 'eval';\n",
                "\n(Function)('return 1');\n",
                "\nconst fB = Function;\n",
                "\nx['Func' + 'tion']('return 1');\n",
                "\nconst tA = setTimeout; tA('evil', 0);\n",
                "\nconst tB = window.setTimeout; tB('evil', 0);\n",
                "\nwindow['setTimeout']('evil', 0);\n",
                "\nsetTimeout(`evil`, 0);\n",
                "\nconst { setTimeout: tC } = window; tC('evil', 0);\n",
                "\nsetInterval('evil', 0);\n",
                "\nReflect.get(obj, 'innerHTML');\n",
                "\nReflect.set(obj, 'x', 1);\n",
                "\nReflect['get'](obj, 'y');\n",
                "\nconst R = Reflect;\n",
                "\nobj[atob('aW5uZXJIVE1M')] = x;\n",
                "\nobj[String.fromCharCode(105, 110)] = x;\n",
                "\nString['fromCharCode'](105);\n",
                "\nconst aA = atob;\n",
                "\ntd.inner\\u0048TML = x;\n",
                "\ndocument['wr' + 'ite'](x);\n"):
            with self.subTest(code=code.strip()[:40]):
                self.assertNotEqual(self.append(lib, code), 0)
        self.assertNotEqual(self.append(
            "admin/admin.js", "\nvar t = setTimeout; t('evil', 0);\n"), 0)
        self.assertNotEqual(self.append(
            "admin/admin.js", "\nvar x = process.env;\n"), 0)

    def test_browser_sb_konkatenasi_gagal(self):
        for code in ("\nvar xA = 'sb_' + 'secret_' + 'abcdefgh';\n",
                     "\nvar xB = 'sb' + '_secret_' + 'abcdefgh';\n",
                     "\nvar xC = `sb_${''}secret_abcdefgh`;\n",
                     "\nvar xD = 's' + 'b_secret_abcdefgh';\n"):
            with self.subTest(code=code.strip()[:40]):
                self.assertNotEqual(self.append("admin/admin.js", code), 0)
        self.assertNotEqual(self.append(
            "api/admin/_lib.js",
            "\nconst xE = 'sk_' + 'live_' + 'abcdefgh';\n"), 0)

    def test_secret_baru_di_paket_gagal(self):
        values = [
            "".join(["sk_", "test_", "a" * 16]),
            "".join(["rk_", "live_", "a" * 16]),
            "".join(["wh", "sec_", "a" * 16]),
            "".join(["gh", "o_", "a" * 20]),
            "".join(["AK", "IA", "A" * 16]),
            "".join(["AS", "IA", "A" * 16]),
            "".join(["postgres", "://user:", "pass@host/db"]),
            "".join(["mongodb", "://user:", "pass@host/db"]),
            "".join(["redis", "://user:", "pass@host/db"]),
            "".join(["Bear", "er ", "a" * 20]),
            "".join(["AI", "za", "a" * 20]),
            "".join(["xai", "-", "a" * 20]),
            "".join(["hf", "_", "a" * 20]),
            "".join(["glpat", "-", "a" * 20]),
            "".join(["S", "G.", "a" * 20, ".", "b" * 20]),
            "".join(["ya", "29.", "a" * 20]),
        ]
        for value in values:
            with self.subTest(value=value[:12]):
                self.assertNotEqual(
                    self.append("README.md", "\n" + value + "\n"), 0)

    def test_html_svg_meta_iframe_javascript_base_object_embed_gagal(self):
        html_rel = "admin/index.html"
        for snippet in (
                '<svg onload="evil()"></svg>',
                '<svg/onload="evil()">',
                '<meta http-equiv="refresh" content="0;url=/evil">',
                '<META HTTP-EQUIV="REFRESH" content="0">',
                '<iframe srcdoc="<p>x</p>"></iframe>',
                '<iframe src="/evil"></iframe>',
                '<a href="javascript:evil()">x</a>',
                '<base href="/evil/">',
                '<object data="/evil"></object>',
                '<embed src="/evil">',
                '<math><annotation-xml encoding="text/html">x'
                '</annotation-xml></math>',
                '<img src="x" onerror="evil()">',
                '<details open ontoggle="evil()">x</details>',
                '<div style="color:red">x</div>'):
            with self.subTest(snippet=snippet[:40]):
                self.assertNotEqual(self.mutate(
                    html_rel, "</body>", snippet + "</body>"), 0)
        self.assertNotEqual(self.mutate(
            html_rel, '<form id="login-form">',
            '<form id="login-form" action="java&#115;cript:evil()">'), 0)
        self.assertNotEqual(self.mutate(
            html_rel, '<body data-lang="id">',
            '<body data-lang="id" onload="evil()">'), 0)


    # ── Re-review 15:09 M1: computed member bracket ─────────────────
    def test_computed_member_dinamis_gagal(self):
        for code in (
                "\nvar a1 = obj[['inner', 'HTML'].join('')];\n",
                "\nvar a2 = obj['innerXHTML'.replace('X', '')];\n",
                "\nvar a3 = obj['LMTHrenni'.split('').reverse().join('')];\n",
                "\nvar a4 = obj[/innerHTML/.source];\n",
                "\nvar a5 = obj[Buffer.from('aW5uZXJIVE1M', 'base64')"
                ".toString()];\n",
                "\nvar a6 = obj[new TextDecoder().decode(bytes)];\n",
                "\nvar k7 = ['inner', 'HTML'].join(''); var a7 = obj[k7];\n",
                "\nvar a8 = obj[key];\n",
                "\nvar a9 = obj[lang];\n",
                "\nvar a10 = obj['text' + 'Content'];\n",
                "\nvar a11 = obj[`text${''}Content`];\n",
                "\nvar a12 = obj?.[['inner', 'HTML'].join('')];\n",
                "\nvar o13 = { [k7]: 1 };\n",
                "\nObject.defineProperty(obj, ['inner', 'HTML'].join(''),"
                " {});\n",
                "\nObject.defineProperty(obj, k7, {});\n",
                "\nObject.defineProperty(obj, /innerHTML/.source, {});\n",
                "\nObject.defineProperty(obj, Buffer.from('eA==')"
                ".toString(), {});\n",
                "\nObject.defineProperty(obj, new TextDecoder()"
                ".decode(bytes), {});\n",
                "\nvar dp = Object.defineProperty; dp(obj, k7, {});\n"):
            with self.subTest(code=code.strip()[:44]):
                self.assertNotEqual(self.append("admin/admin.js", code), 0)
        for code in (
                "\nconst b1 = obj[['inner', 'HTML'].join('')];\n",
                "\nconst b2 = obj[new TextDecoder().decode(bytes)];\n",
                "\nObject.defineProperty(obj, 'innerXHTML'"
                ".replace('X', ''), {});\n"):
            with self.subTest(code=code.strip()[:44]):
                self.assertNotEqual(
                    self.append("api/admin/_lib.js", code), 0)
        # join/replace sah non-member + literal/allowlist tetap boleh:
        # paket asli memuatnya dan lolos (test_paket_asli_lolos), dan
        # tambahan jinak berikut juga harus lolos.
        self.assertEqual(self.append(
            "admin/admin.js",
            "\nvar jinak = ['a', 'b'].join('-').replace('-', '_');"
            "\nvar jinak2 = obj['textContent']; var jinak3 = arr[0];\n"), 0)

    # ── Re-review 15:09 M2: pandangan terlipat ──────────────────────
    def test_terlipat_url_analytics_cookie_script_gagal(self):
        for code in (
                "\nvar u1 = 'https://' + 'evil.example/x';\n",
                "\nvar u2 = 'http' + 's://evil.example/x';\n",
                "\nvar u3 = '//' + 'evil.example/x';\n",
                "\nvar u4 = 'gt' + 'ag';\n",
                "\nvar u5 = 'google-' + 'analytics';\n",
                "\nvar u6 = 'document.' + 'cookie';\n",
                "\nvar u7 = document['cook' + 'ie'];\n",
                "\nvar u8 = '<scr' + 'ipt src=\"/evil.js\">';\n",
                "\nvar u9 = document.createElement('scr' + 'ipt');\n",
                "\nvar u10 = el['sr' + 'c'] = '/evil.js';\n",
                "\nel.src = '/evil.js';\n",
                "\nel.setAttribute('sr' + 'c', '/evil.js');\n",
                "\nvar u13 = 'script-' + 'src';\n",
                "\nvar u14 = 'local' + 'Storage';\n",
                "\nvar u15 = ['gt', 'ag'].join('');\n",
                "\nvar u16 = ['document', 'cookie'].join('.');\n",
                "\nvar u17 = ['<scr', 'ipt src=\"/evil.js\">'].join('');\n"):
            with self.subTest(code=code.strip()[:44]):
                self.assertNotEqual(self.append("admin/admin.js", code), 0)
        self.assertNotEqual(self.append(
            "api/admin/_lib.js",
            "\nconst u15 = 'https://' + 'evil.example/x';\n"), 0)
        self.assertNotEqual(self.append(
            "api/admin/_lib.js",
            "\nconst u16 = 'gt' + 'ag';\n"), 0)

    # ── Re-review 15:09 M3: pola secret baru di paket ───────────────
    def test_secret_baru_1509_di_paket_gagal(self):
        values = [
            "".join(["eyJ", "a" * 12, ".", "b" * 12]),
            "".join(["GOCSPX", "-", "a" * 20]),
            "".join(["npm", "_", "a" * 30]),
            "".join(["pypi", "-", "a" * 30]),
            "".join(["hooks", ".slack.com/services/T", "A" * 8,
                     "/B", "B" * 8, "/", "c" * 16]),
            "".join(["-----BEGIN PGP ", "PRIVATE KEY BLOCK-----"]),
            "".join(["-----BEGIN PGP ", "MESSAGE-----"]),
            "".join(["amqp", "://user:", "pass@host/vhost"]),
            "".join(["mysql", "://user:", "pass@host/db"]),
            "".join(["ftp", "://user:", "pass@host/path"]),
            "".join(["custom+v1", "://user:", "pass@host/path"]),
        ]
        for value in values:
            with self.subTest(value=value[:16]):
                self.assertNotEqual(
                    self.append("README.md", "\n" + value + "\n"), 0)
        # Menghapus alternatif baru apa pun dari runtime gagal.
        lib = "api/admin/_lib.js"
        for frag in (r"eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}"
                     r"(?:\.[A-Za-z0-9_-]{8,})?|",
                     r"GOCSPX-[A-Za-z0-9_-]{10,}|",
                     r"npm_[A-Za-z0-9]{20,}|",
                     r"pypi-[A-Za-z0-9_-]{10,}|",
                     r"hooks\.slack\.com\/services\/[A-Za-z0-9]+"
                     r"\/[A-Za-z0-9]+\/[A-Za-z0-9]+|",
                     r"-----BEGIN PGP [A-Z ]+-----|",
                     r"(?:[A-Za-z][A-Za-z0-9+.-]*:[/\\]{2,}"
                     r"(?:[^\s/@:]*:[^\s/@]*|[^\s/@:]+)@|"
                     r"(?<![A-Za-z0-9+.-])"
                     r"(?![Mm][Aa][Ii][Ll][Tt][Oo]:)"
                     r"[A-Za-z][A-Za-z0-9+.-]*:[/\\]?"
                     r"(?:[A-Za-z0-9._~%!$&()*+,=-]*:"
                     r"[A-Za-z0-9._~%!$&()*+,=-]*|"
                     r"[A-Za-z0-9._~%!$&()*+,=-]+)@)|"):
            with self.subTest(frag=frag[:24]):
                self.assertNotEqual(self.mutate(lib, frag, ""), 0)

    # ── Re-review 15:09 M4: normalisasi NEXT_PUBLIC dilemahkan ──────
    def test_normalisasi_next_public_dilemahkan_gagal(self):
        lib = "api/admin/_lib.js"
        for old, new in (
                ("value.normalize('NFKD')", "value"),
                ("value.normalize('NFKD')", "value.normalize('NFKC')"),
                (r"\u034f", ""), (r"\u061c", ""), (r"\u180b-\u180f", ""),
                (r"\u2060-\u206f", ""), (r"\ufe00-\ufe0f", ""),
                (r"\uffa0", ""),
                ("if (normalizedName !== name) return null;", ""),
                (r"if (/\s/.test(value)) return null;", ""),
                ("normalizedValue === secret", "false"),
                ("normalizedForScan(url) !== url", "false"),
                ("normalizedForScan(key) !== key", "false"),
                ("normalizedForScan(secret) !== secret", "false"),
                ("const normalizedValue = normalizedForScan(value);",
                 "const normalizedValue = value;"),
                ("const normalizedName = normalizedForScan(name);",
                 "const normalizedName = name;")):
            with self.subTest(old=old[:36]):
                self.assertNotEqual(self.mutate(lib, old, new), 0)

    # ── Re-review 15:09 LOW: HTML type/src/meta + pyc UTF-16/NUL ────
    def test_html_type_src_meta_tepat_satu_gagal(self):
        html_rel = "admin/index.html"
        for snippet in (
                '<meta name="robots" content="index, follow">',
                '<meta name="referrer" content="unsafe-url">',
                '<meta charset="utf-8">',
                '<meta name="viewport" content="width=device-width">',
                '<meta http-equiv="Content-Security-Policy" '
                'content="default-src *">',
                '<meta name="description" content="x">',
                '<link rel="stylesheet" href="/admin/admin.css">',
                '<div src="/evil.js"></div>',
                '<input id="evil" type="hidden" value="x">',
                '<input id="evil2" type="image" src="/evil.png">',
                '<div id="status"></div>'):
            with self.subTest(snippet=snippet[:44]):
                self.assertNotEqual(self.mutate(
                    html_rel, "</body>", snippet + "</body>"), 0)
        for old, new in (
                ('<input id="email" type="email"',
                 '<input id="email" type="text"'),
                ('<input id="password" type="password"',
                 '<input id="password" type="hidden"'),
                ('<input id="mfa-code" type="text"',
                 '<input id="mfa-code" type="number"'),
                ('<button id="logout" type="button"',
                 '<button id="logout" type="reset"'),
                ('<link rel="stylesheet" href="/admin/admin.css">',
                 '<link rel="stylesheet" type="text/css" '
                 'href="/admin/admin.css">'),
                ('<meta name="robots" content="noindex, nofollow">',
                 '<meta name="robots" content="index, follow">')):
            with self.subTest(old=old[:36]):
                self.assertNotEqual(self.mutate(html_rel, old, new), 0)

    # ── Re-review 15:22 M1: bracket template + ?. terlipat ─────────
    def test_bracket_template_optional_chain_terlipat_gagal(self):
        for code in (
                "\nvar t1 = document[`cookie`];\n",
                "\nvar t2 = document?.cookie;\n",
                "\nvar t3 = document?.[`cookie`];\n",
                "\nvar t4 = document?.[`cook${''}ie`];\n",
                "\nvar t5 = obj[`innerHTML`];\n",
                "\nvar t6 = obj?.[`innerHTML`];\n",
                "\nvar t7 = obj?.innerHTML;\n",
                "\nel?.[`src`] = '/evil.js';\n",
                "\nel?.['sr' + 'c'] = '/evil.js';\n",
                "\nvar t10 = document?.['cook' + 'ie'];\n"):
            with self.subTest(code=code.strip()[:44]):
                self.assertNotEqual(self.append("admin/admin.js", code), 0)

    # ── Re-review 15:22 M2: URL userinfo/backslash/protocol-rel ───
    def test_url_userinfo_backslash_protocol_relative_gagal(self):
        for code in (
                "".join(["\nvar v1 = 'https:", "//exam", "ple@evil.example/x';\n"]),
                "".join(["\nvar v2 = 'https:", "//us", "er@evil.example/x';\n"]),
                "\nvar v3 = 'https://evil/x';\n",
                "\nvar v4 = 'https:/evil.example/x';\n",
                "\nvar v5 = 'https:evil.example/x';\n",
                "\nvar v6 = 'https:localhost:8080/x';\n",
                r"\nvar v7 = 'https:\\\\evil.example/x';" + "\n",
                r"\nvar v8 = 'https:\/evil.example/x';" + "\n",
                "\nvar v9 = '//evil/x';\n",
                "\nvar v10 = '//localhost/x';\n",
                "\nvar v11 = '//127.0.0.1/x';\n",
                r"\nvar v12 = '\\\\evil.example/x';" + "\n",
                r"\nvar v13 = '\\/\\/evil.example/x';" + "\n",
                r"\nvar v14 = '/\\evil.example/x';" + "\n",
                "\nvar v15 = '//' + 'evil/x';\n",
                "\nvar v16 = `//${'evil'}/x`;\n",
                "\nvar v17 = ['/', '/evil'].join('');\n",
                "\nvar v18 = ['https:', 'evil.example'].join('');\n",
                "\nvar v19 = ['//', 'evil'].join('');\n",
                "\nvar v20 = '//user@evil/x';\n"):
            with self.subTest(code=code.strip()[:44]):
                self.assertNotEqual(self.append("admin/admin.js", code), 0)
        # Path relatif + string protokol persis tetap sah.
        self.assertEqual(self.append(
            "admin/admin.js",
            "\nvar jinakUrl = '/panel/session';"
            "\nvar jinakProto = 'https:';"
            "\nvar jinakJoin = ['/api', '/admin'].join('');\n"), 0)

    # ── Re-review 15:22 M3: storage/worker/beacon + define* ───────
    def test_storage_worker_beacon_define_gagal(self):
        for code in (
                "\nvar s1 = indexedDB.open('a');\n",
                "\nvar s2 = caches.open('a');\n",
                "\nvar s3 = cookieStore.get('a');\n",
                "\nnavigator.sendBeacon('/x', 'y');\n",
                "\nvar s5 = new EventSource('/x');\n",
                "\nvar s6 = new Worker('/x.js');\n",
                "\nvar s7 = new SharedWorker('/x.js');\n",
                "\nvar s8 = new WebSocket('wss://evil.example');\n",
                "\nvar s9 = obj['indexedDB'];\n",
                "\nvar s10 = obj[`sendBeacon`];\n",
                "\nvar s11 = obj['Event' + 'Source'];\n",
                "\nobj.__defineGetter__('x', fn);\n",
                "\nobj.__defineSetter__('x', fn);\n",
                "\nvar s14 = obj.__lookupGetter__('x');\n",
                "\nvar s15 = obj.__lookupSetter__('x');\n",
                "\nvar s16 = obj['__defineGetter__'];\n",
                "\nvar s17 = obj['__define' + 'Setter__'];\n"):
            with self.subTest(code=code.strip()[:44]):
                self.assertNotEqual(self.append("admin/admin.js", code), 0)

    def test_css_import_url_gagal(self):
        for css in (
                "\n@import '/evil.css';\n",
                "\n@IMPORT url(/evil.css);\n",
                "\n@\\69mport '/evil.css';\n",
                "\n.x { background: url(/evil.png); }\n",
                "\n.x { background: URL( /evil.png ); }\n",
                "\n.x { background: u\\72l(/evil.png); }\n",
                "\n.x { background: url /*c*/ (/evil.png); }\n",
                "\n.x { background: image-set('/evil.png' 1x); }\n"):
            with self.subTest(css=css.strip()[:44]):
                self.assertNotEqual(
                    self.append("admin/admin.css", css), 0)

    def test_buffer_textdecoder_reverse_hanya_jwt_persis(self):
        for rel, code in (
                ("admin/admin.js",
                 "\nvar b1 = Buffer.from('Z3RhZw==', 'base64')"
                 ".toString();\n"),
                ("admin/admin.js",
                 "\nvar b2 = new TextDecoder().decode(bytes);\n"),
                ("admin/admin.js",
                 "\nvar b3 = 'gatr'.split('').reverse().join('');\n"),
                ("admin/admin.js", "\nvar b4 = obj['reverse']();\n"),
                ("admin/admin.js", "\nvar b5 = obj['Buf' + 'fer'];\n"),
                ("api/admin/_lib.js",
                 "\nconst b6 = Buffer.concat(chunks);\n"),
                ("api/admin/_lib.js",
                 "\nconst b7 = Buffer.from(x, 'base64')"
                 ".toString('utf8');\n"),
                ("api/admin/_lib.js",
                 "\nconst b8 = JSON.parse(Buffer.from(payload, "
                 "'base64').toString('utf8'));\n"),
                ("api/admin/_lib.js",
                 "\nconst b9 = new TextDecoder().decode(bytes);\n"),
                ("api/admin/_lib.js",
                 "\nconst b10 = [1, 2].reverse();\n")):
            with self.subTest(code=code.strip()[:44]):
                self.assertNotEqual(self.append(rel, code), 0)
        # Melemahkan konteks JWT / readBody tanpa Buffer gagal.
        lib = "api/admin/_lib.js"
        self.assertNotEqual(self.mutate(
            lib, "Buffer.from(payload, 'base64')",
            "Buffer.from(token, 'base64')"), 0)
        self.assertNotEqual(self.mutate(
            lib, "req.setEncoding('utf8')", "req.setEncoding('hex')"), 0)

    def test_secret_provider_1522_di_paket_gagal(self):
        values = [
            "".join(["discord", ".com/api/webhooks/123456789/",
                     "a" * 24]),
            "".join(["a" * 24, ".", "b" * 6, ".", "c" * 27]),
            "".join(["mfa", ".", "a" * 40]),
            "".join(["123456789", ":AA", "a" * 33]),
            "".join(["shpat", "_", "a" * 20]),
            "".join(["dop", "_v1_", "a" * 20]),
            "".join(["lin", "_api_", "a" * 20]),
            "".join(["ntn", "_", "a" * 20]),
            "".join(["hvs", ".", "a" * 20]),
            "".join(["xapp", "-", "a" * 20]),
            "".join(["glrt", "-", "a" * 20]),
            "".join(["Account", "Key=", "A" * 32, "=="]),
            "".join(["api", "_key=", "a" * 16]),
            "".join(["Bas", "ic ", "dXNlcjpwYXNzd29yZA=="]),
            "".join(["SK_", "LIVE_", "a" * 16]),
            "".join(["https://", ":pass@host/db"]),
            "".join(["https://user", ":@host/db"]),
            "".join(["https://", ":@host/db"]),
            "".join(["//", ":pass@host/db"]),
            "".join(["custom", "://:pass@host/db"]),
            "".join(["https:", "\\\\user", ":pass@host/db"]),
        ]
        for value in values:
            with self.subTest(value=value[:16]):
                self.assertNotEqual(
                    self.append("README.md", "\n" + value + "\n"), 0)
        # Menghapus alternatif baru / flag i dari runtime gagal.
        lib = "api/admin/_lib.js"
        for frag in (r"discord(?:app)?\.com\/api\/webhooks\/",
                     r"shp(?:at|ca|pa|ss)_[A-Za-z0-9_-]{16,}|",
                     r"dop_v1_[A-Za-z0-9_-]{16,}|",
                     r"lin_api_[A-Za-z0-9_-]{16,}|",
                     r"ntn_[A-Za-z0-9_-]{16,}|",
                     r"hv[sb]\.[A-Za-z0-9_-]{16,}|",
                     r"xapp-[A-Za-z0-9-]{10,}|",
                     r"gl(?:rt|dt|soat)-[A-Za-z0-9_-]{10,}|",
                     r"api[-_]?key",
                     r"[Bb][Aa][Ss][Ii][Cc]"):
            with self.subTest(frag=frag[:24]):
                self.assertNotEqual(self.mutate(lib, frag, ""), 0)
        self.assertNotEqual(self.mutate(
            lib, "={0,2}/i;", "={0,2}/;"), 0)

    def test_invisible_1522_dilemahkan_gagal(self):
        lib = "api/admin/_lib.js"
        for frag in (r"\ufff0-\ufff8", r"\u{e0001}",
                     r"\u{e0020}-\u{e007f}",
                     r"\u{e0100}-\u{e01ef}",
                     r"|\p{Mn}", r"|\p{Me}", r"|\p{Cf}"):
            with self.subTest(frag=frag):
                self.assertNotEqual(self.mutate(lib, frag, ""), 0)

    def test_analytics_mixpanel_posthog_gagal(self):
        for code in ("\nvar m1 = 'mixpanel';\n",
                     "\nvar m2 = 'posthog';\n",
                     "\nvar m3 = 'mix' + 'panel';\n",
                     "\nvar m4 = ['post', 'hog'].join('');\n",
                     "\nvar m5 = 'MIXPANEL';\n"):
            with self.subTest(code=code.strip()[:36]):
                self.assertNotEqual(self.append("admin/admin.js", code), 0)
        self.assertNotEqual(self.append(
            "admin/admin.css", "\n/* posthog */ .x { color: red; }\n"), 0)


    # ── Re-review 15:42 M1: sink serviceWorker/storage/channel ────
    def test_sink_1542_serviceworker_storage_channel_gagal(self):
        for code in (
                "\nnavigator.serviceWorker.register('/sw.js');\n",
                "\nnavigator.storage.getDirectory();\n",
                "\nvar c1 = new BroadcastChannel('x');\n",
                "\nvar c2 = new WebTransport('/x');\n",
                "\nvar c3 = new RTCPeerConnection();\n",
                "\nCSS.paintWorklet.addModule('/x.js');\n",
                "\nnavigator.audioWorklet.addModule('/x.js');\n",
                "\nvar c6 = new XMLHttpRequest();\n",
                "\nWebAssembly.instantiate(bytes);\n",
                "\nvar c8 = new Proxy({}, {});\n",
                "\nvar c9 = btoa('x');\n",
                "\nvar c10 = obj['service' + 'Worker'];\n",
                "\nvar c11 = obj[`BroadcastChannel`];\n",
                "\nvar c12 = obj['XMLHttp' + 'Request'];\n",
                "\nvar c13 = 'WebAssembly';\n",
                "\nvar c14 = obj?.storage;\n",
                "\nvar c15 = getDirectory();\n",
                "\nvar c16 = obj['Pro' + 'xy'];\n",
                "\nvar c17 = obj[`btoa`];\n"):
            with self.subTest(code=code.strip()[:44]):
                self.assertNotEqual(self.append("admin/admin.js", code), 0)
        self.assertNotEqual(self.append(
            "api/admin/_lib.js",
            "\nconst x1 = new XMLHttpRequest();\n"), 0)
        # Kata jinak mirip tetap sah.
        self.assertEqual(self.append(
            "admin/admin.js",
            "\nvar jinakSink = 'panel';\n"
            "var jinakProksi = 'proksi';\n"), 0)

    # ── Re-review 15:42 M2/M3: secret apikey/provider/URL/NFKD ────
    def test_secret_1542_apikey_provider_url01_nfkd_gagal(self):
        values = [
            "".join(["api", "key=", "a" * 16]),
            "".join(["api", "Key=", "a" * 16]),
            "".join(["API", "KEY=", "a" * 16]),
            "".join(["apikey", ":", "a" * 16]),
            "".join(["api", "Key:", "a" * 16]),
            "".join(["re_", "a" * 24]),
            "".join(["sq0", "atp-", "a" * 24]),
            "".join(["sq0", "csp-", "a" * 24]),
            "".join(["AGE-SECRET", "-KEY-", "A" * 24]),
            "".join(["SK", "0123456789abcdef" * 2]),
            "".join(["secret_", "a" * 24]),
            "".join(["https:", "user:", "pass@host/db"]),
            "".join(["https:/", "user:", "pass@host/db"]),
            "".join(["https:\\", "user:", "pass@host/db"]),
            "".join(["https:", "user@host/db"]),
            "".join(["ftp:/", "user@host/path"]),
            "".join(["custom:", ":pass@host/db"]),
            "".join(["\u015b", "k_live_", "a" * 16]),
            "".join(["sk_liv", "\u00e8_", "a" * 16]),
        ]
        for value in values:
            with self.subTest(value=value[:16]):
                self.assertNotEqual(
                    self.append("README.md", "\n" + value + "\n"), 0)
        # mailto: email publik bukan kredensial, tetap sah.
        self.assertEqual(self.append(
            "README.md",
            "".join(["\nmailto:", "owner", "@example.com\n"])), 0)
        # NFKD checker: string + identifier precomposed di JS.
        self.assertNotEqual(self.append(
            "admin/admin.js",
            "".join(["\nvar n1 = '", "\u015b", "k_live_",
                     "a" * 16, "';\n"])), 0)
        self.assertNotEqual(self.append(
            "admin/admin.js",
            "\nvar n2 = \\u015berviceWorker;\n"), 0)
        # Menghapus alternatif baru apa pun dari runtime gagal.
        lib = "api/admin/_lib.js"
        for frag in (r"(?<![A-Za-z0-9])re_[A-Za-z0-9_-]{16,}|",
                     r"sq0(?:atp|csp)-[A-Za-z0-9_-]{16,}|",
                     r"AGE-SECRET-KEY-[A-Za-z0-9]{16,}|",
                     r"(?<![A-Za-z0-9])SK[0-9a-fA-F]{32}|",
                     r"(?<![A-Za-z0-9_])secret_[A-Za-z0-9]{16,}|",
                     r"api[-_]?key[\"']?\s*(?:=\s*[\"']?"
                     r"[A-Za-z0-9._-]{8,}|:\s*[\"']?(?!cfg\.)"
                     r"[A-Za-z0-9._-]{8,})|"):
            with self.subTest(frag=frag[:24]):
                self.assertNotEqual(self.mutate(lib, frag, ""), 0)

    def test_analytics_segment_amplitude_gagal(self):
        for code in ("\nvar a1 = 'segment';\n",
                     "\nvar a2 = 'amplitude';\n",
                     "\nvar a3 = 'seg' + 'ment';\n",
                     "\nvar a4 = ['ampl', 'itude'].join('');\n",
                     "\nvar a5 = 'SEGMENT';\n",
                     "\nvar a6 = 'Amplitude';\n"):
            with self.subTest(code=code.strip()[:36]):
                self.assertNotEqual(self.append("admin/admin.js", code), 0)
        self.assertNotEqual(self.append(
            "admin/admin.css", "\n/* amplitude */ .x { color: red; }\n"), 0)
        self.assertNotEqual(self.append(
            "admin/admin.css",
            "".join(["\n/* ", "\u015b", "egment */ .x { color: red; }\n"])), 0)

    def test_pyc_utf16_nul_secret_gagal(self):
        exact = "tests/__pycache__/test_checker_mutations.cpython-312.pyc"
        secret = "_".join(["sb", "secret", "pycutf16123456789"])
        self.assertNotEqual(
            self.add_bytes(exact, secret.encode("utf-16-le")), 0)
        self.assertNotEqual(
            self.add_bytes(exact, secret.encode("utf-16-be")), 0)
        nul = b"\x00".join(bytes([b]) for b in secret.encode())
        self.assertNotEqual(self.add_bytes(exact, nul), 0)
        sisip = secret[:4].encode() + b"\x00\x00" + secret[4:].encode()
        self.assertNotEqual(self.add_bytes(exact, sisip), 0)
        self.assertEqual(self.add_bytes(exact, b"x\x00y"), 0)


if __name__ == "__main__":
    unittest.main()
