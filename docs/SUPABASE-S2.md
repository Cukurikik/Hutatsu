# Supabase S2 — Auth guards: Turnstile captcha, rate limits, session revoke

Auth stays Supabase. Nothing in this change is active in
production by itself: captcha stays off until the owner
configures it (gates below), and the provider registry from
`LOGIN-PROVIDER.md` is unchanged.

## What shipped in code

- **Turnstile captcha, config-driven and fail-closed**
  (`lib/features/auth/auth_guard.dart`,
  `lib/features/auth/turnstile_widget.dart`). The public site
  key and its allowlisted hostname are build-time defines
  (`TURNSTILE_SITE_KEY`, `TURNSTILE_HOSTNAME`); the secret key
  never enters the app, the repo, or chat. With neither define
  set, password auth is exactly as before and no widget
  renders. With both set and well-formed, the login, signup,
  forgot-password, and reconnect surfaces render the Turnstile
  challenge and every attempt must carry a fresh token, sent as
  `captchaToken` to `signInWithPassword`, `signUp`, and
  `resetPasswordForEmail` (verified against the official
  Supabase Auth captcha docs and the pinned
  `supabase_flutter` 2.16.0 / `gotrue` 2.26.0 SDK). A partial
  or malformed configuration refuses password auth instead of
  silently bypassing the guard. Turnstile tokens are single-use
  and live 300 seconds, so the widget resets after every
  attempt and no token is ever cached or persisted.
- **Rate-limit handling.** Supabase Auth enforces the real
  limits server-side per IP (Authentication > Rate Limits;
  defaults include 30 sign-up/sign-in-class requests and 150
  token requests per 5 minutes, HTTP 429 when exceeded). The
  app now classifies `captcha_failed` and rate-limit answers
  into honest messages instead of raw server text, and adds an
  in-memory client backoff (cooldown after 5 consecutive failed
  password attempts, doubling from 30 seconds to a 5-minute
  cap, reset on success). The backoff is UX only, keeps no
  persisted state, and so Kids profiles and incognito sessions
  neither leak attempt history nor inherit a cooldown.
- **Session revoke per device class** (account screen:
  "Sign out other devices", "Sign out everywhere"). Supabase
  Auth exposes `signOut(scope: others | global | local)` to a
  signed-in client; there is **no client API to list a user's
  sessions or revoke one named device**, so the app offers the
  two honest actions instead of a fake device list. "Other
  devices" ends every session except this device's — the lost
  TV/phone case — while this device stays signed in.
  "Everywhere" ends all sessions including this one and takes
  the same backup-library-first path as a plain log out.
  Revoking kills the other sessions' refresh tokens
  immediately; an access token already issued stays valid until
  it expires, because Supabase cannot revoke a JWT before its
  `exp` claim — the confirmation copy says so. Both actions
  fail closed: no live session, nothing is sent; a failed
  request is reported as failed with local state untouched.
  Plain log out and the forged-session purge are now explicitly
  `local` scope, so neither can ever revoke other devices.

## Limits, stated plainly

- TV password login has no captcha widget (no pointer-friendly
  WebView flow); if captcha is enabled server-side, TV sign-in
  is QR pairing, which does not use a password. Provider
  sign-in (OAuth redirect) does not take a captcha token.
- Whether captcha enforcement also covers the TV pairing
  one-time-code verification must be smoke-tested on a device
  right after enabling it, before relying on pairing.
- Revoke needs a live session on this device; a lapsed session
  must reconnect first. There is no per-device list to revoke
  from — see above.

## Owner gates (in this order)

1. Create a Cloudflare Turnstile widget (Managed mode),
   allowlisting the hostname that will be compiled in as
   `TURNSTILE_HOSTNAME`. Keep the secret key out of chat.
2. Build with `--dart-define=TURNSTILE_SITE_KEY=<site key>`
   and `--dart-define=TURNSTILE_HOSTNAME=<hostname>` (site key
   is public) and ship that build first: with server captcha
   still off, Supabase ignores the token, so this step is safe.
3. In the Supabase dashboard, Authentication > Bot and Abuse
   Protection: enable CAPTCHA protection, choose Cloudflare
   Turnstile, paste the secret key there only.
4. Smoke-test on a device: password login/signup/reset with
   the widget, TV QR pairing, provider sign-in, and both
   revoke actions. Note that enabling captcha refuses sign-ins
   from older builds without the widget.
5. Review Authentication > Rate Limits and tune the defaults
   if wanted; no app change is needed for that.

## Verification

- Targeted: `test/features/auth/auth_guard_test.dart` (config,
  gate, limiter, error classification) and
  `test/features/auth/auth_guard_cubit_test.dart` (refusal
  before network, token sent, cooldown, revoke
  others/global/failure against a recording mock backend).
- Module: `test/features/auth` + `test/core/supabase`.
- Full suite via `scripts/ci-server.sh`; results recorded in
  the round report. The debug APK build step cannot run on
  this box (no Android SDK) and must be covered by the merge
  build.
- Not verified: a live Turnstile round-trip or live revoke,
  because captcha is not configured yet (owner gates above).
