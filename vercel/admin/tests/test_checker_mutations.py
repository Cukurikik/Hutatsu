#!/usr/bin/env python3
"""Test mutasi negatif checker panel admin V5: tiap mutasi berbahaya
harus membuat checker gagal. Paket asli harus lolos. Meliputi M1
(allowlist file, route persis, sink, SQL grant/policy/RLS, CSP utuh,
secret README/tests, env bracket), M2 (production/secret-shaped/
whitespace), M3 (urutan IP, eviction terkunci, cap fail-closed,
bucket audit unauth), LOW (Strict, logout, bersihkan client) dan
re-review 14:41 (M-1 statement SQL persis, M-2 env/sink/script/
pycache, M-3 secret-shaped/control, LOW bucket audit auth/email/
busy MFA/fixture persis)."""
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


class CheckerMutations(unittest.TestCase):
    def mutate(self, rel: str, old: str, new: str) -> int:
        with tempfile.TemporaryDirectory() as tmp:
            dst = Path(tmp) / "admin"
            shutil.copytree(ROOT, dst,
                            ignore=shutil.ignore_patterns("__pycache__"))
            path = dst / rel
            text = path.read_text(encoding="utf-8")
            self.assertIn(old, text, f"needle mutasi tidak ada di {rel}")
            path.write_text(text.replace(old, new, 1), encoding="utf-8")
            return run_checker(dst)

    def add_file(self, rel: str, content: str) -> int:
        with tempfile.TemporaryDirectory() as tmp:
            dst = Path(tmp) / "admin"
            shutil.copytree(ROOT, dst,
                            ignore=shutil.ignore_patterns("__pycache__"))
            path = dst / rel
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding="utf-8")
            return run_checker(dst)

    def append(self, rel: str, content: str) -> int:
        with tempfile.TemporaryDirectory() as tmp:
            dst = Path(tmp) / "admin"
            shutil.copytree(ROOT, dst,
                            ignore=shutil.ignore_patterns("__pycache__"))
            path = dst / rel
            path.write_text(path.read_text(encoding="utf-8") + content,
                            encoding="utf-8")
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
        fake = "sb_" + "secret_" + "mutasi123456789"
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
            "api/admin/_lib.js", "name.startsWith('NEXT_PUBLIC_')",
            "name.startsWith('NEXT_PUBLIC_SUPABASE_')"), 0)
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js", "SECRET_SHAPED_VALUE_RE.test(value)",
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
        self.assertEqual(
            self.add_file("tests/__pycache__/probe.cpython-312.pyc", "x"), 0)
        for rel in ("__pycache__/evil.pyc", "api/admin/__pycache__/evil.pyc",
                    "admin/__pycache__/evil.pyc", "tests/evil.pyc",
                    "tests/__pycache__/evil.py",
                    "tests/__pycache__/sub/evil.pyc"):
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

    def test_karakter_kontrol_dilemahkan_gagal(self):
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js",
            r"const CONTROL_CHAR_RE = /[\u0000-\u001f\u007f]/;",
            r"const CONTROL_CHAR_RE = /[\u0000-\u001f]/;"), 0)
        self.assertNotEqual(self.mutate(
            "api/admin/_lib.js", "CONTROL_CHAR_RE.test(key)", "false"), 0)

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
        fake = "sb_" + "secret_" + "testkey123456789"
        self.assertNotEqual(self.append(
            "tests/test_admin.mjs", "\n// " + fake + "EXTRA\n"), 0)
        self.assertNotEqual(self.append(
            "tests/test_admin.mjs", "\n// " + fake + "\n"), 0)
        pub = "sb_" + "publishable_" + "testkey123456"
        self.assertNotEqual(self.append(
            "tests/test_admin.mjs", "\n// " + pub + "EXTRA\n"), 0)


if __name__ == "__main__":
    unittest.main()
