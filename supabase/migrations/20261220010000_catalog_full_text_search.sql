-- BE12: full-text search katalog Postgres (seam siap apply).
--
-- GERBANG BE1: file ini TIDAK boleh di-apply ke produksi tanpa
-- persetujuan owner lewat gerbang apply BE1 (sidik jari rencana,
-- backup segar drill-terverifikasi, dry-run lulus). Ronde ini hanya
-- menyiapkan migrasi + seam klien; tidak ada apply, tidak ada
-- aktivasi UI, dan seam klien fail-closed sampai apply terkonfirmasi.
--
-- Katalog Hutatsu datang dari provider/ekstensi, jadi belum ada tabel
-- katalog di Postgres. Migrasi ini membuat tabel indeks katalog yang
-- diisi jalur server (service_role saja), kolom tsvector generated
-- berbobot judul A > judul alternatif B > kreator C > sinopsis D
-- dengan config 'simple' (katalog multibahasa, tanpa stemming satu
-- bahasa), index GIN, dan satu RPC pencarian sebagai satu-satunya
-- pintu baca. RLS menyala tanpa policy dan tanpa grant langsung:
-- anon/public dicabut, hanya `authenticated` boleh execute RPC.
-- Bobot rank {D 0.1, C 0.2, B 0.4, A 1.0} sama dengan fondasi klien
-- BE12; tsquery dibangun klien dari token tervalidasi, RPC tetap
-- memvalidasi ulang (panjang, kind, tahun, limit) karena RPC tidak
-- percaya klien. Urutan deterministik skor -> popularitas -> id
-- dengan paginasi keyset-only.

-- to_tsvector dengan nama config tidak immutable bagi kolom
-- generated, jadi ekspresi bobot dibungkus fungsi IMMUTABLE dengan
-- config 'simple' yang memang tetap (pola baku Postgres/Supabase).
create or replace function public.catalog_search_tsvector(
  p_title text,
  p_alt_titles text[],
  p_creators text[],
  p_synopsis text
)
returns tsvector
language sql
immutable
as $$
  select
    setweight(to_tsvector('simple', coalesce(p_title, '')), 'A') ||
    setweight(
      to_tsvector('simple', coalesce(array_to_string(p_alt_titles, ' '), '')),
      'B') ||
    setweight(
      to_tsvector('simple', coalesce(array_to_string(p_creators, ' '), '')),
      'C') ||
    setweight(to_tsvector('simple', coalesce(p_synopsis, '')), 'D')
$$;

create table if not exists public.catalog_entries (
  id text not null check (length(id) between 1 and 256),
  kind text not null check (kind in (
    'anime', 'manga', 'light_novel', 'movie', 'tv')),
  title text not null check (length(title) between 1 and 512),
  alt_titles text[] not null default '{}',
  creators text[] not null default '{}',
  synopsis text not null default '' check (length(synopsis) <= 8192),
  genres text[] not null default '{}',
  year int check (year is null or year between 1900 and 2100),
  popularity double precision not null default 0
    check (popularity >= 0 and popularity < 'Infinity'::double precision),
  updated_at timestamptz not null default now(),
  search_tsv tsvector generated always as (
    public.catalog_search_tsvector(title, alt_titles, creators, synopsis)
  ) stored,
  primary key (id)
);

create index if not exists catalog_entries_search_tsv_gin
  on public.catalog_entries using gin (search_tsv);
create index if not exists catalog_entries_genres_gin
  on public.catalog_entries using gin (genres);
create index if not exists catalog_entries_kind_year_idx
  on public.catalog_entries (kind, year);

alter table public.catalog_entries enable row level security;
revoke all on public.catalog_entries from public, anon, authenticated;

create or replace function public.search_catalog(
  p_tsquery text,
  p_kind text default null,
  p_genres text[] default null,
  p_year_min int default null,
  p_year_max int default null,
  p_limit int default 20,
  p_cursor_score double precision default null,
  p_cursor_popularity double precision default null,
  p_cursor_id text default null
)
returns table (
  id text,
  kind text,
  title text,
  year int,
  genres text[],
  popularity double precision,
  score double precision
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_query tsquery;
  v_limit int := coalesce(p_limit, 20);
begin
  if p_tsquery is null or length(p_tsquery) < 1
      or length(p_tsquery) > 500 then
    raise exception 'invalid_tsquery' using errcode = '22023';
  end if;
  begin
    v_query := p_tsquery::tsquery;
  exception when others then
    raise exception 'invalid_tsquery' using errcode = '22023';
  end;
  if v_query::text = '' then
    raise exception 'invalid_tsquery' using errcode = '22023';
  end if;
  if p_kind is not null and p_kind not in (
      'anime', 'manga', 'light_novel', 'movie', 'tv') then
    raise exception 'invalid_kind' using errcode = '22023';
  end if;
  if p_genres is not null and (
      array_length(p_genres, 1) > 5
      or exists (
        select 1 from unnest(p_genres) as g
        where g !~ '^[a-z0-9][a-z0-9-]{0,63}$')) then
    raise exception 'invalid_genres' using errcode = '22023';
  end if;
  if (p_year_min is not null and p_year_min not between 1900 and 2100)
      or (p_year_max is not null and p_year_max not between 1900 and 2100)
      or (p_year_min is not null and p_year_max is not null
          and p_year_min > p_year_max) then
    raise exception 'invalid_year_range' using errcode = '22023';
  end if;
  if v_limit < 1 or v_limit > 50 then
    raise exception 'invalid_limit' using errcode = '22023';
  end if;
  if (p_cursor_score is null) <> (p_cursor_popularity is null)
      or (p_cursor_score is null) <> (p_cursor_id is null) then
    raise exception 'invalid_cursor' using errcode = '22023';
  end if;

  return query
  select ranked.id, ranked.kind, ranked.title, ranked.year,
    ranked.genres, ranked.popularity, ranked.score
  from (
    select e.id, e.kind, e.title, e.year, e.genres, e.popularity,
      ts_rank_cd(
        array[0.1, 0.2, 0.4, 1.0]::real[], e.search_tsv, v_query
      )::double precision as score
    from public.catalog_entries e
    where e.search_tsv @@ v_query
      and (p_kind is null or e.kind = p_kind)
      and (p_genres is null or e.genres @> p_genres)
      and (p_year_min is null or e.year >= p_year_min)
      and (p_year_max is null or e.year <= p_year_max)
  ) ranked
  where p_cursor_id is null
    or ranked.score < p_cursor_score
    or (ranked.score = p_cursor_score
        and ranked.popularity < p_cursor_popularity)
    or (ranked.score = p_cursor_score
        and ranked.popularity = p_cursor_popularity
        and ranked.id > p_cursor_id)
  order by ranked.score desc, ranked.popularity desc, ranked.id asc
  limit v_limit;
end;
$$;

revoke all on function public.search_catalog(
  text, text, text[], int, int, int,
  double precision, double precision, text)
  from public, anon;
grant execute on function public.search_catalog(
  text, text, text[], int, int, int,
  double precision, double precision, text)
  to authenticated;
