import copy
import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import check_domain_plan as chk

EXAMPLE = chk.load_json_no_dupes(
    Path(__file__).resolve().parent.parent / "plan.example.json")


def real_plan():
    plan = copy.deepcopy(EXAMPLE)
    plan["template"] = False
    plan["apex_domain"] = "hutatsu.id"
    plan["domain_owned_by_owner"] = True
    plan["supabase"]["site_url"] = "https://hutatsu.id"
    plan["supabase"]["uri_allow_list"] = [
        "https://hutatsu.id/auth/update-password/",
        "https://hutatsu.id/auth/confirmed/",
    ]
    return plan


class TestDomainPlan(unittest.TestCase):
    def assert_bad(self, plan, needle):
        errors = chk.check_plan(plan)
        self.assertTrue(
            any(needle in e for e in errors),
            f"harap error mengandung {needle!r}, dapat {errors}")

    def test_example_template_ok(self):
        self.assertEqual(chk.check_plan(copy.deepcopy(EXAMPLE)), [])

    def test_real_plan_ok(self):
        self.assertEqual(chk.check_plan(real_plan()), [])

    def test_www_canonical_ok(self):
        plan = real_plan()
        plan["canonical"] = "www"
        plan["supabase"]["site_url"] = "https://www.hutatsu.id"
        plan["supabase"]["uri_allow_list"] = [
            "https://www.hutatsu.id/auth/update-password/",
            "https://www.hutatsu.id/auth/confirmed/",
        ]
        self.assertEqual(chk.check_plan(plan), [])

    def test_vercel_app_rejected(self):
        plan = real_plan()
        plan["apex_domain"] = "hutatsu.vercel.app"
        self.assert_bad(plan, "vercel.app")

    def test_example_domain_real_rejected(self):
        plan = real_plan()
        plan["apex_domain"] = "hutatsu.example"
        self.assert_bad(plan, "contoh")

    def test_owner_gate(self):
        plan = real_plan()
        plan["domain_owned_by_owner"] = False
        self.assert_bad(plan, "gerbang owner")

    def test_skom_id_needs_account_ack(self):
        plan = real_plan()
        plan["apex_domain"] = "skom.id"
        plan["supabase"]["site_url"] = "https://skom.id"
        plan["supabase"]["uri_allow_list"] = [
            "https://skom.id/auth/update-password/",
            "https://skom.id/auth/confirmed/",
        ]
        self.assert_bad(plan, "0 zona")
        plan["owner_dns_account_confirmed"] = True
        self.assertEqual(chk.check_plan(plan), [])

    def test_cloudflare_proxied_rejected(self):
        plan = real_plan()
        plan["cloudflare_proxied"] = True
        self.assert_bad(plan, "DNS-only")

    def test_nameservers_need_mx_ack(self):
        plan = real_plan()
        plan["dns_provider"] = "vercel-nameservers"
        self.assert_bad(plan, "mx_txt_migrated_ack")

    def test_bad_domains(self):
        for domain in ("https://hutatsu.id", "hutatsu.id:443",
                        "HUTATSU.ID", "hutatsu_id.id", "-hutatsu.id",
                        "hutatsu", "127.0.0.1", "*.hutatsu.id",
                        "hutatsu.id.", "hutatsu.local"):
            plan = real_plan()
            plan["apex_domain"] = domain
            self.assertTrue(chk.check_plan(plan), domain)

    def test_records_exact(self):
        plan = real_plan()
        plan["records"].append(
            {"type": "AAAA", "name": "@", "value": "::1", "ttl": 300})
        self.assert_bad(plan, "persis")

    def test_a_private_ip_rejected(self):
        plan = real_plan()
        plan["records"][0]["value"] = "192.168.1.1"
        self.assert_bad(plan, "publik")

    def test_cname_wrong_target(self):
        plan = real_plan()
        plan["records"][1]["value"] = "hutatsu.vercel.app"
        self.assert_bad(plan, "vercel-dns")

    def test_cname_project_specific_ok(self):
        plan = real_plan()
        plan["records"][1]["value"] = \
            "abc123.vercel-dns-017.com"
        self.assertEqual(chk.check_plan(plan), [])

    def test_txt_mismatch(self):
        plan = real_plan()
        plan["txt_verification_required"] = True
        self.assert_bad(plan, "persis")
        plan["records"].append(
            {"type": "TXT", "name": "_vercel",
             "value": "vc-domain-verify=abc", "ttl": 300})
        self.assertEqual(chk.check_plan(plan), [])

    def test_ttl_bounds(self):
        plan = real_plan()
        plan["records"][0]["ttl"] = 30
        self.assert_bad(plan, "TTL")

    def test_hsts_preload_gate(self):
        plan = real_plan()
        plan["hsts_preload"] = True
        self.assert_bad(plan, "preload")
        plan["hsts_preload_acknowledged_permanent"] = True
        plan["hsts_include_subdomains_audited"] = True
        self.assertEqual(chk.check_plan(plan), [])

    def test_site_url_trailing_slash(self):
        plan = real_plan()
        plan["supabase"]["site_url"] = "https://hutatsu.id/"
        self.assert_bad(plan, "site_url")

    def test_allowlist_wildcard(self):
        plan = real_plan()
        plan["supabase"]["uri_allow_list"].append(
            "https://*.vercel.app/**")
        self.assert_bad(plan, "wildcard")

    def test_allowlist_missing_required(self):
        plan = real_plan()
        plan["supabase"]["uri_allow_list"] = [
            "https://hutatsu.id/auth/confirmed/"]
        self.assert_bad(plan, "wajib memuat")

    def test_legacy_needs_deadline(self):
        plan = real_plan()
        plan["supabase"]["uri_allow_list"].append(
            "https://hutatsu.vercel.app/auth/confirmed/")
        self.assert_bad(plan, "legacy")
        plan["supabase"]["keep_legacy_vercel_allowlist"] = True
        self.assert_bad(plan, "deadline")
        plan["supabase"]["legacy_removal_deadline"] = "2027-01-31"
        self.assertEqual(chk.check_plan(plan), [])

    def test_smtp_gate(self):
        plan = real_plan()
        plan["email"]["uses_domain_for_smtp"] = True
        self.assert_bad(plan, "SPF/DKIM/DMARC")

    def test_rollback_required(self):
        plan = real_plan()
        plan["rollback"]["keep_vercel_app_alias"] = False
        self.assert_bad(plan, "rollback")

    def test_extra_key_rejected(self):
        plan = real_plan()
        plan["surprise"] = True
        self.assert_bad(plan, "kunci plan")

    def test_bool_not_int(self):
        plan = real_plan()
        plan["hsts_preload"] = 0
        self.assert_bad(plan, "boolean")

    def test_redirect_snippet(self):
        plan = real_plan()
        plan["redirect_mechanism"] = "vercel-json"
        good = {"redirects": [{
            "source": "/:path*",
            "has": [{"type": "host", "value": "www.hutatsu.id"}],
            "destination": "https://hutatsu.id/:path*",
            "permanent": True}]}
        self.assertEqual(
            chk.check_redirect_snippet(plan, good), [])
        bad = copy.deepcopy(good)
        bad["redirects"][0]["has"] = [
            {"type": "host", "value": "hutatsu.id"}]
        self.assertTrue(chk.check_redirect_snippet(plan, bad))

    def test_redirect_snippet_skipped_for_domain_mechanism(self):
        plan = real_plan()
        self.assertEqual(
            chk.check_redirect_snippet(plan, {"redirects": []}), [])

    def test_duplicate_json_keys(self):
        path = Path(__file__).parent / "_dup_tmp.json"
        path.write_text('{"a": 1, "a": 2}', encoding="utf-8")
        try:
            with self.assertRaises(ValueError):
                chk.load_json_no_dupes(path)
        finally:
            path.unlink()

    def test_record_value_non_string_no_crash(self):
        plan = real_plan()
        plan["records"][1]["value"] = 12345
        self.assert_bad(plan, "vercel-dns")
        plan = real_plan()
        plan["records"][0]["value"] = 2130706433
        self.assertTrue(chk.check_plan(plan))

    def test_template_gate(self):
        plan = real_plan()
        plan["template"] = True
        self.assertTrue(chk.check_template_gate(plan, False))
        self.assertEqual(chk.check_template_gate(plan, True), [])

    def test_proxied_any_provider_rejected(self):
        plan = real_plan()
        plan["dns_provider"] = "other"
        plan["cloudflare_proxied"] = True
        self.assert_bad(plan, "DNS-only")

    def test_legacy_deadline_past_rejected(self):
        plan = real_plan()
        plan["supabase"]["keep_legacy_vercel_allowlist"] = True
        plan["supabase"]["legacy_removal_deadline"] = "2020-01-01"
        self.assert_bad(plan, "deadline")

    def test_deep_link_shape(self):
        plan = real_plan()
        plan["supabase"]["uri_allow_list"].append("hutatsu://open")
        self.assertEqual(chk.check_plan(plan), [])
        plan["supabase"]["uri_allow_list"].append(
            "hutatsu://open?next=https://evil.example")
        self.assert_bad(plan, "deep link")

    def test_secret_scan_clean(self):
        self.assertEqual(chk.scan_secrets(), [])


if __name__ == "__main__":
    unittest.main()
