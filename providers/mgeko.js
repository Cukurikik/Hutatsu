// Mgeko provider (built-in) - https://www.mgeko.cc
// Studied live 2026-12-21 (P0 RB3 isi ulang 24, eighth manga
// source): catalog is a JSON API the browse page itself calls,
// GET /browse-comics/ink/?page&sort&safe_mode=0[&q][&include_genres]
// (latest page 1: 24 of 7723 total / 322 pages, page 2 disjoint,
// q=astral 3 hits, no-match 0 honestly, include_genres=Action
// 4809, sort=popular_weekly works). Detail /manga/<slug>/ SSR
// h1.novel-title + cover data-src imgsrv5.com (bare 200) +
// Summary text; unknown slug is a real HTTP 404. Full chapter
// list /manga/<slug>/all-chapters/ (Astral Pet Store 233 unique
// /reader/en/<slug>-chapter-<n>-eng-li/, n=0..232). Reader page
// carries every page image in one fetch (chapter 1: 23
// img.mgr-page imgsrv5.com jpgs, bare GET 200 JPEG 90350 bytes
// ffd8ff, Referer sent anyway). Kiryuu v8 + Softkomik chapter
// images were Cloudflare 403 the same day: blacklisted, not
// retried, not built.

var SOURCE_ID = 'mgeko';
var SITE = 'https://www.mgeko.cc';
var UA = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 ' +
  '(KHTML, like Gecko) Chrome/131.0 Safari/537.36';

function getInfo() {
  return { name: 'Mgeko', lang: 'en', baseUrl: SITE,
           logo: SITE + '/static/img/logo_200x200.png',
           type: 'manga', version: '1.0.0' };
}

function _get(path) {
  return fetch(SITE + path, { headers: { 'User-Agent': UA } })
    .then(function (r) {
      if (!r.ok) throw new Error('Mgeko: HTTP ' + r.status);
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

function _slugOf(url) {
  var s = String(url || '');
  var m = s.match(/\/manga\/([a-z0-9-]+)/i);
  if (m) return m[1];
  return s.replace(/^\/+|\/+$/g, '');
}

function _ink(params) {
  var qs = [];
  for (var k in params) {
    if (params[k] !== '' && params[k] != null) {
      qs.push(k + '=' + encodeURIComponent(params[k]));
    }
  }
  return _get('/browse-comics/ink/?' + qs.join('&'))
    .then(function (body) {
      var data = JSON.parse(body);
      return data.results || [];
    });
}

function _items(results) {
  var out = [], seen = {};
  for (var i = 0; i < results.length; i++) {
    var r = results[i];
    var slug = _slugOf(r.url);
    if (!slug || !r.title || seen[slug]) continue;
    seen[slug] = true;
    out.push({
      id: slug,
      title: _decode(r.title),
      cover: r.cover || null,
      coverHeaders: _imgHeaders(),
      url: slug,
      type: 'manga',
      sourceId: SOURCE_ID,
      status: String(r.status || 'unknown').toLowerCase(),
      genres: r.genres || []
    });
  }
  return out;
}

function _list(sort, genre, page) {
  return _ink({
    page: page || 1, sort: sort, safe_mode: '0',
    include_genres: genre || ''
  }).then(_items);
}

var GENRE_ROWS = ['Action', 'Fantasy', 'Romance', 'Comedy'];

function popular(opts) {
  opts = opts || {};
  return _list('popular_weekly', '', opts.page || 1);
}

function getHome(opts) {
  var jobs = [
    _list('latest', '', 1).then(function (items) {
      return { id: 'new', title: 'Latest Updates', items: items };
    }),
    _list('popular_weekly', '', 1).then(function (items) {
      return items.length
        ? { id: 'popular', title: 'Popular This Week', items: items }
        : null;
    }).catch(function () { return null; })
  ];
  for (var i = 0; i < GENRE_ROWS.length; i++) {
    (function (genre) {
      jobs.push(_list('latest', genre, 1).then(function (items) {
        return items.length
          ? { id: 'genre:' + genre, title: genre, items: items }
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
    var genre = id.slice(6);
    if (!/^[A-Za-z][A-Za-z ]*$/.test(genre)) {
      throw new Error('Mgeko: bad genre ' + genre);
    }
    return _list('latest', genre, page || 1);
  }
  if (id === 'popular') return _list('popular_weekly', '', page || 1);
  return _list('latest', '', page || 1);
}

function search(query, page, opts) {
  var q = String(query || '').trim();
  if (!q) return Promise.resolve([]);
  return _ink({
    page: page || 1, sort: 'latest', safe_mode: '0', q: q
  }).then(_items);
}

function _chapters(html, slug) {
  var out = [], seen = {};
  var re = /href="\/reader\/en\/([a-z0-9-]+-chapter-([0-9]+(?:\.[0-9]+)?)-eng-li)\/"/g;
  var m;
  while ((m = re.exec(html)) !== null) {
    if (seen[m[1]]) continue;
    seen[m[1]] = true;
    var number = Number(m[2]);
    out.push({
      id: m[1],
      title: 'Chapter ' + m[2],
      number: number,
      url: m[1],
      date: null
    });
  }
  out.sort(function (a, b) { return a.number - b.number; });
  return out;
}

function getChapters(url, opts) {
  var slug = _slugOf(url);
  return _get('/manga/' + slug + '/all-chapters/')
    .then(function (html) {
      var chapters = _chapters(html, slug);
      if (chapters.length === 0) {
        throw new Error('Mgeko: no chapters for ' + slug);
      }
      return chapters;
    });
}

function getEpisodes(url, opts) { return getChapters(url, opts); }

function getDetail(url, opts) {
  var slug = _slugOf(url);
  return Promise.all([
    _get('/manga/' + slug + '/'),
    _get('/manga/' + slug + '/all-chapters/')
  ]).then(function (pages) {
    var html = pages[0];
    var title = html.match(
      /<h1[^>]*class="novel-title[^"]*"[^>]*>([\s\S]*?)<\/h1>/);
    if (!title) {
      throw new Error('Mgeko: detail not found for ' + slug);
    }
    var cover = html.match(
      /data-src="(https:\/\/imgsrv5\.com\/[^"]+)"/) ||
      html.match(/property="og:image" content="([^"]+)"/);
    var summary = html.match(
      /The Summary is\s*(?:<br\s*\/?>\s*)*([\s\S]*?)<\/p>/);
    var author = html.match(
      /itemprop="author">([^<]+)</);
    return {
      id: slug,
      title: _decode(title[1].replace(/<[^>]+>/g, ' ')),
      cover: cover ? cover[1] : null,
      coverHeaders: _imgHeaders(),
      url: slug,
      description: summary
        ? _decode(summary[1].replace(/<[^>]+>/g, ' ')) : '',
      status: />\s*Completed\s*</.test(html) ? 'completed'
        : (/Ongoing/.test(html) ? 'ongoing' : 'unknown'),
      genres: [],
      studios: author ? [_decode(author[1])] : [],
      score: null,
      year: null,
      type: 'manga',
      sourceId: SOURCE_ID,
      episodes: _chapters(pages[1], slug)
    };
  });
}

function getPages(chapterUrl) {
  var s = String(chapterUrl || '');
  var m = s.match(/([a-z0-9-]+-chapter-[0-9.]+-eng-li)/i);
  var id = m ? m[1] : s.replace(/^\/+|\/+$/g, '');
  return _get('/reader/en/' + id + '/').then(function (html) {
    var out = [], seen = {};
    var re = /<img[^>]+class="mgr-page"[^>]+src="([^"]+)"/g;
    var u;
    while ((u = re.exec(html)) !== null) {
      if (seen[u[1]]) continue;
      seen[u[1]] = true;
      out.push({ url: u[1], headers: _imgHeaders() });
    }
    if (out.length === 0) {
      throw new Error('Mgeko: page list not found');
    }
    return out;
  });
}
