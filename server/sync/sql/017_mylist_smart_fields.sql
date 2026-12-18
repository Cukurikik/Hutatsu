-- Koleksi Cerdas v2: smart-collection evidence on My List rows
-- (VPS stage twin of supabase/migrations/
-- 20261218030000_mylist_smart_fields.sql).
--
-- CAVEAT: apply before a release that writes these columns
-- ships, on both stages, or the library bridge replay of the
-- new fields has nowhere to land. Idempotent: safe to re-run.

--
-- Bridge drain/coalesce: events captured before this migration
-- carry row_data without the new keys. They do NOT need to be
-- drained first — once these columns exist, the library bridge
-- normalizes a missing/null is_adult to false (never an explicit
-- NULL into the NOT NULL column) and coalesces the nullable
-- smart fields against the existing row (is_adult ORs), so a
-- pre-migration replay can neither jam the bridge nor
-- null-clobber evidence a newer build already landed. The one
-- hard order is this migration BEFORE a bridge/client build
-- that writes the new columns replays: before it lands, those
-- replays have nowhere to land.

alter table sync_api.mylist
  add column if not exists release_year integer
    check (release_year is null or release_year between 1900 and 2100),
  add column if not exists is_adult boolean not null default false,
  add column if not exists imdb_id text,
  add column if not exists genres jsonb,
  add column if not exists score integer
    check (score is null or score between 0 and 100),
  add column if not exists saved_from text;

alter table sync_api.profile_mylist
  add column if not exists release_year integer
    check (release_year is null or release_year between 1900 and 2100),
  add column if not exists is_adult boolean not null default false,
  add column if not exists imdb_id text,
  add column if not exists genres jsonb,
  add column if not exists score integer
    check (score is null or score between 0 and 100),
  add column if not exists saved_from text;
