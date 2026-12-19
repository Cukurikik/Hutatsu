# Hutatsu Key Classification (A2, 2026-12-19)

Every key/token class in the system, where it may live, and what happens
at logout. **No secret values are recorded here or anywhere in the repo.**
Classes: PUBLIC (safe in app/repo), USER (per-account credential),
SERVER (must never ship in the app), OWNER (offline, owner-held).

## Supabase
| Key | Class | Lives | Logout |
|---|---|---|---|
| Project URL | PUBLIC | `environment.dart` dart-define | — |
| Anon/publishable key | PUBLIC | dart-define; RLS is the real gate | — |
| User access+refresh tokens | USER | platform session storage | signOut + local clear |
| Service-role key | SERVER | server/owner only, never app | — |
| Database password, JWT secret | OWNER | owner backup, mode-600 files | — |
| Auth provider client secrets (non-Google) | SERVER | Supabase Auth dashboard only | — |

## Cloudflare
| Key | Class | Lives | Logout |
|---|---|---|---|
| Workers public API URL + public key | PUBLIC | hardcoded in app | — |
| API token, account ID | SERVER | owner/CI only, never app | — |
| R2 access keys (extension packages, backups) | SERVER | Worker bindings/owner | — |
| Worker secrets (sync JWT, log intake) | SERVER | Worker secret store | — |

## Trackers (existing only; no new OAuth logins)
| Key | Class | Lives | Logout |
|---|---|---|---|
| AniList/MAL/Simkl/MangaBaka client IDs | PUBLIC | `environment.dart` | — |
| Tracker client secret (where provider requires) | PUBLIC-by-necessity in a public client; treat as identifier, not a secret; rotate if provider allows | `environment.dart` | — |
| User access/refresh tokens | USER | Hive boxes per tracker | **wiped by SessionWipe (A2)** |
| Discord user token | USER (full account access) | platform keystore only, never Hive/logs | **wiped by SessionWipe (A2)** |

## Firebase (not auth; Supabase is the only login)
| Key | Class | Lives | Logout |
|---|---|---|---|
| `google-services.json` / plist API keys | PUBLIC identifiers | app bundle (json not committed; CI secret) | — |
| Service-account keys | SERVER | owner only | — |
| App Check attestation | PUBLIC flow | Play Integrity/App Attest | — |

## App / device
| Key | Class | Lives | Logout |
|---|---|---|---|
| Release signing keystore + passwords | OWNER | owner backup; loss = no same-key updates | — |
| Debug signing key | PUBLIC-ish | dev machines | — |
| Kids/profile PIN hashes | USER | secure storage | kept (device profile, not account) |
| Backup encryption passphrase | USER | user-held; never stored plaintext | kept (user data) |
| Extension hash/signer pins | PUBLIC integrity data | Hive | kept (continuity) |

## Rules
1. SERVER/OWNER keys never enter the app, repo, logs, or chat reports.
2. USER credentials are wiped at logout (`SessionWipe`); device-profile
   data (PINs, library, pins) is not account data and survives.
3. PUBLIC keys are identifiers; security must come from RLS, hash
   binding, and consent gates — never from hiding a public key.
4. Any key exposed in chat is rotated by the owner; agents never quote
   values back.
