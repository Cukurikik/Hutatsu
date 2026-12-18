#!/usr/bin/env python3
"""Checker paket panel admin V5 C1 read-only (stdlib saja).

Menjaga invarian: gate aal2 + allowlist JWT user sebelum secret dipakai
membaca data, secret hanya env server Production (absen = 503), data
termasking kolom eksplisit tanpa kolom secret pairing, audit insert-only
termasuk denied tanpa IP mentah, nol analytics/skrip pihak ketiga/
storage di rute admin, header keamanan, nol mutasi C2.
Direktori dipindai allowlist file persis (file ekstra = gagal), isi
route delegasi persis, JS dinormalisasi dulu (komentar dibuang,
escape \\u/\\x identifier+string di-decode, kurung/spasi diratakan,
bracket string menjadi dot, konkatenasi string dilipat) lalu env
di luar allowlist persis, alias/spread/destructure env, Object/
JSON/Reflect atas env, eval/Function telanjang, setTimeout alias/
string, Reflect properti string, atob/fromCharCode nama properti
dan sink DOM semua terlarang dalam bentuk obfuscation apa pun.
Computed member access bracket hanya literal tunggal atau variabel
allowlist pada konteks persisnya (item[key], }[lang]): nama dinamis
dari join/reverse/replace/regex .source/Buffer.from/TextDecoder/
konkatenasi/template/ekspresi apa pun dan Object.defineProperty
bernama dinamis terlarang, sedangkan join/replace sah non-member
tetap boleh. Pandangan terlipat juga dipindai pola URL eksternal/
analytics/cookie/script-src. Satu daftar pola secret bersama
checker+runtime (regex runtime harus persis daftar ini; termasuk
JWT dua segmen, GOCSPX-, npm_, pypi-, webhook Slack, blok PGP, dan
URL berkredensial skema apa pun), statement SQL allowlist persis
utuh, CSP header utuh persis, README dan tests ikut dipindai pola
secret (fixture test persis, bukan prefix), HTML allowlist tag/
atribut/type input-button/src hanya script/meta tiap jenis tepat
satu (svg/iframe/base/object/embed/meta-refresh/srcdoc/javascript:
terlarang), __pycache__ hanya nama pyc persis dan byte-nya dipindai
pola secret termasuk pandangan UTF-16 dan sesudah NUL dibuang.
Re-review 15:22: bracket template dan ?. dilipat ke pandangan
dot yang sama, URL userinfo/backslash/protocol-relative tanpa TLD,
indexedDB/caches/cookieStore/sendBeacon/EventSource/Worker/
WebSocket, CSS @import/url(), Buffer/TextDecoder/.reverse()
(Buffer hanya decode JWT persis satu konteks), URL kredensial
user/password kosong, invisible FFF0-FFF8/tag/variation-selector
astral + strip Mn/Me/Cf runtime, __defineGetter__/Setter/lookup,
secret Discord/Telegram/shpat_/dop_v1_/lin_api_/ntn_/hvs./xapp-/
glrt-/AccountKey=/api_key=/Basic base64/SK_LIVE case-insensitive,
analytics mixpanel/posthog semua terlarang/ditolak.
Re-review 15:42: serviceWorker/navigator/storage/OPFS
(getDirectory)/BroadcastChannel/WebTransport/RTCPeerConnection/
worklet/XMLHttpRequest/WebAssembly/Proxy/btoa terlarang checker
(identifier, string, bracket/konkatenasi/template terlipat),
normalisasi NFKD sebelum strip Mn/Me/Cf runtime+checker (huruf
precomposed setara huruf polosnya, bukan hanya combining mark
terpisah), URL berkredensial skema 0-1 slash, apikey=/apiKey=
(termasuk bentuk titik dua selain header cfg. sah), provider
re_/sq0atp-/AGE-SECRET-KEY-/Twilio SK 32hex/Notion secret_,
analytics segment/amplitude semua terlarang/ditolak.
Keluar nonzero + daftar pelanggaran bila ada yang dilanggar.
"""
import html
import json
import re
import sys
import unicodedata
from html.parser import HTMLParser
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DEPLOYABLE = [
    "admin/index.html", "admin/en/index.html", "admin/admin.js",
    "admin/admin.css", "api/admin/_lib.js", "api/admin/login.js",
    "api/admin/mfa.js", "api/admin/logout.js", "api/admin/session.js",
    "api/admin/overview.js", "api/admin/users.js", "api/admin/pairings.js",
    "api/admin/audit.js", "headers.vercel.json",
    "sql/20261218_admin_users_audit.sql",
]
# Nilai secret nyata tidak pernah ada di paket; nama env secret hanya
# boleh di server _lib.js + SQL/README, tidak di file browser.
# Satu daftar bersama checker+runtime: _lib.js wajib memuat
# SECRET_SHAPED_VALUE_RE persis gabungan daftar ini.
SECRET_VALUE_PATTERNS = [
    r"sb_secret_[A-Za-z0-9_-]{8,}",
    r"sb_publishable_[A-Za-z0-9_-]{8,}",
    r"sbp_[A-Za-z0-9]{4,}",
    r"eyJ[A-Za-z0-9_-]{20,}",
    r"eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}(?:\.[A-Za-z0-9_-]{8,})?",
    r"GOCSPX-[A-Za-z0-9_-]{10,}",
    r"npm_[A-Za-z0-9]{20,}",
    r"pypi-[A-Za-z0-9_-]{10,}",
    r"hooks\.slack\.com\/services\/[A-Za-z0-9]+\/[A-Za-z0-9]+\/[A-Za-z0-9]+",
    r"-----BEGIN PGP [A-Z ]+-----",
    r"(?:[A-Za-z][A-Za-z0-9+.-]*:[/\\]{2,}(?:[^\s/@:]*:[^\s/@]*|[^\s/@:]+)@|(?<![A-Za-z0-9+.-])(?![Mm][Aa][Ii][Ll][Tt][Oo]:)[A-Za-z][A-Za-z0-9+.-]*:[/\\]?(?:[A-Za-z0-9._~%!$&()*+,=-]*:[A-Za-z0-9._~%!$&()*+,=-]*|[A-Za-z0-9._~%!$&()*+,=-]+)@)",
    r"(?:^|[\s'\"=(])[/\\]{2,}[^\s/@:]*:[^\s/@]*@",
    r"[Bb][Ee][Aa][Rr][Ee][Rr]\s+[A-Za-z0-9._-]{16,}",
    r"sk_live_[A-Za-z0-9]{4,}",
    r"sk_test_[A-Za-z0-9]{4,}",
    r"rk_live_[A-Za-z0-9]{4,}",
    r"rk_test_[A-Za-z0-9]{4,}",
    r"whsec_[A-Za-z0-9]{4,}",
    r"sk-proj-[A-Za-z0-9_-]{4,}",
    r"sk-ant-[A-Za-z0-9_-]{4,}",
    r"sk-[A-Za-z0-9]{16,}",
    r"ghp_[A-Za-z0-9]{16,}",
    r"github_pat_[A-Za-z0-9_]{16,}",
    r"gh[ousr]_[A-Za-z0-9]{16,}",
    r"AKIA[0-9A-Z]{16}",
    r"ASIA[0-9A-Z]{16}",
    r"postgres(?:ql)?:\/\/[^\s\/:@]+:[^\s\/@]+@",
    r"mongodb(?:\+srv)?:\/\/[^\s\/:@]+:[^\s\/@]+@",
    r"rediss?:\/\/[^\s\/:@]+:[^\s\/@]+@",
    r"AIza[0-9A-Za-z_-]{10,}",
    r"xai-[A-Za-z0-9]{8,}",
    r"hf_[A-Za-z0-9]{16,}",
    r"glpat-[A-Za-z0-9_-]{10,}",
    r"SG\.[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{16,}",
    r"ya29\.[A-Za-z0-9_-]{10,}",
    r"xox[baprs]-[A-Za-z0-9-]{10,}",
    r"-----BEGIN [A-Z ]*PRIVATE KEY-----",
    r"discord(?:app)?\.com\/api\/webhooks\/[0-9]+\/[A-Za-z0-9_-]+",
    r"[A-Za-z0-9_-]{24,}\.[A-Za-z0-9_-]{6}\.[A-Za-z0-9_-]{27,}",
    r"mfa\.[A-Za-z0-9_-]{20,}",
    r"[0-9]{8,10}:AA[A-Za-z0-9_-]{30,}",
    r"shp(?:at|ca|pa|ss)_[A-Za-z0-9_-]{16,}",
    r"dop_v1_[A-Za-z0-9_-]{16,}",
    r"lin_api_[A-Za-z0-9_-]{16,}",
    r"ntn_[A-Za-z0-9_-]{16,}",
    r"hv[sb]\.[A-Za-z0-9_-]{16,}",
    r"xapp-[A-Za-z0-9-]{10,}",
    r"gl(?:rt|dt|soat)-[A-Za-z0-9_-]{10,}",
    r"(?<![A-Za-z0-9])re_[A-Za-z0-9_-]{16,}",
    r"sq0(?:atp|csp)-[A-Za-z0-9_-]{16,}",
    r"AGE-SECRET-KEY-[A-Za-z0-9]{16,}",
    r"(?<![A-Za-z0-9])SK[0-9a-fA-F]{32}",
    r"(?<![A-Za-z0-9_])secret_[A-Za-z0-9]{16,}",
    r"(?:AccountKey|SharedAccessKey)\s*=\s*[\"\']?[A-Za-z0-9+/]{16,}={0,2}",
    r"api[-_]?key[\"']?\s*(?:=\s*[\"']?[A-Za-z0-9._-]{8,}|:\s*[\"']?(?!cfg\.)[A-Za-z0-9._-]{8,})",
    r"[Bb][Aa][Ss][Ii][Cc]\s+[A-Za-z0-9+/]{8,}={0,2}",
]
BROWSER_FILES = ["admin/index.html", "admin/en/index.html",
                 "admin/admin.js", "admin/admin.css"]
ANALYTICS_PATTERNS = [
    r"gtag", r"google-analytics", r"googletagmanager", r"plausible",
    r"umami", r"vercel-insights", r"speed-insights", r"_vercel/insights",
    r"analytics", r"mixpanel", r"posthog", r"segment", r"amplitude",
]
# Kolom secret pairing tidak boleh di-select/disebut di kode server;
# penyebutan di komentar larangan SQL/README tidak termasuk deployable JS.
PAIRING_SECRET_COLUMNS = [r"tv_secret", r"app_secret", r"tracker_blob",
                          r"tvSecret", r"appSecret", r"trackerBlob"]
# Allowlist file persis seluruh paket: file ekstra/hilang = gagal.
# __pycache__/*.pyc hasil menjalankan test dikecualikan eksplisit.
EXPECTED_FILES = {
    "README.md", "check_admin.py", "headers.vercel.json",
    "admin/index.html", "admin/en/index.html", "admin/admin.js",
    "admin/admin.css", "api/admin/_lib.js", "api/admin/login.js",
    "api/admin/mfa.js", "api/admin/logout.js", "api/admin/session.js",
    "api/admin/overview.js", "api/admin/users.js", "api/admin/pairings.js",
    "api/admin/audit.js", "sql/20261218_admin_users_audit.sql",
    "tests/test_admin.mjs", "tests/test_checker_mutations.py",
}
ROUTE_HANDLERS = {
    "api/admin/login.js": "handleLogin", "api/admin/mfa.js": "handleMfa",
    "api/admin/logout.js": "handleLogout",
    "api/admin/session.js": "handleSession",
    "api/admin/overview.js": "handleOverview",
    "api/admin/users.js": "handleUsers",
    "api/admin/pairings.js": "handlePairings",
    "api/admin/audit.js": "handleAudit",
}
# Fixture palsu probe yang dikenal persis (token utuh + jumlah persis);
# fixture sebagai prefix token lebih panjang BUKAN fixture dan tetap
# gagal pola secret. Hanya boleh di tests/test_admin.mjs.
FAKE_FIXTURE_COUNTS = {"sb_publishable_testkey123456": 1,
                       "sb_secret_testkey123456789": 1,
                       "sb_secret_x123456789": 2}
ALLOWED_ENV_NAMES = {
    "NEXT_PUBLIC_SUPABASE_URL", "NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY",
    "SUPABASE_SECRET_KEY", "VERCEL_ENV", "HUTATSU_ADMIN_ALLOW_NONPROD",
}
ADMIN_CSP = ("default-src 'none'; script-src 'self'; style-src 'self'; "
             "connect-src 'self'; img-src 'self' data:; base-uri 'none'; "
             "form-action 'self'; frame-ancestors 'none'")
API_CSP = ("default-src 'none'; frame-ancestors 'none'; "
           "base-uri 'none'; form-action 'none'")
def _headers(csp):
    return {"Cache-Control": "no-store", "Referrer-Policy": "no-referrer",
            "X-Content-Type-Options": "nosniff", "X-Frame-Options": "DENY",
            "Content-Security-Policy": csp,
            "Permissions-Policy":
                "camera=(), microphone=(), geolocation=(), payment=()"}
EXPECTED_HEADERS = {"/admin": _headers(ADMIN_CSP),
                    "/admin/(.*)": _headers(ADMIN_CSP),
                    "/api/admin/(.*)": _headers(API_CSP)}
# Allowlist statement SQL persis utuh berurutan: statement tambahan/
# diubah/dihapus apa pun (termasuk insert/update/delete/alter policy/
# do/execute/create function/trigger) = gagal.
EXPECTED_SQL_STATEMENTS = [
    "create table if not exists public.admin_users ( user_id uuid primary key references auth.users(id) on delete cascade, note text not null default '', created_at timestamptz not null default now() )",
    'alter table public.admin_users enable row level security',
    'drop policy if exists admin_users_select_own on public.admin_users',
    'create policy admin_users_select_own on public.admin_users for select to authenticated using (user_id = (select auth.uid()))',
    'drop policy if exists admin_users_require_aal2 on public.admin_users',
    "create policy admin_users_require_aal2 on public.admin_users as restrictive for select to authenticated using ((select auth.jwt()->>'aal') = 'aal2')",
    'revoke all on public.admin_users from anon, authenticated',
    'grant select on public.admin_users to authenticated',
    'revoke insert, update, delete, truncate on public.admin_users from service_role',
    'grant select on public.admin_users to service_role',
    "create table if not exists public.admin_audit_log ( id bigint generated always as identity primary key, actor_user_id uuid references auth.users(id) on delete set null, action text not null check (action in ( 'login', 'mfa_verify', 'logout', 'overview_read', 'users_read', 'pairings_read', 'audit_read', 'denied' )), target_type text check (target_type is null or target_type in ( 'login', 'mfa', 'allowlist' )), target_id uuid, reason text, result text not null check (result in ('ok', 'denied', 'error')), ip_hash text check (ip_hash is null or length(ip_hash) = 64), user_agent text check (user_agent is null or length(user_agent) <= 160), created_at timestamptz not null default now() )",
    'create index if not exists idx_admin_audit_log_created on public.admin_audit_log (created_at desc)',
    'create index if not exists idx_admin_audit_log_actor on public.admin_audit_log (actor_user_id, created_at desc)',
    'alter table public.admin_audit_log enable row level security',
    'revoke all on public.admin_audit_log from anon, authenticated',
    'revoke update, delete, truncate on public.admin_audit_log from service_role',
    'grant insert, select on public.admin_audit_log to service_role',
    'grant usage, select on sequence public.admin_audit_log_id_seq to service_role',
]


# ── Normalisasi JS (bukan regex tambal) ─────────────────────────────
# Tokenizer stdlib: komentar dibuang, escape \u/\x di identifier dan
# string di-decode, kurung pengelompok diratakan, bracket string
# tunggal menjadi dot, konkatenasi string dilipat pada pandangan
# kedua. Analisis env/sink/eval berjalan di atas token ternormalisasi
# sehingga varian obfuscation setara bentuk polosnya dan gagal sama.
_JS_KEYWORDS = {
    "return", "typeof", "void", "delete", "in", "of", "instanceof",
    "new", "case", "throw", "yield", "await", "else", "do",
}
_FORBIDDEN_IDENTS = {
    "eval", "Function", "Reflect", "atob", "fromCharCode",
    "fromCodePoint", "decodeURIComponent", "decodeURI", "unescape",
    "innerHTML", "outerHTML", "insertAdjacentHTML", "DOMParser",
    "srcdoc", "localStorage", "sessionStorage", "constructor",
    "__proto__", "global", "window", "self", "__dirname",
    "__filename", "structuredClone",
    "indexedDB", "caches", "cookieStore", "sendBeacon",
    "EventSource", "Worker", "SharedWorker", "ServiceWorker",
    "WebSocket", "TextDecoder", "reverse",
    "serviceWorker", "navigator", "storage", "getDirectory",
    "BroadcastChannel", "WebTransport", "RTCPeerConnection",
    "worklet", "paintWorklet", "audioWorklet", "XMLHttpRequest",
    "WebAssembly", "Proxy", "btoa",
    "__defineGetter__", "__defineSetter__",
    "__lookupGetter__", "__lookupSetter__",
}
_FORBIDDEN_STRINGS = _FORBIDDEN_IDENTS | {
    "setTimeout", "setInterval", "prototype", "globalThis", "env",
    "Buffer",
}
_SINK_SUBSTRINGS = ("innerHTML", "outerHTML", "insertAdjacentHTML",
                    "DOMParser", "fromCharCode", "localStorage",
                    "sessionStorage", "srcdoc", "indexedDB",
                    "cookieStore", "sendBeacon", "EventSource",
                    "WebSocket", "TextDecoder", "Buffer", "reverse",
                    "serviceWorker", "navigator", "storage",
                    "getDirectory", "BroadcastChannel", "WebTransport",
                    "RTCPeerConnection", "worklet", "Worklet",
                    "XMLHttpRequest", "WebAssembly", "Proxy", "btoa",
                    "__defineGetter__", "__defineSetter__",
                    "__lookupGetter__", "__lookupSetter__")
_PUNCTS = ("...", "===", "!==", ">>>=", ">>>", "<<=", ">>=", "**=",
           "&&=", "||=", "??=", "?.", "=>", "==", "!=", "<=", ">=",
           "&&", "||", "??", "++", "--", "+=", "-=", "*=", "/=",
           "%=", "**", "<<", ">>", "&=", "|=", "^=")
_PUNCT_BY_FIRST = {}
for _punct in _PUNCTS:
    _PUNCT_BY_FIRST.setdefault(_punct[0], []).append(_punct)


def _js_escape(text, i):
    """Decode satu escape JS; i menunjuk backslash. (nilai, i_baru)."""
    if i + 1 >= len(text):
        raise ValueError("escape terpotong")
    ch = text[i + 1]
    simple = {"n": "\n", "r": "\r", "t": "\t", "b": "\b", "f": "\f",
              "v": "\v", "0": "\0"}
    if ch in simple:
        return simple[ch], i + 2
    if ch == "x":
        return chr(int(text[i + 2:i + 4], 16)), i + 4
    if ch == "u":
        if i + 2 < len(text) and text[i + 2] == "{":
            end = text.index("}", i + 3)
            return chr(int(text[i + 3:end], 16)), end + 1
        return chr(int(text[i + 2:i + 6], 16)), i + 6
    if ch in "\n\r":
        j = i + 2
        if ch == "\r" and j < len(text) and text[j] == "\n":
            j += 1
        return "", j
    return ch, i + 2


class _JsScanner:
    def __init__(self, text):
        self.text = text
        self.i = 0
        self.tokens = []

    def _prev(self):
        return self.tokens[-1] if self.tokens else None

    def _regex_allowed(self):
        prev = self._prev()
        if prev is None:
            return True
        kind, value = prev
        if kind == "id":
            return value in _JS_KEYWORDS
        if kind in ("str", "tpl", "num", "re"):
            return False
        return value not in (")", "]", "++", "--")

    def scan(self, stop_brace=False):
        text = self.text
        depth = 0
        while self.i < len(text):
            ch = text[self.i]
            if ch.isspace():
                self.i += 1
                continue
            if stop_brace and ch == "}" and depth == 0:
                self.i += 1
                return
            if ch == "/" and text.startswith("//", self.i):
                end = text.find("\n", self.i)
                self.i = len(text) if end < 0 else end
                continue
            if ch == "/" and text.startswith("/*", self.i):
                end = text.index("*/", self.i + 2)
                self.i = end + 2
                continue
            if ch in "'\"":
                self.tokens.append(("str", self._string(ch)))
                continue
            if ch == "`":
                self._template()
                continue
            if ch == "/" and self._regex_allowed():
                self.tokens.append(("re", self._regex()))
                continue
            if ch.isalpha() or ch in "_$" or (
                    ch == "\\" and self.i + 1 < len(text)
                    and text[self.i + 1] == "u"):
                self.tokens.append(("id", self._ident()))
                continue
            if ch.isdigit():
                start = self.i
                while self.i < len(text) and (
                        text[self.i].isalnum() or text[self.i] in "._"):
                    self.i += 1
                self.tokens.append(("num", text[start:self.i]))
                continue
            for punct in _PUNCT_BY_FIRST.get(ch, ()):
                if text.startswith(punct, self.i):
                    if punct == "?." and self.i + 2 < len(text) \
                            and text[self.i + 2].isdigit():
                        break
                    self.tokens.append(("punct", punct))
                    self.i += len(punct)
                    break
            else:
                if ch == "{":
                    depth += 1
                elif ch == "}":
                    depth -= 1
                self.tokens.append(("punct", ch))
                self.i += 1
        if stop_brace:
            raise ValueError("template substitution tidak tertutup")

    def _string(self, quote):
        text = self.text
        self.i += 1
        out = []
        while self.i < len(text):
            ch = text[self.i]
            if ch == quote:
                self.i += 1
                return "".join(out)
            if ch == "\n":
                raise ValueError("string tidak tertutup")
            if ch == "\\":
                value, self.i = _js_escape(text, self.i)
                out.append(value)
            else:
                out.append(ch)
                self.i += 1
        raise ValueError("string tidak tertutup")

    def _template(self):
        # Template menjadi konkatenasi string + ekspresi substitution:
        # `a${x}b` -> "a"+(x)+"b" sehingga lipatan string menangkap
        # nama properti yang disusun dari potongan literal.
        text = self.text
        self.i += 1
        parts = []
        out = []
        while self.i < len(text):
            ch = text[self.i]
            if ch == "`":
                self.i += 1
                parts.append(("tpl", "".join(out)))
                break
            if text.startswith("${", self.i):
                parts.append(("str", "".join(out)))
                out = []
                self.i += 2
                inner = _JsScanner(text)
                inner.i = self.i
                inner.scan(stop_brace=True)
                self.i = inner.i
                parts.append(("punct", "+"))
                parts.append(("punct", "("))
                parts.extend(inner.tokens)
                parts.append(("punct", ")"))
                parts.append(("punct", "+"))
                continue
            if ch == "\\":
                value, self.i = _js_escape(text, self.i)
                out.append(value)
            else:
                out.append(ch)
                self.i += 1
        else:
            raise ValueError("template tidak tertutup")
        if len(parts) == 1:
            self.tokens.append(parts[0])
        else:
            self.tokens.extend(parts)

    def _regex(self):
        text = self.text
        start = self.i
        self.i += 1
        in_class = False
        while self.i < len(text):
            ch = text[self.i]
            if ch == "\\":
                self.i += 2
                continue
            if ch == "[":
                in_class = True
            elif ch == "]":
                in_class = False
            elif ch == "/" and not in_class:
                self.i += 1
                while self.i < len(text) and text[self.i].isalpha():
                    self.i += 1
                return text[start:self.i]
            elif ch == "\n":
                break
            self.i += 1
        raise ValueError("regex tidak tertutup")

    def _ident(self):
        text = self.text
        out = []
        while self.i < len(text):
            ch = text[self.i]
            if ch == "\\" and self.i + 1 < len(text) \
                    and text[self.i + 1] == "u":
                value, self.i = _js_escape(text, self.i)
                out.append(value)
            elif ch.isalnum() or ch in "_$\u200c\u200d":
                out.append(ch)
                self.i += 1
            else:
                break
        name = unicodedata.normalize("NFKD", "".join(out))
        return "".join(
            ch for ch in name
            if unicodedata.category(ch) not in ("Mn", "Me", "Cf")
            and not 0xFFF0 <= ord(ch) <= 0xFFF8)


def _fold_brackets(tokens):
    out = []
    i = 0
    while i < len(tokens):
        if tokens[i] == ("punct", "[") and i + 2 < len(tokens) \
                and tokens[i + 1][0] in ("str", "tpl") \
                and tokens[i + 2] == ("punct", "]") \
                and re.fullmatch(r"[A-Za-z_$][A-Za-z0-9_$]*",
                                 tokens[i + 1][1]) \
                and out and (out[-1][0] in ("id", "num", "str", "tpl", "re")
                             or out[-1] in (("punct", ")"),
                                            ("punct", "]"),
                                            ("punct", "?."))):
            if out[-1] != ("punct", "?."):
                out.append(("punct", "."))
            out.append(("id", tokens[i + 1][1]))
            i += 3
            continue
        out.append(tokens[i])
        i += 1
    return out


def _simple_chain(tokens):
    if len(tokens) == 1:
        return tokens[0][0] in ("id", "str", "tpl", "num", "re")
    if len(tokens) >= 3 and len(tokens) % 2 == 1 \
            and tokens[0][0] == "id":
        return all(tokens[j] in (("punct", "."), ("punct", "?."))
                   and tokens[j + 1][0] == "id"
                   for j in range(1, len(tokens), 2))
    return False


def _flatten_parens(tokens):
    # Satu lintasan stack: kurung pengelompok isi rantai sederhana
    # diratakan, kurung panggilan fungsi dipertahankan.
    out = []
    for token in tokens:
        if token != ("punct", ")"):
            out.append(token)
            continue
        depth = 0
        start = None
        for j in range(len(out) - 1, -1, -1):
            if out[j] == ("punct", ")"):
                depth += 1
            elif out[j] == ("punct", "("):
                if depth == 0:
                    start = j
                    break
                depth -= 1
        if start is None:
            out.append(token)
            continue
        prev = out[start - 1] if start else None
        call_like = prev is not None and (
            prev[0] in ("num", "str", "tpl", "re")
            or prev in (("punct", ")"), ("punct", "]"))
            or (prev[0] == "id" and prev[1] not in _JS_KEYWORDS))
        if not call_like and _simple_chain(out[start + 1:]):
            inner = out[start + 1:]
            del out[start:]
            out.extend(inner)
        else:
            out.append(token)
    return out


def _fold_concat(tokens):
    changed = True
    while changed:
        changed = False
        out = []
        i = 0
        while i < len(tokens):
            if i + 2 < len(tokens) and tokens[i][0] in ("str", "tpl") \
                    and tokens[i + 1] == ("punct", "+") \
                    and tokens[i + 2][0] in ("str", "tpl"):
                out.append(("str", tokens[i][1] + tokens[i + 2][1]))
                i += 3
                changed = True
                continue
            out.append(tokens[i])
            i += 1
        tokens = _fold_brackets(_flatten_parens(out))
    return tokens


def normalize_js(text):
    """(token ternormalisasi, token terlipat konkatenasi string)."""
    scanner = _JsScanner(text)
    scanner.scan()
    tokens = scanner.tokens
    for _ in range(8):
        folded = _flatten_parens(_fold_brackets(tokens))
        if folded == tokens:
            break
        tokens = folded
    folded = _fold_concat(list(tokens))
    # Pandangan terlipat: ?. setara . (document?.cookie,
    # document?.[`cookie`], el?.src semua terlihat bentuk dot).
    folded = [("punct", ".") if token == ("punct", "?.") else token
              for token in folded]
    return tokens, folded


def _render_js(tokens):
    out = []
    for kind, value in tokens:
        piece = json.dumps(value, ensure_ascii=False) \
            if kind in ("str", "tpl") else value
        if out and (out[-1][-1].isalnum() or out[-1][-1] in "_$") \
                and (piece[0].isalnum() or piece[0] in "_$"):
            out.append(" ")
        out.append(piece)
    return "".join(out)


def _seq(tokens, start, expected):
    return tokens[start:start + len(expected)] == expected


def _nfkd_strip(text):
    """NFKD lalu buang Mn/Me/Cf/FFF0-FFF8 (spasi dipertahankan).

    Huruf precomposed (huruf+aksen satu codepoint) terurai dulu
    menjadi huruf polos + combining mark, lalu mark dibuang:
    bentuk menyamar setara bentuk polosnya. NFKC tidak cukup
    karena ia menyusun ulang pasangan itu.
    """
    return "".join(
        ch for ch in unicodedata.normalize("NFKD", text)
        if unicodedata.category(ch) not in ("Mn", "Me", "Cf")
        and not 0xFFF0 <= ord(ch) <= 0xFFF8)


def _squash_view(text):
    """NFKD, lalu buang spasi/kontrol/invisible/Mn/Me/Cf."""
    out = []
    for ch in unicodedata.normalize("NFKD", text):
        code = ord(ch)
        if ch.isspace() or code < 0x20 or 0x7F <= code <= 0x9F \
                or unicodedata.category(ch) in ("Mn", "Me", "Cf") \
                or 0xFFF0 <= code <= 0xFFF8 \
                or code in (0x115F, 0x1160, 0x2028, 0x2029, 0x2800,
                            0x3164, 0xFFA0):
            continue
        out.append(ch)
    return "".join(out)


def check_js_normalized(rel, text, mode, problems):
    """mode: lib | browser | route. Menambah pelanggaran ke problems."""
    try:
        tokens, folded = normalize_js(text)
    except (ValueError, IndexError) as exc:
        problems.append(f"{rel}: JS gagal dinormalisasi ({exc})")
        return "", ""
    found = set()

    def flag(why):
        if why not in found:
            found.add(why)
            problems.append(f"{rel}: {why}")

    allowed_require = {"lib": {"node:crypto", "node:net"},
                       "route": {"./_lib"}, "browser": set()}[mode]
    for view in (tokens, folded):
        for i, (kind, value) in enumerate(view):
            prev = view[i - 1] if i else None
            nxt = view[i + 1] if i + 1 < len(view) else None
            if kind in ("str", "tpl"):
                if value in _FORBIDDEN_STRINGS:
                    flag(f"string nama terlarang {value!r}")
                if any(s in value for s in _SINK_SUBSTRINGS):
                    flag(f"string sink terlarang {value!r}")
                if "process" in value:
                    flag("string process terlarang")
                if re.search(r"/{2,}|\\{2,}|\\/|/\\", value):
                    flag("string URL protocol-relative/backslash "
                         "terlarang")
                squashed = re.sub(r"[\x00-\x20]+", "", value).lower()
                if squashed.startswith(("javascript:", "vbscript:",
                                        "data:text/html")):
                    flag("string URI skrip terlarang")
                if re.fullmatch(r"(NEXT_PUBLIC_|SUPABASE_)[A-Z0-9_]+",
                                value) and value not in (
                        "NEXT_PUBLIC_",
                        "NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY"):
                    flag(f"string nama env terlarang {value!r}")
                continue
            if kind != "id":
                continue
            if value in _FORBIDDEN_IDENTS:
                flag(f"identifier terlarang {value}")
            if value == "import":
                flag("import terlarang")
            if value == "globalThis":
                if mode != "lib" or nxt != ("punct", ".") or \
                        view[i + 2:i + 3] != [("id", "fetch")]:
                    flag("globalThis hanya globalThis.fetch di _lib")
            if value in ("setTimeout", "setInterval"):
                # Hanya panggilan langsung callback panah berkurung:
                # alias/bracket/string/template semua gagal.
                if prev in (("punct", "."), ("punct", "?.")) \
                        or nxt != ("punct", "(") \
                        or view[i + 2:i + 3] != [("punct", "(")]:
                    flag(f"{value} hanya panggilan langsung panah")
            if value == "Buffer":
                # Satu-satunya Buffer sah: decode payload JWT persis
                # JSON.parse(Buffer.from(payload, 'base64')
                #   .toString('utf8')) di _lib, tepat satu (dihitung
                # sesudah loop). Bentuk/konteks lain apa pun gagal.
                exact_jwt = (
                    mode == "lib"
                    and view[i - 4:i] == [("id", "JSON"),
                                          ("punct", "."),
                                          ("id", "parse"),
                                          ("punct", "(")]
                    and view[i + 1:i + 13] == [
                        ("punct", "."), ("id", "from"),
                        ("punct", "("), ("id", "payload"),
                        ("punct", ","), ("str", "base64"),
                        ("punct", ")"), ("punct", "."),
                        ("id", "toString"), ("punct", "("),
                        ("str", "utf8"), ("punct", ")")])
                if not exact_jwt:
                    flag("Buffer hanya decode JWT persis di _lib")
            if value == "document" and nxt == ("punct", ".") \
                    and view[i + 2:i + 3] in ([("id", "write")],
                                              [("id", "writeln")]):
                flag("document.write/writeln terlarang")
            if value == "require":
                arg = view[i + 2][1] if nxt == ("punct", "(") \
                    and i + 3 < len(view) and view[i + 2][0] == "str" \
                    and view[i + 3] == ("punct", ")") else None
                if arg not in allowed_require:
                    flag(f"require di luar allowlist {arg!r}")
            if value == "module":
                if nxt != ("punct", ".") or \
                        view[i + 2:i + 3] != [("id", "exports")]:
                    flag("module hanya module.exports")
            if value == "exports" and prev == ("punct", ".") \
                    and view[i - 2:i - 1] != [("id", "module")]:
                flag("exports hanya module.exports")
            if value in ("Object", "JSON"):
                methods = {"entries", "assign", "keys", "values",
                           "freeze", "defineProperty", "create",
                           "fromEntries", "getOwnPropertyDescriptor"} \
                    if value == "Object" else {"parse", "stringify"}
                if nxt != ("punct", ".") or i + 2 >= len(view) \
                        or view[i + 2][0] != "id" \
                        or view[i + 2][1] not in methods \
                        or view[i + 3:i + 4] != [("punct", "(")]:
                    flag(f"alias {value} terlarang")
    # String nama publishable persis hanya satu di _lib.
    pub_count = sum(1 for kind, value in folded
                    if kind in ("str", "tpl")
                    and value == "NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY")
    if pub_count != (1 if mode == "lib" else 0):
        flag("string nama publishable harus persis satu di _lib")

    # M1: computed member access bracket hanya literal tunggal
    # (string/template polos/angka) atau variabel allowlist pada
    # konteks persisnya item[key] / }[lang]. Isi bracket lain apa
    # pun -- join/reverse/replace, regex .source, Buffer.from,
    # TextDecoder, konkatenasi, template substitution, panggilan,
    # variabel lain -- adalah nama properti dinamis dan terlarang.
    # join/replace di luar posisi nama member tidak disentuh aturan
    # ini (pemakaian sah sanitize/JWT tetap boleh).
    def _matching_bracket(view, start):
        depth = 0
        for j in range(start, len(view)):
            if view[j] == ("punct", "["):
                depth += 1
            elif view[j] == ("punct", "]"):
                depth -= 1
                if depth == 0:
                    return j
        return None

    def _literal_name(inner):
        return len(inner) == 1 and inner[0][0] in ("str", "tpl", "num")

    for i, token in enumerate(tokens):
        if token != ("punct", "["):
            continue
        end = _matching_bracket(tokens, i)
        if end is None:
            flag("bracket member tidak tertutup")
            continue
        inner = tokens[i + 1:end]
        prev = tokens[i - 1] if i else None
        after = tokens[end + 1] if end + 1 < len(tokens) else None
        member = prev is not None and (
            (prev[0] == "id" and prev[1] not in _JS_KEYWORDS
             and prev[1] not in ("const", "let", "var", "function",
                                 "class", "extends", "if", "while",
                                 "for", "switch", "catch", "try",
                                 "finally", "export", "default"))
            or prev[0] in ("num", "str", "tpl", "re")
            or prev in (("punct", ")"), ("punct", "]"),
                        ("punct", "}"), ("punct", "?."),
                        ("punct", "++"), ("punct", "--")))
        # Computed property { [nama]: v } / { [nama]() {} } juga
        # nama dinamis; array literal biasa tidak diikuti : / (
        # sesudah ] pada posisi sesudah { atau ,.
        computed_prop = (after == ("punct", ":")
                         and prev != ("punct", "?")) or (
            prev in (("punct", "{"), ("punct", ","),
                     ("punct", ";"), ("punct", "}"))
            and after == ("punct", "("))
        if computed_prop:
            if not _literal_name(inner):
                flag("computed property bracket hanya literal")
            continue
        if not member:
            continue
        if _literal_name(inner):
            continue
        if inner == [("id", "key")] and prev == ("id", "item"):
            continue
        if inner == [("id", "lang")] and prev == ("punct", "}"):
            continue
        flag("computed member bracket hanya literal/allowlist "
             "item[key]/}[lang], nama dinamis terlarang")
    # Object.defineProperty (dan descriptor) nama dinamis terlarang:
    # argumen kedua wajib literal string/template tunggal. Alias
    # Object.defineProperty sudah gagal aturan panggilan langsung.
    for i, (kind, value) in enumerate(tokens):
        if kind != "id" or value not in (
                "defineProperty", "getOwnPropertyDescriptor"):
            continue
        if tokens[i - 2:i] != [("id", "Object"), ("punct", ".")] \
                and tokens[i - 2:i] != [("id", "Object"),
                                         ("punct", "?.")]:
            flag(f"{value} hanya Object.{value} langsung")
            continue
        # Pisah argumen tingkat atas di dalam kurung panggilan.
        if tokens[i + 1:i + 2] != [("punct", "(")]:
            flag(f"alias {value} terlarang")
            continue
        args = []
        current = []
        depth = 0
        closed = False
        for token in tokens[i + 2:]:
            if token in (("punct", "("), ("punct", "["),
                         ("punct", "{")):
                depth += 1
            elif token in (("punct", ")"), ("punct", "]"),
                           ("punct", "}")):
                if depth == 0 and token == ("punct", ")"):
                    args.append(current)
                    closed = True
                    break
                depth -= 1
            if depth == 0 and token == ("punct", ","):
                args.append(current)
                current = []
                continue
            current.append(token)
        if not closed or len(args) < 2 or not (
                len(args[1]) == 1
                and args[1][0][0] in ("str", "tpl")):
            flag(f"{value} nama dinamis terlarang, hanya literal")

    # Klasifikasi setiap kemunculan e/env/process (pandangan belum
    # terlipat: bracket konkatenasi/dinamis tetap terlihat dan gagal).
    entries_count = 0
    for i, (kind, value) in enumerate(tokens):
        if kind != "id" or value not in ("e", "env", "process"):
            continue
        prev = tokens[i - 1] if i else None
        nxt = tokens[i + 1] if i + 1 < len(tokens) else None
        nxt2 = tokens[i + 2] if i + 2 < len(tokens) else None
        if mode != "lib":
            if value in ("env", "process"):
                flag(f"{value} terlarang di {mode}")
            elif nxt in (("punct", "."), ("punct", "?."),
                         ("punct", "[")) or prev == ("punct", "."):
                flag("akses e.* terlarang di browser/route")
            continue
        if value == "process":
            if not (prev == ("punct", "||") and nxt == ("punct", ".")
                    and nxt2 == ("id", "env")
                    and tokens[i + 3:i + 4] == [("punct", ",")]):
                flag("process hanya process.env default depsOf")
            continue
        if value == "e":
            if prev == ("id", "const") and _seq(tokens, i, [
                    ("id", "e"), ("punct", "="), ("id", "env"),
                    ("punct", "||"), ("punct", "{"), ("punct", "}"),
                    ("punct", ";")]):
                continue
            if _seq(tokens, i - 4, [("id", "Object"), ("punct", "."),
                                    ("id", "entries"), ("punct", "("),
                                    ("id", "e"), ("punct", ")")]):
                entries_count += 1
                continue
            if nxt == ("punct", ".") and nxt2 and nxt2[0] == "id":
                if nxt2[1] not in ALLOWED_ENV_NAMES:
                    flag(f"env di luar allowlist {nxt2[1]}")
                continue
            flag("e hanya akses allowlist/Object.entries(e) persis")
            continue
        # value == "env"
        canonical = (
            # const e = env || {};
            (prev == ("punct", "=")
             and tokens[i - 3:i - 1] == [("id", "const"), ("id", "e")]
             and nxt == ("punct", "||"))
            # readEnv(env) / function readEnv(env)
            or (prev == ("punct", "(")
                and tokens[i - 2:i - 1] == [("id", "readEnv")]
                and nxt == ("punct", ")"))
            # const { fetch: fetchImpl, env, now } = depsOf(deps);
            or _seq(tokens, i - 6, [
                ("id", "const"), ("punct", "{"), ("id", "fetch"),
                ("punct", ":"), ("id", "fetchImpl"), ("punct", ","),
                ("id", "env"), ("punct", ","), ("id", "now"),
                ("punct", "}"), ("punct", "="), ("id", "depsOf"),
                ("punct", "("), ("id", "deps"), ("punct", ")"),
                ("punct", ";")])
            # env: (deps && deps.env) || process.env,
            or _seq(tokens, i, [
                ("id", "env"), ("punct", ":"), ("punct", "("),
                ("id", "deps"), ("punct", "&&"), ("id", "deps"),
                ("punct", "."), ("id", "env"), ("punct", ")"),
                ("punct", "||"), ("id", "process"), ("punct", "."),
                ("id", "env"), ("punct", ",")])
            or _seq(tokens, i - 7, [
                ("id", "env"), ("punct", ":"), ("punct", "("),
                ("id", "deps"), ("punct", "&&"), ("id", "deps"),
                ("punct", "."), ("id", "env"), ("punct", ")"),
                ("punct", "||"), ("id", "process"), ("punct", "."),
                ("id", "env"), ("punct", ",")])
            or _seq(tokens, i - 12, [
                ("id", "env"), ("punct", ":"), ("punct", "("),
                ("id", "deps"), ("punct", "&&"), ("id", "deps"),
                ("punct", "."), ("id", "env"), ("punct", ")"),
                ("punct", "||"), ("id", "process"), ("punct", "."),
                ("id", "env"), ("punct", ",")]))
        if canonical:
            continue
        if nxt == ("punct", ".") and nxt2 and nxt2[0] == "id" \
                and prev != ("punct", "."):
            if nxt2[1] not in ALLOWED_ENV_NAMES:
                flag(f"env di luar allowlist {nxt2[1]}")
            continue
        flag("env hanya bentuk kanonis/akses allowlist persis")
    buffer_count = sum(1 for kind, value in tokens
                       if kind == "id" and value == "Buffer")
    if buffer_count != (1 if mode == "lib" else 0):
        flag("Buffer harus tepat satu decode JWT di _lib, nol di lain")
    if mode == "lib" and entries_count != 1:
        flag("Object.entries(e) hanya pindai NEXT_PUBLIC persis satu")
    # Urutan isi string literal terlipat: fragmen join seperti
    # ['gt','ag'] / ['document','cookie'] terlihat sebagai satu
    # rangkaian untuk pindai M2 (bukan pola secret: rangkaian string
    # sah bisa membentuk pola secret semu antar-string).
    # Array literal string yang di-join literal dievaluasi persis:
    # ['/','/evil'].join('') dan ['https:','evil'].join('')
    # setara string hasil join-nya untuk pindai URL/analytics.
    for i, token in enumerate(folded):
        if token != ("punct", "["):
            continue
        parts = []
        j = i + 1
        ok = True
        while j < len(folded) and folded[j] != ("punct", "]"):
            if folded[j][0] in ("str", "tpl"):
                parts.append(folded[j][1])
                j += 1
                if j < len(folded) and folded[j] == ("punct", ","):
                    j += 1
                continue
            ok = False
            break
        if not ok or not parts or j + 4 >= len(folded):
            continue
        if folded[j:j + 5] != [("punct", "]"), ("punct", "."),
                               ("id", "join"), ("punct", "("),
                               folded[j + 4]] or \
                folded[j + 4][0] not in ("str", "tpl"):
            continue
        joined = folded[j + 4][1].join(parts)
        if re.search(r"https?:|/{2,}|\\{2,}|\\/|/\\", joined,
                     re.IGNORECASE) and \
                not re.fullmatch(r"https?:", joined, re.IGNORECASE):
            flag("array join URL eksternal/protocol-relative "
                 "terlarang")
        if any(re.search(pattern, joined, re.IGNORECASE)
               for pattern in ANALYTICS_PATTERNS):
            flag("array join analytics terlarang")
    strings_text = "".join(value for kind, value in folded
                           if kind in ("str", "tpl"))
    return _render_js(folded), strings_text


# ── Audit HTML allowlist tag/atribut ────────────────────────────────
_HTML_TAGS = {
    "html", "head", "meta", "title", "link", "script", "body",
    "main", "header", "p", "h1", "h2", "button", "section", "form",
    "label", "input", "dl", "div", "table", "thead", "tbody", "tr",
    "th", "td", "span",
}
_HTML_ATTRS = {
    "lang", "charset", "name", "content", "http-equiv", "rel",
    "href", "src", "defer", "data-lang", "class", "id", "type",
    "hidden", "role", "aria-live", "aria-label", "autocomplete",
    "required", "maxlength", "inputmode", "pattern", "for",
    "value", "placeholder", "scope", "colspan", "rowspan",
    "disabled", "readonly",
}


class _HtmlAudit(HTMLParser):
    def __init__(self, rel, problems):
        super().__init__(convert_charrefs=True)
        self.rel = rel
        self.problems = problems
        self.meta_kinds = []
        self.link_count = 0
        self.script_count = 0
        self.input_types = {}
        self.button_types = {}
        self.ids = []

    def finish(self):
        # Meta tiap jenis tepat satu, total tepat lima; link/script
        # tepat satu; input tepat tiga id/type persis; button tepat
        # empat id/type persis; id tidak boleh duplikat.
        if sorted(self.meta_kinds) != ["charset", "csp", "referrer",
                                       "robots", "viewport"]:
            self.problems.append(
                f"{self.rel}: meta tiap jenis harus tepat satu "
                f"(charset/viewport/robots/referrer/CSP), "
                f"dapat {self.meta_kinds}")
        if self.link_count != 1:
            self.problems.append(
                f"{self.rel}: link harus tepat satu, dapat {self.link_count}")
        if self.script_count != 1:
            self.problems.append(
                f"{self.rel}: script harus tepat satu, "
                f"dapat {self.script_count}")
        if self.input_types != {"email": "email",
                                "password": "password",
                                "mfa-code": "text"}:
            self.problems.append(
                f"{self.rel}: input id/type harus persis "
                f"email/password/mfa-code, dapat {self.input_types}")
        if self.button_types != {"logout": "button",
                                 "login-submit": "submit",
                                 "mfa-submit": "submit",
                                 "refresh": "button"}:
            self.problems.append(
                f"{self.rel}: button id/type harus persis, "
                f"dapat {self.button_types}")
        if len(self.ids) != len(set(self.ids)):
            self.problems.append(f"{self.rel}: id HTML duplikat terlarang")

    def _tag(self, tag, attrs):
        if tag not in _HTML_TAGS:
            self.problems.append(
                f"{self.rel}: tag HTML di luar allowlist <{tag}>")
        seen = set()
        values = {}
        for name, value in attrs:
            if name in seen:
                self.problems.append(
                    f"{self.rel}: atribut HTML duplikat {name}")
            seen.add(name)
            values[name] = value or ""
            if name not in _HTML_ATTRS:
                self.problems.append(
                    f"{self.rel}: atribut HTML terlarang {name}")
            squashed = re.sub(r"[\x00-\x20]+", "",
                              value or "").lower()
            if squashed.startswith(("javascript:", "vbscript:",
                                    "data:text/html")):
                self.problems.append(
                    f"{self.rel}: URI skrip HTML terlarang {name}")
        if "id" in values:
            self.ids.append(values["id"])
        # src hanya script sendiri; href hanya link css sendiri;
        # type hanya input/button dengan nilai allowlist di bawah.
        if "src" in values and tag != "script":
            self.problems.append(
                f"{self.rel}: src hanya pada script, bukan <{tag}>")
        if "href" in values and tag != "link":
            self.problems.append(
                f"{self.rel}: href hanya pada link, bukan <{tag}>")
        if "type" in values and tag not in ("input", "button"):
            self.problems.append(
                f"{self.rel}: type hanya input/button, bukan <{tag}>")
        if tag == "input":
            if values.get("type") not in ("email", "password", "text"):
                self.problems.append(
                    f"{self.rel}: type input di luar allowlist "
                    f"{values.get('type')!r}")
            self.input_types[values.get("id", "")] = values.get("type", "")
        if tag == "button":
            if values.get("type") not in ("submit", "button"):
                self.problems.append(
                    f"{self.rel}: type button di luar allowlist "
                    f"{values.get('type')!r}")
            self.button_types[values.get("id", "")] = values.get("type", "")
        if tag == "meta":
            if set(values) == {"charset"} and values["charset"] == "utf-8":
                self.meta_kinds.append("charset")
            elif set(values) == {"name", "content"} and \
                    values["name"] in ("viewport", "robots", "referrer"):
                expected = {
                    "viewport": "width=device-width, initial-scale=1",
                    "robots": "noindex, nofollow",
                    "referrer": "no-referrer",
                }[values["name"]]
                if values["content"] != expected:
                    self.problems.append(
                        f"{self.rel}: meta {values['name']} content "
                        f"harus persis {expected!r}")
                self.meta_kinds.append(values["name"])
            elif set(values) == {"http-equiv", "content"} and \
                    values["http-equiv"] == "Content-Security-Policy":
                if values["content"] != ADMIN_CSP.replace(
                        "; frame-ancestors 'none'", ""):
                    self.problems.append(
                        f"{self.rel}: meta CSP content harus utuh persis")
                self.meta_kinds.append("csp")
            else:
                self.problems.append(
                    f"{self.rel}: meta di luar allowlist persis {values}")
                self.meta_kinds.append("lain")
        if tag == "link":
            self.link_count += 1
            if values != {"rel": "stylesheet",
                          "href": "/admin/admin.css"}:
                self.problems.append(
                    f"{self.rel}: link harus rel/href css sendiri persis")
        if tag == "script":
            self.script_count += 1
            if values.get("src") != "/admin/admin.js":
                self.problems.append(
                    f"{self.rel}: script src harus js sendiri")
        if tag in ("a", "form") and any(
                k in values for k in ("href", "action", "formaction")):
            self.problems.append(f"{self.rel}: tautan/aksi HTML terlarang")

    def handle_starttag(self, tag, attrs):
        self._tag(tag, attrs)

    def handle_startendtag(self, tag, attrs):
        self._tag(tag, attrs)


def main() -> int:
    problems = []
    texts = {}
    # Pindai direktori: allowlist file+direktori persis, ekstra = gagal.
    # Satu-satunya pengecualian: pyc nama persis hasil test, dan
    # byte-nya dipindai pola secret. Pyc nama lain/tempat lain,
    # symlink di mana pun = gagal.
    expected_dirs = {"admin", "admin/en", "api", "api/admin", "sql",
                     "tests", "tests/__pycache__"}
    found = set()
    for path in ROOT.rglob("*"):
        rel = path.relative_to(ROOT).as_posix()
        if path.is_symlink():
            problems.append(f"symlink terlarang di paket: {rel}")
            continue
        if path.is_dir():
            if rel not in expected_dirs:
                problems.append(f"direktori ekstra di luar allowlist: {rel}")
            continue
        if rel == "tests/__pycache__/test_checker_mutations.cpython-312.pyc":
            data = path.read_bytes()
            # Pandangan byte mentah, sesudah NUL dibuang, dan hasil
            # decode UTF-16LE/BE: secret tersisip NUL/UTF-16 di pyc
            # setara bentuk polosnya dan tetap gagal.
            views = [data.decode("utf-8", "ignore"),
                     data.replace(b"\x00", b"").decode("utf-8", "ignore"),
                     data.decode("utf-16-le", "ignore"),
                     data.decode("utf-16-be", "ignore"),
                     data.replace(b"\x00", b"").decode(
                         "utf-16-le", "ignore"),
                     data.replace(b"\x00", b"").decode(
                         "utf-16-be", "ignore")]
            views += [_nfkd_strip(view) for view in views]
            for pattern in SECRET_VALUE_PATTERNS:
                if any(re.search(pattern, view) for view in views):
                    problems.append(
                        f"{rel}: byte pyc memuat pola secret {pattern!r}")
            continue
        if path.is_file():
            found.add(rel)
    for rel in sorted(found - EXPECTED_FILES):
        problems.append(f"file ekstra di luar allowlist: {rel}")
    for rel in sorted(EXPECTED_FILES - found):
        problems.append(f"file hilang: {rel}")
    for rel in sorted(EXPECTED_FILES - {"check_admin.py"}):
        path = ROOT / rel
        if path.is_file():
            texts[rel] = path.read_text(encoding="utf-8")

    def need(rel, needle, why):
        if needle not in texts.get(rel, ""):
            problems.append(f"{rel}: {why} (tidak ada {needle!r})")

    def forbid(rel, pattern, why):
        if re.search(pattern, texts.get(rel, ""), re.IGNORECASE):
            problems.append(f"{rel}: {why} (pola {pattern!r})")

    def forbid_text(rel, text, pattern, why):
        if re.search(pattern, text, re.IGNORECASE):
            problems.append(f"{rel}: {why} (pola {pattern!r})")

    # Pola secret dipindai di SEMUA file paket kecuali checker ini
    # (yang memuat polanya sendiri), termasuk README dan tests.
    for rel in sorted(EXPECTED_FILES - {"check_admin.py"}):
        text = texts.get(rel, "")
        if rel == "tests/test_admin.mjs":
            for fake, expected_count in FAKE_FIXTURE_COUNTS.items():
                bounded = (r"(?<![A-Za-z0-9_-])" + re.escape(fake) +
                           r"(?![A-Za-z0-9_-])")
                if len(re.findall(bounded, text)) != expected_count:
                    problems.append(
                        f"{rel}: fixture {fake} harus token persis "
                        f"x{expected_count}, bukan prefix/salinan ekstra")
                text = re.sub(bounded, "", text)
        view = _nfkd_strip(text)
        for pattern in SECRET_VALUE_PATTERNS:
            forbid_text(rel, text, pattern, "nilai secret terlarang di paket")
            if view != text:
                forbid_text(rel, view, pattern,
                            "nilai secret NFKD terlarang di paket")
    for rel in DEPLOYABLE:
        deployable_view = _nfkd_strip(texts.get(rel, ""))
        for pattern in ANALYTICS_PATTERNS:
            forbid(rel, pattern, "analytics terlarang di rute admin")
            if deployable_view != texts.get(rel, ""):
                forbid_text(rel, deployable_view, pattern,
                            "analytics NFKD terlarang di rute admin")
        # Skema http(s) apa pun dengan isi sesudah titik dua adalah
        # URL eksternal: userinfo (example@host), backslash, dan
        # host tanpa TLD tidak lagi lolos pengecualian example.
        # String persis 'https:'/'http:' (cek protokol) tetap sah.
        forbid(rel, r"https?:(?![\s'\"])", "URL eksternal terlarang")
        forbid(rel, r"localStorage|sessionStorage|document\.cookie",
               "storage/cookie browser terlarang")
    for rel in BROWSER_FILES:
        forbid(rel, r"SUPABASE_SECRET|sb_secret|service_role|admin_users|admin_audit_log",
               "nama secret/tabel admin terlarang di file browser")
        forbid(rel, r"access_token|refresh_token",
               "token terlarang di file browser")
        forbid(rel, r"sb_", "fragmen kunci sb_ terlarang di browser")

    # CSS: @import/url() (dan image-set/expression/behavior)
    # terlarang dalam bentuk escape/komentar/spasi/kapital apa pun.
    css_text = texts.get("admin/admin.css", "")
    css_norm = re.sub(r"/\*.*?\*/", "", css_text, flags=re.DOTALL)
    css_norm = re.sub(
        r"\\([0-9a-fA-F]{1,6})\s?",
        lambda m: chr(int(m.group(1), 16)), css_norm)
    css_norm = re.sub(r"\\(.)", r"\1", css_norm, flags=re.DOTALL)
    css_norm = _squash_view(css_norm).lower()
    for needle in ("@import", "url(", "image-set(", "expression(",
                   "behavior:", "-moz-binding", "javascript:",
                   "vbscript:"):
        if needle in css_norm:
            problems.append(
                f"admin/admin.css: CSS terlarang {needle!r}")

    # JS dinormalisasi dulu, lalu env/sink/eval/alias dicek di atas
    # token: bentuk bracket/konkatenasi/escape/komentar/kurung setara
    # bentuk polos. Pandangan terlipat juga dipindai pola secret
    # (konkatenasi sb_+secret_ di browser dan sejenisnya).
    js_modes = {"admin/admin.js": "browser", "api/admin/_lib.js": "lib"}
    js_modes.update({rel: "route" for rel in ROUTE_HANDLERS})
    # M2: pandangan terlipat (konkatenasi/template/escape sudah
    # menjadi bentuk polos) dipindai bukan hanya pola secret, juga
    # URL eksternal, analytics, cookie/storage, dan script-src:
    # 'https://'+host, 'gt'+'ag', 'document.'+'cookie',
    # '<scr'+'ipt src=', createElement('scr'+'ipt'), el['sr'+'c']=,
    # setAttribute('sr'+'c', ...) semua setara bentuk polosnya.
    folded_patterns = (
        [(pattern, "nilai secret konkatenasi terlarang")
         for pattern in SECRET_VALUE_PATTERNS]
        + [(pattern, "analytics konkatenasi terlarang")
           for pattern in ANALYTICS_PATTERNS]
        + [(r"https?:[/\\]{2,}", "URL eksternal konkatenasi terlarang"),
           (r"[\'\"][/\\]{2,}[A-Za-z0-9.-]+\.[A-Za-z]{2,}",
            "URL eksternal protocol-relative konkatenasi terlarang"),
           (r"document\.cookie|localStorage|sessionStorage",
            "cookie/storage konkatenasi terlarang"),
           (r"<script[^>]*src\s*=", "script-src konkatenasi terlarang"),
           (r"createElement\([\'\"]script[\'\"]\)",
            "script-src createElement konkatenasi terlarang"),
           (r"\.src\s*=", "script-src assignment .src terlarang"),
           (r"setAttribute\([\'\"]src[\'\"]",
            "script-src setAttribute src terlarang"),
           (r"script-src", "script-src konkatenasi terlarang")])
    for rel, mode in sorted(js_modes.items()):
        folded_text, strings_text = check_js_normalized(
            rel, texts.get(rel, ""), mode, problems)
        # Pandangan kedua tanpa spasi/kontrol/invisible: bentuk
        # 'https ://', 'gt ag', '<script src =' setara polosnya.
        squashed_text = _squash_view(folded_text)
        squashed_strings = _squash_view(strings_text)
        for pattern, why in folded_patterns:
            views = [folded_text, squashed_text]
            if why != "nilai secret konkatenasi terlarang":
                views += [strings_text, squashed_strings]
            if any(re.search(pattern, view, re.IGNORECASE)
                   for view in views):
                problems.append(f"{rel}: {why} (pola {pattern!r})")
        # Pandangan terlipat saja: skema berisi host apa pun
        # (https:evil, https:localhost:8080, https:user@host)
        # terlarang; string persis "https:" tetap sah karena
        # sesudah titik dua adalah kutip penutup render.
        if re.search(r"https?:(?![\"\'\s])", folded_text,
                     re.IGNORECASE) or re.search(
                r"https?:(?![\"\'\s])", squashed_text,
                re.IGNORECASE):
            problems.append(
                f"{rel}: URL eksternal skema-host konkatenasi "
                "terlarang")
        # Fragmen join di rangkaian string: cookie, protocol-
        # relative ber-TLD/IP/userinfo/backslash, skema-host.
        # Protocol-relative tanpa TLD bentuk string tunggal/
        # konkatenasi/template sudah gagal di token string dan
        # array-join literal; rangkaian string polos tidak dipakai
        # untuk itu karena path sah '/factors/'+id+'/challenge'
        # membentuk '//challenge' semu antar-string.
        for pattern, why in (
                (r"document\.?cookie",
                 "cookie/storage konkatenasi terlarang"),
                (r"[/\\]{2,}[A-Za-z0-9.-]+\.[A-Za-z]{2,}",
                 "URL eksternal protocol-relative konkatenasi "
                 "terlarang"),
                (r"[/\\]{2,}(?:[0-9]{1,3}\.){3}[0-9]{1,3}",
                 "URL eksternal protocol-relative IP konkatenasi "
                 "terlarang"),
                (r"[/\\]{2,}[^\s/@:]*:[^\s/@]*@",
                 "URL kredensial protocol-relative konkatenasi "
                 "terlarang"),
                (r"[/\\]{2,}[^\s/@]+@",
                 "URL userinfo protocol-relative konkatenasi "
                 "terlarang"),
                (r"(?:\\\\|\\/|/\\)[A-Za-z0-9]",
                 "URL eksternal backslash konkatenasi terlarang"),
                # Pengecualian rangkaian string sah cek protokol:
                 # 'https:'+'http:'+'localhost'+'127.0.0.1'.
                (r"https?:(?!https?:|http:|localhost[0-9])"
                 r"(?:[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+"
                 r"|[A-Za-z0-9-]+@|[A-Za-z0-9-]+[/\\]"
                 r"|[A-Za-z0-9-]+:[0-9])",
                 "URL eksternal skema-host konkatenasi terlarang")):
            if re.search(pattern, strings_text, re.IGNORECASE) or \
                    re.search(pattern, squashed_strings,
                              re.IGNORECASE):
                problems.append(f"{rel}: {why} (pola {pattern!r})")
    # Isi route delegasi persis: tidak ada logika tambahan di route.
    for rel, handler in sorted(ROUTE_HANDLERS.items()):
        expected = (f"'use strict';\nconst {{ {handler} }} = "
                    f"require('./_lib');\nmodule.exports = (req, res) => "
                    f"{handler}(req, res);\n")
        if texts.get(rel, "") != expected:
            problems.append(f"{rel}: isi route delegasi harus persis {handler}")

    for rel, lang in [("admin/index.html", "id"), ("admin/en/index.html", "en")]:
        need(rel, f'<html lang="{lang}">', "lang halaman")
        need(rel, 'name="robots" content="noindex', "noindex wajib")
        need(rel, 'name="referrer" content="no-referrer"', "no-referrer wajib")
        need(rel, "default-src 'none'", "CSP ketat wajib")
        need(rel, "script-src 'self'", "CSP script-src self wajib")
        need(rel, 'content="' + ADMIN_CSP.replace(
            "; frame-ancestors 'none'", "") + '"',
            "meta CSP halaman harus utuh persis")
        need(rel, '<script src="/admin/admin.js" defer></script>',
             "hanya skrip sendiri")
        need(rel, 'id="login-submit" type="submit"', "tombol login ber-id wajib")
        need(rel, 'id="mfa-submit" type="submit"', "tombol MFA ber-id wajib")
        need(rel, 'pattern="[0-9]{6}"', "pattern kode MFA 6 digit wajib")
        forbid(rel, r"<script(?![^>]*src=)", "skrip inline terlarang")
        # Tag script persis satu-satunya yang diizinkan: tag tambahan/
        # atribut tambahan/urutan atribut lain/kutip lain = gagal.
        script_tags = re.findall(r"<script\b[^>]*>", texts.get(rel, ""),
                                 re.IGNORECASE)
        if script_tags != ['<script src="/admin/admin.js" defer>']:
            problems.append(
                f"{rel}: tag script harus persis satu yang diizinkan, "
                f"dapat {script_tags}")
        if texts.get(rel, "").lower().count("</script>") != 1:
            problems.append(f"{rel}: penutup script harus tepat satu")
        audit = _HtmlAudit(rel, problems)
        audit.feed(texts.get(rel, ""))
        audit.close()
        audit.finish()
        raw_html = re.sub(r"[\x00-\x20]+", "",
                          html.unescape(texts.get(rel, ""))).lower()
        for needle in ("javascript:", "vbscript:", "srcdoc", "<svg",
                       "<iframe", "<base", "<object", "<embed",
                       "<math", "http-equiv=\"refresh\"",
                       "http-equiv='refresh'", "http-equiv=refresh"):
            if needle in raw_html:
                problems.append(f"{rel}: HTML terlarang {needle!r}")
        forbid(rel, r"<style", "style inline terlarang")
        forbid(rel, r"\son\w+=", "handler inline terlarang")
        # C1 read-only: tidak ada kontrol mutasi di UI.
        forbid(rel, r"ban|unban|hapus user|delete user|impersonat",
               "kontrol mutasi C2 terlarang di C1")

    js = texts.get("admin/admin.js", "")
    need("admin/admin.js", "textContent", "data tampil via textContent")
    # Bersihkan DOM/password/kode MFA sesudah logout/gagal/bukan-ready.
    for needle, why in [
        ("el('password').value = '';", "password wajib dibersihkan client"),
        ("el('mfa-code').value = '';", "kode MFA wajib dibersihkan client"),
        ("el('email').value = '';", "email wajib dibersihkan sesudah logout"),
        ("'overview', 'users-body', 'profiles-body', 'pairings-body'",
         "DOM data wajib dibersihkan client"),
        ("'audit-body'].forEach(clearNode)", "DOM audit wajib dibersihkan"),
    ]:
        need("admin/admin.js", needle, why)
    if js.count("clearSensitive();") < 6:
        problems.append("admin/admin.js: clearSensitive wajib di semua jalur gagal/logout")
    # Email ikut dibersihkan: login sukses+gagal, MFA sukses+gagal,
    # logout sukses+gagal = 6 pemanggilan clearAllClient.
    if js.count("clearAllClient();") < 6:
        problems.append("admin/admin.js: clearAllClient (email) wajib di login/MFA/logout sukses+gagal")
    # Busy MFA wajib dilepas sebelum refreshStage: loadData() di
    # dalamnya no-op bila busy masih true (data tidak pernah termuat).
    need("admin/admin.js",
         "setBusy(false);\n          return refreshStage();",
         "busy MFA wajib dilepas sebelum refreshStage/loadData")
    for path in ("/api/admin/login", "/api/admin/mfa", "/api/admin/logout",
                 "/api/admin/session", "/api/admin/overview",
                 "/api/admin/users", "/api/admin/pairings", "/api/admin/audit"):
        if js.count(path) != 1:
            problems.append(f"admin/admin.js: panggilan {path} harus tepat 1")

    lib = "api/admin/_lib.js"
    for needle, why in [
        ("originOk(req)", "cek Origin wajib"),
        ("sec-fetch-site", "cek Sec-Fetch-Site wajib"),
        ("'/auth/v1/user'", "validasi getUser server-side wajib"),
        ("claims.aal !== 'aal2'", "gate aal2 wajib"),
        ("verifiedTotpFactor(user)", "faktor TOTP terverifikasi wajib"),
        ("'/rest/v1/admin_users?select=user_id&user_id=eq.'",
         "cek allowlist admin_users wajib"),
        ("apikey: cfg.key, Authorization: 'Bearer ' + token",
         "allowlist wajib memakai JWT user sendiri"),
        ("SUPABASE_SECRET_KEY", "env secret server wajib"),
        ("NEXT_PUBLIC_SUPABASE_URL", "env publik URL wajib"),
        ("NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY", "env publik publishable wajib"),
        ("sb_publishable_", "hanya publishable key diterima di nama publik"),
        ("if (!secret.startsWith('sb_secret_') || secret.length <= 20) return null;",
         "secret wajib ada + hanya bentuk sb_secret_ (absen = 503)"),
        ("normalizedName.startsWith('NEXT_PUBLIC_')",
         "semua NEXT_PUBLIC_* wajib dipindai secret-shaped"),
        ("const normalizedName = normalizedForScan(name);",
         "nama NEXT_PUBLIC wajib dinormalisasi NFKD/invisible"),
        ("if (normalizedName !== name) return null;",
         "nama NEXT_PUBLIC menyamar fullwidth/spasi/invisible wajib ditolak"),
        (r"const INVISIBLE_CHAR_RE = /(?:[\s\u0000-\u001f"
         r"\u007f-\u009f\u00ad\u034f\u061c\u115f\u1160"
         r"\u17b4\u17b5\u180b-\u180f\u200b-\u200f\u2028"
         r"\u2029\u202a-\u202e\u2060-\u206f\u2800\u3164"
         r"\ufe00-\ufe0f\ufeff\uffa0\ufff0-\ufff8"
         r"\u{e0001}\u{e0020}-\u{e007f}\u{e0100}-\u{e01ef}]"
         r"|\p{Mn}|\p{Me}|\p{Cf})/gu;",
         "daftar spasi/invisible luas + Mn/Me/Cf wajib persis"),
        ("return value.normalize('NFKD').replace(INVISIBLE_CHAR_RE, '');",
         "normalisasi NFKD sebelum strip Mn/Me/Cf + buang "
         "spasi/invisible wajib (NFKC menyusun ulang precomposed)"),
        ("const normalizedValue = normalizedForScan(value);",
         "nilai NEXT_PUBLIC wajib dinormalisasi sebelum dipindai"),
        (r"if (/\s/.test(value)) return null;",
         "spasi nilai publik apa pun wajib ditolak"),


        ("const SECRET_SHAPED_VALUE_RE = /" +
         "|".join(SECRET_VALUE_PATTERNS) + "/i;",
         "daftar pola secret runtime persis + case-insensitive "
         "(SK_LIVE dan sejenisnya) wajib"),
        ("const SECRET_SHAPED_NAME_RE = /(SECRET|SERVICE[_-]?ROLE|"
         "PRIVATE|PASSWORD|PASSWD|TOKEN|CREDENTIAL|ENCRYPTION|"
         "API[_-]?KEY|AUTH|KEY|DSN|WEBHOOK|SIGNING|JWT|SESSION|"
         "BEARER|PWD|PASS|CERT|SALT|SEED|SERVICE|ACCESS|ADMIN|"
         "CONNECTION|DB[_-]?URL|BOT|MASTER)/i;",
         "nama NEXT_PUBLIC secret-shaped harus persis daftar penuh"),
        ("normalizedName.endsWith('_PUBLISHABLE_KEY')",
         "pengecualian KEY hanya akhiran _PUBLISHABLE_KEY persis"),
        ("SECRET_SHAPED_NAME_RE.test(nameForCheck)",
         "nama NEXT_PUBLIC wajib dipindai sesudah pengecualian KEY"),
        ("CONTROL_CHAR_RE.test(name)",
         "nama env berkontrol/bidi/ZWSP wajib ditolak"),
        ("CONTROL_CHAR_RE.test(value)",
         "nilai NEXT_PUBLIC berkontrol/bidi/ZWSP wajib ditolak"),
        ("const isPublishable = name === "
         "'NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY' &&",
         "pengecualian publishable hanya nama persis"),
        ("if (!isPublishable && "
         "SECRET_SHAPED_VALUE_RE.test(normalizedValue)) {",
         "nilai NEXT_PUBLIC secret-shaped ternormalisasi wajib ditolak"),
        ("sk_live_", "nilai NEXT_PUBLIC sk_live_ wajib ditolak"),
        ("sk-proj-", "nilai NEXT_PUBLIC sk-proj- wajib ditolak"),
        ("sk-ant-", "nilai NEXT_PUBLIC sk-ant- wajib ditolak"),
        ("sbp_[A-Za-z0-9]{4,}", "nilai NEXT_PUBLIC sbp_ wajib ditolak"),
        ("SERVICE[_-]?ROLE|PRIVATE|PASSWORD|PASSWD|TOKEN",
         "nama NEXT_PUBLIC PRIVATE/TOKEN wajib ditolak"),
        ("CREDENTIAL|ENCRYPTION|API[_-]?KEY|AUTH",
         "nama NEXT_PUBLIC CREDENTIAL/ENCRYPTION/API_KEY/AUTH wajib ditolak"),
        (r"const CONTROL_CHAR_RE = /[\u0000-\u001f\u007f-\u009f"
         r"\u00ad\u200b-\u200f\u202a-\u202e\u2060\u2066-\u2069"
         r"\ufeff\ufff0-\ufff8\u{e0001}\u{e0020}-\u{e007f}"
         r"\u{e0100}-\u{e01ef}]/u;",
         "kontrol C0/C1/bidi/ZWSP/tag/variation URL/kunci "
         "wajib ditolak"),
        ("value === secret || normalizedValue === secret",
         "nilai publik sama dengan secret wajib ditolak"),
        ("normalizedForScan(url) !== url || "
         "normalizedForScan(key) !== key ||",
         "fullwidth/invisible URL/kunci wajib ditolak"),
        ("normalizedForScan(secret) !== secret",
         "fullwidth/invisible secret wajib ditolak"),
        ("e.VERCEL_ENV !== 'production'",
         "fail-closed kecuali VERCEL_ENV=production wajib"),
        ("e.HUTATSU_ADMIN_ALLOW_NONPROD === '1'",
         "flag probe nonprod eksplisit wajib"),
        (r"/\s/.test(url) || /\s/.test(key) || /\s/.test(secret)",
         "whitespace URL/kedua kunci wajib ditolak"),
        ("HttpOnly; Secure; SameSite=Strict", "cookie sesi httpOnly Strict wajib"),
        ("const AUDIT_DENIED_UNAUTH_MAX_PER_IP = 5;",
         "bucket audit denied unauth lebih ketat wajib"),
        ("admin-audit-denied-unauth-ip:",
         "bucket audit denied unauth terpisah wajib"),
        ("const AUDIT_DENIED_AUTH_MAX = 5;",
         "bucket audit denied terautentikasi ketat wajib"),
        ("admin-audit-denied-auth-user:",
         "bucket audit denied auth per user wajib"),
        ("admin-audit-denied-auth-ip:",
         "bucket audit denied auth per IP wajib"),
        ("admin-logout-ip:", "rate limit logout wajib"),
        ("action: 'logout'", "audit logout wajib"),
        ("bucket.hits.length < bucket.max",
         "eviction hanya bucket tidak terkunci wajib"),
        ("if (!makeRateRoom(now)) return true;",
         "cap bucket keras fail-closed 429 wajib"),
        ("'Cache-Control', 'no-store'", "header no-store wajib"),
        ("'Referrer-Policy', 'no-referrer'", "header no-referrer wajib"),
        ("frame-ancestors 'none'", "frame-ancestors none wajib"),
        ("'/rest/v1/admin_audit_log'", "audit log wajib"),
        ("action: 'denied'", "audit denied wajib"),
        ("createHmac('sha256', cfg.secret)", "IP wajib di-HMAC, bukan mentah"),
        ("maskEmail(u && u.email)", "email wajib termasking"),
        ("maskUuid(u && u.id)", "UUID user wajib termasking"),
        ("maskName(p && p.display_name)", "nama profil wajib termasking"),
        ("select=id,status,device_name,app_user_id,created_at,expires_at",
         "pairing kolom eksplisit tanpa secret wajib"),
        ("select=id,display_name,created_at", "profil kolom eksplisit wajib"),
        ("'/auth/v1/logout?scope=local'", "logout wajib scope=local"),
        ("'/challenge'", "MFA challenge wajib"),
        ("'/verify'", "MFA verify wajib"),
        ("nextClaims.aal !== 'aal2'", "token sesudah MFA wajib benar aal2"),
        ("DATA_MAX_PER_USER", "rate limit data per user wajib"),
        ("DATA_MAX_PER_IP", "rate limit data per IP wajib"),
        ("MFA_MAX_PER_USER", "rate limit MFA per user wajib"),
        ("429", "rate limit 429 wajib"),
        ("503", "fail-closed 503 wajib"),
        ("makeRateRoom(now)", "eviction bucket kedaluwarsa/tidak terkunci wajib"),
        ("const claims = JSON.parse(Buffer.from(payload, 'base64')"
         ".toString('utf8'));",
         "Buffer hanya decode JWT persis wajib"),
        ("if (typeof req.setEncoding === 'function') "
         "req.setEncoding('utf8');",
         "readBody tanpa Buffer via setEncoding wajib"),
        (r"\u202a-\u202e", "sanitasi bidi wajib"),
    ]:
        need(lib, needle, why)
    for pattern in PAIRING_SECRET_COLUMNS:
        # Komentar larangan di kepala file menyebut nama kolom; yang
        # dilarang adalah pemakaian di query/kode. Cek baris select saja.
        for line in texts.get(lib, "").splitlines():
            if "select=" in line and re.search(pattern, line):
                problems.append(f"{lib}: kolom secret pairing di-select ({pattern!r})")
    forbid(lib, r"select=\*", "select * terlarang")
    forbid(lib, r"console\.", "log buatan sendiri terlarang")
    forbid(lib, r"method: '(PUT|PATCH|DELETE)'",
           "mutasi upstream terlarang di C1 read-only")
    forbid(lib, r"/auth/v1/admin/users/[^']*ban|ban_duration",
           "mutasi ban C2 terlarang di C1")
    # Env hanya allowlist persis: klasifikasi token ternormalisasi
    # di check_js_normalized (dot/bracket/(e).X/escape/alias/spread/
    # destructure/Object/JSON/Reflect bentuk apa pun).
    need(lib, "net.isIP(first)", "validasi IP header wajib ketat")
    forbid(lib, r"SameSite=Lax", "SameSite=Lax terlarang, wajib Strict")
    # Urutan header IP: platform Vercel, lalu x-real-ip, baru xff.
    ip_at = texts.get(lib, "").find("function clientIp")
    ip_order = [texts.get(lib, "").find(name, ip_at) for name in
                ("x-vercel-forwarded-for", "x-real-ip", "x-forwarded-for")]
    if not (ip_at >= 0 and 0 <= ip_order[0] < ip_order[1] < ip_order[2]):
        problems.append(f"{lib}: clientIp wajib dahulukan x-vercel/x-real-ip")
    lib_text = texts.get(lib, "")
    # Urutan gate di adminGate: getUser -> aal2 -> allowlist.
    gate_at = lib_text.find("async function adminGate")
    order = [lib_text.find("getUser(cfg, token", gate_at),
             lib_text.find("claims.aal !== 'aal2'", gate_at),
             lib_text.find("/rest/v1/admin_users", gate_at)]
    if not (gate_at >= 0 and order[0] >= 0 and order[0] < order[1] < order[2]):
        problems.append(f"{lib}: urutan gate harus getUser -> aal2 -> allowlist")
    # Secret dipakai membaca data hanya di secretGet/secretCount, yang
    # dipanggil sesudah gate di makeDataHandler.
    handler_at = lib_text.find("function makeDataHandler")
    if not (0 <= lib_text.find("adminGate(cfg, sessionToken(req)", handler_at)
            < lib_text.find("load(cfg, fetchImpl, page)", handler_at)):
        problems.append(f"{lib}: gate harus mendahului pembacaan data")
    if not (0 <= lib_text.find("writeAudit(cfg, fetchImpl, req", handler_at)
            < lib_text.find("load(cfg, fetchImpl, page)", handler_at)):
        problems.append(f"{lib}: audit harus mendahului pemberian data")
    # Rate limit IP sebelum gate di endpoint data.
    if not (0 <= lib_text.find("rateLimited('admin-data-ip:'", handler_at)
            < lib_text.find("adminGate(cfg, sessionToken(req)", handler_at)):
        problems.append(f"{lib}: rate limit IP data harus sebelum gate")
    # Allowlist spesifik di adminGate: JWT user, secret tidak muncul di
    # segmen panggilan allowlist (needle global bisa dipenuhi getUser).
    allow_at = lib_text.find("/rest/v1/admin_users", gate_at)
    allow_segment = lib_text[allow_at:allow_at + 400] if allow_at >= 0 else ""
    if "apikey: cfg.key" not in allow_segment or "cfg.secret" in allow_segment:
        problems.append(f"{lib}: allowlist wajib JWT user sendiri, bukan secret")
    # Audit denied di semua jalur: login, mfa (3), gate data = 5.
    if lib_text.count("action: 'denied'") < 5:
        problems.append(f"{lib}: audit denied wajib di login/mfa/gate data")
    # Denied terautentikasi (MFA x3 + gate data) wajib lewat bucket
    # ketat writeAuthDeniedAudit, bukan writeAudit langsung.
    if lib_text.count("writeAuthDeniedAudit(cfg") < 5:
        problems.append(
            f"{lib}: writeAuthDeniedAudit wajib di MFA x3 + gate data")
    if re.search(r"writeAudit\(cfg, fetchImpl, req,\s*\{[^}]*"
                 r"action: 'denied'", lib_text):
        problems.append(
            f"{lib}: audit denied langsung tanpa bucket ketat terlarang")
    if lib_text.count("CONTROL_CHAR_RE.test(") != 5:
        problems.append(
            f"{lib}: cek karakter kontrol wajib di URL + kedua kunci")
    if lib_text.count("rateBuckets.clear()") != 1:
        problems.append(f"{lib}: rateBuckets.clear() hanya untuk _resetRate")
    if lib_text.count("if (!originOk(req))") < 3:
        problems.append(f"{lib}: cek Origin harus di login, mfa, logout")

    sql = "sql/20261218_admin_users_audit.sql"
    for needle, why in [
        ("create table if not exists public.admin_users", "tabel admin_users wajib"),
        ("create table if not exists public.admin_audit_log", "tabel audit wajib"),
        ("enable row level security", "RLS wajib"),
        ("as restrictive", "policy restrictive aal2 wajib"),
        ("auth.jwt()->>'aal') = 'aal2'", "RLS aal2 wajib"),
        ("user_id = (select auth.uid())", "select baris sendiri wajib"),
        ("revoke all on public.admin_audit_log from anon, authenticated",
         "audit nol grant klien wajib"),
        ("revoke update, delete, truncate on public.admin_audit_log from service_role",
         "audit insert-only wajib"),
        ("grant insert, select on public.admin_audit_log to service_role",
         "grant audit server wajib"),
        ("GERBANG CUTOVER", "gerbang cutover SQL wajib dinyatakan"),
        ("'login', 'mfa_verify', 'logout',", "aksi audit logout wajib di SQL"),
    ]:
        need(sql, needle, why)
    if texts.get(sql, "").count("enable row level security") < 2:
        problems.append(f"{sql}: RLS wajib di kedua tabel")
    forbid(sql, r"create policy[^;]*for (insert|update|delete|all) to (anon|authenticated)",
           "policy tulis klien terlarang")
    forbid(sql, r"using \(true\)", "policy terbuka terlarang")
    forbid(sql, r"disable\s+row\s+level\s+security",
           "mematikan RLS terlarang")
    # Allowlist statement persis utuh: tambahan/ubahan/hilangan apa
    # pun = gagal. Komentar SQL dibuang dulu agar contoh manual di
    # komentar tidak terhitung; komentar blok tidak dibuang sehingga
    # statement berkomentar blok pun tidak cocok allowlist.
    sql_code = "\n".join(
        line.split("--", 1)[0] for line in texts.get(sql, "").splitlines())
    statements = [" ".join(stmt.split()).lower()
                  for stmt in sql_code.split(";") if stmt.strip()]
    if statements != EXPECTED_SQL_STATEMENTS:
        problems.append(
            f"{sql}: statement harus persis allowlist "
            f"{len(EXPECTED_SQL_STATEMENTS)}, dapat {statements}")
    for stmt in statements:
        if re.match(r"(insert|update|delete|alter\s+policy|do|execute)\b",
                    stmt):
            problems.append(
                f"{sql}: statement terlarang di migrasi: {stmt[:80]}")

    # Header/CSP utuh persis per source: nilai dilemahkan, header
    # hilang/tambahan, source tambahan/duplikat semua gagal.
    try:
        headers = json.loads(texts.get("headers.vercel.json", "{}"))
        if set(headers) != {"_comment", "headers"}:
            problems.append("headers.vercel.json: kunci atas harus persis")
        sources = {}
        for entry in headers.get("headers", []):
            if set(entry) != {"source", "headers"}:
                problems.append("headers.vercel.json: entri harus source+headers")
                continue
            if entry["source"] in sources:
                problems.append(f"headers {entry['source']}: source duplikat")
            got = {}
            for item in entry["headers"]:
                if set(item) != {"key", "value"} or item["key"] in got:
                    problems.append(
                        f"headers {entry['source']}: header duplikat/cacat")
                got[item["key"]] = item["value"]
            sources[entry["source"]] = got
        if sources != EXPECTED_HEADERS:
            problems.append(
                f"headers.vercel.json: header/CSP harus utuh persis, "
                f"dapat {sources}")
    except (json.JSONDecodeError, KeyError, TypeError, AttributeError) as exc:
        problems.append(f"headers.vercel.json tidak valid: {exc}")
    need(lib, '"' + API_CSP + '"', "CSP respons API harus utuh persis")
    for rel in ("README.md", "admin/admin.js"):
        forbid(rel, r"SameSite=Lax", "SameSite=Lax terlarang, wajib Strict")
    # Caveat jujur wajib dinyatakan di README, bukan diklaim selesai.
    for needle, why in [
        ("VERCEL_ENV=production", "gerbang production wajib dinyatakan"),
        ("HUTATSU_ADMIN_ALLOW_NONPROD", "flag probe wajib dinyatakan"),
        ("belum terdistribusi", "rate limit belum terdistribusi wajib jujur"),
        ("SameSite=Strict", "cookie Strict wajib dinyatakan"),
    ]:
        need("README.md", needle, why)

    if problems:
        print("CHECK FAIL")
        for problem in problems:
            print("-", problem)
        return 1
    print("CHECK OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
