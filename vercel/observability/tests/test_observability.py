import contextlib
import io
import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import check_observability  # noqa: E402
import make_health  # noqa: E402

VERSION = "2.3.7+23927"


def _frag(*parts):
    # Gabung saat runtime supaya fixture rahasia/alias tidak terlipat
    # jadi konstanta utuh di bytecode (checker memindai .pyc juga).
    return "".join(parts)


class HealthTest(unittest.TestCase):
    def test_build_and_render_deterministic(self):
        a = make_health.render(make_health.build_health(VERSION))
        b = make_health.render(make_health.build_health(VERSION))
        self.assertEqual(a, b)
        self.assertEqual(json.loads(a), {"status": "ok", "service": "hutatsu-web",
                                         "version": VERSION})
        self.assertTrue(a.endswith("\n"))

    def test_committed_health_json_matches_generator(self):
        on_disk = (ROOT / "health.json").read_text(encoding="utf-8")
        self.assertEqual(on_disk, make_health.render(
            make_health.build_health(VERSION)))

    def test_rejects_secret_keys(self):
        for bad in ("token", "password", "api_secret", "authKey"):
            with self.assertRaises(ValueError):
                make_health.build_health(VERSION, extra={bad: "x"})
        with self.assertRaises(ValueError):
            make_health.validate({"status": "ok", "service": "hutatsu-web",
                                  "version": VERSION, "nested": {"token": "x"}})

    def test_rejects_bad_schema(self):
        for payload in (
            {"status": "down", "service": "hutatsu-web", "version": VERSION},
            {"status": "ok", "service": "lain", "version": VERSION},
            {"status": "ok", "service": "hutatsu-web", "version": "2.3.7"},
            {"status": "ok", "service": "hutatsu-web"},
            {"status": "ok", "service": "hutatsu-web", "version": VERSION, "x": 1},
            "bukan-objek",
        ):
            with self.assertRaises(ValueError):
                make_health.validate(payload)

    def test_version_rejects_newline_and_unicode_digits(self):
        for bad in (VERSION + "\n", VERSION + "\r\n", " " + VERSION,
                    VERSION + " ", "٢.٣.٧+٢٣٧١٧", "２.３.７+２３７１７",
                    "2.3.7+23717\nx"):
            with self.assertRaises(ValueError, msg=repr(bad)):
                make_health.build_health(bad)
            self.assertIsNone(make_health.VERSION_RE.match(bad), repr(bad))

    def test_loads_health_rejects_duplicate_keys(self):
        dup = ('{"status": "ok", "service": "hutatsu-web", '
               f'"version": "0.0.1+1", "version": "{VERSION}"}}')
        with self.assertRaises(ValueError):
            make_health.loads_health(dup)
        nested = '{"a": {"x": 1, "x": 2}}'
        with self.assertRaises(ValueError):
            make_health.loads_health(nested)
        ok = make_health.loads_health(
            make_health.render(make_health.build_health(VERSION)))
        self.assertEqual(ok["version"], VERSION)

    def test_make_health_check_rejects_duplicate_file(self):
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, tmp)
        target = tmp / "health.json"
        target.write_text(
            '{"status": "ok", "service": "hutatsu-web", '
            f'"version": "{VERSION}", "version": "{VERSION}"}}',
            encoding="utf-8")
        rc = make_health.main(
            ["--version", VERSION, "--output", str(target), "--check"])
        self.assertEqual(rc, 1)


class CheckerTest(unittest.TestCase):
    def _copy(self):
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, tmp)
        for name in ("health.json", "analytics-guard.js", "README.md",
                     "make_health.py", "check_observability.py"):
            shutil.copy(ROOT / name, tmp / name)
        (tmp / "pubspec.yaml").write_text(
            f"name: hutatsu\nversion: {VERSION}\n", encoding="utf-8")
        return tmp

    def test_real_package_passes(self):
        self.assertEqual(check_observability.check(ROOT), [])

    def test_clean_copy_passes(self):
        self.assertEqual(check_observability.check(self._copy()), [])

    def test_mutation_secret_in_health_fails(self):
        tmp = self._copy()
        data = json.loads((tmp / "health.json").read_text())
        data["token"] = "abc"
        (tmp / "health.json").write_text(json.dumps(data))
        self.assertTrue(check_observability.check(tmp))

    def test_mutation_duplicate_health_key_fails(self):
        tmp = self._copy()
        (tmp / "health.json").write_text(
            '{"status": "ok", "service": "hutatsu-web", '
            f'"version": "0.0.1+1", "version": "{VERSION}"}}',
            encoding="utf-8")
        errors = check_observability.check(tmp)
        self.assertTrue(any("duplikat" in e for e in errors), errors)

    def test_mutation_stale_health_version_fails(self):
        tmp = self._copy()
        data = json.loads((tmp / "health.json").read_text())
        data["version"] = "2.3.6+23715"
        (tmp / "health.json").write_text(json.dumps(data))
        errors = check_observability.check(tmp)
        self.assertTrue(any("basi" in e for e in errors), errors)

    def test_mutation_pubspec_version_mismatch_fails(self):
        tmp = self._copy()
        (tmp / "pubspec.yaml").write_text(
            "name: hutatsu\nversion: 9.9.9+99999\n", encoding="utf-8")
        self.assertTrue(check_observability.check(tmp))

    def test_missing_pubspec_fails_closed(self):
        tmp = self._copy()
        (tmp / "pubspec.yaml").unlink()
        errors = check_observability.check(tmp)
        self.assertTrue(any("pubspec" in e for e in errors), errors)

    def test_mutation_missing_denylist_fails(self):
        tmp = self._copy()
        guard = (tmp / "analytics-guard.js").read_text()
        (tmp / "analytics-guard.js").write_text(guard.replace("/pair", "/pasangan"))
        self.assertTrue(any("DENY_PATHS" in e
                            for e in check_observability.check(tmp)))

    def test_mutation_missing_quota_fails(self):
        tmp = self._copy()
        readme = (tmp / "README.md").read_text()
        (tmp / "README.md").write_text(readme.replace("50.000", "banyak"))
        self.assertTrue(any("50.000" in e for e in check_observability.check(tmp)))

    def test_mutation_comment_needles_decide_always_true_fails(self):
        # Mutasi reviewer: semua needle hanya di komentar, decide
        # selalu mengizinkan. Checker perilaku/struktural harus gagal.
        tmp = self._copy()
        needles = " ".join(check_observability.REQUIRED_DENY)
        (tmp / "analytics-guard.js").write_text(
            f"// {needles} doNotTrack globalPrivacyControl noindex "
            "preview sampleRate\n"
            "'use strict';\n"
            "function decide(input) {\n"
            "  return { loadAnalytics: true, loadSpeedInsights: true,\n"
            "           sampleRate: 1, reason: 'public' };\n"
            "}\n"
            "if (typeof module !== 'undefined' && module.exports) {\n"
            "  module.exports = { decide: decide };\n"
            "}\n",
            encoding="utf-8")
        self.assertTrue(check_observability.check(tmp))

    def test_mutation_decide_early_true_fails(self):
        tmp = self._copy()
        guard = (tmp / "analytics-guard.js").read_text()
        mutated = guard.replace(
            "  var denied = isDeniedPath(input.pathname);",
            "  return { loadAnalytics: true, loadSpeedInsights: true,"
            " sampleRate: sampleRate, reason: 'public' };\n"
            "  var denied = isDeniedPath(input.pathname);")
        self.assertNotEqual(mutated, guard)
        (tmp / "analytics-guard.js").write_text(mutated)
        self.assertTrue(check_observability.check(tmp))

    def test_mutation_decide_override_fails(self):
        tmp = self._copy()
        guard = (tmp / "analytics-guard.js").read_text()
        (tmp / "analytics-guard.js").write_text(
            guard + "\nfunction decide(input) {\n"
            "  return { loadAnalytics: true, loadSpeedInsights: true,"
            " sampleRate: 1, reason: 'public' };\n}\n")
        self.assertTrue(check_observability.check(tmp))

    def test_mutation_is_denied_always_null_fails(self):
        tmp = self._copy()
        guard = (tmp / "analytics-guard.js").read_text()
        mutated = guard.replace(
            "function isDeniedPath(pathname) {",
            "function isDeniedPath(pathname) { return null;")
        self.assertNotEqual(mutated, guard)
        (tmp / "analytics-guard.js").write_text(mutated)
        self.assertTrue(check_observability.check(tmp))

    def test_mutation_no_percent_decode_fails(self):
        tmp = self._copy()
        guard = (tmp / "analytics-guard.js").read_text()
        mutated = guard.replace("decodeURIComponent(p)", "p")
        self.assertNotEqual(mutated, guard)
        (tmp / "analytics-guard.js").write_text(mutated)
        self.assertTrue(check_observability.check(tmp))

    def test_mutation_double_sampling_fails(self):
        tmp = self._copy()
        guard = (tmp / "analytics-guard.js").read_text()
        (tmp / "analytics-guard.js").write_text(
            guard + "\nvar x = 'data-sample' + '-rate';\n"
            .replace("'data-sample' + '-rate'", "'data-sample-rate'"))
        self.assertTrue(check_observability.check(tmp))

    def test_secret_patterns_any_extension(self):
        # Fixture dibangun terfragmentasi supaya file test ini sendiri
        # tidak memuat pola rahasia utuh (checker memindai test juga).
        secrets = [
            _frag("ey", "J", "a" * 12, ".", "b" * 12, ".", "c" * 8),
            _frag("AK", "IA", "A1" * 8),
            _frag("sb", "p_", "a" * 24),
            _frag("gh", "p_", "A" * 30),
            _frag("sk", "-", "a" * 24),
            _frag("Bear", "er ", "a" * 24),
            _frag("-----BEGIN ", "RSA ", "PRIV", "ATE KEY-----"),
            _frag("tok", "en=", "'abcd1234efgh'"),
            _frag("tok", "en=", "`abcd1234efgh`"),
            _frag("tok", "en=", "abcd1234efgh"),
            _frag("pass", "word: ", '"abcd1234efgh"'),
            _frag("api_", "key=", "abcd1234efgh"),
        ]
        names = ["leak.txt", ".env", "leak", "leak.bak", "leak.xyz",
                 "sub/leak.md"]
        for i, secret in enumerate(secrets):
            with self.subTest(secret=secret[:12]):
                tmp = self._copy()
                target = tmp / names[i % len(names)]
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_text(secret + "\n", encoding="utf-8")
                errors = check_observability.check(tmp)
                self.assertTrue(
                    any("rahasia" in e for e in errors), errors)

    def test_storage_aliases_rejected(self):
        aliases = [
            _frag("document", ".", "coo", "kie = 'x';"),
            _frag("doc", ".", "coo", "kie;"),
            _frag("x['", "coo", "kie'];"),
            _frag("win.", "local", "Storage.setItem('a', 'b');"),
            _frag("session", "Storage.getItem('a');"),
            _frag("indexed", "DB.open('x');"),
            _frag("win['", "session", "Storage'];"),
            _frag("navigator", ".storage.estimate();"),
        ]
        for alias in aliases:
            with self.subTest(alias=alias[:24]):
                tmp = self._copy()
                guard = (tmp / "analytics-guard.js").read_text()
                (tmp / "analytics-guard.js").write_text(
                    guard + "\n" + alias + "\n")
                errors = check_observability.check(tmp)
                self.assertTrue(
                    any("penyimpanan" in e or "cookie" in e
                        for e in errors), errors)

    def test_storage_in_extra_file_rejected(self):
        tmp = self._copy()
        (tmp / "extra.txt").write_text(
            _frag("session", "Storage\n"), encoding="utf-8")
        self.assertTrue(check_observability.check(tmp))


class CheckerFixer2Test(unittest.TestCase):
    """Re-review V6: pin guard, probe marker, scan ter-encode, LOW3."""

    def _copy(self):
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, tmp)
        for name in ("health.json", "analytics-guard.js", "README.md",
                     "make_health.py", "check_observability.py"):
            shutil.copy(ROOT / name, tmp / name)
        (tmp / "pubspec.yaml").write_text(
            f"name: hutatsu\nversion: {VERSION}\n", encoding="utf-8")
        return tmp

    def _check_no_node(self, tmp):
        # Box tanpa node: pin + statis harus tetap menangkap mutasi.
        with mock.patch.object(check_observability.shutil, "which",
                               return_value=None):
            return check_observability.check(tmp)

    def test_reviewer_10_mutations_fail_without_node_via_pin(self):
        def sub(old, new):
            def mutate(guard):
                assert old in guard, old
                return guard.replace(old, new)
            return mutate

        mutations = {
            # 1. deny hostname tidak pernah jalan
            "deny-hostname-never": sub(
                "if (isLocalHost(input.hostname))",
                "if (false && isLocalHost(input.hostname))"),
            # 2. kunci segmen digeser
            "deny-segments-suffix": sub(
                "DENY_SEGMENTS[segments[i]]",
                "DENY_SEGMENTS[segments[i] + 'x']"),
            # 3. normalisasi backslash dihapus
            "no-backslash": sub(
                "p = p.replace(/\\\\/g, '/').toLowerCase();",
                "p = p.toLowerCase();"),
            # 4. clamp tak-hingga jadi 1
            "clamp-to-1": sub(
                "if (!isFinite(n)) return 0;",
                "if (!isFinite(n)) return 1;"),
            # 5. truthySignal dibalik
            "truthy-signal": sub(
                "if (v === true || v === 1) return true;",
                "if (v === true || v === 1) return false;"),
            # 6. slice preview digeser (tidak pernah cocok)
            "ispreview-slice": sub(
                "host.slice(-11) === '.vercel.app'",
                "host.slice(-10) === '.vercel.app'"),
            # 7. alias DNT diganti nama
            "ms-do-not-track-x": sub("msDoNotTrack", "msDoNotTrackX"),
            # 8. denylist dikosongkan sesudah definisi
            "deny-segments-empty":
                lambda g: g + "\nDENY_SEGMENTS = {};\n",
            # 9. entri denylist dihapus
            "delete-deny-segment":
                lambda g: g + "\ndelete DENY_SEGMENTS['admin'];\n",
            # 10. ekspor dioverride di ekor
            "override-exports": lambda g: g + (
                "\nmodule.exports = { decide: function () { return "
                "{ loadAnalytics: true, loadSpeedInsights: true, "
                "sampleRate: 1, reason: 'public' }; } };\n"),
        }
        self.assertEqual(len(mutations), 10)
        for name, mutate in mutations.items():
            with self.subTest(mutation=name):
                tmp = self._copy()
                guard = (tmp / "analytics-guard.js").read_text()
                mutated = mutate(guard)
                self.assertNotEqual(mutated, guard, name)
                (tmp / "analytics-guard.js").write_text(mutated)
                errors = self._check_no_node(tmp)
                self.assertTrue(
                    any("pin sha256" in e for e in errors),
                    (name, errors))

    def test_benign_comment_mutation_also_fails_pin(self):
        tmp = self._copy()
        guard = (tmp / "analytics-guard.js").read_text()
        (tmp / "analytics-guard.js").write_text(guard + "\n// komentar\n")
        errors = self._check_no_node(tmp)
        self.assertTrue(any("pin sha256" in e for e in errors), errors)

    def test_static_bans_process_console_delete_literal_decode(self):
        tails = [
            _frag("proc", "ess.exit(0);"),
            _frag("cons", "ole.log('x');"),
            "delete DENY_SEGMENTS['admin'];",
            _frag("var q = decode", "URIComponent('%2fadmin');"),
            "module.exports.decide = decide;",
            "exports.decide = decide;",
        ]
        for tail in tails:
            with self.subTest(tail=tail[:32]):
                tmp = self._copy()
                guard = (tmp / "analytics-guard.js").read_text()
                (tmp / "analytics-guard.js").write_text(
                    guard + "\n" + tail + "\n")
                errors = self._check_no_node(tmp)
                self.assertTrue(
                    any("terlarang" in e or "ekspor" in e or "exports" in e
                        or "module.exports" in e for e in errors),
                    (tail, errors))

    def test_probe_marker_must_be_exact(self):
        tmp = self._copy()

        class Proc:
            def __init__(self, rc, out, err=""):
                self.returncode = rc
                self.stdout = out
                self.stderr = err

        cases = [
            (Proc(0, "PROBE OK\n"), False),
            # Ekor yang mengakhiri proses lebih awal: rc 0, marker hilang.
            (Proc(0, ""), True),
            (Proc(0, "PROBE OK\nextra\n"), True),
            (Proc(0, "noise\nPROBE OK\n"), True),
            (Proc(1, "", "PROBE FAIL x"), True),
        ]
        for proc, should_fail in cases:
            with self.subTest(out=proc.stdout, rc=proc.returncode):
                errors = []
                with mock.patch.object(
                        check_observability.shutil, "which",
                        return_value="/usr/bin/node"), \
                        mock.patch.object(
                            check_observability.subprocess, "run",
                            return_value=proc):
                    check_observability._check_guard_node_probe(tmp, errors)
                self.assertEqual(bool(errors), should_fail, errors)

    def test_encoded_storage_alias_in_literal_rejected(self):
        aliases = [
            _frag("var x = 'document%2E", "coo", "kie';"),
            _frag("var y = 'local%53", "tor", "age';"),
            _frag("var z = 'document%252E", "coo", "kie';"),
            _frag("var w = 'session%53", "tor", "age';"),
        ]
        for alias in aliases:
            with self.subTest(alias=alias[:32]):
                tmp = self._copy()
                (tmp / "extra.js").write_text(alias + "\n", encoding="utf-8")
                errors = self._check_no_node(tmp)
                self.assertTrue(
                    any("penyimpanan" in e for e in errors), errors)

    def test_secret_concatenated_literals_rejected(self):
        tmp = self._copy()
        leak = _frag("var k = '", "gh", "p_' + '", "A" * 30, "';\n")
        (tmp / "leak.js").write_text(leak, encoding="utf-8")
        errors = self._check_no_node(tmp)
        self.assertTrue(any("rahasia" in e for e in errors), errors)

    def test_utf16_secret_and_storage_rejected(self):
        secret = _frag("gh", "p_", "A" * 30)
        alias = _frag("local", "Storage")
        for encoding, payload in (("utf-16le", secret),
                                  ("utf-16be", secret),
                                  ("utf-16le", alias),
                                  ("utf-16be", alias)):
            with self.subTest(encoding=encoding, payload=payload[:8]):
                tmp = self._copy()
                (tmp / "leak.txt").write_bytes(
                    (payload + "\n").encode(encoding))
                errors = self._check_no_node(tmp)
                self.assertTrue(
                    any("rahasia" in e or "penyimpanan" in e
                        for e in errors), errors)

    def test_readme_html_comment_needle_not_counted(self):
        tmp = self._copy()
        readme = (tmp / "README.md").read_text()
        self.assertIn("50.000", readme)
        (tmp / "README.md").write_text(
            readme.replace("50.000", "<!-- 50.000 -->"))
        errors = self._check_no_node(tmp)
        self.assertTrue(any("50.000" in e for e in errors), errors)

    def test_pubspec_duplicate_version_line_fails(self):
        tmp = self._copy()
        (tmp / "pubspec.yaml").write_text(
            f"name: hutatsu\nversion: {VERSION}\nversion: {VERSION}\n",
            encoding="utf-8")
        errors = self._check_no_node(tmp)
        self.assertTrue(any("version" in e for e in errors), errors)

    def test_invalid_utf8_neat_error_no_traceback(self):
        for name in ("analytics-guard.js", "README.md", "extra.txt"):
            with self.subTest(name=name):
                tmp = self._copy()
                (tmp / name).write_bytes(b"\xff\xfe\xfd bukan utf-8 \x80\x81")
                errors = self._check_no_node(tmp)  # tidak boleh raise
                self.assertTrue(errors, name)
                err = io.StringIO()
                with contextlib.redirect_stderr(err):
                    rc = check_observability.main([str(tmp)])
                self.assertEqual(rc, 1)
                self.assertNotIn("Traceback", err.getvalue())


if __name__ == "__main__":
    unittest.main()
