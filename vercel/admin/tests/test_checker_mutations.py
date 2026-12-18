#!/usr/bin/env python3
"""Test mutasi negatif checker panel admin V5: tiap mutasi berbahaya
harus membuat checker gagal. Paket asli harus lolos. Meliputi M1
(allowlist file, route persis, sink, SQL grant/policy/RLS, CSP utuh,
secret README/tests, env bracket), M2 (production/secret-shaped/
whitespace), M3 (urutan IP, eviction terkunci, cap fail-closed,
bucket audit unauth) dan LOW (Strict, logout, bersihkan client)."""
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


if __name__ == "__main__":
    unittest.main()
