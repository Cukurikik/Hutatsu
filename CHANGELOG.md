# Changelog

All notable changes to Hutatsu are documented here, following
Keep a Changelog and Semantic Versioning. The newest entries
are on top; history is kept.

## [Unreleased]

### Added

- Two-factor authentication (TOTP) through Supabase Auth:
  enroll from the account screen with a QR code and one-time
  secret, a code required at every sign-in (password,
  provider, TV pairing and reconnect included; cancelling
  signs the first-factor session out), and turning it off
  requires the password plus a current code. Kids profiles,
  incognito and unloaded identities cannot change factors.
  The feature stays honestly unavailable until TOTP is
  enabled in the Supabase dashboard.

- Auth guards for Supabase sign-in: Cloudflare Turnstile
  captcha wiring that stays off until the owner configures it
  (fail-closed, fresh single-use token per attempt), honest
  rate-limit messaging with a client-side attempt cooldown,
  and account actions to sign out other devices or everywhere.
  See `SUPABASE-S2.md`.

- Provider sign-in through Supabase Auth (Apple, Discord,
  GitHub, Twitch, X), config-driven and fail-closed: buttons
  appear only for providers the owner has enabled in the
  Supabase dashboard, returning through
  `hutatsu://auth-callback`. Email/password sign-in and TV
  pairing are unchanged. See `LOGIN-PROVIDER.md`.
