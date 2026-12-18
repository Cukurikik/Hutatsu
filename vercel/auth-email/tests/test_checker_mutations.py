#!/usr/bin/env python3
"""Test checker paket auth email V2 + mutasi negatif (stdlib unittest).

Mutasi wajib tertangkap checker: auto-verify saat muat, next dipercaya,
secret bocor, error membedakan penyebab, tanpa cek Origin, analytics di
rute auth, logout global menggantikan others/local, template implicit,
cookie tidak httpOnly, runbook kehilangan flip autoconfirm terakhir.
Jalankan: python3 -m unittest discover -s tests -v  (dari root paket)
"""
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def run_checker(package: Path) -> subprocess.CompletedProcess:
    return subprocess.run(
        [sys.executable, str(package / "check_auth_email.py")],
        capture_output=True, text=True, timeout=60)


class CheckerMutations(unittest.TestCase):
    def copy_package(self) -> Path:
        tmp = Path(tempfile.mkdtemp(prefix="auth-email-mut-"))
        self.addCleanup(shutil.rmtree, tmp, True)
        package = tmp / "auth-email"
        shutil.copytree(ROOT, package,
                        ignore=shutil.ignore_patterns("__pycache__"))
        return package

    def mutate(self, package: Path, rel: str, old: str, new: str) -> None:
        path = package / rel
        text = path.read_text(encoding="utf-8")
        self.assertIn(old, text, f"jangkar mutasi hilang di {rel}")
        path.write_text(text.replace(old, new, 1), encoding="utf-8")

    def assert_caught(self, package: Path) -> None:
        result = run_checker(package)
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("CHECK FAIL", result.stdout)

    def test_clean_package_passes(self):
        result = run_checker(self.copy_package())
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("CHECK OK", result.stdout)

    def test_auto_verify_on_load_caught(self):
        package = self.copy_package()
        self.mutate(package, "auth/auth.js",
                    "confirmBtn.addEventListener('click', function () {",
                    "postJson('/api/auth/confirm', {});\n"
                    "    confirmBtn.addEventListener('click', function () {")
        self.assert_caught(package)

    def test_token_not_cleaned_from_url_caught(self):
        package = self.copy_package()
        self.mutate(package, "auth/auth.js",
                    "window.history.replaceState(null, '', "
                    "window.location.pathname);",
                    "/* token dibiarkan di URL */")
        self.assert_caught(package)

    def test_next_param_trusted_caught(self):
        package = self.copy_package()
        self.mutate(package, "auth/auth.js",
                    "var tokenHash = params.get('token_hash') || '';",
                    "var tokenHash = params.get('token_hash') || '';\n"
                    "    var next = params.get('next');")
        self.assert_caught(package)

    def test_secret_leak_caught(self):
        package = self.copy_package()
        self.mutate(package, "api/auth/_lib.js",
                    "'use strict';",
                    "'use strict';\nconst LEAK = 'sb_' + 'secret_x';")
        # Bentuk terkonkatenasi di atas bukan pola nilai; pakai pola nama
        # env secret yang dilarang di kode deployable.
        self.mutate(package, "api/auth/_lib.js",
                    "const LEAK = 'sb_' + 'secret_x';",
                    "const LEAK = process.env.SUPABASE_SECRET_KEY;")
        self.assert_caught(package)

    def test_distinguishing_error_caught(self):
        package = self.copy_package()
        self.mutate(package, "api/auth/_lib.js",
                    "{ error: 'confirm_failed' }",
                    "{ error: 'token_expired' }")
        self.assert_caught(package)

    def test_missing_origin_check_caught(self):
        package = self.copy_package()
        path = package / "api/auth/_lib.js"
        text = path.read_text(encoding="utf-8")
        path.write_text(text.replace("if (!originOk(req))", "if (false)"),
                        encoding="utf-8")
        self.assert_caught(package)

    def test_analytics_in_auth_caught(self):
        package = self.copy_package()
        self.mutate(package, "auth/confirm/index.html",
                    '<script src="/auth/auth.js" defer></script>',
                    '<script src="/auth/auth.js" defer></script>\n'
                    '<script src="/_vercel/insights/script.js"></script>')
        self.assert_caught(package)

    def test_storage_token_caught(self):
        package = self.copy_package()
        self.mutate(package, "auth/auth.js",
                    "tokenHash = '';",
                    "localStorage.setItem('t', tokenHash);")
        self.assert_caught(package)

    def test_cookie_not_httponly_caught(self):
        package = self.copy_package()
        self.mutate(package, "api/auth/_lib.js",
                    "HttpOnly; Secure; SameSite=Lax",
                    "Secure; SameSite=Lax")
        self.assert_caught(package)

    def test_type_allowlist_widened_caught(self):
        package = self.copy_package()
        self.mutate(package, "api/auth/_lib.js",
                    "type !== 'recovery' && type !== 'email'",
                    "type !== 'recovery' && type !== 'email' && "
                    "type !== 'magiclink'")
        self.assert_caught(package)

    def test_no_revoke_others_caught(self):
        package = self.copy_package()
        self.mutate(package, "api/auth/_lib.js",
                    "'/auth/v1/logout?scope=others'",
                    "'/auth/v1/logout?scope=local'")
        self.assert_caught(package)

    def test_template_implicit_caught(self):
        package = self.copy_package()
        self.mutate(package, "templates/recovery.html",
                    "{{ .SiteURL }}/auth/confirm?token_hash="
                    "{{ .TokenHash }}&amp;type=recovery",
                    "{{ .ConfirmationURL }}")
        self.assert_caught(package)

    def test_runbook_flip_not_last_caught(self):
        package = self.copy_package()
        path = package / "README.md"
        text = path.read_text(encoding="utf-8")
        path.write_text(text.replace("paling terakhir", "kapan saja"),
                        encoding="utf-8")
        self.assert_caught(package)

    def test_autoclick_caught(self):
        package = self.copy_package()
        self.mutate(package, "auth/auth.js",
                    "confirmBtn.addEventListener('click', function () {",
                    "confirmBtn.click();\n"
                    "    confirmBtn.addEventListener('click', function () {")
        self.assert_caught(package)

    def test_type_concat_caught(self):
        package = self.copy_package()
        self.mutate(package, "api/auth/_lib.js",
                    "(type !== 'recovery' && type !== 'email') ||",
                    "(type !== 'rec' + 'overy' && type !== 'email') ||")
        self.assert_caught(package)

    def test_publishable_concat_caught(self):
        package = self.copy_package()
        self.mutate(package, "api/auth/_lib.js",
                    "if (!/^sb_publishable_[A-Za-z0-9_-]{16,}$/.test(key)) "
                    "return null;",
                    "if (!key.startsWith('sb_publish' + 'able_')) "
                    "return null;")
        self.assert_caught(package)

    def test_external_script_caught(self):
        package = self.copy_package()
        self.mutate(package, "auth/forgot-password/index.html",
                    '<script src="/auth/auth.js" defer></script>',
                    '<script src="https://evil.example/x.js"></script>')
        self.assert_caught(package)


if __name__ == "__main__":
    unittest.main()
