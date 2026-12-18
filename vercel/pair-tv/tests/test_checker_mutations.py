#!/usr/bin/env python3
"""Test checker paket pairing TV + mutasi negatif (stdlib unittest).

Mutasi wajib tertangkap checker: auto-approve prefill, secret bocor,
error membedakan penyebab, tanpa cek Origin, analytics di rute pair.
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
        [sys.executable, str(package / "check_pair_tv.py")],
        capture_output=True, text=True, timeout=60)


class CheckerMutations(unittest.TestCase):
    def copy_package(self) -> Path:
        tmp = Path(tempfile.mkdtemp(prefix="pair-tv-mut-"))
        self.addCleanup(shutil.rmtree, tmp, True)
        package = tmp / "pair-tv"
        shutil.copytree(ROOT, package,
                        ignore=shutil.ignore_patterns("__pycache__"))
        return package

    def mutate(self, package: Path, rel: str, old: str, new: str) -> None:
        path = package / rel
        text = path.read_text(encoding="utf-8")
        self.assertIn(old, text, f"jangkar mutasi hilang di {rel}")
        path.write_text(text.replace(old, new, 1), encoding="utf-8")

    def test_clean_package_passes(self):
        result = run_checker(self.copy_package())
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("CHECK OK", result.stdout)

    def test_mutation_auto_approve_prefill_fails(self):
        package = self.copy_package()
        self.mutate(package, "pair/pair.js",
                    "if (clean) codeInput.value = clean;",
                    "if (clean) { codeInput.value = clean; "
                    "postJson('/api/pair/approve', { code: clean }); }")
        result = run_checker(package)
        self.assertNotEqual(result.returncode, 0, result.stdout)

    def test_mutation_secret_leak_fails(self):
        package = self.copy_package()
        self.mutate(package, "api/pair/_lib.js",
                    "deviceName: sanitizeDeviceName(upstream.data.deviceName),",
                    "deviceName: sanitizeDeviceName(upstream.data.deviceName),"
                    " appSecret: upstream.data.appSecret,")
        result = run_checker(package)
        self.assertNotEqual(result.returncode, 0, result.stdout)

    def test_mutation_distinguishing_error_fails(self):
        package = self.copy_package()
        self.mutate(package, "api/pair/_lib.js",
                    "if (!code) return sendJson(res, 400, { error: 'pairing_failed' });",
                    "if (!code) return sendJson(res, 400, { error: 'expired' });")
        result = run_checker(package)
        self.assertNotEqual(result.returncode, 0, result.stdout)

    def test_mutation_without_origin_check_fails(self):
        package = self.copy_package()
        path = package / "api/pair/_lib.js"
        text = path.read_text(encoding="utf-8")
        self.assertGreaterEqual(text.count("if (!originOk(req))"), 3)
        path.write_text(text.replace("if (!originOk(req))", "if (false)"),
                        encoding="utf-8")
        result = run_checker(package)
        self.assertNotEqual(result.returncode, 0, result.stdout)

    def test_mutation_logout_global_scope_fails(self):
        # H1: logout scope=global mencabut semua sesi user, wajib tertangkap.
        package = self.copy_package()
        self.mutate(package, "api/pair/_lib.js",
                    "'/auth/v1/logout?scope=local'",
                    "'/auth/v1/logout?scope=global'")
        result = run_checker(package)
        self.assertNotEqual(result.returncode, 0, result.stdout)

    def test_mutation_approve_live_input_fails(self):
        # M1: approve membaca isi kolom hidup, bukan snapshot, wajib tertangkap.
        package = self.copy_package()
        self.mutate(package, "pair/pair.js",
                    "postJson('/api/pair/approve', { code: snapshot })",
                    "postJson('/api/pair/approve', { code: codeInput.value })")
        result = run_checker(package)
        self.assertNotEqual(result.returncode, 0, result.stdout)

    def test_mutation_analytics_on_pair_fails(self):
        package = self.copy_package()
        self.mutate(package, "pair/index.html",
                    '<script src="/pair/pair.js" defer></script>',
                    '<script src="/_vercel/insights/script.js" defer></script>\n'
                    '<script src="/pair/pair.js" defer></script>')
        result = run_checker(package)
        self.assertNotEqual(result.returncode, 0, result.stdout)


if __name__ == "__main__":
    unittest.main()
