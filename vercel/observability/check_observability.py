#!/usr/bin/env python3
"""Checker stdlib paket observabilitas V6. Exit 1 bila ada pelanggaran.

Validasi guard bersifat perilaku + struktur, bukan substring komentar:
- pin sha256 analytics-guard.js: mutasi guard apa pun tanpa update
  pin gagal, termasuk di box tanpa node;
- probe perilaku WAJIB dijalankan via node bila node tersedia dan
  marker stdout harus persis PROBE OK (ekor yang mengakhiri proses
  lebih awal gagal karena marker hilang);
- parser statis ketat selalu berjalan (box tanpa node tetap aman):
  denylist dibaca dari array kode sesudah komentar dibuang, fungsi
  kunci wajib ada tepat sekali dengan pemeriksaan sebelum return
  publik, override/eval/dinamis ditolak.
- SEMUA file paket (ekstensi apa pun, termasuk tersembunyi) dipindai
  pola rahasia luas dan alias cookie/penyimpanan browser, termasuk
  varian UTF-16LE/BE, literal terkonkatenasi, dan alias ter-encode
  persen di dalam string literal.
- health.json: kunci duplikat ditolak, versi dibandingkan ke
  pubspec.yaml (root paket, induk, atau kakeknya; hilang = gagal).
"""
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import urllib.parse
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from make_health import validate  # noqa: E402

REQUIRED_DENY = [
    "/reset-password", "/confirm-email", "/pair", "/admin", "/api",
    "/auth", "/login", "/forgot-password", "/verify-email",
    "/tv-connect", "/open", "/settings",
]
REQUIRED_README = [
    "50.000", "custom event", "UTM",            # Web Analytics Hobby
    "10.000", "30 hari", "RES",                 # Speed Insights Hobby
    "3-6 data point", "sampling sekali",        # data point per kunjungan
    "100 GB", "1.000.000", "100/hari", "1 jam",  # transfer/CDN+function/deploy/logs
    "pause", "±30 hari", "resume", "7 hari",    # durasi pause/resume Hobby
    "non-komersial",                            # aturan Hobby
    "bukan anonim mutlak", "hash harian", "IP",  # privasi jujur
    "dashboard", "CSP", "privasi", "health.json",
    "Vercel Authentication", "noindex", "rollback", "auto-assign",
    "/download/", "bukan unduhan selesai", "Better Stack",
    "/auth", "/login", "/forgot-password", "/verify-email",
    "/tv-connect", "/open", "/settings", "localhost",
    ".vercelignore", "vercel/observability/",   # kecualikan paket dari deploy
    "Cache-Control", "s-maxage=60",             # contoh header health.json
    "pin sha256", "JS test hijau",              # update pin guard wajib teruji
]

# Pin perilaku guard: sha256 analytics-guard.js persis. Update pin
# HANYA bersamaan dengan perubahan guard yang JS test-nya hijau
# (perilaku terbukti saat pin dibuat; lihat README). Mutasi guard
# tanpa update pin = checker gagal, juga tanpa node.
_GUARD_SHA256_PIN = (
    "6e7f0ce6835337c3ab524164479bce61170e7fceeaf450aa39b4397cfe976d19")
# Pola rahasia luas. Ditulis terfragmentasi seperlunya supaya checker
# tidak menandai teks polanya sendiri saat memindai seluruh paket.
SECRET_PATTERNS = [
    ("jwt", re.compile(r"\bey" + r"J[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{5,}")),
    ("aws-access-key", re.compile(r"\b(?:AK|AS)IA[0-9A-Z]{16}\b")),
    ("supabase-key", re.compile(
        r"\bsb" + r"p_[A-Za-z0-9]{16,}"
        r"|\bsb_(?:secret|publishable)_[A-Za-z0-9_-]{16,}")),
    ("github-token", re.compile(
        r"\bgh[pousr]_[A-Za-z0-9]{20,}|\bgithub_pat_[A-Za-z0-9_]{20,}")),
    ("sk-key", re.compile(r"\bsk-(?:proj-)?[A-Za-z0-9_-]{20,}")),
    ("stripe-key", re.compile(r"\b[srp]k_(?:live|test)_[A-Za-z0-9]{16,}")),
    ("google-api-key", re.compile(r"\bAI" + r"za[0-9A-Za-z_-]{30,}")),
    ("slack-token", re.compile(r"\bxox[baprs]-[A-Za-z0-9-]{10,}")),
    ("bearer", re.compile(r"(?i)\bbear" + r"er\s+[A-Za-z0-9._~+/=-]{10,}")),
    ("private-key", re.compile(r"-----BEGIN (?:[A-Z]+ )?PRIV" + r"ATE KEY-----")),
    ("credential-assignment", re.compile(
        r"(?i)\b(?:" + "tok" + "en|sec" + "ret|pass" + "word|passwd|"
        + "api[_-]?key|access[_-]?tok" + "en|auth[_-]?tok" + "en|"
        + "client[_-]?sec" + "ret)"
        + r"\s*[:=]\s*(?:['\"`][^'\"`\s]{4,}['\"`]"
        + r"|[A-Za-z0-9._~+/=-]{8,})")),
    ("url-password", re.compile(r"https?://[^\s/:@]+:[^\s/@]{4,}@")),
]
def _frag(*parts):
    # Gabung saat runtime: konstanta bytecode tidak terlipat jadi
    # kata utuh yang akan ditandai pemindai paket sendiri.
    return "".join(parts)


_STORAGE_WORDS = [_frag("local", "Storage"), _frag("session", "Storage"),
                  _frag("indexed", "DB")]
STORAGE_PATTERNS = [
    re.compile(_frag(r"\.", "coo", r"kie\b")),
    re.compile(_frag(r"\[\s*['\"`]", "coo", r"kie['\"`]\s*\]")),
    re.compile(r"\b(?:" + "|".join(_STORAGE_WORDS) + r")\b"),
    re.compile(r"\[\s*['\"`](?:" + "|".join(_STORAGE_WORDS) + r")['\"`]\s*\]"),
    re.compile(r"\bnavigator\s*\.\s*storage\b"),
    re.compile(r"\bcaches\s*\.\s*(?:open|match|has)\b"),
]
VERSION_RE = re.compile(r"\A[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+\Z")
PUBSPEC_VERSION_RE = re.compile(r"^version:[ \t]*([^\s#]+)[ \t]*$", re.M)


def _object_no_duplicates(pairs):
    obj = {}
    for key, value in pairs:
        if key in obj:
            raise ValueError(f"kunci JSON duplikat dilarang: {key!r}")
        obj[key] = value
    return obj


def _find_pubspec(root):
    for cand in (root / "pubspec.yaml", root.parent / "pubspec.yaml",
                 root.parent.parent / "pubspec.yaml"):
        if cand.is_file():
            return cand
    return None


def _check_health(root, errors):
    health_path = root / "health.json"
    try:
        text = health_path.read_text(encoding="utf-8")
        payload = json.loads(text, object_pairs_hook=_object_no_duplicates)
    except (OSError, ValueError) as e:
        errors.append(f"health.json: {e}")
        return
    try:
        validate(payload)
    except ValueError as e:
        errors.append(f"health.json: {e}")
        return
    # Pemeriksaan mandiri (tidak hanya percaya make_health yang bisa
    # ikut termutasi): skema persis + versi ASCII.
    if set(payload) != {"status", "service", "version"}:
        errors.append("health.json: kunci harus persis status/service/version")
        return
    if payload.get("status") != "ok" or payload.get("service") != "hutatsu-web":
        errors.append("health.json: status/service tidak sah")
        return
    version = payload.get("version")
    if not isinstance(version, str) or not VERSION_RE.match(version):
        errors.append("health.json: version harus x.y.z+build ASCII")
        return
    pubspec = _find_pubspec(root)
    if pubspec is None:
        errors.append("pubspec.yaml tidak ditemukan di root/induk/kakek "
                      "paket; versi health tidak bisa diverifikasi")
        return
    try:
        pub_text = pubspec.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as e:
        errors.append(f"pubspec.yaml: {e}")
        return
    version_lines = re.findall(r"^version[ \t]*:", pub_text, re.M)
    if len(version_lines) > 1:
        errors.append("pubspec.yaml: baris version lebih dari satu "
                      f"({len(version_lines)}), harus tepat satu")
        return
    m = PUBSPEC_VERSION_RE.search(pub_text)
    if not m:
        errors.append("pubspec.yaml: baris version tidak ditemukan")
    elif m.group(1) != version:
        errors.append(f"health.json: versi basi {version} != "
                      f"pubspec.yaml {m.group(1)}")


def _strip_js_comments(code):
    """Buang komentar // dan /* */ sambil mempertahankan string."""
    out = []
    i = 0
    n = len(code)
    state = None  # None | quote char
    while i < n:
        ch = code[i]
        nxt = code[i + 1] if i + 1 < n else ""
        if state:
            out.append(ch)
            if ch == "\\" and i + 1 < n:
                out.append(code[i + 1])
                i += 2
                continue
            if ch == state:
                state = None
            i += 1
            continue
        if ch in ("'", '"', "`"):
            state = ch
            out.append(ch)
            i += 1
            continue
        if ch == "/" and nxt == "/":
            while i < n and code[i] != "\n":
                i += 1
            continue
        if ch == "/" and nxt == "*":
            i += 2
            while i + 1 < n and not (code[i] == "*" and code[i + 1] == "/"):
                if code[i] == "\n":
                    out.append("\n")
                i += 1
            i += 2
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def _function_body(code, name):
    m = re.search(r"\bfunction\s+" + re.escape(name) + r"\s*\(", code)
    if not m:
        return None
    start = code.find("{", m.end())
    if start == -1:
        return None
    depth = 0
    state = None
    i = start
    while i < len(code):
        ch = code[i]
        if state:
            if ch == "\\":
                i += 2
                continue
            if ch == state:
                state = None
        elif ch in ("'", '"', "`"):
            state = ch
        elif ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return code[start + 1:i]
        i += 1
    return None


# Token wajib per fungsi (di dalam badan fungsi, bukan komentar).
_REQUIRED_IN_FUNCTION = {
    "normalizePath": ["decodeURIComponent", "split(';')", "toLowerCase",
                      "'..'", "return null", "NFKC"],
    "isDeniedPath": ["normalizePath(", "DENY_SEGMENTS"],
    "isPreview": ["vercel.app", "isLocalHost(", "environment", "isPreview",
                  "truthySignal("],
    "isLocalHost": ["localhost", "isNonPublicIpv6(", "return true"],
    "isNoindexSignal": ["noindex", "none"],
    "clampSampleRate": ["isFinite", "return 0"],
    "shouldSample": ["isFinite", "clampSampleRate("],
    "decide": ["isDeniedPath(", "isPreview(", "isNoindexSignal(",
               "doNotTrack", "msDoNotTrack", "windowDoNotTrack",
               "globalPrivacyControl", "loadAnalytics: false",
               "loadAnalytics: true", "missing-path", "missing-hostname"],
    "robotsContents": ["querySelectorAll", "getAttribute", "googlebot"],
    "scriptAlreadyInDom": ["getElementById", "data-hutatsu-obs"],
    "loadInBrowser": ["robotsContents(", "hutatsu-obs-", "dataset",
                      "shouldSample(Math.random()", "msDoNotTrack",
                      "windowDoNotTrack", "data-hutatsu-obs",
                      "appendChild", "inject-failed"],
}
_GUARD_FUNCTIONS = sorted(_REQUIRED_IN_FUNCTION)


def _check_guard_static(guard, errors):
    """Parser statis ketat; mengembalikan True bila lolos."""
    before = len(errors)
    code = _strip_js_comments(guard)

    m = re.search(r"\bDENY_PATHS\s*=\s*\[([^\]]*)\]", code, re.S)
    if not m:
        errors.append("analytics-guard.js: array DENY_PATHS tidak ditemukan "
                      "di kode (komentar tidak dihitung)")
    else:
        found = re.findall(r"'([^']*)'|\"([^\"]*)\"", m.group(1))
        found = [a or b for a, b in found]
        if sorted(found) != sorted(REQUIRED_DENY) or len(found) != len(set(found)):
            errors.append(f"analytics-guard.js: DENY_PATHS harus persis "
                          f"{REQUIRED_DENY}, dapat {found}")

    for name in _GUARD_FUNCTIONS:
        count = len(re.findall(r"\bfunction\s+" + name + r"\s*\(", code))
        if count != 1:
            errors.append(f"analytics-guard.js: function {name} harus ada "
                          f"tepat sekali, dapat {count}")
            continue
        body = _function_body(code, name)
        if body is None:
            errors.append(f"analytics-guard.js: badan function {name} rusak")
            continue
        for needle in _REQUIRED_IN_FUNCTION[name]:
            if needle not in body:
                errors.append(f"analytics-guard.js: {name} kehilangan "
                              f"pemeriksaan {needle}")
        stripped = body.strip()
        if re.match(r"return\s+(?:true|null|undefined)\s*;", stripped):
            errors.append(f"analytics-guard.js: {name} return konstan "
                          "di awal (selalu-lolos ditolak)")

    decide_body = _function_body(code, "decide") or ""
    public_at = decide_body.find("loadAnalytics: true")
    for needle in ("missing-path", "isDeniedPath(", "isPreview(",
                   "isNoindexSignal(", "doNotTrack",
                   "globalPrivacyControl"):
        at = decide_body.find(needle)
        if at == -1 or (public_at != -1 and at > public_at):
            errors.append(f"analytics-guard.js: decide harus memeriksa "
                          f"{needle} sebelum return publik")

    for pat, label in [
        (r"\bif\s*\(\s*(?:false|0|null|undefined)\s*\)", "if(false)"),
        (r"\bwhile\s*\(\s*false\s*\)", "while(false)"),
        (r"\beval\b", "eval"),
        (r"\bFunction\b", "Function constructor"),
        (r"\bprocess\b", "process"),
        (r"\bconsole\b", "console"),
        (r"\bdelete\b", "delete"),
        (r"\bglobalThis\b", "globalThis"),
        (r"decodeURIComponent\s*\(\s*['\"`]",
         "decodeURIComponent dengan literal string"),
        (r"\brequire\s*\(", "require"),
        (r"\bimport\s*\(", "dynamic import"),
        (r"fromCharCode", "fromCharCode"),
        (r"\bReflect\s*\.", "Reflect"),
        (r"\.constructor\b", ".constructor"),
        (r"\[\s*['\"`][^'\"`]*['\"`]\s*\+", "akses properti konkatenasi"),
        (r"\[\s*`", "akses properti template literal"),
    ]:
        if re.search(pat, code):
            errors.append(f"analytics-guard.js: konstruksi terlarang {label}")
    for name in _GUARD_FUNCTIONS:
        if re.search(r"(?<![\w.])" + name + r"\s*=(?!=)", code):
            errors.append(f"analytics-guard.js: override {name} ditolak")
    # Ekspor awal tepat satu assignment; assignment sesudahnya
    # (termasuk module.exports.<nama> / exports.<nama>) ditolak.
    exports_assign = re.findall(
        r"\bmodule\s*\.\s*exports\b"
        r"(?:\s*\.\s*[A-Za-z_$][\w$]*|\s*\[[^\]]*\])?\s*=(?!=)", code)
    if len(exports_assign) != 1:
        errors.append("analytics-guard.js: assignment module.exports "
                      f"harus tepat sekali, dapat {len(exports_assign)}")
    if re.search(r"(?<![\w$.])exports\b"
                 r"(?:\s*\.\s*[A-Za-z_$][\w$]*|\s*\[[^\]]*\])?"
                 r"\s*=(?!=)", code):
        errors.append("analytics-guard.js: assignment exports ditolak")
    if re.search(r"\bObject\s*\.\s*(?:assign|defineProperty|"
                 r"defineProperties)\s*\(\s*(?:module|exports)\b", code):
        errors.append("analytics-guard.js: mutasi ekspor via Object "
                      "ditolak")
    if "data-sample-rate" in code:
        errors.append("analytics-guard.js: sampling ganda ditolak "
                      "(atribut sampling skrip tidak boleh dipakai; "
                      "undian guard saja)")
    return len(errors) == before


def _check_guard_pin(root, errors):
    try:
        data = (root / "analytics-guard.js").read_bytes()
    except OSError:
        return  # ketiadaan file sudah dilaporkan pemanggil
    actual = hashlib.sha256(data).hexdigest()
    if actual != _GUARD_SHA256_PIN:
        errors.append(
            "analytics-guard.js: pin sha256 tidak cocok "
            f"(pin {_GUARD_SHA256_PIN}, aktual {actual}); mutasi guard "
            "tanpa update pin ditolak")


_NODE_PROBE = r"""
'use strict';
const guard = require(process.argv[1]);
function fail(msg) { console.error('PROBE FAIL ' + msg); process.exit(1); }
const denyPaths = [
  '//reset-password', '/%72eset-password', '//admin', '/%61dmin',
  '/admin%2fusers', '//api/health', '/%61pi/health', '/pair%2fabc',
  '/reset-password.', '/reset-password;', '/reset-password;x=1',
  '/confirm-email', '/pair', '/pair/abc', '/admin', '/admin/users',
  '/api', '/api/health', '/auth', '/auth/callback', '/login',
  '/forgot-password', '/verify-email', '/tv-connect', '/tv-connect/x',
  '/open', '/open/abc', '/settings', '/settings/profile',
  '\\admin', '/admin\\users', '/./admin', '/x/../admin',
  '/en/admin', '/admin;foo/users', '/%252fadmin', '/admin%252fusers',
  '/reset-password%', '/reset-password%zz', '/%ff', '/ADMIN',
  '/Reset-Password', '/login.', '/settings;',
  '/\u0430dmin', '/\u03b1dmin', '/\uff41\uff44\uff4d\uff49\uff4e',
  '\uff0fadmin', '/admin\uff0fusers', '/adm\u200bin', '/adm\ufeffin',
  '/admin\uff1bx=1', '/admin\u3002', '/login\uff0e', '/\u03bfpen',
  '/\u0440\u0430ir', '/s\u0435ttings', '/\u0455ettings',
  '/reset\u2011password', '/admin\u2044users',
];
for (const p of denyPaths) {
  const d = guard.decide({ pathname: p, hostname: 'hutatsu.vercel.app' });
  if (d.loadAnalytics || d.loadSpeedInsights) fail('deny path lolos ' + p);
}
const allowPaths = ['/', '/en/', '/download/', '/privacy/',
  '/pairing-guide', '/open-source', '/settings-guide', '/auth-guide',
  '/administrator', '/apiary', '/opening', '/caf\u00e9/', '/cafe\u0301/'];
for (const p of allowPaths) {
  const d = guard.decide({ pathname: p, hostname: 'hutatsu.vercel.app' });
  if (!d.loadAnalytics) fail('path publik ditolak ' + p + ' ' + d.reason);
}
if (guard.decide({}).loadAnalytics) fail('decide({}) harus menolak');
if (guard.decide({ pathname: '' }).loadAnalytics) fail('pathname kosong');
if (guard.decide().loadAnalytics) fail('decide() harus menolak');
const previewCases = [
  { isPreview: true }, { isPreview: 1 }, { isPreview: '1' },
  { isPreview: 'true' }, { isPreview: 'TRUE' }, { isPreview: 'yes' },
  { environment: 'preview' }, { environment: 'Preview' },
  { environment: ' PREVIEW ' }, { environment: 1 },
  { hostname: 'hutatsu-git-x-scope.vercel.app' },
  { hostname: 'hutatsu-git-x-scope.vercel.app.' },
  { hostname: 'HUTATSU-GIT-X-SCOPE.VERCEL.APP.' },
  { hostname: 'localhost' }, { hostname: 'localhost.' },
  { hostname: 'sub.localhost' }, { hostname: '127.0.0.1' },
  { hostname: '127.0.0.1.' }, { hostname: '[::1]' },
  { hostname: '' }, { hostname: '   ' }, { hostname: '::' },
  { hostname: '[::]' }, { hostname: '::ffff:7f00:1' },
  { hostname: '::ffff:127.0.0.1' },
  { hostname: '0:0:0:0:0:ffff:7f00:1' },
  { hostname: '::ffff:0a00:0001' }, { hostname: '::ffff:c0a8:0101' },
  { hostname: '10.0.0.5' }, { hostname: '172.16.0.1' },
  { hostname: '172.31.255.1' }, { hostname: '192.168.1.20' },
  { hostname: 'fe80::1' }, { hostname: 'fe80::1%25en0' },
  { hostname: '[fe80::1]' }, { hostname: 'fd00::1' },
];
for (const c of previewCases) {
  const d = guard.decide(Object.assign({ pathname: '/' }, c));
  if (d.loadAnalytics) fail('preview/localhost lolos ' + JSON.stringify(c));
}
if (!guard.decide({ pathname: '/', hostname: 'hutatsu.vercel.app.' })
    .loadAnalytics) fail('production titik ekor harus lolos');
if (guard.decide({ pathname: '/' }).loadAnalytics) {
  fail('hostname hilang harus menolak');
}
for (const h of ['172.32.0.1', '192.169.0.1', '8.8.8.8',
                 '2606:4700::1', '::ffff:808:808']) {
  if (!guard.decide({ pathname: '/', hostname: h }).loadAnalytics) {
    fail('hostname publik ditolak ' + h);
  }
}
for (const v of [true, 1, '1', 'true', 'TRUE', 'yes', 'on', 'noindex',
                 'none', 'noindex, nofollow', ' NONE ']) {
  if (guard.decide({ pathname: '/', hostname: 'hutatsu.vercel.app', noindex: v }).loadAnalytics) {
    fail('noindex lolos ' + JSON.stringify(v));
  }
}
for (const v of ['Yes', 'TRUE', 'on', ' 1', 'yes', true, 1]) {
  if (guard.decide({ pathname: '/', hostname: 'hutatsu.vercel.app', doNotTrack: v }).loadAnalytics) {
    fail('DNT lolos ' + JSON.stringify(v));
  }
  if (guard.decide({ pathname: '/', hostname: 'hutatsu.vercel.app', msDoNotTrack: v }).loadAnalytics) {
    fail('msDoNotTrack lolos ' + JSON.stringify(v));
  }
  if (guard.decide({ pathname: '/', hostname: 'hutatsu.vercel.app', windowDoNotTrack: v }).loadAnalytics) {
    fail('windowDoNotTrack lolos ' + JSON.stringify(v));
  }
}
for (const v of [NaN, Infinity, -Infinity, 'NaN', 'Infinity']) {
  const d = guard.decide({ pathname: '/', hostname: 'hutatsu.vercel.app', sampleRate: v });
  if (d.sampleRate !== 0 || d.loadSpeedInsights) {
    fail('sampleRate tak hingga harus 0: ' + String(v));
  }
  if (guard.clampSampleRate(v) !== 0) fail('clamp harus 0: ' + String(v));
}
if (guard.shouldSample(NaN, 0.5)) fail('shouldSample NaN acak');
if (guard.shouldSample(0.1, NaN)) fail('shouldSample NaN laju');
if (guard.shouldSample(NaN, 1)) fail('shouldSample NaN laju 1');
if (!guard.shouldSample(0.1, 0.5)) fail('shouldSample 0.1/0.5');
if (guard.shouldSample(0.9, 0.5)) fail('shouldSample 0.9/0.5');

function fakeWin(metaContents, navExtra, winExtra) {
  const children = [];
  const byName = Array.isArray(metaContents)
    ? { robots: metaContents } : (metaContents || {});
  const metasFor = (name) => (byName[name] || []).map((c) => ({
    getAttribute: (k) => (k === 'content' ? c : null),
  }));
  const metas = metasFor('robots');
  const doc = {
    head: { children, appendChild(s) { children.push(s); } },
    documentElement: { dataset: {} },
    createElement() {
      return { dataset: {}, attrs: {},
               setAttribute(k, v) { this.attrs[k] = v; } };
    },
    querySelectorAll(sel) {
      const m = /meta\[name="([^"]+)"/.exec(sel || '');
      return m ? metasFor(m[1].toLowerCase()) : metas;
    },
    querySelector(sel) {
      const m = /data-hutatsu-obs="([^"]+)"/.exec(sel || '');
      if (m) return children.find(
        (s) => s.dataset && s.dataset.hutatsuObs === m[1]) || null;
      const mm = /meta\[name="([^"]+)"/.exec(sel || '');
      if (mm) return metasFor(mm[1].toLowerCase())[0] || null;
      return metas[0] || null;
    },
    getElementById(id) { return children.find((s) => s.id === id) || null; },
  };
  const win = {
    document: doc,
    navigator: Object.assign({}, navExtra || {}),
    location: { pathname: '/', hostname: 'hutatsu.vercel.app' },
  };
  Object.assign(win, winExtra || {});
  return { win, children };
}
{
  const { win, children } = fakeWin(['index,follow']);
  guard.loadInBrowser(win, { sampleRate: 1 });
  guard.loadInBrowser(win, { sampleRate: 1 });
  if (children.length !== 2) {
    fail('injeksi ganda harus total 2 skrip, dapat ' + children.length);
  }
  const kinds = children.map((s) => s.dataset.hutatsuObs).sort().join(',');
  if (kinds !== 'analytics,speed-insights') fail('penanda dataset ' + kinds);
  for (const s of children) {
    if (!s.id || s.id.indexOf('hutatsu-obs-') !== 0) fail('penanda id');
    if (s.attrs && 'data-sample-rate' in s.attrs) {
      fail('sampling ganda: atribut sampling terpasang');
    }
  }
}
{
  const { win, children } = fakeWin(['index,follow', 'none']);
  guard.loadInBrowser(win, { sampleRate: 1 });
  if (children.length !== 0) fail('meta robots kedua none harus menolak');
}
{
  const { win, children } = fakeWin(['noindex']);
  guard.loadInBrowser(win, { sampleRate: 1 });
  if (children.length !== 0) fail('meta noindex harus menolak');
}
{
  const a = fakeWin([], { msDoNotTrack: '1' });
  guard.loadInBrowser(a.win, { sampleRate: 1 });
  if (a.children.length !== 0) fail('navigator msDoNotTrack harus menolak');
  const b = fakeWin([], {}, { doNotTrack: 'yes' });
  guard.loadInBrowser(b.win, { sampleRate: 1 });
  if (b.children.length !== 0) fail('window doNotTrack harus menolak');
}
{
  const seq = [0.9, 0.1];
  const realRandom = Math.random;
  Math.random = () => (seq.length ? seq.shift() : 0.1);
  try {
    const { win, children } = fakeWin([]);
    guard.loadInBrowser(win, { sampleRate: 0.5 });
    guard.loadInBrowser(win, { sampleRate: 0.5 });
    if (children.length !== 1) {
      fail('sampling sekali: undian ulang tidak boleh menyuntik, dapat ' +
           children.length);
    }
  } finally {
    Math.random = realRandom;
  }
}
{
  const g = fakeWin({ googlebot: ['noindex'] });
  guard.loadInBrowser(g.win, { sampleRate: 1 });
  if (g.children.length !== 0) fail('meta googlebot noindex harus menolak');
  const g2 = fakeWin({ robots: ['index,follow'], googlebot: ['none'] });
  guard.loadInBrowser(g2.win, { sampleRate: 1 });
  if (g2.children.length !== 0) fail('meta googlebot none harus menolak');
}
{
  const { win, children } = fakeWin(['index,follow']);
  win.document.head.appendChild = () => { throw new Error('dom rusak'); };
  let decision = null;
  try {
    decision = guard.loadInBrowser(win, { sampleRate: 1 });
  } catch (e) {
    fail('appendChild melempar tidak boleh propagasi');
  }
  if (children.length !== 0) fail('appendChild gagal: skrip terpasang');
  if (!decision || decision.loadAnalytics || decision.loadSpeedInsights) {
    fail('appendChild gagal harus fail-closed');
  }
}
console.log('PROBE OK');
"""


def _check_guard_node_probe(root, errors):
    node = shutil.which("node") or shutil.which("nodejs")
    if not node:
        return  # parser statis ketat adalah gerbang di box tanpa node
    guard_path = str((root / "analytics-guard.js").resolve())
    try:
        proc = subprocess.run(
            [node, "-e", _NODE_PROBE, guard_path],
            capture_output=True, text=True, timeout=20)
    except (OSError, subprocess.TimeoutExpired) as e:
        errors.append(f"analytics-guard.js: probe node gagal jalan: {e}")
        return
    if proc.returncode != 0:
        detail = (proc.stderr or proc.stdout or "").strip().splitlines()
        errors.append("analytics-guard.js: probe perilaku node gagal: "
                      + (detail[0][:300] if detail else f"exit {proc.returncode}"))
    if (proc.stdout or "").strip() != "PROBE OK":
        errors.append("analytics-guard.js: marker probe harus persis "
                      "'PROBE OK' di stdout, dapat "
                      f"{(proc.stdout or '').strip()[:120]!r}")


_TEXT_SUFFIXES = {".js", ".md", ".py", ".json", ".yaml", ".yml", ".txt",
                  ".html", ".css", ".toml", ".sh", ".gitignore"}
_LITERAL_RE = re.compile(
    r"'([^'\\\n]*(?:\\.[^'\\\n]*)*)'"
    r'|"([^"\\\n]*(?:\\.[^"\\\n]*)*)"'
    r"|`([^`\\]*(?:\\.[^`\\]*)*)`")


def _percent_decode(text):
    if "%" not in text:
        return text
    for _ in range(3):
        decoded = urllib.parse.unquote(text, errors="replace")
        if decoded == text:
            break
        text = decoded
    return text


def _joined_literals(text):
    # Gabung literal berurutan: 'ghp_' + '...' / 'a' 'b' jadi satu.
    return re.sub(r"['\"`]\s*(?:\+\s*)?['\"`]", "", text)


def _decoded_literals(text):
    # Dekode persen tiap string literal sebelum scan alias/rahasia.
    parts = []
    for m in _LITERAL_RE.finditer(text):
        lit = next((g for g in m.groups() if g is not None), "")
        parts.append(_percent_decode(lit))
    # Pemisah NUL: alias utuh di satu literal tertangkap, potongan
    # antar-literal (fixture terfragmentasi) tidak menyatu palsu.
    return "\x00".join(parts)


def _scan_variants(data):
    bases = [data.decode("utf-8", errors="replace")]
    if b"\x00" in data:
        # Teks ASCII UTF-16 selalu memuat byte NUL; tanpa NUL varian
        # UTF-16 tidak mungkin memuat pola ASCII, jadi dilewati.
        bases.append(data.decode("utf-16le", errors="replace"))
        bases.append(data.decode("utf-16be", errors="replace"))
    variants = []
    for base in bases:
        joined = _joined_literals(base)
        variants.extend([base, joined, _percent_decode(base),
                         _percent_decode(joined),
                         _decoded_literals(base),
                         _decoded_literals(joined)])
    return list(dict.fromkeys(variants))


def _scan_all_files(root, errors):
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames.sort()
        for dirname in list(dirnames):
            if os.path.islink(os.path.join(dirpath, dirname)):
                errors.append(f"{dirname}: symlink direktori dilarang di paket")
                dirnames.remove(dirname)
        for filename in sorted(filenames):
            path = Path(dirpath) / filename
            rel = path.relative_to(root)
            if path.is_symlink():
                errors.append(f"{rel}: symlink dilarang di paket")
            if not path.is_file():
                errors.append(f"{rel}: bukan file reguler")
                continue
            try:
                data = path.read_bytes()
            except OSError as e:
                errors.append(f"{rel}: tidak terbaca: {e}")
                continue
            try:
                data.decode("utf-8")
            except UnicodeDecodeError:
                if (path.suffix.lower() in _TEXT_SUFFIXES
                        or filename == ".env"):
                    errors.append(f"{rel}: bukan UTF-8 valid")
            # Varian: UTF-8/UTF-16LE/BE, literal terkonkatenasi, dan
            # persen-terdekode (termasuk per string literal).
            variants = _scan_variants(data)
            for label, pat in SECRET_PATTERNS:
                if any(pat.search(v) for v in variants):
                    errors.append(f"{rel}: pola rahasia terdeteksi ({label})")
            for pat in STORAGE_PATTERNS:
                if any(pat.search(v) for v in variants):
                    errors.append(f"{rel}: alias cookie/penyimpanan "
                                  "browser dilarang")
                    break


def check(root):
    root = Path(root)
    errors = []

    _check_health(root, errors)

    guard = ""
    try:
        guard = (root / "analytics-guard.js").read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as e:
        errors.append(f"analytics-guard.js: {e}")
    if guard:
        _check_guard_static(guard, errors)
    _check_guard_pin(root, errors)
    if (root / "analytics-guard.js").is_file():
        # Bila node ada probe wajib jalan walau statis/pin gagal;
        # marker PROBE OK persis diverifikasi di dalam probe.
        _check_guard_node_probe(root, errors)

    readme = ""
    try:
        readme = (root / "README.md").read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as e:
        errors.append(f"README.md: {e}")
    # Needle di komentar HTML tidak dihitung sebagai dokumentasi.
    readme = re.sub(r"<!--.*?-->", "", readme, flags=re.S)
    readme = re.sub(r"<!--.*\Z", "", readme, flags=re.S)
    for needle in REQUIRED_README:
        if needle not in readme:
            errors.append(f"README.md: angka/istilah wajib hilang: {needle}")

    _scan_all_files(root, errors)
    return errors


def main(argv=None):
    root = Path(argv[0]) if argv else Path(__file__).resolve().parent
    try:
        errors = check(root)
    except (OSError, UnicodeDecodeError, ValueError) as e:
        print(f"FAIL {e}", file=sys.stderr)
        return 1
    if errors:
        for e in errors:
            print(f"FAIL {e}", file=sys.stderr)
        return 1
    print(f"OK observability check: {root}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
