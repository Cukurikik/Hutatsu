# Login providers

Third-party sign-in buttons on the login screen mirror the Supabase
project the app signs in to (`lib/core/environment.dart` /
`AuthRoute.cloud`). The app asks `GET /auth/v1/settings` and shows a
button only for providers that project reports enabled under
`external`, intersected with the registry in
`lib/features/auth/login_providers.dart` (Apple, Discord, GitHub,
GitLab, Kakao, Spotify, Twitch, X). A provider enabled in the
dashboard appears without an app update; a provider absent from the
registry never appears even if the project enables it.

Probed 2026-12-20 against the app project: settings answered 200
with the app's publishable key; GitHub, GitLab, Kakao and Spotify
were enabled (their `/auth/v1/authorize` answered 302 to the
provider), while Apple, Discord, Twitch and X answered
`400 provider is not enabled`. Enabling those four is a dashboard
action on that same project — provider secrets are the owner's and
are never handled in code or chat. Until then their buttons
correctly stay hidden instead of launching a dead flow.

The browser flow returns via `hutatsu://auth-callback`, which must
stay in the project's redirect allowlist (Authentication → URL
Configuration) and in the Android manifest / iOS URL schemes. Each
provider's own console callback is the project's Supabase callback
(`https://<project-ref>.supabase.co/auth/v1/callback`).

If the settings request fails, the login screen says so and offers
Try again; failures are not cached, so the retry really refetches.
Cancelling in the browser leaves the email form untouched.

Not yet verified on a real device: the full browser round-trip per
provider (button → provider → back into the app signed in) and the
redirect allowlist on the live project.
