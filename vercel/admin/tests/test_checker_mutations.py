#!/usr/bin/env python3
"""Test mutasi negatif checker panel admin V5: tiap mutasi berbahaya
harus membuat checker gagal. Paket asli harus lolos."""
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


if __name__ == "__main__":
    unittest.main()
