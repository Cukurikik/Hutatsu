# Login Provider (Supabase Auth)

Provider sign-in for Hutatsu, through Supabase Auth only.
Email/password sign-in is unchanged, TV pairing is unchanged,
and no provider is active until the owner configures it in the
Supabase dashboard — the app ships no client ID and no secret.

## Providers in the registry

Verified against the official Supabase Auth documentation
(social sign-in provider list) and the pinned
`supabase_flutter` 2.16.0 SDK:

| Provider | Supabase id | Notes |
| --- | --- | --- |
| Apple | `apple` | Needs an Apple Developer account (below). |
| Discord | `discord` | Fits the existing Discord community surface. |
| GitHub | `github` | |
| GitLab | `gitlab` | |
| Kakao | `kakao` | |
| Spotify | `spotify` | |
| Twitch | `twitch` | Anime/streaming audience. |
| X | `x` | OAuth 2.0 provider, not the legacy OAuth 1.0a `twitter` provider. |

The registry in `lib/features/auth/login_providers.dart` is the
only source of provider buttons. A provider the server reports
as enabled but that is not in the registry never renders and
can never be launched.

## How it works

- On the login/signup screens the app asks the Supabase project
  `GET /auth/v1/settings` which external providers are enabled.
  Only enabled registry providers render as
  "Continue with …" buttons. Any fetch failure, timeout, or
  malformed answer hides every button (fail-closed) and leaves
  the email/password form exactly as before. The answer is
  cached for the launch, so enabling a provider takes effect
  on the next app start.
- Tapping a button re-checks the enabled list in `AuthCubit`
  before launching, then opens the provider flow in the
  external browser via `signInWithOAuth` with the fixed
  redirect `hutatsu://auth-callback`.
- The callback returns through the `hutatsu` scheme (Android
  manifest host `auth-callback`, iOS URL scheme). Supabase's
  session-in-URI detection completes the PKCE exchange;
  `AuthCubit` adopts the resulting session, seeds the
  `profiles` row from provider metadata on first sign-in, and
  the login screen closes.
- Unsolicited sessions are purged: a deep link carrying session
  parameters that this app did not ask for (no password flow,
  TV pairing, or launched provider sign-in in flight) is
  signed out instead of adopted, so a forged link cannot
  fixate the app into someone else's account. A launched
  provider sign-in stays expected for 10 minutes, persisted
  across process death for the browser round-trip.
- TV keeps QR pairing (`hutatsu://pair`); provider buttons are
  phone/tablet only, where a browser round-trip works.

## Owner gates (per provider, in the Supabase dashboard)

Nothing below is done by the app or by this change; each
provider stays invisible until its gate is completed. Client
IDs and secrets go only into the Supabase dashboard
(Authentication → Sign In / Providers), never into the app,
the repo, or chat.

Shared, once:

1. Authentication → URL Configuration: add
   `hutatsu://auth-callback` to the redirect URL allowlist.
2. In each provider's developer console, the callback URL is
   the one the Supabase dashboard shows for that provider
   (`https://<project-ref>.supabase.co/auth/v1/callback`).

Per provider:

- **Apple** — Apple Developer Program membership; create an
  App ID with Sign in with Apple, a Services ID, and a signing
  key; enter the Services ID + generated secret in Supabase.
  Enable Apple before shipping an iOS build that shows any
  other provider button (App Store requirement).
- **Discord** — Discord Developer Portal application; add the
  Supabase callback as an OAuth2 redirect; enter client ID +
  secret in Supabase.
- **GitHub** — GitHub OAuth App; authorization callback URL is
  the Supabase callback; enter client ID + secret in Supabase.
- **Twitch** — Twitch Developer Console application; OAuth
  redirect URL is the Supabase callback; enter client ID +
  secret in Supabase.
- **X** — X Developer Portal project + app with user
  authentication (OAuth 2.0, confidential client); callback
  URI is the Supabase callback; enable "Request email from
  users" if email is wanted; enter the OAuth 2.0 client ID +
  secret under **X / Twitter (OAuth 2.0)** in Supabase.

## Verification

- Targeted: `test/features/auth/login_providers_test.dart`
  (registry, settings parsing/fetch fail-closed, launch
  refusal for unconfigured providers, metadata name fallbacks,
  button visibility).
- Module: `test/features/auth` + `test/core/supabase`.
- Full suite via `scripts/ci-server.sh`: analyze clean,
  8500 passed / 0 failed / 3 skipped. The debug APK build step
  could not run on this box (no Android SDK installed); the
  manifest change is a single validated `data` element and
  must be covered by the merge build.
- Not verified: a live provider round-trip, because no
  provider is configured yet (owner gates above). The first
  enabled provider should be smoke-tested on a device:
  button appears, browser flow completes, app returns signed
  in, and cancelling in the browser leaves the form usable.

Probed 2026-12-20 against the app project: GitHub, GitLab,
Kakao and Spotify were enabled; Apple, Discord, Twitch and X
were not yet enabled. Buttons mirror the project settings, so
enabling a provider in the dashboard shows its button without
an app update. A failed settings load is shown with a retry
instead of looking like no providers.
