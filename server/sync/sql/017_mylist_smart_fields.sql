-- Koleksi Cerdas v2: smart-collection evidence on My List rows
-- (VPS stage twin of supabase/migrations/
-- 20261218030000_mylist_smart_fields.sql).
--
-- CAVEAT: apply before a release that writes these columns
-- ships, on both stages, or the library bridge replay of the
-- new fields has nowhere to land. Idempotent: safe to re-run.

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
