# Official plugin index (schema v2)

Source of truth for the official Hutatsu plugin index served read-only at
`https://hutatsu-assets.njirlah.workers.dev/ext-index/plugins/index.json`.

- `registry.json` — seed registry. It never carries hashes; the generator
  computes `sha256` (artifact bytes) and `entrySha256` (entry bytes, new in
  schema v2) from the exact seed files, closing the v1 install-time TOFU
  gap where the entry was pinned as-is.
- `<slug>/<version>/artifact.json` + `entry.json` — declarative seed
  documents. Entries are data, never code; non-declarative runtimes are
  refused by the parser in `lib/core/extensions/official_plugin_index.dart`.
- `index.json` — generated. Never edit by hand.

## Regenerate / verify

```sh
dart run tool/generate_official_plugin_index.dart           # fresh generatedAt
dart run tool/generate_official_plugin_index.dart --check   # seed/hash match
dart run tool/generate_official_plugin_index.dart --check-fresh
```

The app refuses an index older than 30 days, so republish is mandatory
before `generatedAt + 30 days` even when nothing changed. Scheduled
republish becomes due at 21 days.

## Scheduled republish

`.github/workflows/official-plugin-index-republish.yml` runs weekly
(Monday 03:17 UTC) and on manual dispatch: verify seed, regenerate,
upload every artifact/entry to R2 first and `index.json` last, verify the
live index byte-for-byte against the regenerated one, then commit the
regenerated index. It needs repository secrets `R2_ACCOUNT_ID`,
`R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` (bucket from `vars.R2_BUCKET`,
default `hutatsu-public-assets`). Without them the job fails loudly; it
never pretends to publish. Cron only runs from the default branch, and
the app must ship the v2 parser before the v2 index goes live (a v1
parser refuses schema v2 fail-closed).

## Add a plugin

1. Add `<slug>/<version>/artifact.json` and `entry.json` (declarative,
   identity/hooks matching the registry entry).
2. Add the registry entry (no hashes).
3. Regenerate, run `--check`, and publish artifact + entry before index.
