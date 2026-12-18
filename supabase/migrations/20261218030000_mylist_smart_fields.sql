-- Koleksi Cerdas v2: smart-collection evidence on My List rows.
--
-- release_year / is_adult / imdb_id / genres / score / saved_from
-- ride the cloud row so a reinstall or second device judges
-- year rules and the Kids gate from the same facts the saving
-- device had, instead of starting unknown/unmarked.
--
-- CAVEAT: this migration MUST be applied before a release that
-- writes these columns ships; until then the columns do not
-- exist on the live project. Idempotent: safe to re-run.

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

alter table public.mylist
  add column if not exists release_year integer
    check (release_year is null or release_year between 1900 and 2100),
  add column if not exists is_adult boolean not null default false,
  add column if not exists imdb_id text,
  add column if not exists genres jsonb,
  add column if not exists score integer
    check (score is null or score between 0 and 100),
  add column if not exists saved_from text;

alter table public.profile_mylist
  add column if not exists release_year integer
    check (release_year is null or release_year between 1900 and 2100),
  add column if not exists is_adult boolean not null default false,
  add column if not exists imdb_id text,
  add column if not exists genres jsonb,
  add column if not exists score integer
    check (score is null or score between 0 and 100),
  add column if not exists saved_from text;
