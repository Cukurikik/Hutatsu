# Hutatsu Security Threat Model

Formal threat model for managed extensions, the plugin system, and
the Supabase backend. The machine-checked source of truth is
`lib/core/security/threat_model.dart` plus
`lib/core/security/key_classification.dart`; gate tests fail when
the model or the key registry becomes incomplete. This document
explains the same model for humans. Owner validation of the
assumptions below is a recorded gate; the round proceeded without
waiting for it.

## Assets

- User account identity and session tokens (Supabase Auth).
- Library, history, profiles, sync state, notifications.
- Tracker tokens and other device-local credentials.
- Extension index integrity and official extension packages.
- Server secrets: service-role key, provider secrets, Cloudflare
  tokens, index signing key, Android release keystore.

## Trust boundaries

Device, Supabase (Auth/Postgres/Edge Functions), Cloudflare index
and package storage, extension packages, plugins, third-party
trackers, and the network. Anything crossing a boundary is
untrusted until verified: index entries need a valid signature,
packages need a matching hash, server rows need RLS, and plugin
or extension code never receives user credentials.

## Invariants

1. Community extensions never install automatically; the user
   chooses, with an unverified label.
2. Official managed packages load only after hash and signature
   verification; failure keeps the last good cache.
3. Kids, incognito, and identity-not-loaded gates fail closed for
   extensions, plugins, sync, and account actions.
4. Google sign-in is forbidden entirely.
5. Server secrets never ship in the app; a gate test scans `lib/`.
6. Plugins and extensions receive no user credentials.
7. Supabase RLS is deny-by-default; the publishable key is public
   by design and is not the data guard.
8. Logout wipes session and account caches; partial failure is
   reported honestly, never claimed clean.
9. Third-party code runs only through the verified official gate;
   iOS has no dynamic loading and says so.
10. A deleted account cannot be resurrected by sync (tombstone).

## Key classification

Public client keys (publishable key, URLs, client IDs, index verify
key, Firebase client config) may ship. Device-local credentials
(session tokens, tracker tokens, Discord token, profile PIN hash,
user-supplied API keys) live in secure storage and are wiped on
logout or disconnect. Server-only secrets and signing private keys
must never ship. One legacy embedded tracker secret is pinned in
the registry as extractable debt with a migration note; it is
treated as public until the code exchange moves server-side and
the secret is rotated. Adding another embedded secret fails the
gate test.

## Logout wipe

Logout revokes the local session, clears the cached identity, and
the sync controller wipes notifications, profiles, library,
history, categories, series groups, and sync state. Every step
runs even if an earlier step fails or times out; the resulting
report names failed steps. A clean claim requires every step to
succeed. An already-issued access token remains valid until
expiry; global session revoke exists for lost devices.

## Residual risks (honest list)

- Index signing key compromise until rotation plus a new release.
- RLS policy mistakes; held by migration review and policy tests.
- The pinned legacy embedded secret until migration and rotation.
- Token-bearing addon URLs in path segments are not fully
  scrubbed in exports; source configuration is excluded instead.
- Until the account-deletion migration and Edge Function deploy,
  account deletion honestly reports server-unavailable.
- A user who deliberately installs community code bears that
  source's risk inside the capability seam.

## Out of scope

A modified app on the owner's own device, physical device
extraction with the device unlocked, and provider-side breaches
at Supabase, Cloudflare, or trackers.
