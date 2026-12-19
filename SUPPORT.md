# Support channel (D12)

In-app bug reports and crash-report consent. Entry: Settings →
Share logs now opens the support page (`lib/features/support/
support_screen.dart`) instead of sending a log on one tap.

## What a report contains

- Only what the user types (capped at 200 chars, links dropped
  whole, secrets redacted), plus whatever they explicitly switch on
  for that report:
  - **Version & device** (default off): app version+build, device
    model + OS, form factor, content mode, source counts by
    ecosystem. Previewed on the page before sending.
  - **Diagnostic log** (default off): the in-app log, re-redacted
    before sending. `AppLogger.redact` strips emails, JWTs, keys,
    token/secret/title/query values, and reduces every URL to
    scheme+host — no path slug, no query string.
- Never: account/profile id, email, token, title, search query.
- One report per minute per owner+profile (intake spam guard).
- Reports go to the existing log-intake Worker; the reply reference
  is shown to quote. Sharing the log file by hand stays available.

## Crash consent

- Off by default for everyone, including installs that predate the
  switch. The support page switch is the only opt-in, stored per
  owner+profile in `app_prefs` (`SupportStore`).
- `CrashReports.enable()` (boot, after Firebase init) only marks the
  SDK reachable; collection follows the applied consent
  (`CrashReports.applyConsent`, driven by the injector's identity,
  incognito and consent listeners). Switching to a profile that
  never consented stops collection; incognito always pauses it and
  drops breadcrumbs.
- Breadcrumbs/custom keys stay the owner-approved `Observability`
  allowlist (mode, ecosystem, boot stage, route name) — unchanged.

## Fail-closed gates

Incognito on or identity not loaded: sending is blocked with an
honest message, granting crash consent is blocked, and stored
consent reads as off. Revoking consent stays possible in incognito.
If identity changes mid-send, the send is not attributed to the new
identity and does not start its cooldown.

## Follow-ups

- Localise the support page text (12 languages) when the l10n
  territory is free; it is literal English like the D3 page.
- Device/Emuly check at merge: fresh install → support page shows
  version/device preview, toggles default off, send returns a
  reference, crash switch persists per profile, incognito blocks.
