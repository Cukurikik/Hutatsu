# Changelog

All notable changes to Hutatsu are documented here, following
Keep a Changelog and Semantic Versioning. The newest entries
are on top; history is kept.

## [Unreleased]

### Added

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
