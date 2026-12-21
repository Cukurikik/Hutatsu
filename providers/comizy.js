// Comizy provider (built-in) - https://comizy.io
// Studied live 2026-12-21 (P0 RB3 isi ulang 26, ninth manga
// source; mangabuddy.com now lands here). Next.js SSR: every
// page carries __NEXT_DATA__ JSON. /latest items 24 (total
// >=10000, 416 pages, page 2 disjoint), /genres/<slug> items
// 24, /search?q= ssrItems (astral pet store 55 hits, first
// astral-pet-store; no-match 0 honestly), detail /<slug>
// initialManga (Astral Pet Store, Ongoing, 2022, genres,
// summary, cover rx.comizy.io bare 200 webp) but only the
// newest 50 chapters; the full list is the site's own API
// GET api.comizy.io/titles/<sqid>/chapters (284 chapters
// chapter-0..chapter-232 incl. splits). Reader
// /<slug>/chapter-<n> initialChapter.pages in one fetch
// (chapter 1: 17 webp pages; bare GET 403, Referer
// https://comizy.io/ 200 image/webp). Unknown slug is a
// real HTTP 404. Same day: mangahere.cc reader images are
// packed chapter_h.js eval (fanfox family), bato.to closed,
// mangago.me Cloudflare 403: blacklisted/not built.

var SOURCE_ID = 'comizy';
var SITE = 'https://comizy.io';
var API = 'https://api.comizy.io';
var UA = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 ' +
  '(KHTML, like Gecko) Chrome/131.0 Safari/537.36';

function getInfo() {
  return { name: 'Comizy', lang: 'en', baseUrl: SITE,
           logo: SITE + '/static/sites/comizy/logo.webp',
           type: 'manga', version: '1.0.0' };
}

function _get(url) {
  return fetch(url, { headers: { 'User-Agent': UA,
                                 'Referer': SITE + '/' } })
    .then(function (r) {
      if (!r.ok) throw new Error('Comizy: HTTP ' + r.status);
      return r.body || '';
    });
}

function _imgHeaders() {
  return { 'User-Agent': UA, 'Referer': SITE + '/' };
}

function _slugOf(url) {
  var s = String(url || '').replace(/^https?:\/\/[^/]+/, '');
  return s.replace(/^\/+|\/+$/g, '').split('/')[0];
}

function _pageProps(html) {
  var m = html.match(/__NEXT_DATA__[^>]*>([\s\S]*?)<\/script>/);
  if (!m) throw new Error('Comizy: no SSR data');
  return JSON.parse(m[1]).props.pageProps;
}

function _items(list) {
  var out = [], seen = {};
  list = list || [];
  for (var i = 0; i < list.length; i++) {
    var r = list[i];
    var slug = r.slug || _slugOf(r.url);
    if (!slug || !r.name || seen[slug]) continue;
    seen[slug] = true;
    var genres = [];
    var gs = r.genres || [];
    for (var j = 0; j < gs.length; j++) {
      if (gs[j] && gs[j].name) genres.push(gs[j].name);
    }
    out.push({
      id: slug,
      title: r.name,
      cover: r.cover || null,
      coverHeaders: _imgHeaders(),
      url: slug,
      type: 'manga',
      sourceId: SOURCE_ID,
      status: String(r.status || 'unknown').toLowerCase(),
      genres: genres
    });
  }
  return out;
}

function _latest(page) {
  return _get(SITE + '/latest?page=' + (page || 1))
    .then(function (html) { return _items(_pageProps(html).items); });
}

function _genre(slug, page) {
  return _get(SITE + '/genres/' + slug + '?page=' + (page || 1))
    .then(function (html) { return _items(_pageProps(html).items); });
}

var GENRE_ROWS = ['action', 'fantasy', 'romance', 'comedy'];

function popular(opts) {
  opts = opts || {};
  return _latest(opts.page || 1);
}

function getHome(opts) {
  var jobs = [
    _latest(1).then(function (items) {
      return { id: 'new', title: 'Latest Updates', items: items };
    })
  ];
  for (var i = 0; i < GENRE_ROWS.length; i++) {
    (function (genre) {
      jobs.push(_genre(genre, 1).then(function (items) {
        return items.length
          ? { id: 'genre:' + genre,
              title: genre.charAt(0).toUpperCase() + genre.slice(1),
              items: items }
          : null;
      }).catch(function () { return null; }));
    })(GENRE_ROWS[i]);
  }
  return Promise.all(jobs).then(function (rows) {
    var out = [];
    for (var j = 0; j < rows.length; j++) {
      if (rows[j]) out.push(rows[j]);
    }
    return out;
  });
}

function getHomePage(rowId, page, opts) {
  var id = String(rowId || '');
  if (id.indexOf('genre:') === 0) {
    var genre = id.slice(6).toLowerCase();
    if (!/^[a-z][a-z-]*$/.test(genre)) {
      throw new Error('Comizy: bad genre ' + genre);
    }
    return _genre(genre, page || 1);
  }
  return _latest(page || 1);
}

function search(query, page, opts) {
  var q = String(query || '').trim();
  if (!q) return Promise.resolve([]);
  return _get(SITE + '/search?q=' + encodeURIComponent(q) +
              '&page=' + (page || 1))
    .then(function (html) {
      return _items(_pageProps(html).ssrItems);
    });
}

function _chapterList(slug, chapters) {
  var out = [], seen = {};
  chapters = chapters || [];
  for (var i = 0; i < chapters.length; i++) {
    var c = chapters[i];
    if (!c || !c.slug || seen[c.slug]) continue;
    seen[c.slug] = true;
    var m = String(c.slug).match(/chapter-([0-9]+(?:\.[0-9]+)?)/);
    out.push({
      id: slug + '/' + c.slug,
      title: c.name || ('Chapter ' + (m ? m[1] : '')),
      number: m ? Number(m[1]) : 0,
      url: slug + '/' + c.slug,
      date: c.updated_at || c.updatedAt || c.date || null
    });
  }
  out.sort(function (a, b) { return a.number - b.number; });
  return out;
}

function _detailManga(slug) {
  return _get(SITE + '/' + slug).then(function (html) {
    var manga = _pageProps(html).initialManga;
    if (!manga || !manga.name) {
      throw new Error('Comizy: detail not found for ' + slug);
    }
    return manga;
  });
}

function _fullChapters(slug, manga) {
  if (!manga.id) {
    return Promise.resolve(_chapterList(slug, manga.chapters));
  }
  return _get(API + '/titles/' + encodeURIComponent(manga.id) +
              '/chapters')
    .then(function (body) {
      var data = JSON.parse(body).data || {};
      var chapters = _chapterList(slug, data.chapters);
      return chapters.length
        ? chapters : _chapterList(slug, manga.chapters);
    })
    .catch(function () {
      return _chapterList(slug, manga.chapters);
    });
}

function getChapters(url, opts) {
  var slug = _slugOf(url);
  return _detailManga(slug).then(function (manga) {
    return _fullChapters(slug, manga);
  }).then(function (chapters) {
    if (chapters.length === 0) {
      throw new Error('Comizy: no chapters for ' + slug);
    }
    return chapters;
  });
}

function getEpisodes(url, opts) { return getChapters(url, opts); }

function getDetail(url, opts) {
  var slug = _slugOf(url);
  return _detailManga(slug).then(function (manga) {
    return _fullChapters(slug, manga).then(function (chapters) {
      var genres = [], gs = manga.genres || [];
      for (var i = 0; i < gs.length; i++) {
        if (gs[i] && gs[i].name) genres.push(gs[i].name);
      }
      var authors = [], as = manga.authors || [];
      for (var j = 0; j < as.length; j++) {
        if (as[j] && as[j].name) authors.push(as[j].name);
      }
      return {
        id: slug,
        title: manga.name,
        cover: manga.cover || null,
        coverHeaders: _imgHeaders(),
        url: slug,
        description: manga.summary || '',
        status: String(manga.status || 'unknown').toLowerCase(),
        genres: genres,
        studios: authors,
        score: null,
        year: manga.releaseDate ? String(manga.releaseDate) : null,
        type: 'manga',
        sourceId: SOURCE_ID,
        episodes: chapters
      };
    });
  });
}

function getPages(chapterUrl) {
  var s = String(chapterUrl || '')
    .replace(/^https?:\/\/[^/]+/, '')
    .replace(/^\/+|\/+$/g, '');
  if (s.indexOf('/') < 0) {
    throw new Error('Comizy: bad chapter id ' + s);
  }
  return _get(SITE + '/' + s).then(function (html) {
    var chapter = _pageProps(html).initialChapter;
    var pages = (chapter && chapter.pages) || [];
    var out = [], seen = {};
    for (var i = 0; i < pages.length; i++) {
      var u = pages[i] && pages[i].url;
      if (!u || seen[u]) continue;
      seen[u] = true;
      out.push({ url: u, headers: _imgHeaders() });
    }
    if (out.length === 0) {
      throw new Error('Comizy: page list not found');
    }
    return out;
  });
}
