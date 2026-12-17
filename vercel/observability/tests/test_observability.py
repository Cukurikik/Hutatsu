import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import check_observability  # noqa: E402
import make_health  # noqa: E402


class HealthTest(unittest.TestCase):
    def test_build_and_render_deterministic(self):
        a = make_health.render(make_health.build_health("2.3.7+23716"))
        b = make_health.render(make_health.build_health("2.3.7+23716"))
        self.assertEqual(a, b)
        self.assertEqual(json.loads(a), {"status": "ok", "service": "hutatsu-web",
                                         "version": "2.3.7+23716"})
        self.assertTrue(a.endswith("\n"))

    def test_committed_health_json_matches_generator(self):
        on_disk = (ROOT / "health.json").read_text(encoding="utf-8")
        self.assertEqual(on_disk, make_health.render(
            make_health.build_health("2.3.7+23716")))

    def test_rejects_secret_keys(self):
        for bad in ("token", "password", "api_secret", "authKey"):
            with self.assertRaises(ValueError):
                make_health.build_health("2.3.7+23716", extra={bad: "x"})
        with self.assertRaises(ValueError):
            make_health.validate({"status": "ok", "service": "hutatsu-web",
                                  "version": "2.3.7+23716", "nested": {"token": "x"}})

    def test_rejects_bad_schema(self):
        for payload in (
            {"status": "down", "service": "hutatsu-web", "version": "2.3.7+23716"},
            {"status": "ok", "service": "lain", "version": "2.3.7+23716"},
            {"status": "ok", "service": "hutatsu-web", "version": "2.3.7"},
            {"status": "ok", "service": "hutatsu-web"},
            {"status": "ok", "service": "hutatsu-web", "version": "2.3.7+23716", "x": 1},
            "bukan-objek",
        ):
            with self.assertRaises(ValueError):
                make_health.validate(payload)


class CheckerTest(unittest.TestCase):
    def _copy(self):
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, tmp)
        for name in ("health.json", "analytics-guard.js", "README.md",
                     "make_health.py", "check_observability.py"):
            shutil.copy(ROOT / name, tmp / name)
        return tmp

    def test_real_package_passes(self):
        self.assertEqual(check_observability.check(ROOT), [])

    def test_mutation_secret_in_health_fails(self):
        tmp = self._copy()
        data = json.loads((tmp / "health.json").read_text())
        data["token"] = "abc"
        (tmp / "health.json").write_text(json.dumps(data))
        self.assertTrue(check_observability.check(tmp))

    def test_mutation_missing_denylist_fails(self):
        tmp = self._copy()
        guard = (tmp / "analytics-guard.js").read_text()
        (tmp / "analytics-guard.js").write_text(guard.replace("/pair", "/pasangan"))
        self.assertTrue(any("/pair" in e for e in check_observability.check(tmp)))

    def test_mutation_missing_quota_fails(self):
        tmp = self._copy()
        readme = (tmp / "README.md").read_text()
        (tmp / "README.md").write_text(readme.replace("50.000", "banyak"))
        self.assertTrue(any("50.000" in e for e in check_observability.check(tmp)))

    def test_mutation_token_pattern_fails(self):
        tmp = self._copy()
        with open(tmp / "README.md", "a") as f:
            f.write("\nghp_" + "A" * 30 + "\n")
        self.assertTrue(check_observability.check(tmp))


if __name__ == "__main__":
    unittest.main()
