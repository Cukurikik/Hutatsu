// MangaPill provider (built-in) — https://mangapill.com
// Studied live 2026-12-21 (P0 RB3 isi ulang 16, fourth manga
// source): SSR, no bot challenge from plantain. Catalog:
// /mangas/new (50 cards), genre /search?genre=<Genre> (50 cards,
// page 2 disjoint), search /search?q=<q> (page 2 disjoint,
// no-match returns 0 cards honestly, unknown manga id 404).
// Card = a[href=/manga/<id>/<slug>] > figure > img[data-src=cover]
// then a title div (mt-3 font-black). Detail: /manga/<id>/<slug>
// h1 title, og:image cover, synopsis p.text-sm, Status label
// (publishing/completed), Year label, genre links
// /search?genre=<Genre> (the title's own, verified Berserk 10).
// Chapters are all in the SSR detail (Berserk 405 links
// /chapters/<id>-<chapid>/<slug>-chapter-<n>, title "Group 2
// Chapter 386"). Chapter pages: img src
// cdn.readdetectiveconan.com/file/mangap/<id>/<chapid>/<n>.jpg
// (Berserk ch1 verified; page 1 is 403 without Referer and
// 200 image/jpeg 164210 bytes with Referer https://mangapill.com/,
// so covers/pages carry coverHeaders/headers).
// Blocked candidates this round (blacklist, not retried):
// mangahub.io, mangago.me (Cloudflare 403 "Just a moment").
// Unreachable from plantain (000, not built): mangasee123.com,
// manga4life.com, mangakakalot.com, readm.org.

var SOURCE_ID = 'mangapill';
var SITE = 'https://mangapill.com';
var UA = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 ' +
  '(KHTML, like Gecko) Chrome/131.0 Safari/537.36';

function getInfo() {
  return { name: 'MangaPill', lang: 'en', baseUrl: SITE,
           logo: SITE + '/static/favicon/favicon-32x32.png',
           type: 'manga', version: '1.0.0' };
}

function _get(path) {
  return fetch(SITE + path, { headers: { 'User-Agent': UA } })
    .then(function (r) {
      if (!r.ok) throw new Error('MangaPill: HTTP ' + r.status);
      return r.body || '';
    });
}

function _decode(s) {
  return String(s || '')
    .replace(/&amp;/g, '&').replace(/&quot;/g, '"')
    .replace(/&#x27;|&#0?39;|&apos;/g, "'").replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>').replace(/&nbsp;|&#160;/g, ' ')
    .replace(/&#34;/g, '"')
    .replace(/\s+/g, ' ').trim();
}

function _imgHeaders() {
  return { 'User-Agent': UA, 'Referer': SITE + '/' };
}

function _items(html, genreLabel) {
  var out = [], seen = {};
  var re = /<a href="\/manga\/(\d+)\/([a-z0-9-]+)" class="relative block">/g;
  var m;
  while ((m = re.exec(html)) !== null) {
    var id = m[1] + '/' + m[2];
    if (seen[id]) continue;
    var seg = html.slice(m.index, m.index + 1600);
    var cover = seg.match(/data-src="([^"]+)"/);
    var title = seg.match(/font-black leading-tight line-clamp-2">([^<]+)</);
    if (!title) continue;
    seen[id] = true;
    out.push({
      id: id,
      title: _decode(title[1]),
      cover: cover ? cover[1] : null,
      coverHeaders: _imgHeaders(),
      url: id,
      type: 'manga',
      sourceId: SOURCE_ID,
      status: 'unknown',
      genres: genreLabel ? [genreLabel] : []
    });
  }
  return out;
}

var GENRE_ROWS = ['Action', 'Fantasy', 'Romance', 'Comedy'];

function _genreList(genre, page) {
  var p = page || 1;
  var path = '/search?genre=' + encodeURIComponent(genre) +
    (p > 1 ? '&page=' + p : '');
  return _get(path).then(function (html) {
    return _items(html, genre);
  });
}

function _newList(page) {
  var p = page || 1;
  var path = '/mangas/new' + (p > 1 ? '?page=' + p : '');
  return _get(path).then(function (html) { return _items(html); });
}

function popular(opts) {
  opts = opts || {};
  return _genreList('Action', opts.page || 1);
}

function getHome(opts) {
  var jobs = [_newList(1)];
  for (var i = 0; i < GENRE_ROWS.length; i++) {
    (function (genre) {
      jobs.push(_genreList(genre, 1).then(function (items) {
        return items.length
          ? { id: 'genre:' + genre, title: genre, items: items }
          : null;
      }).catch(function () { return null; }));
    })(GENRE_ROWS[i]);
  }
  return Promise.all(jobs).then(function (rows) {
    var out = [{ id: 'new', title: 'Recently Added', items: rows[0] }];
    for (var j = 1; j < rows.length; j++) {
      if (rows[j]) out.push(rows[j]);
    }
    return out;
  });
}

function getHomePage(rowId, page, opts) {
  if (String(rowId || '').indexOf('genre:') === 0) {
    var genre = String(rowId).slice(6);
    if (!/^[A-Za-z][A-Za-z ]*$/.test(genre)) {
      throw new Error('MangaPill: bad genre ' + genre);
    }
    return _genreList(genre, page || 1);
  }
  return _newList(page || 1);
}

function search(query, page, opts) {
  var q = String(query || '').trim();
  if (!q) return Promise.resolve([]);
  var p = page || 1;
  var path = '/search?q=' + encodeURIComponent(q) +
    (p > 1 ? '&page=' + p : '');
  return _get(path).then(function (html) { return _items(html); });
}

function _idOf(url) {
  var s = String(url || '');
  var m = s.match(/\/manga\/(\d+)\/([a-z0-9-]+)/);
  if (m) return m[1] + '/' + m[2];
  return s.replace(/^\/+|\/+$/g, '');
}

function getChapters(url, opts) {
  var id = _idOf(url);
  return _get('/manga/' + id).then(function (html) {
    var out = [], seen = {};
    var re = /href="\/chapters\/([^"]+)" title="([^"]*)"/g, m;
    while ((m = re.exec(html)) !== null) {
      if (seen[m[1]]) continue;
      seen[m[1]] = true;
      var title = _decode(m[2]);
      var num = title.match(/Chapter\s+([0-9]+(?:\.[0-9]+)?)/i) ||
        m[1].match(/-chapter-([0-9]+(?:-[0-9]+)?)$/);
      var number = num ? Number(String(num[1]).replace('-', '.')) : 0;
      out.push({
        id: m[1],
        title: title || ('Chapter ' + number),
        number: number,
        url: m[1],
        date: null
      });
    }
    if (out.length === 0) {
      throw new Error('MangaPill: no chapters for ' + id);
    }
    out.sort(function (a, b) { return a.number - b.number; });
    return out;
  });
}

function getEpisodes(url, opts) { return getChapters(url, opts); }

function getDetail(url, opts) {
  var id = _idOf(url);
  return Promise.all([_get('/manga/' + id), getChapters(id)])
    .then(function (parts) {
      var html = parts[0];
      var title = html.match(/<h1[^>]*>([\s\S]*?)<\/h1>/);
      var cover = html.match(/property="og:image" content="([^"]+)"/);
      var desc = html.match(
        /<p class="text-sm text--secondary">([\s\S]*?)<\/p>/);
      var status = html.match(
        /Status<\/label>\s*<div>([^<]+)<\/div>/);
      var year = html.match(/Year<\/label>\s*<div>(\d{4})<\/div>/);
      var genres = [], gre = /href="\/search\?genre=([^"&]+)"/g, gm;
      while ((gm = gre.exec(html)) !== null) {
        var g = _decode(decodeURIComponent(gm[1].replace(/\+/g, ' ')));
        if (g && genres.indexOf(g) < 0) genres.push(g);
      }
      var st = status ? _decode(status[1]).toLowerCase() : '';
      return {
        id: id,
        title: title ? _decode(title[1].replace(/<[^>]+>/g, '')) : id,
        cover: cover ? cover[1] : null,
        coverHeaders: _imgHeaders(),
        url: id,
        description: desc
          ? _decode(desc[1].replace(/<[^>]+>/g, ' ')) : '',
        status: st === 'publishing' ? 'ongoing'
          : (st === 'completed' || st === 'finished'
            ? 'completed' : 'unknown'),
        genres: genres,
        studios: [],
        score: null,
        year: year ? year[1] : null,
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
    : '/chapters/' + s.replace(/^\/+/, '');
  return _get(path).then(function (html) {
    var byPage = {}, found = false;
    var re = /src="(https:\/\/[^"]+\/mangap\/[^"]+\/(\d+)\.(?:jpg|png|webp))"/g;
    var u;
    while ((u = re.exec(html)) !== null) {
      var n = parseInt(u[2], 10);
      if (byPage[n] == null) { byPage[n] = u[1]; found = true; }
    }
    if (!found) throw new Error('MangaPill: page list not found');
    var nums = Object.keys(byPage).map(Number)
      .sort(function (a, b) { return a - b; });
    var out = [];
    for (var i = 0; i < nums.length; i++) {
      out.push({ url: byPage[nums[i]], headers: _imgHeaders() });
    }
    return out;
  });
}
