# Personal setup (D3): onboarding genres, tracker import, personal rail

First-run flow (phone): brand -> account (sign in / sign up / guest)
-> **personal setup** -> profile picker -> app. Replay from
Settings -> How it works runs the same steps. TV onboarding is
unchanged this round.

## Genre picks

- Up to 5 genres from `GenreCatalog.genresFor(ZKind.anime,
  adult: false)`; the adult genre is never offered on this page.
- Stored per **owner + data profile** in `app_prefs`
  (`personal_setup:<owner>:genres` under the profile scope), so
  accounts/profiles on one phone never see each other's picks.
- Skip is always available and records only a done flag.

## Tracker import (existing accounts only)

- Offers every tracker in `TrackerHub` (AniList, MyAnimeList, Simkl,
  MangaBaka). Connect uses each tracker's existing OAuth flow; the
  page never prompts creating a tracker account.
- Import reads only the connected viewer's own library
  (`Tracker.fetchList`), newest first, capped at 200 adds per run
  (remainder reported; re-running continues where it left off).
- Entries marked private on the tracker are skipped. Titles already
  in My List (matched by source id, MAL id, AniList id, TMDB id, or
  IMDb id) are left untouched — import never overwrites or removes.
- Status is written before the My List add so the cloud row carries
  it. My List belongs to a signed-in Hutatsu account, so a guest sees
  an honest blocked state instead of a silent zero.
- `fetchList` returns [] for both an empty library and a read
  failure; the summary wording says exactly that.

## Fail-closed gates

- Incognito on: nothing saved, nothing imported, personal rail
  hidden. Flipping incognito re-merges Home immediately.
- Identity not loaded for the current user: same. The page re-reads
  the gate when the profile store finishes loading.
- Gate and identity are re-checked before every imported add;
  switching account or enabling incognito mid-import stops it.
  Adds already made stay (they are the user's own entries).

## Personal rail

- `PersonalGenreHomeRow` (`local:personal-genres`), composed in
  `HomeCubit` from sections already loaded — no extra fetch.
  Items matching picked genres, most matches first, deduped, cap 20.
- Sits under Continue, visible by default when it exists, honours a
  hidden entry in a saved layout, and re-enters visible for layouts
  saved before D3. The Settings home-rows editor does not list it
  yet (that surface is another round's territory); saving an
  arrangement there drops the entry and the composer re-adds it.
- Phone renders it; TV home does not consume home rows yet.

## Known follow-ups

- Localise the page strings (literals this round; l10n was another
  round's territory).
- Settings editor entry + TV rail.
- Device proof on a fresh install (Emuly) at merge time.
