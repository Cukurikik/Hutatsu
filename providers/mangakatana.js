// MangaKatana provider (built-in) — https://mangakatana.com
// Studied live 2026-12-21 (P0 RB3 isi ulang 3, second manga source):
// plain server-rendered HTML, no bot challenge from the fleet.
// Catalog: GET / (latest updates, 74 items), /latest, /new-manga,
// pagination /page/<n>; item = div.item > div.wrap_img img cover +
// h3.title a[href=/manga/<slug>.<id>], scoped to #book_list (the
// page also carries #hot_update slick + #hot_book sidebar items
// that repeat on every page — re-studied live 2026-12-21 isi
// ulang 8: search "the" 55 div.item total, only 20 in #book_list).
// Genre rows (isi ulang 11, live 2026-12-21): /genre/<slug> serves
// the same #book_list (20 items; /genre/<slug>/page/2 another 20,
// overlap 0 for action/fantasy/romance/comedy; unknown slug 404;
// site menu lists 52 genre slugs). getHome exposes four genre rows
// through the existing row-id paging contract (getHomePage
// 'genre:<slug>') — no Dart genre contract needed. A failing genre
// row is omitted so one flaky genre never blanks the catalogue.
// Search: GET /?search=<q>&search_by=book_name, page N>1 is
// /page/<n>?search=<q>&search_by=book_name (the site's own
// pagination links; &page=<n> is ignored and repeats page 1).
// Detail: GET /manga/<slug>.<id> — h1.heading, og:image cover,
// div.summary p description, div.value.status, chapter rows
// div.chapters td div.chapter a[href=.../c<number>] + update_time.
// Chapter: GET /manga/<slug>.<id>/c<number> — page image URLs in the
// `var ytaw=[...]` JS array (i1.mangakatana.com/token/.../<n>.jpg,
// verified 200 JPEG 1137x1600). Blocked candidates this round
// (blacklist, not retried): komiku.org, weebcentral.com, mangafire.to
// (Cloudflare 403).

var SOURCE_ID = 'mangakatana';
var SITE = 'https://mangakatana.com';
var UA = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 ' +
  '(KHTML, like Gecko) Chrome/120.0 Safari/537.36';

function getInfo() {
  return { name: 'MangaKatana', lang: 'en', baseUrl: SITE,
           logo: SITE + '/static/img/fav.png', type: 'manga',
           version: '1.0.0' };
}

function _get(path) {
  return fetch(SITE + path, { headers: { 'User-Agent': UA } })
    .then(function (r) {
      if (!r.ok) throw new Error('MangaKatana: HTTP ' + r.status);
      return r.body || '';
    });
}

function _decode(s) {
  return String(s || '')
    .replace(/&amp;/g, '&').replace(/&quot;/g, '"')
    .replace(/&#0?39;|&apos;/g, "'").replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>').replace(/&nbsp;/g, ' ')
    .replace(/\s+/g, ' ').trim();
}

function _items(html, genreLabel) {
  // Item markup varies by page (home grid vs /new-manga vs search):
  // cover may be img src, img lazy-src, or picture source srcset, and
  // the title anchor may carry target="_blank". Parse per item chunk
  // instead of one rigid pattern.
  var out = [], seen = {};
  var scope = String(html || '');
  var start = scope.indexOf('id="book_list"');
  if (start >= 0) {
    var end = scope.indexOf('id="col_right"', start);
    scope = end > start ? scope.slice(start, end) : scope.slice(start);
  }
  var chunks = scope.split('<div class="item"');
  for (var i = 1; i < chunks.length; i++) {
    var chunk = chunks[i];
    var link = chunk.match(
      /href="https:\/\/mangakatana\.com\/manga\/([^"\/]+)"/);
    var title = chunk.match(
      /<h3 class="title">\s*<a [^>]*>([\s\S]*?)<\/a>/);
    if (!link || !title || seen[link[1]]) continue;
    var cover = chunk.match(/<img[^>]*(?:lazy-src|src)="([^"]+)"/) ||
      chunk.match(/<source srcset="([^"]+)"/);
    seen[link[1]] = true;
    out.push({
      id: link[1],
      title: _decode(title[1].replace(/<[^>]+>/g, '')),
      cover: cover ? cover[1] : null,
      url: link[1],
      type: 'manga',
      sourceId: SOURCE_ID,
      status: 'unknown',
      genres: genreLabel ? [genreLabel] : []
    });
  }
  return out;
}


function _catalog(path, page, genreLabel) {
  var p = page || 1;
  var url = p > 1 ? path + '/page/' + p : path;
  if (path === '/' && p > 1) url = '/page/' + p;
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
  return _catalog('/genre/' + genre.slug, 1, genre.title)
    .then(function (items) {
      return items.length
        ? { id: 'genre:' + genre.slug, title: genre.title, items: items }
        : null;
    })
    .catch(function () { return null; });
}

function popular(opts) {
  opts = opts || {};
  return _catalog('/new-manga', opts.page || 1);
}

function getHome(opts) {
  var jobs = [_catalog('/', 1), _catalog('/new-manga', 1)];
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
  if (rowId === 'new') return _catalog('/new-manga', page || 1);
  if (String(rowId || '').indexOf('genre:') === 0) {
    var slug = String(rowId).slice(6);
    if (!/^[a-z0-9-]+$/.test(slug)) {
      throw new Error('MangaKatana: bad genre slug ' + slug);
    }
    var label = slug.replace(/-/g, ' ')
      .replace(/\b\w/g, function (c) { return c.toUpperCase(); });
    return _catalog('/genre/' + slug, page || 1, label);
  }
  return _catalog('/', page || 1);
}

function search(query, page, opts) {
  var p = page || 1;
  var q = '?search=' + encodeURIComponent(String(query || '')) +
    '&search_by=book_name';
  var path = p > 1 ? '/page/' + p + q : '/' + q;
  return _get(path).then(_items);
}

function _slugOf(url) {
  var s = String(url || '');
  var m = s.match(/\/manga\/([^/?#]+)/);
  if (m) return m[1];
  return s.replace(/^\/+|\/+$/g, '');
}

function _chapters(html, slug) {
  var out = [], seen = {};
  var re = new RegExp(
    '<div class="chapter"><a href="https://mangakatana\\.com/manga/' +
    slug.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') +
    '/c([0-9]+(?:\\.[0-9]+)?)">([\\s\\S]*?)</a>' +
    '[\\s\\S]*?<div class="update_time">([^<]*)</div>', 'g');
  var m;
  while ((m = re.exec(html)) !== null) {
    var num = parseFloat(m[1]);
    if (seen[m[1]]) continue;
    seen[m[1]] = true;
    out.push({
      id: slug + '/c' + m[1],
      title: _decode(m[2].replace(/<[^>]+>/g, '')) ||
        ('Chapter ' + m[1]),
      number: num,
      url: slug + '/c' + m[1],
      date: _decode(m[3]) || null
    });
  }
  out.sort(function (a, b) { return a.number - b.number; });
  return out;
}

function getChapters(url, opts) {
  var slug = _slugOf(url);
  return _get('/manga/' + slug).then(function (html) {
    var eps = _chapters(html, slug);
    if (eps.length === 0) {
      throw new Error('MangaKatana: no chapters for ' + slug);
    }
    return eps;
  });
}

function getEpisodes(url, opts) { return getChapters(url, opts); }

function getDetail(url, opts) {
  var slug = _slugOf(url);
  return _get('/manga/' + slug).then(function (html) {
    var title = html.match(/<h1 class="heading">([\s\S]*?)<\/h1>/);
    var cover = html.match(/property="og:image" content="([^"]+)"/);
    var desc = html.match(
      /<div class="summary">[\s\S]*?<p>([\s\S]*?)<\/p>/);
    var status = html.match(
      /<div class="d-cell-small value status[^"]*">([^<]+)<\/div>/);
    var genres = [], gm;
    var gre = /<div class="genres">([\s\S]*?)<\/div>/;
    var gblock = html.match(gre);
    var gre2 = /<a href="https:\/\/mangakatana\.com\/genre\/[^"]+"[^>]*>([^<]+)<\/a>/g;
    var ghtml = gblock ? gblock[1] : '';
    while ((gm = gre2.exec(ghtml)) !== null) {
      var g = _decode(gm[1]);
      if (g && genres.indexOf(g) < 0) genres.push(g);
    }
    return {
      id: slug,
      title: title ? _decode(title[1].replace(/<[^>]+>/g, '')) : slug,
      cover: cover ? cover[1] : null,
      url: slug,
      description: desc ? _decode(desc[1].replace(/<[^>]+>/g, '')) : '',
      status: status ? _decode(status[1]).toLowerCase() : 'unknown',
      genres: genres,
      studios: [],
      year: null,
      type: 'manga',
      sourceId: SOURCE_ID,
      episodes: _chapters(html, slug)
    };
  });
}

function getPages(chapterUrl) {
  var s = String(chapterUrl || '');
  var path = s.indexOf('http') === 0
    ? s.replace(SITE, '')
    : '/manga/' + s.replace(/^\/+/, '');
  return _get(path).then(function (html) {
    // Page URLs live in JS arrays (var ytaw=[first page],
    // var thzq=[every page]); collect all token image URLs in
    // document order, dedupe by page number, sort by it.
    var byPage = {}, found = false;
    var re = /'(https:\/\/[a-z0-9.]*mangakatana\.com\/token\/[^']+\/(\d+)\.(?:jpg|png|webp))'/g, u;
    while ((u = re.exec(html)) !== null) {
      var n = parseInt(u[2], 10);
      if (byPage[n] == null) { byPage[n] = u[1]; found = true; }
    }
    if (!found) throw new Error('MangaKatana: page list not found');
    var nums = Object.keys(byPage).map(Number)
      .sort(function (a, b) { return a - b; });
    var out = [];
    for (var i = 0; i < nums.length; i++) {
      out.push({ url: byPage[nums[i]],
                 headers: { 'User-Agent': UA, 'Referer': SITE + path } });
    }
    return out;
  });
}
