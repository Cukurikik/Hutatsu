# Master Inventory — 32 Target Websites

**Date:** 2026-12-29  
**Summary:** **30 / 32** covered/implemented | **1 / 32** `RESTRICTED` (`animeindo.cloud` HTTP 403) | **1 / 32** `INVESTIGATING` (`animesub.web.id` client-side SPA)

## Group A — Indonesian Anime Streaming (12)

| # | Target URL | Status | Implementation | File / Notes |
|---|---|---|---|---|
| 1 | `https://anichin.my` | `IMPLEMENTED` | QuickJS (`animestream`) | `hutatsu-extensions/providers/animestream.js` (mirror, HTTP 200) |
| 2 | `https://samehadaku.li` | `IMPLEMENTED` | QuickJS (`animestream`) | `hutatsu-extensions/providers/animestream.js` (mirror, HTTP 200) |
| 3 | `https://animeindo.cloud` | `RESTRICTED` | None | HTTP 403 in live probe |
| 4 | `https://anoboy.be` | `IMPLEMENTED` | QuickJS (`animestream`) | `hutatsu-extensions/providers/animestream.js` (mirror, HTTP 200) |
| 5 | `https://animesub.web.id` | `INVESTIGATING` | None | HTTP 200; SSR HTML renders `skeleton-card` SPA placeholders |
| 6 | `https://animeplay.org` | `IMPLEMENTED` | QuickJS (`muvipro`) | `hutatsu-extensions/providers/muvipro.js` (mirror) + `idmuvi` extractor |
| 7 | `https://myanimeku.com` | `IMPLEMENTED` | QuickJS (`animestream`) | Added to `MIRRORS` (Themesia, `class="bs"`, HTTP 200) |
| 8 | `https://anime-indo.lol` | `TESTED` | QuickJS (`animeindo`) | `hutatsu-extensions/providers/animeindo.js` (fixture test passes) |
| 9 | `https://otakudesu.monster` | `TESTED` | QuickJS (`kotakanime`) | `hutatsu-extensions/providers/kotakanime.js` (HTTP 200, fixture test passes) |
| 10 | `https://otakudesu.me.uk` | `IMPLEMENTED` | QuickJS (`animestream`) | `hutatsu-extensions/providers/animestream.js` (mirror, HTTP 200) |
| 11 | `https://www.nontonanimeid.my.id` | `IMPLEMENTED` | QuickJS (`nontonanimeid-my`) | `hutatsu-extensions/providers/nontonanimeid-my.js` (contract test passes) |
| 12 | `https://animekhor.org` | `IMPLEMENTED` | QuickJS (`animestream`) | `hutatsu-extensions/providers/animestream.js` (mirror) |

## Group B — Movies, TV & Drama (8)

| # | Target URL | Status | Implementation | File / Notes |
|---|---|---|---|---|
| 13 | `https://lk21layarkacafilm.net/tv` | `IMPLEMENTED` | QuickJS (`muvipro`) | `hutatsu-extensions/providers/muvipro.js` + `idmuvi` extractor |
| 14 | `https://klikxxi.app` | `IMPLEMENTED` | QuickJS (`muvipro`) | `hutatsu-extensions/providers/muvipro.js` + `idmuvi` extractor |
| 15 | `https://bioskopkeren.top` | `TESTED` | Kotlin + QuickJS (`kebioskop`) | `Extension/src/id/kebioskop` & `hutatsu-extensions/providers/kebioskop.js` |
| 16 | `https://kitanonton2.living` | `IMPLEMENTED` | QuickJS (`kitanonton`) | `hutatsu-extensions/providers/kitanonton.js` (`indoxxi` theme, contract test passes) |
| 17 | `https://idlix.casa` | `IMPLEMENTED` | Kotlin + QuickJS (`muvipro`) | `Extension/src/id/muvipro` & `hutatsu-extensions/providers/muvipro.js` |
| 18 | `https://klikxxi.cc` | `IMPLEMENTED` | QuickJS (`muvipro`) | Redirects (2 hops) to `https://klikxxi.media/` (already in `muvipro.js`) |
| 19 | `https://indoxxidlix.tech` | `IMPLEMENTED` | QuickJS (`muvipro`) | `hutatsu-extensions/providers/muvipro.js` + `idmuvi` extractor |
| 20 | `https://drakorid.to` | `TESTED` | Kotlin + QuickJS (`drakor`) | `Extension/src/id/drakor` & `hutatsu-extensions/providers/drakor.js` |

## Group C — Donghua & Chinese Animation (12)

| # | Target URL | Status | Implementation | File / Notes |
|---|---|---|---|---|
| 21 | `https://animexin.dev` | `IMPLEMENTED` | QuickJS (`animestream`) | `hutatsu-extensions/providers/animestream.js` (mirror) |
| 22 | `https://nontondonghua.com` | `IMPLEMENTED` | QuickJS (`animestream`) | `hutatsu-extensions/providers/animestream.js` (mirror) |
| 23 | `https://anichin.co.uk` | `TESTED` | QuickJS (`toroflix`) | `hutatsu-extensions/providers/toroflix.js` (fixture test passes) |
| 24 | `https://anichin.co` | `TESTED` | QuickJS (`animestream`) | `hutatsu-extensions/providers/animestream.js` (fixture test passes) |
| 25 | `https://donghuanation.com` | `IMPLEMENTED` | QuickJS (`donghuanation`) | `hutatsu-extensions/providers/donghuanation.js` (contract test passes) |
| 26 | `https://www.donghuazone.com` | `TESTED` | QuickJS (`donghuazone`) | `hutatsu-extensions/providers/donghuazone.js` (fixture test passes) |
| 27 | `https://animechina.ws` | `TESTED` | QuickJS (`animechina`) | `hutatsu-extensions/providers/animechina.js` (fixture test passes) |
| 28 | `https://lmanime.com` | `IMPLEMENTED` | QuickJS (`animestream`) | `hutatsu-extensions/providers/animestream.js` (mirror) |
| 29 | `https://anichin.help` | `TESTED` | QuickJS (`tailwind`) | `hutatsu-extensions/providers/tailwind.js` (fixture test passes) |
| 30 | `https://v1.anichin.space` | `IMPLEMENTED` | QuickJS (`toroflix`) | `hutatsu-extensions/providers/toroflix.js` (mirror) |
| 31 | `https://donghuaria.com` | `IMPLEMENTED` | QuickJS (`animestream`) | `hutatsu-extensions/providers/animestream.js` (mirror) |
| 32 | `https://misterdonghua.com` | `IMPLEMENTED` | QuickJS (`animestream`) | `hutatsu-extensions/providers/animestream.js` (mirror) |
