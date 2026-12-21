// MangaGoku provider (built-in) — https://www.mangagoku.com
// Studied live 2026-12-21 (P0 RB3 isi ulang 12, third manga source):
// Next.js SSR, no bot challenge from the fleet. Catalog lists:
// /manga-list/latest-manga|hot-manga|new-manga (?page=<n>, 24 cards
// each, page 2 disjoint), genre /genre/<slug> (?page=<n>, 24 cards),
// search /search?q=<q>&page=<n> (28 cards, page 2 disjoint, no-match
// returns 0 cards honestly). Card = h3 > a[href=/manga/<slug>
// title=...] with the cover <img> just before it in the same card.
// Detail: /manga/<slug> — h1 title, og:image cover, synopsis <p>,
// Status Ongoing/Completed. The SSR chapter list only carries the
// first + latest 10 chapters; the site's own full list is
// GET /api/manga/<slug>/chapters -> {success,data:{chapters:[
// {chapter_name,chapter_slug,chapter_num,updated_at}]}} (verified:
// a-match-with-me 30 chapters ch1..28 incl. decimals, unknown slug
// 404). PAGINATION (isi ulang 13): that API pages at limit=50 by
// default with data.pagination {total,limit,offset,has_more} —
// one-piece total 1389 but only the newest 50 came back, so
// chapters 0..1153 were unreachable. ?limit=500&offset=<n> pages
// cleanly (offset 1350 -> last 39, has_more false); getChapters
// follows has_more until total is collected. Chapter: /manga/<slug>/chapter-<n> — page images
// img-r1.2xstorage.com/<slug>/<n>/<page>.webp (verified 89 pages,
// 200 image/webp only with Referer https://www.mangagoku.com/;
// plain request 403, so covers/pages carry coverHeaders/headers).
// Detail metadata (isi ulang 13, probed live 2026-12-21): the
// page carries several JSON-LD blocks; only the @type Book block
// is the title's own (Organization/WebPage author = MangaGoku
// itself, and the 57 /genre/ links are the site menu, NOT this
// title's genres). Book gives real genre[] (a-match-with-me:
// Drama/Action/School life/Shounen/Manga; solo-leveling 19),
// author[] Person names (MIMIC; Eiichirou Oda), aggregateRating
// ratingValue/bestRating (4.90/5, 4.80/5) -> score /100.
// Blocked candidates this round (blacklist, not retried):
// mangapark.io, manhuafast.com, mangareader.to, komikcast.lol,
// v8.kiryuu.to (Cloudflare 403); bato.to closed; mangahere.cc
// chapter images obfuscated (dm5_key empty) — not built.

var SOURCE_ID = 'mangagoku';
var SITE = 'https://www.mangagoku.com';
var UA = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 ' +
  '(KHTML, like Gecko) Chrome/131.0 Safari/537.36';

function getInfo() {
  return { name: 'MangaGoku', lang: 'en', baseUrl: SITE,
           logo: SITE + '/images/goku/logo.png', type: 'manga',
           version: '1.0.0' };
}

function _get(path) {
  return fetch(SITE + path, { headers: { 'User-Agent': UA } })
    .then(function (r) {
      if (!r.ok) throw new Error('MangaGoku: HTTP ' + r.status);
      return r.body || '';
    });
}

function _decode(s) {
  return String(s || '')
    .replace(/&amp;/g, '&').replace(/&quot;/g, '"')
    .replace(/&#x27;|&#0?39;|&apos;/g, "'").replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>').replace(/&nbsp;|&#160;/g, ' ')
    .replace(/\s+/g, ' ').trim();
}

function _imgHeaders() {
  return { 'User-Agent': UA, 'Referer': SITE + '/' };
}

function _items(html, genreLabel) {
  var out = [], seen = {};
  var re = /<h3[^>]*><a href="\/manga\/([a-z0-9-]+)" title="([^"]*)"/g;
  var m;
  while ((m = re.exec(html)) !== null) {
    if (seen[m[1]]) continue;
    var seg = html.slice(Math.max(0, m.index - 2500), m.index);
    var imgs = seg.match(/<img src="([^"]+)"/g);
    var cover = null;
    if (imgs && imgs.length) {
      cover = imgs[imgs.length - 1].match(/src="([^"]+)"/)[1];
    }
    seen[m[1]] = true;
    out.push({
      id: m[1],
      title: _decode(m[2]),
      cover: cover,
      coverHeaders: _imgHeaders(),
      url: m[1],
      type: 'manga',
      sourceId: SOURCE_ID,
      status: 'unknown',
      genres: genreLabel ? [genreLabel] : []
    });
  }
  return out;
}

function _list(path, page, genreLabel) {
  var p = page || 1;
  var url = p > 1 ? path + '?page=' + p : path;
  return _get(url).then(function (html) {
    return _items(html, genreLabel);
  });
}

var GENRE_ROWS = [
  { slug: 'action', title: 'Action' },
  { slug: 'fantasy', title: 'Fantasy' },
  { slug: 'romance', title: 'Romance' },
  { slug: 'comedy', title: 'Comedy' }
];

function _genreRow(genre) {
  return _list('/genre/' + genre.slug, 1, genre.title)
    .then(function (items) {
      return items.length
        ? { id: 'genre:' + genre.slug, title: genre.title, items: items }
        : null;
    })
    .catch(function () { return null; });
}

function popular(opts) {
  opts = opts || {};
  return _list('/manga-list/hot-manga', opts.page || 1);
}

function getHome(opts) {
  var jobs = [_list('/manga-list/latest-manga', 1),
              _list('/manga-list/new-manga', 1)];
  for (var i = 0; i < GENRE_ROWS.length; i++) {
    jobs.push(_genreRow(GENRE_ROWS[i]));
  }
  return Promise.all(jobs).then(function (rows) {
    var out = [
      { id: 'latest', title: 'Latest Updates', items: rows[0] },
      { id: 'new', title: 'New Manga', items: rows[1] }
    ];
    for (var j = 2; j < rows.length; j++) {
      if (rows[j]) out.push(rows[j]);
    }
    return out;
  });
}

function getHomePage(rowId, page, opts) {
  if (rowId === 'new') return _list('/manga-list/new-manga', page || 1);
  if (String(rowId || '').indexOf('genre:') === 0) {
    var slug = String(rowId).slice(6);
    if (!/^[a-z0-9-]+$/.test(slug)) {
      throw new Error('MangaGoku: bad genre slug ' + slug);
    }
    var label = slug.replace(/-/g, ' ')
      .replace(/\b\w/g, function (c) { return c.toUpperCase(); });
    return _list('/genre/' + slug, page || 1, label);
  }
  return _list('/manga-list/latest-manga', page || 1);
}

function search(query, page, opts) {
  var q = String(query || '').trim();
  if (!q) return Promise.resolve([]);
  var p = page || 1;
  var path = '/search?q=' + encodeURIComponent(q) +
    (p > 1 ? '&page=' + p : '');
  return _get(path).then(function (html) { return _items(html); });
}

function _slugOf(url) {
  var s = String(url || '');
  var m = s.match(/\/manga\/([a-z0-9-]+)/);
  if (m) return m[1];
  return s.replace(/^\/+|\/+$/g, '');
}

function _chapterPage(slug, offset) {
  return _get('/api/manga/' + slug + '/chapters?limit=500&offset=' + offset)
    .then(function (body) { return JSON.parse(body); });
}

function getChapters(url, opts) {
  var slug = _slugOf(url);
  return _chapterPage(slug, 0).then(function (first) {
    var data = (first && first.data) || {};
    var page = data.pagination || {};
    var total = Number(page.total) || (data.chapters || []).length;
    var limit = Number(page.limit) || 500;
    var jobs = [];
    // Follow has_more/total: a long series must not stop at the
    // newest page (one-piece: 1389 total, default page = 50).
    for (var offset = limit; offset < total && jobs.length < 40;
         offset += limit) {
      jobs.push(_chapterPage(slug, offset));
    }
    return Promise.all(jobs).then(function (rest) {
      var rows = (data.chapters || []).slice();
      for (var i = 0; i < rest.length; i++) {
        rows = rows.concat((rest[i].data || {}).chapters || []);
      }
      var out = [], seen = {};
      for (var j = 0; j < rows.length; j++) {
        var r = rows[j];
        if (!r.chapter_slug || seen[r.chapter_slug]) continue;
        seen[r.chapter_slug] = true;
        out.push({
          id: slug + '/' + r.chapter_slug,
          title: r.chapter_name || ('Chapter ' + r.chapter_num),
          number: Number(r.chapter_num),
          url: slug + '/' + r.chapter_slug,
          date: r.updated_at || null
        });
      }
      if (out.length === 0) {
        throw new Error('MangaGoku: no chapters for ' + slug);
      }
      out.sort(function (a, b) { return a.number - b.number; });
      return out;
    });
  });
}

function getEpisodes(url, opts) { return getChapters(url, opts); }

function _bookLd(html) {
  // Only the Book JSON-LD block describes this title; the
  // Organization/WebPage blocks name MangaGoku as author and
  // must never leak into studios/genres.
  var re = /<script type="application\/ld\+json">([\s\S]*?)<\/script>/g, m;
  while ((m = re.exec(html)) !== null) {
    try {
      var d = JSON.parse(m[1]);
      if (d && d['@type'] === 'Book') return d;
    } catch (e) { /* malformed block: keep looking */ }
  }
  return null;
}

function _bookGenres(book) {
  var out = [], rows = (book && book.genre) || [];
  if (typeof rows === 'string') rows = [rows];
  for (var i = 0; i < rows.length; i++) {
    var g = _decode(rows[i]);
    if (g && out.indexOf(g) < 0) out.push(g);
  }
  return out;
}

function _bookAuthors(book) {
  var out = [], rows = (book && book.author) || [];
  if (!Array.isArray(rows)) rows = [rows];
  for (var i = 0; i < rows.length; i++) {
    var name = _decode(typeof rows[i] === 'string'
      ? rows[i] : (rows[i] && rows[i].name));
    if (name && name !== 'MangaGoku' && out.indexOf(name) < 0) {
      out.push(name);
    }
  }
  return out;
}

function _bookScore(book) {
  var r = book && book.aggregateRating;
  if (!r) return null;
  var value = Number(r.ratingValue), best = Number(r.bestRating) || 5;
  if (!(value > 0) || !(best > 0)) return null;
  var score = Math.round(value / best * 100);
  return score > 100 ? 100 : score;
}

function getDetail(url, opts) {
  var slug = _slugOf(url);
  return Promise.all([_get('/manga/' + slug), getChapters(slug)])
    .then(function (parts) {
      var html = parts[0];
      var title = html.match(/<h1[^>]*>([\s\S]*?)<\/h1>/);
      var cover = html.match(/property="og:image" content="([^"]+)"/);
      var text = _decode(html.replace(/<[^>]+>/g, ' '));
      var status = text.match(/Status\s+(Ongoing|Completed)/);
      // Synopsis is the longest real <p>; skip nav/SEO boilerplate.
      var desc = '', pm;
      var pre = /<p[^>]*>([\s\S]*?)<\/p>/g;
      while ((pm = pre.exec(html)) !== null) {
        var t = _decode(pm[1].replace(/<[^>]+>/g, ' '));
        if (t.length > desc.length &&
            t.indexOf('There are many reasons') < 0 &&
            t.indexOf('contact us') < 0 &&
            t.indexOf('Search manga') < 0 &&
            t.indexOf('@context') < 0) {
          desc = t;
        }
      }
      var book = _bookLd(html);
      return {
        id: slug,
        title: title ? _decode(title[1].replace(/<[^>]+>/g, '')) : slug,
        cover: cover ? cover[1] : null,
        coverHeaders: _imgHeaders(),
        url: slug,
        description: desc || _decode(book && book.description),
        status: status ? status[1].toLowerCase() : 'unknown',
        genres: _bookGenres(book),
        studios: _bookAuthors(book),
        score: _bookScore(book),
        year: null,
        type: 'manga',
        sourceId: SOURCE_ID,
        episodes: parts[1]
      };
    });
}

function getPages(chapterUrl) {
  var s = String(chapterUrl || '');
  var path = s.indexOf('http') === 0
    ? s.replace(SITE, '')
    : '/manga/' + s.replace(/^\/+/, '');
  var slug = _slugOf(path);
  return _get(path).then(function (html) {
    var byPage = {}, found = false;
    var re = new RegExp(
      'https://[^"\\\\ ]+/' +
      slug.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') +
      '/[^"\\\\ ]+/(\\d+)\\.(?:webp|jpg|png)', 'g');
    var u;
    while ((u = re.exec(html)) !== null) {
      var n = parseInt(u[1], 10);
      if (byPage[n] == null) { byPage[n] = u[0]; found = true; }
    }
    if (!found) throw new Error('MangaGoku: page list not found');
    var nums = Object.keys(byPage).map(Number)
      .sort(function (a, b) { return a - b; });
    var out = [];
    for (var i = 0; i < nums.length; i++) {
      out.push({ url: byPage[nums[i]], headers: _imgHeaders() });
    }
    return out;
  });
}
