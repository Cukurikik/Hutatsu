# Hutatsu Threat Model (A2, 2026-12-19)

Formal threat model for the managed-extension system, the 16-plugin
system, and the Supabase backend. Companion: `KEY-CLASSIFICATION.md`.
Assumptions marked **[owner]** need owner validation (A2 gate); the rest
are verified against code at vc23757.

## Assets

1. User account session (Supabase access/refresh tokens) and profile data.
2. Linked-account credentials: tracker tokens (AniList, MAL, Simkl,
   MangaBaka), Discord user token.
3. Local library, downloads, watch/read history, Kids profile PINs.
4. Extension/plugin artifacts (DEX/APK packages) and their index.
5. Backend data: sync rows, backups, avatars, watch rooms.
6. Signing identity of the app itself (release keystore, Paket 5).

## Trust boundaries

- **App process**: everything loaded in-process (including third-party
  DEX extensions after the trust gate) runs with full app privileges.
  The DEX gate is continuity (TOFU + hash/signer pinning), **not a
  sandbox** — stated honestly in `lib/core/dexgate/dex_trust.dart`.
- **Network**: extension indexes, tracker APIs, Supabase, Cloudflare
  Workers/R2, Firebase (Analytics/Crashlytics/Messaging/Remote Config/
  App Check/Performance only — never auth).
- **Device**: shared/resold device, other apps, deep links
  (`hutatsu://open`, `hutatsu://pair`), share intents, backups/exports.
- **Server operators**: Supabase project, Cloudflare account, tracker
  providers. **[owner]** RLS policies on every user table are assumed
  owner-verified; the app ships only the anon/publishable key.

## STRIDE

### Spoofing
- T-SPOOF-1 Fake extension index impersonating the official one.
  Mitigated: strict fail-closed index parsing, entry+artifact SHA-256
  binding, official base URL pinning, staleness window
  (`official_plugin_index.dart`).
- T-SPOOF-2 Tracker OAuth redirect hijack via deep link. Mitigated:
  per-tracker redirect hosts, PKCE where supported; no new tracker
  logins are added without owner order.
- T-SPOOF-3 Account takeover via leaked refresh token. Mitigated:
  tokens stay in platform storage; logout wipes linked credentials
  (T-LOGOUT below). **[owner]** Supabase refresh-token rotation/reuse
  detection settings.

### Tampering
- T-TAMP-1 Malicious/compromised extension update. Mitigated: hash pin
  continuity, signer fingerprint check when declared, quarantine of
  unpinned legacy extensions, never silent re-pin.
- T-TAMP-2 Plugin manifest swapped after consent. Mitigated: consent
  bound to the exact manifest (id, author, version, sha256,
  capabilities, URLs) in `hutatsu_plugin_gate.dart`.
- T-TAMP-3 Sync/backup payload tampering. Mitigated: encrypted backup
  with SHA-256 pin; sync over TLS + JWT. **[owner]** Worker-side
  validation of sync payloads.

### Repudiation
- T-REP-1 Extension/plugin actions unattributable. Partially mitigated:
  install provenance (source, hash, consent) recorded; in-process DEX
  actions cannot be fully attributed — accepted, documented.

### Information disclosure
- T-LOGOUT Next account on a shared device inherits tracker/chat
  identities because logout only ended the Supabase session.
  **Fixed in A2**: `SessionWipe` runs every linked-account credential
  wipe at logout, even offline; wipes tokens only, never the library.
- T-DISC-1 Kids/incognito leakage to extensions/plugins. Mitigated:
  fail-closed gates (Kids, incognito, NSFW toggle) before install,
  activation, and sensitive capabilities.
- T-DISC-2 Secrets in logs/crashes. Mitigated: Discord token keystore-
  only, never Hive/logs; credentials never quoted in reports.
- T-DISC-3 Public index/API scraping. Mitigated: index is public data
  by design; no credentials in index entries (parser rejects
  credential fields). Rate-limit/anti-abuse is queued separately (B14).

### Denial of service
- T-DOS-1 Malicious extension exhausting CPU/storage/network.
  Partially mitigated: plugin runtime quotas; DEX extensions are
  in-process and can still hang the app — accepted, uninstall path is
  the remedy. Zip-bomb guards queued (C3).
- T-DOS-2 Backend quota exhaustion (Supabase free tier pause).
  Mitigated: keepalive worker, B2 backup; **[owner]** billing alerts.

### Elevation of privilege
- T-EOP-1 Sideloaded plugin gaining sensitive capabilities silently.
  Mitigated: explicit per-capability consent, sideload warning +
  mandatory hash, https-only non-private URLs, domain blacklist.
- T-EOP-2 Community extension treated as official. Mitigated: managed
  (official, hash-bound, auto-update+rollback) vs community
  (user-installed, labelled unverified) separation; iOS has no dynamic
  loading at all.
- T-EOP-3 Anon key used to read other users' rows. Depends entirely on
  RLS. **[owner]** verify RLS on profiles, sync, backups, watch_rooms,
  room_participants, room_messages, avatars bucket policies.

## Explicit non-goals / accepted risks

- No Google login, ever. No new tracker OAuth logins without owner order.
- In-process third-party code is trusted once installed; the gates prove
  origin/continuity, not benignity.
- Device compromise (rooted phone, unlocked keystore) is out of scope.
