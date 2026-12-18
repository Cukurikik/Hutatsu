#!/usr/bin/env python3
"""Checker paket auth email V2 (stdlib saja).

Menjaga invarian keamanan paket merge-aman vercel/auth-email/:
token_hash + verify server-side (bukan PKCE/implicit), GET confirm tidak
memverifikasi, type allowlist + tujuan tetap (next tidak dipercaya),
respons forgot/resend generik anti-enumerasi, cookie recovery httpOnly
umur pendek, update password sesudah getUser + cabut sesi lain, env hanya
publik fail-closed, nol secret/analytics/storage/skrip eksternal di rute
auth, header keamanan, template email token_hash, runbook cutover utuh.
Keluar nonzero + daftar pelanggaran bila ada yang dilanggar.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PAGES = [
    "auth/forgot-password/index.html", "auth/forgot-password/en/index.html",
    "auth/confirm/index.html", "auth/confirm/en/index.html",
    "auth/update-password/index.html", "auth/update-password/en/index.html",
    "auth/confirmed/index.html", "auth/confirmed/en/index.html",
    "auth/reset-complete/index.html", "auth/reset-complete/en/index.html",
]
DEPLOYABLE = PAGES + [
    "auth/auth.js", "auth/auth.css",
    "api/auth/_lib.js", "api/auth/forgot.js", "api/auth/resend.js",
    "api/auth/confirm.js", "api/auth/update-password.js",
    "headers.vercel.json",
    "templates/confirm-signup.html", "templates/recovery.html",
]
# Pola secret terlarang di file deployable (nama env secret pun tidak boleh
# muncul di kode; README boleh menyebutnya sebagai yang dilarang).
SECRET_PATTERNS = [
    r"sb_secret_", r"service_role", r"SUPABASE_SECRET", r"SMTP_PASS",
    r"eyJ[A-Za-z0-9_-]{20,}", r"Bearer\s+[A-Za-z0-9._-]{16,}",
    r"sk-[A-Za-z0-9]{16,}", r"ghp_[A-Za-z0-9]{16,}",
    r"AKIA[A-Z0-9]{16}", r"BEGIN [A-Z ]*PRIVATE KEY",
]
# Nilai secret terlarang di SEMUA file paket termasuk README/test.
SECRET_VALUE_PATTERNS = [
    r"sb_secret_[A-Za-z0-9_-]{8,}", r"eyJ[A-Za-z0-9_-]{20,}",
    r"Bearer\s+[A-Za-z0-9._-]{16,}", r"sk-[A-Za-z0-9]{16,}",
    r"ghp_[A-Za-z0-9]{16,}", r"AKIA[A-Z0-9]{16}",
    r"BEGIN [A-Z ]*PRIVATE KEY",
]
ANALYTICS_PATTERNS = [
    r"gtag", r"google-analytics", r"googletagmanager", r"plausible",
    r"umami", r"vercel-insights", r"speed-insights", r"_vercel/insights",
    r"analytics",
]
DISTINGUISHING_ERRORS = [
    r"['\"]expired['\"]", r"['\"]already_used['\"]", r"['\"]not_found['\"]",
    r"['\"]invalid_token['\"]", r"['\"]token_expired['\"]",
    r"['\"]user_not_found['\"]", r"['\"]email_not_found['\"]",
]


def main() -> int:
    problems = []
    texts = {}
    for rel in DEPLOYABLE + ["README.md"]:
        path = ROOT / rel
        if not path.is_file():
            problems.append(f"file hilang: {rel}")
            continue
        texts[rel] = path.read_text(encoding="utf-8")

    def need(rel, needle, why):
        if needle not in texts.get(rel, ""):
            problems.append(f"{rel}: {why} (tidak ada {needle!r})")

    def forbid(rel, pattern, why):
        if re.search(pattern, texts.get(rel, ""), re.IGNORECASE):
            problems.append(f"{rel}: {why} (pola {pattern!r})")

    # Scan nilai secret di semua file paket (selain cache).
    for path in sorted(ROOT.rglob("*")):
        if not path.is_file() or "__pycache__" in path.parts:
            continue
        try:
            content = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            problems.append(f"{path.relative_to(ROOT)}: tidak terbaca utf-8")
            continue
        for pattern in SECRET_VALUE_PATTERNS:
            if re.search(pattern, content):
                problems.append(
                    f"{path.relative_to(ROOT)}: nilai secret terlarang "
                    f"(pola {pattern!r})")

    # Secret / analytics / URL eksternal / storage di file deployable.
    for rel in DEPLOYABLE:
        for pattern in SECRET_PATTERNS:
            forbid(rel, pattern, "pola secret terlarang")
        for pattern in ANALYTICS_PATTERNS:
            forbid(rel, pattern, "analytics terlarang di rute auth")
        forbid(rel, r"https?://(?!example)", "URL eksternal terlarang")
        forbid(rel, r"localStorage|sessionStorage|document\.cookie",
               "storage/cookie browser terlarang")
        forbid(rel, r"ConfirmationURL|RedirectTo",
               "variabel template implicit/redirect bebas terlarang")
        forbid(rel, r"exchangeCodeForSession|code_verifier",
               "alur PKCE terlarang")

    # Halaman statis id/en.
    for rel in PAGES:
        lang = "en" if "/en/" in rel else "id"
        need(rel, f'<html lang="{lang}">', "lang halaman")
        need(rel, 'name="robots" content="noindex', "noindex wajib")
        need(rel, 'name="referrer" content="no-referrer"', "no-referrer wajib")
        need(rel, "default-src 'none'", "CSP ketat wajib")
        need(rel, "script-src 'self'", "CSP script-src self wajib")
        need(rel, 'id="status" role="status" aria-live="polite"',
             "status aksesibel wajib")
        need(rel, '<link rel="stylesheet" href="/auth/auth.css">',
             "hanya stylesheet sendiri")
        forbid(rel, r"<script(?![^>]*src=)", "skrip inline terlarang")
        forbid(rel, r"<style", "style inline terlarang")
        forbid(rel, r"\son\w+=", "handler inline terlarang")
        forbid(rel, r'<script[^>]+src="(?!/auth/auth\.js")',
               "skrip selain auth.js terlarang")
    for rel in ("auth/forgot-password/index.html",
                "auth/forgot-password/en/index.html"):
        need(rel, 'id="mail-form"', "form email wajib")
        need(rel, 'id="reset-submit" type="submit"', "tombol reset wajib")
        need(rel, 'id="resend-submit" type="button"', "tombol resend wajib")
        need(rel, '<script src="/auth/auth.js" defer></script>',
             "hanya skrip sendiri")
    for rel in ("auth/confirm/index.html", "auth/confirm/en/index.html"):
        need(rel, 'id="confirm-intro"', "interstitial wajib")
        need(rel, 'id="confirm-submit" type="button"',
             "tombol konfirmasi eksplisit wajib")
        need(rel, '<script src="/auth/auth.js" defer></script>',
             "hanya skrip sendiri")
    for rel in ("auth/update-password/index.html",
                "auth/update-password/en/index.html"):
        need(rel, 'id="update-form"', "form update wajib")
        need(rel, 'minlength="8"', "password minimal 8 samakan aplikasi")
        need(rel, 'autocomplete="new-password"', "autocomplete wajib")
        need(rel, '<script src="/auth/auth.js" defer></script>',
             "hanya skrip sendiri")
    # Halaman sukses statis murni: nol JS wajib.
    for rel in ("auth/confirmed/index.html", "auth/confirmed/en/index.html",
                "auth/reset-complete/index.html",
                "auth/reset-complete/en/index.html"):
        forbid(rel, r"<script", "halaman sukses tanpa skrip")

    # auth.js: token dibersihkan, verifikasi hanya dari klik, next diabaikan.
    js = "auth/auth.js"
    for needle, why in [
        ("window.history.replaceState(null, '', window.location.pathname)",
         "token wajib dibersihkan dari URL seketika"),
        ("params.get('token_hash')", "token dibaca dari URL confirm"),
        ("ALLOWED_REDIRECTS", "allowlist tujuan lokal wajib"),
        ("confirmBtn.addEventListener('click'",
         "verifikasi hanya dari klik eksplisit"),
        ("postJson('/api/auth/confirm'", "POST confirm wajib"),
        ("sendMail('/api/auth/forgot')", "POST forgot wajib"),
        ("sendMail('/api/auth/resend')", "POST resend wajib"),
        ("postJson('/api/auth/update-password'", "POST update wajib"),
        ("sessions_revoked === false",
         "revoke parsial wajib diperingatkan UI, bukan auto-redirect"),
        ("sessionsNotRevoked", "wording peringatan revoke parsial wajib"),
    ]:
        need(js, needle, why)
    for pattern, why in [
        (r"innerHTML", "innerHTML terlarang"),
        (r"console\.", "log token/password terlarang"),
        (r"location\.hash|access_token|refresh_token",
         "alur implicit/token di JS terlarang"),
        (r"params\.get\('next'\)|params\.get\(\"next\"\)|searchParams\.get\('redirect",
         "parameter next/redirect tidak boleh dibaca"),
        (r"fetch\(\s*['\"]https?:", "fetch eksternal terlarang"),
        (r"\.click\s*\(",
         "klik programatik terlarang (auto-verify interstitial)"),
    ]:
        forbid(js, pattern, why)
    js_text = texts.get(js, "")
    confirm_calls = [m.start() for m in re.finditer(r"/api/auth/confirm", js_text)]
    click_at = js_text.find("confirmBtn.addEventListener('click'")
    if len(confirm_calls) != 1:
        problems.append(
            f"{js}: panggilan confirm harus tepat 1, ada {len(confirm_calls)}")
    elif click_at < 0 or confirm_calls[0] < click_at:
        problems.append(f"{js}: confirm di luar handler klik (auto-verify?)")
    # replaceState harus mendahului handler klik (token dibersihkan dulu).
    if not (0 <= js_text.find("replaceState") < click_at):
        problems.append(f"{js}: replaceState harus sebelum handler confirm")

    # Server route.
    lib = "api/auth/_lib.js"
    for needle, why in [
        ("originOk(req)", "cek Origin wajib"),
        ("sec-fetch-site", "cek Sec-Fetch-Site wajib"),
        ("'/auth/v1/recover'", "forgot lewat recover wajib"),
        ("'/auth/v1/resend'", "resend lewat resend wajib"),
        ("{ type: 'signup', email }", "resend type signup wajib"),
        ("'/auth/v1/verify'", "verifyOtp token_hash server-side wajib"),
        ("JSON.stringify({ type, token_hash: tokenHash })",
         "body verify persis type+token_hash"),
        ("(type !== 'recovery' && type !== 'email') ||",
         "type allowlist recovery+email persis sampai ) || wajib"),
        ("tokenHash.startsWith('pkce_')", "token PKCE wajib ditolak"),
        ("DESTINATIONS", "peta tujuan tetap wajib"),
        ("'/auth/update-password/'", "tujuan recovery tetap wajib"),
        ("'/auth/confirmed/'", "tujuan email tetap wajib"),
        ("{ error: 'confirm_failed' }", "error generik confirm wajib"),
        ("{ error: 'unavailable' }", "fail-closed env wajib"),
        ("503", "status fail-closed wajib"),
        ("NEXT_PUBLIC_SUPABASE_URL", "env publik URL wajib"),
        ("NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY",
         "env publik publishable wajib"),
        ("NEXT_PUBLIC_TURNSTILE_SITE_KEY", "seam captcha publik wajib"),
        ("captcha_required", "captcha fail-closed wajib"),
        ("gotrue_meta_security", "token captcha diteruskan ke Auth wajib"),
        ("if (!/^sb_publishable_[A-Za-z0-9_-]{16,}$/.test(key)) return null;",
         "baris publishable key persis (charset ketat) wajib"),
        ("if (parsed.port) return null;", "env port eksplisit wajib ditolak"),
        ("MAIL_MIN_RESPONSE_MS = 750",
         "lantai padding timing mail 750ms wajib"),
        ("sendPadded(200, { ok: true })",
         "jalur generik mail wajib dipadding"),
        ("sendPadded(400, { error: 'captcha_required' })",
         "captcha-required wajib dipadding"),
        ("sessions_revoked: sessionsRevoked",
         "hasil revoke wajib dilaporkan jujur ke UI"),
        ("/^application\\/json(;.*)?$/i",
         "content-type application/json persis wajib"),
        ("__Host-hutatsu_recovery", "cookie __Host- wajib"),
        ("HttpOnly; Secure; SameSite=Lax", "cookie sesi httpOnly wajib"),
        ("RECOVERY_COOKIE_MAX_AGE = 900", "cookie recovery maks 15 menit"),
        ("'/auth/v1/user'", "validasi getUser server-side wajib"),
        ("method: 'PUT'", "update password PUT user wajib"),
        ("PASSWORD_MIN = 8", "password minimal 8 samakan aplikasi"),
        ("'/auth/v1/logout?scope=others'",
         "cabut sesi lain sesudah update wajib"),
        ("'/auth/v1/logout?scope=global'",
         "fallback global bila others gagal wajib"),
        ("'/auth/v1/logout?scope=local'",
         "sign-out lokal wajib (konfirmasi email + sesudah update)"),
        ("'Cache-Control', 'no-store'", "header no-store wajib"),
        ("'Referrer-Policy', 'no-referrer'", "header no-referrer wajib"),
        ("frame-ancestors 'none'", "frame-ancestors none wajib"),
        ("MAIL_MAX_PER_IP", "rate limit mail per IP wajib"),
        ("MAIL_MAX_PER_EMAIL", "rate limit mail per email wajib"),
        ("CONFIRM_MAX_PER_IP", "rate limit confirm per IP wajib"),
        ("UPDATE_MAX_PER_IP", "rate limit update per IP wajib"),
        ("createHash('sha256')", "bucket email wajib hash, bukan mentah"),
        ("429", "rate limit 429 wajib"),
        ("413", "body cap 413 wajib"),
        ("rejected: res.status === 401 || res.status === 403",
         "getUser wajib membedakan penolakan tegas vs gangguan"),
        ("evictRateBuckets", "eviction bucket tertua wajib"),
    ]:
        need(lib, needle, why)
    for pattern in DISTINGUISHING_ERRORS:
        forbid(lib, pattern, "error membedakan penyebab terlarang")
    for pattern, why in [
        (r"console\.", "log buatan sendiri terlarang"),
        (r"process\.env\.(?!NEXT_PUBLIC_)", "env non-publik terlarang"),
        (r"body\.next|body\.redirect|searchParams|req\.query",
         "next/redirect permintaan tidak boleh dibaca"),
        (r"['\"]redirect_to['\"]|redirect_to\s*[:=]", "redirect_to upstream terlarang (template SiteURL)"),
        (r"'magiclink'|'invite'|'email_change'",
         "type di luar allowlist recovery+email terlarang"),
        (r"refresh_token\s*[:=]\s*[^,}\s]",
         "refresh token tidak boleh disimpan/dikembalikan"),
        (r"req\.destroy\s*\(",
         "readBody oversize wajib pause/drain 413, bukan destroy socket"),
    ]:
        forbid(lib, pattern, why)
    lib_text = texts.get(lib, "")
    if lib_text.count("if (!originOk(req))") < 3:
        problems.append(f"{lib}: cek Origin harus di mail, confirm, update")
    if lib_text.count("rateBuckets.clear()") != 1:
        problems.append(f"{lib}: rateBuckets.clear() hanya untuk _resetRate")
    # Urutan update: getUser -> PUT user -> others -> local.
    update_at = lib_text.find("handleUpdatePassword")
    order = [lib_text.find(needle, update_at) for needle in (
        "getUser(cfg, token", "method: 'PUT'",
        "logout?scope=others", "logout?scope=local")]
    if not (update_at >= 0 and all(x > update_at for x in order)
            and order == sorted(order)):
        problems.append(
            f"{lib}: urutan update harus getUser, PUT, others, local")
    # Captcha sebelum bucket email: tanpa token tidak membakar kuota korban.
    captcha_at = lib_text.find("captcha_required")
    email_bucket_at = lib_text.find("rateLimited('mail-email:'")
    if not (0 <= captcha_at < email_bucket_at):
        problems.append(
            f"{lib}: cek captcha harus sebelum rate limit per email")
    # Update: env sebelum rate limit (503 fail-closed tidak tertutup 429).
    upd_slice = lib_text[lib_text.find('handleUpdatePassword'):]
    if not (0 <= upd_slice.find("readEnv(env)")
            < upd_slice.find("rateLimited('update-ip:'")):
        problems.append(
            f"{lib}: validasi env update harus sebelum rate limit")
    # Confirm email: logout local sesudah verify, tanpa Set-Cookie di cabang
    # email. Cabang recovery satu-satunya Set-Cookie token di confirm.
    confirm_at = lib_text.find("handleConfirm")
    update_fn_at = lib_text.find("handleUpdatePassword")
    confirm_slice = lib_text[confirm_at:update_fn_at]
    if "logout?scope=local" not in confirm_slice:
        problems.append(f"{lib}: konfirmasi email wajib logout scope=local")
    if confirm_slice.count("sessionCookie(token") != 1:
        problems.append(
            f"{lib}: cookie sesi hanya dipasang cabang recovery confirm")

    # Shim handler.
    for rel, name in [("api/auth/forgot.js", "handleForgot"),
                      ("api/auth/resend.js", "handleResend"),
                      ("api/auth/confirm.js", "handleConfirm"),
                      ("api/auth/update-password.js", "handleUpdatePassword")]:
        need(rel, name, "shim handler wajib")

    # Template email token_hash.
    for rel, typ in [("templates/confirm-signup.html", "email"),
                     ("templates/recovery.html", "recovery")]:
        need(rel, "{{ .SiteURL }}/auth/confirm?token_hash={{ .TokenHash }}",
             "tautan token_hash ke interstitial wajib")
        need(rel, f"&amp;type={typ}", f"type={typ} di href wajib")
        need(rel, f"&type={typ}</p>", f"type={typ} baris salin wajib")
        forbid(rel, r"<script", "skrip di email terlarang")
        forbid(rel, r"<img", "gambar tracking di email terlarang")

    # Header snippet merge.
    try:
        headers = json.loads(texts.get("headers.vercel.json", "{}"))
        sources = {h["source"]: {x["key"]: x["value"] for x in h["headers"]}
                   for h in headers.get("headers", [])}
        for source in ("/auth/(.*)", "/api/auth/(.*)"):
            got = sources.get(source, {})
            if got.get("Cache-Control") != "no-store":
                problems.append(f"headers {source}: Cache-Control no-store wajib")
            if got.get("Referrer-Policy") != "no-referrer":
                problems.append(f"headers {source}: Referrer-Policy no-referrer wajib")
            if got.get("X-Content-Type-Options") != "nosniff":
                problems.append(f"headers {source}: nosniff wajib")
            csp = got.get("Content-Security-Policy", "")
            if "frame-ancestors 'none'" not in csp:
                problems.append(f"headers {source}: CSP frame-ancestors none wajib")
            if "default-src 'none'" not in csp:
                problems.append(f"headers {source}: CSP default-src none wajib")
    except (json.JSONDecodeError, KeyError, TypeError) as exc:
        problems.append(f"headers.vercel.json tidak valid: {exc}")

    # Runbook wajib utuh: cutover, gerbang owner, kejujuran belum live.
    readme = "README.md"
    for needle, why in [
        ("mailer_autoconfirm=false", "flip autoconfirm wajib di runbook"),
        ("paling terakhir", "flip autoconfirm paling terakhir wajib"),
        ("click tracking", "click tracking mati wajib di runbook"),
        ("SPF", "SPF wajib di runbook"),
        ("DKIM", "DKIM wajib di runbook"),
        ("DMARC", "DMARC wajib di runbook"),
        ("site_url", "site_url wajib di runbook"),
        ("uri_allow_list", "allowlist wajib di runbook"),
        ("tanpa wildcard", "allowlist tanpa wildcard wajib"),
        ("rollback", "rollback wajib di runbook"),
        (".vercelignore", ".vercelignore sesudah salin wajib"),
        ("belum deploy", "kejujuran belum deploy wajib"),
        ("belum live", "kejujuran belum live wajib"),
        ("emailRedirectTo", "patch aplikasi emailRedirectTo wajib"),
        ("resetPasswordForEmail", "patch aplikasi reset wajib"),
        ("captcha", "gerbang captcha wajib di runbook"),
        ("lantai 750", "padding timing + sisa risiko SMTP wajib di runbook"),
        ("sessions_revoked:false",
         "revoke parsial + caveat access token wajib di runbook"),
        ("service worker", "pengecualian SW/PWA /auth/* wajib di runbook"),
        ("tanpa trailing slash", "site_url tanpa trailing slash wajib"),
        ("Production saja", "env Production saja wajib di runbook"),
        ("secure password change",
         "secure password change/reauth wajib di runbook"),
        ("magiclink", "caveat template magiclink/email-change wajib"),
        ("nilai aktual", "verifikasi uri_allow_list aktual wajib"),
        ("tidak sirkular", "uji konfirmasi pra-flip tidak sirkular wajib"),
        ("autoconfirm=true` lebih dulu",
         "rollback terbalik autoconfirm dulu wajib"),
    ]:
        need(readme, needle, why)
    # Resend provider email ditolak owner: hanya boleh disebut sebagai
    # ditolak, tidak pernah diusulkan. (Kata resend untuk kirim ulang
    # konfirmasi adalah fitur, bukan provider.)
    readme_text = texts.get(readme, "")
    if "Resend ditolak" not in readme_text:
        problems.append(f"{readme}: penolakan provider Resend wajib dicatat")

    if problems:
        print("CHECK FAIL")
        for problem in problems:
            print("-", problem)
        return 1
    print("CHECK OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
