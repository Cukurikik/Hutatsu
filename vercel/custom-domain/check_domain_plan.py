#!/usr/bin/env python3
"""Validator rencana domain kustom Vercel Hutatsu (V7), stdlib saja.

Memvalidasi plan JSON (salinan plan.example.json yang diisi owner)
sebelum DNS/domain disentuh: bentuk domain, record A/CNAME/TXT,
redirect www<->apex satu mekanisme, HSTS preload, Supabase
site_url/allowlist, gerbang owner, dan scan rahasia paket.
Tidak mengubah DNS, Vercel, Supabase, atau apa pun yang live.
"""
import datetime
import ipaddress
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent

TOP_KEYS = {
    "template", "apex_domain", "canonical", "domain_owned_by_owner",
    "owner_dns_account_confirmed", "dns_provider", "cloudflare_proxied",
    "mx_txt_migrated_ack", "txt_verification_required", "records",
    "redirect_mechanism", "hsts_preload",
    "hsts_preload_acknowledged_permanent",
    "hsts_include_subdomains_audited", "supabase", "email", "rollback",
}
BOOL_KEYS = [
    "template", "domain_owned_by_owner", "owner_dns_account_confirmed",
    "cloudflare_proxied", "mx_txt_migrated_ack",
    "txt_verification_required", "hsts_preload",
    "hsts_preload_acknowledged_permanent",
    "hsts_include_subdomains_audited",
]
LABEL = re.compile(r"^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$")
CNAME_TARGET = re.compile(
    r"^([a-z0-9][a-z0-9-]*\.)?vercel-dns(-\d+)?\.com$")
SECRET_PATTERNS = [
    re.compile(r"sb_secret_[A-Za-z0-9]"),
    re.compile(r"sbp_[A-Za-z0-9]{10,}"),
    re.compile(r"ghp_[A-Za-z0-9]{10,}"),
    re.compile(r"github_pat_[A-Za-z0-9]"),
    re.compile(r"sk-[A-Za-z0-9]{16,}"),
    re.compile(r"AKIA[0-9A-Z]{16}"),
    re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    re.compile(r"eyJ[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{10,}"),
    re.compile(r"Bearer\s+[A-Za-z0-9._-]{20,}"),
]
README_NEEDLES = [
    "skom.id", "0 zona", "DNS-only", "kartu domain",
    "sumber kebenaran", "preload", "site_url", "rollback",
    "MX", ".vercelignore", "hutatsu.vercel.app",
]


def load_json_no_dupes(path):
    def hook(pairs):
        obj = {}
        for key, value in pairs:
            if key in obj:
                raise ValueError(f"kunci JSON duplikat: {key}")
            obj[key] = value
        return obj
    return json.loads(Path(path).read_text(encoding="utf-8"),
                      object_pairs_hook=hook)


def valid_domain(domain):
    if not isinstance(domain, str) or not domain:
        return False
    if domain != domain.lower() or not domain.isascii():
        return False
    if len(domain) > 253 or domain.endswith("."):
        return False
    if any(c in domain for c in " /:@_*"):
        return False
    labels = domain.split(".")
    if len(labels) < 2:
        return False
    if not all(LABEL.match(label) for label in labels):
        return False
    tld = labels[-1]
    if len(tld) < 2 or not tld.isalpha():
        return False
    try:
        ipaddress.ip_address(domain)
        return False
    except ValueError:
        pass
    return True


def canonical_host(plan):
    apex = plan.get("apex_domain", "")
    return apex if plan.get("canonical") == "apex" else f"www.{apex}"


def check_plan(plan):
    errors = []
    if not isinstance(plan, dict):
        return ["plan bukan objek JSON"]
    if set(plan) != TOP_KEYS:
        errors.append(
            f"kunci plan harus persis {sorted(TOP_KEYS)}, "
            f"dapat {sorted(plan)}")
        return errors
    for key in BOOL_KEYS:
        if not isinstance(plan[key], bool):
            errors.append(f"{key} harus boolean")
    if errors:
        return errors

    domain = plan["apex_domain"]
    if not valid_domain(domain):
        errors.append(f"apex_domain tidak valid: {domain!r}")
        return errors
    if domain == "vercel.app" or domain.endswith(".vercel.app"):
        errors.append("domain kustom tidak boleh *.vercel.app")
    if domain in ("localhost",) or domain.endswith(
            (".local", ".internal", ".localhost")):
        errors.append("domain lokal/internal dilarang")
    if not plan["template"]:
        if domain.endswith(".example") or domain == "example.com" \
                or domain.endswith(".example.com"):
            errors.append("domain contoh hanya untuk template")
        if not plan["domain_owned_by_owner"]:
            errors.append(
                "gerbang owner: domain_owned_by_owner harus true "
                "sebelum cutover nyata")
    if (domain == "skom.id" or domain.endswith(".skom.id")) \
            and not plan["owner_dns_account_confirmed"]:
        errors.append(
            "skom.id ada di akun Cloudflare lain (akun terhubung "
            "0 zona): owner_dns_account_confirmed wajib true "
            "sesudah owner membuktikan akses DNS akun itu")
    if plan["canonical"] not in ("apex", "www"):
        errors.append("canonical harus 'apex' atau 'www'")
    if plan["dns_provider"] not in (
            "cloudflare", "registrar", "vercel-nameservers", "other"):
        errors.append("dns_provider tidak dikenal")
    if plan["cloudflare_proxied"]:
        errors.append(
            "proxy di depan Vercel dilarang (Cloudflare harus "
            "DNS-only, proxied=false); proxy menghalangi "
            "verifikasi + tantangan TLS Vercel")
    if plan["dns_provider"] == "vercel-nameservers" \
            and not plan["mx_txt_migrated_ack"]:
        errors.append(
            "nameserver Vercel mengambil alih seluruh zona: "
            "mx_txt_migrated_ack wajib true sesudah MX/TXT "
            "disalin dan diverifikasi")
    if plan["redirect_mechanism"] not in ("vercel-domain", "vercel-json"):
        errors.append(
            "redirect_mechanism harus tepat satu: "
            "'vercel-domain' atau 'vercel-json'")

    records = plan["records"]
    if not isinstance(records, list) or not records:
        errors.append("records harus daftar tidak kosong")
        records = []
    seen = set()
    by_key = {}
    for rec in records:
        if not isinstance(rec, dict) or set(rec) != {
                "type", "name", "value", "ttl"}:
            errors.append(f"record bentuk salah: {rec!r}")
            continue
        key = (rec["type"], rec["name"])
        if key in seen:
            errors.append(f"record duplikat: {key}")
        seen.add(key)
        by_key[key] = rec
        if not isinstance(rec["ttl"], int) \
                or isinstance(rec["ttl"], bool) \
                or not 60 <= rec["ttl"] <= 86400:
            errors.append(f"TTL di luar 60..86400: {rec!r}")
        if not isinstance(rec["value"], str) or not rec["value"] \
                or rec["value"] != rec["value"].strip():
            errors.append(f"nilai record kosong/spasi: {rec!r}")
    allowed = {("A", "@"), ("CNAME", "www")}
    if plan["txt_verification_required"]:
        allowed.add(("TXT", "_vercel"))
    if set(by_key) != allowed:
        errors.append(
            f"record web harus persis {sorted(allowed)} "
            f"(tanpa AAAA/MX/ekstra di plan ini), "
            f"dapat {sorted(by_key)}")
    a_rec = by_key.get(("A", "@"))
    if a_rec and isinstance(a_rec["value"], str):
        try:
            ip = ipaddress.ip_address(a_rec["value"])
            if ip.version != 4 or not ip.is_global:
                errors.append("A @ harus IPv4 publik global")
        except ValueError:
            errors.append("A @ harus alamat IPv4 dari kartu domain")
    cname = by_key.get(("CNAME", "www"))
    if cname and not (isinstance(cname["value"], str)
                      and CNAME_TARGET.match(cname["value"])):
        errors.append(
            "CNAME www harus target *.vercel-dns*.com persis "
            "dari kartu domain Vercel")
    txt = by_key.get(("TXT", "_vercel"))
    if txt and not (isinstance(txt["value"], str)
                    and len(txt["value"]) >= 8):
        errors.append("TXT _vercel terlalu pendek")

    if plan["hsts_preload"] and not (
            plan["hsts_preload_acknowledged_permanent"]
            and plan["hsts_include_subdomains_audited"]):
        errors.append(
            "HSTS preload nyaris permanen: wajib ack permanen + "
            "audit includeSubDomains semua subdomain HTTPS")

    supa = plan["supabase"]
    if not isinstance(supa, dict) or set(supa) != {
            "site_url", "uri_allow_list",
            "keep_legacy_vercel_allowlist", "legacy_removal_deadline"}:
        errors.append("supabase bentuk salah")
    else:
        host = canonical_host(plan)
        if supa["site_url"] != f"https://{host}":
            errors.append(
                "site_url harus persis https://<canonical> "
                "tanpa path/trailing slash")
        allow = supa["uri_allow_list"]
        if not isinstance(allow, list) or not allow:
            errors.append("uri_allow_list harus daftar tidak kosong")
            allow = []
        required = {
            f"https://{host}/auth/update-password/",
            f"https://{host}/auth/confirmed/",
        }
        if not required.issubset(set(allow)):
            errors.append(
                "uri_allow_list wajib memuat persis "
                "update-password + confirmed di host canonical")
        if len(allow) != len(set(allow)):
            errors.append("uri_allow_list duplikat")
        for entry in allow:
            if not isinstance(entry, str) or "*" in entry:
                errors.append(f"allowlist wildcard dilarang: {entry!r}")
            elif entry.startswith("https://"):
                if not (entry.startswith(f"https://{host}/")
                        or entry.startswith(
                            "https://hutatsu.vercel.app/")):
                    errors.append(
                        f"allowlist https di luar host canonical: "
                        f"{entry!r}")
            elif not re.match(r"^hutatsu://[a-z0-9][a-z0-9/_-]*$",
                              entry):
                errors.append(
                    f"allowlist deep link bentuk salah: {entry!r}")
        legacy = [e for e in allow if isinstance(e, str)
                  and "hutatsu.vercel.app" in e]
        if legacy and not supa["keep_legacy_vercel_allowlist"]:
            errors.append(
                "entri legacy hutatsu.vercel.app ada tapi "
                "keep_legacy_vercel_allowlist false")
        if supa["keep_legacy_vercel_allowlist"]:
            deadline = supa["legacy_removal_deadline"]
            parsed = None
            if isinstance(deadline, str):
                try:
                    parsed = datetime.date.fromisoformat(deadline)
                except ValueError:
                    parsed = None
            if parsed is None or parsed < datetime.date.today():
                errors.append(
                    "legacy allowlist wajib deadline hapus "
                    "YYYY-MM-DD yang belum lewat")

    email = plan["email"]
    if not isinstance(email, dict) or set(email) != {
            "uses_domain_for_smtp", "spf_dkim_dmarc_ack",
            "click_tracking_off_ack"}:
        errors.append("email bentuk salah")
    elif email["uses_domain_for_smtp"] and not (
            email["spf_dkim_dmarc_ack"]
            and email["click_tracking_off_ack"]):
        errors.append(
            "SMTP di domain ini wajib ack SPF/DKIM/DMARC pass + "
            "click tracking mati")

    rollback = plan["rollback"]
    if not isinstance(rollback, dict) or set(rollback) != {
            "record_old_values", "keep_vercel_app_alias"}:
        errors.append("rollback bentuk salah")
    elif rollback["record_old_values"] is not True \
            or rollback["keep_vercel_app_alias"] is not True:
        errors.append(
            "rollback wajib: catat nilai lama + pertahankan "
            "alias hutatsu.vercel.app")
    return errors


def check_redirect_snippet(plan, snippet):
    errors = []
    if plan.get("redirect_mechanism") != "vercel-json":
        return errors
    apex = plan["apex_domain"]
    host = canonical_host(plan)
    other = f"www.{apex}" if plan["canonical"] == "apex" else apex
    redirects = snippet.get("redirects") if isinstance(
        snippet, dict) else None
    if not isinstance(redirects, list) or len(redirects) != 1:
        return ["snippet redirect harus tepat 1 aturan"]
    rule = redirects[0]
    if rule.get("source") != "/:path*":
        errors.append("redirect source harus /:path*")
    if rule.get("has") != [{"type": "host", "value": other}]:
        errors.append(
            f"redirect host harus host non-canonical {other}")
    if rule.get("destination") != f"https://{host}/:path*":
        errors.append("redirect destination harus host canonical")
    if rule.get("permanent") is not True:
        errors.append("redirect harus permanent (308)")
    if other == host:
        errors.append("redirect loop: sumber = canonical")
    return errors


def check_template_gate(plan, is_example_path):
    if plan.get("template") and not is_example_path:
        return ["rencana nyata tidak boleh template:true "
                "(gerbang owner terlewati)"]
    return []


def scan_secrets(root=HERE):
    hits = []
    for path in sorted(Path(root).rglob("*")):
        if not path.is_file() or "__pycache__" in path.parts:
            continue
        if path.suffix not in (".md", ".json", ".py"):
            continue
        text = path.read_text(encoding="utf-8", errors="replace")
        for pattern in SECRET_PATTERNS:
            if pattern.search(text):
                hits.append(f"{path.name}: pola rahasia {pattern.pattern}")
    return hits


def main(argv):
    plan_path = Path(argv[1]) if len(argv) > 1 \
        else HERE / "plan.example.json"
    errors = []
    try:
        plan = load_json_no_dupes(plan_path)
    except (OSError, ValueError) as exc:
        print(f"FAIL plan tidak terbaca: {exc}")
        return 1
    errors += check_plan(plan)
    errors += check_template_gate(
        plan, plan_path.resolve() == (HERE / "plan.example.json").resolve())
    dumped = json.dumps(plan)
    for pattern in SECRET_PATTERNS:
        if pattern.search(dumped):
            errors.append(f"plan mengandung pola rahasia {pattern.pattern}")
    snippet_path = HERE / "redirects.vercel.json"
    try:
        snippet = load_json_no_dupes(snippet_path)
        errors += check_redirect_snippet(plan, snippet)
    except (OSError, ValueError) as exc:
        errors.append(f"snippet redirect tidak terbaca: {exc}")
    readme = (HERE / "README.md").read_text(encoding="utf-8")
    for needle in README_NEEDLES:
        if needle not in readme:
            errors.append(f"README kehilangan needle wajib: {needle}")
    errors += scan_secrets()
    if errors:
        for error in errors:
            print(f"FAIL {error}")
        return 1
    print(f"OK domain plan valid ({plan_path.name}, "
          f"canonical={canonical_host(plan)}, "
          f"template={plan['template']})")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
