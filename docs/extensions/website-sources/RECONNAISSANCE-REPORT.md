# Reconnaissance Report

**Date:** 2026-12-29  
**Method:** Non-invasive HTTP probes (`curl -L --max-time 10`) and SSR HTML marker inspection.

## Live Probe Results

| Original URL | Final URL | HTTP | Redirects | Time | Theme / Structure Notes |
|---|---|---|---|---|---|
| `https://samehadaku.li` | `https://samehadaku.li/` | 200 | 0 | 0.58s | `animestream` mirror |
| `https://anoboy.be` | `https://anoboy.be/` | 200 | 0 | 0.43s | `animestream` mirror |
| `https://otakudesu.monster` | `https://otakudesu.monster/` | 200 | 0 | 0.81s | `kotakanime` primary site |
| `https://otakudesu.me.uk` | `https://otakudesu.me.uk/` | 200 | 0 | 0.71s | `animestream` mirror |
| `https://animeindo.cloud` | `https://animeindo.cloud/` | 403 | 0 | 0.11s | `RESTRICTED` (access denied) |
| `https://anichin.my` | `https://anichin.my/` | 200 | 0 | 0.63s | `animestream` mirror |
| `https://animesub.web.id` | `https://animesub.web.id/` | 200 | 0 | 3.01s | `70 KB`; client-side SPA (`skeleton-card`), uses `img.animesub.web.id` & `video.animesub.web.id` |
| `https://myanimeku.com` | `https://myanimeku.com/` | 200 | 0 | 2.95s | `103 KB`; `themesia`, `class="bs"` (`animestream` compatible) |
| `https://www.nontonanimeid.my.id` | `https://www.nontonanimeid.my.id/` | 200 | 0 | 0.26s | `347 KB`; `<article class="anime-card">`, `<form action='/search' method='get'>` |
| `https://kitanonton2.living` | `https://kitanonton2.living/` | 200 | 0 | 0.61s | `356 KB`; `wp-content/themes/indoxxi`, `<form id="searchform">`, `movies-list` |
| `https://klikxxi.cc` | `https://klikxxi.media/` | 200 | 2 | 1.87s | Redirects to `klikxxi.media` (already in `muvipro.js`) |
| `https://donghuanation.com` | `https://donghuanation.com/` | 200 | 0 | 1.84s | `221 KB`; `<div class="anime-card">`, `href="/anime/<slug>"` |
