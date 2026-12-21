// MangaFreak provider (built-in) - https://ww3.mangafreak.me
// Studied live 2026-12-21 (P0 RB3 isi ulang 22, seventh manga
// source): plain SSR, no bot challenge from plantain
// (mangabtt/rawkuma/komikindo/toonily = Cloudflare 403
// "Just a moment", blacklisted, not retried; fanfox chapter
// images are JS-packed, not built). Catalog
// /Latest_Releases (30 cards, /2 disjoint 30), genre
// /Genre/<Genre> (15 ranking cards, /2 disjoint), search
// /Find/<q> (one piece 7 cards, no-match 0 honestly),
// detail /Manga/<Slug> h1/og:image/ON-GOING/Year Published/
// series_sub_genre_list/Synopsis + full chapter list in the
// same fetch (One Piece 1208 unique /Read1_One_Piece_<n>
// incl. letter suffixes 1053a-d, unknown slug redirects to
// home so a missing h1 is an error, never a fake detail).
// Chapter page: every page image one fetch (chapter 1: 54
// images.mangafreak.me/mangas/... jpgs, bare GET 200 JPEG
// 169378 bytes ffd8ff, Referer sent anyway).

var SOURCE_ID = 'mangafreak';
var SITE = 'https://ww3.mangafreak.me';
var UA = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 ' +
  '(KHTML, like Gecko) Chrome/131.0 Safari/537.36';

function getInfo() {
  return { name: 'MangaFreak', lang: 'en', baseUrl: SITE,
           logo: SITE + '/misc/MF.ico',
           type: 'manga', version: '1.0.0' };
}

function _get(path) {
  return fetch(SITE + path, { headers: { 'User-Agent': UA } })
    .then(function (r) {
      if (!r.ok) throw new Error('MangaFreak: HTTP ' + r.status);
      return r.body || '';
    });
}

function _decode(s) {
  return String(s || '')
    .replace(/&amp;/g, '&').replace(/&quot;/g, '"')
    .replace(/&#x27;|&#0?39;|&apos;/g, "'").replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>').replace(/&nbsp;|&#160;/g, ' ')
    .replace(/&#8220;|&#8221;/g, '"').replace(/&#8217;/g, "'")
    .replace(/&#8211;|&#8212;/g, '-')
    .replace(/\s+/g, ' ').trim();
}

function _imgHeaders() {
  return { 'User-Agent': UA, 'Referer': SITE + '/' };
}

function _items(html, genreLabel) {
  var out = [], seen = {}, covers = {};
  var re = /<a[^>]+href="\/Manga\/([A-Za-z0-9_.-]+)"[^>]*>([\s\S]*?)<\/a>/g;
  var m;
  while ((m = re.exec(html)) !== null) {
    var slug = m[1];
    var innerImg = m[2].match(/<img[^>]+src="([^"]+)"/);
    if (innerImg && !covers[slug]) covers[slug] = innerImg[1];
    var title = _decode(m[2].replace(/<[^>]+>/g, ' '));
    if (!title || seen[slug]) continue;
    var before = html.slice(Math.max(0, m.index - 700), m.index);
    var imgs = before.match(/<img[^>]+src="([^"]+)"/g);
    var cover = covers[slug] ||
      (imgs ? imgs[imgs.length - 1].match(/src="([^"]+)"/)[1] : null);
    seen[slug] = true;
    out.push({
      id: slug,
      title: title,
      cover: cover,
      coverHeaders: _imgHeaders(),
      url: slug,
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
  var path = '/Genre/' + genre + (p > 1 ? '/' + p : '');
  return _get(path).then(function (html) {
    return _items(html, genre);
  });
}

function _newList(page) {
  var p = page || 1;
  var path = '/Latest_Releases' + (p > 1 ? '/' + p : '');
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
    var out = [{ id: 'new', title: 'Latest Releases', items: rows[0] }];
    for (var j = 1; j < rows.length; j++) {
      if (rows[j]) out.push(rows[j]);
    }
    return out;
  });
}

function getHomePage(rowId, page, opts) {
  if (String(rowId || '').indexOf('genre:') === 0) {
    var genre = String(rowId).slice(6);
    if (!/^[A-Za-z][A-Za-z_ ]*$/.test(genre)) {
      throw new Error('MangaFreak: bad genre ' + genre);
    }
    return _genreList(genre.replace(/\s+/g, '_'), page || 1);
  }
  return _newList(page || 1);
}

function search(query, page, opts) {
  var q = String(query || '').trim();
  if (!q) return Promise.resolve([]);
  var p = page || 1;
  var path = '/Find/' + encodeURIComponent(q) +
    (p > 1 ? '?page=' + p : '');
  return _get(path).then(function (html) { return _items(html); });
}

function _slugOf(url) {
  var s = String(url || '');
  var m = s.match(/\/Manga\/([A-Za-z0-9_.-]+)/);
  if (m) return m[1];
  return s.replace(/^\/+|\/+$/g, '');
}

function _chapters(html) {
  var out = [], seen = {};
  var re = /href="(\/Read\d+_[^"]+)"[^>]*>([\s\S]*?)<\/a>/g;
  var m;
  while ((m = re.exec(html)) !== null) {
    var id = m[1].replace(/^\//, '');
    if (seen[id]) continue;
    var title = _decode(m[2].replace(/<[^>]+>/g, ' '));
    var num = title.match(/Chapter\s+([0-9]+)([a-z])?/i) ||
      id.match(/_([0-9]+)([a-z])?$/);
    if (!num) continue;
    seen[id] = true;
    var number = Number(num[1]) +
      (num[2] ? (num[2].toLowerCase().charCodeAt(0) - 96) / 10 : 0);
    out.push({
      id: id,
      title: title || ('Chapter ' + number),
      number: number,
      url: id,
      date: null
    });
  }
  out.sort(function (a, b) { return a.number - b.number; });
  return out;
}

function getChapters(url, opts) {
  var slug = _slugOf(url);
  return _get('/Manga/' + slug).then(function (html) {
    var chapters = _chapters(html);
    if (chapters.length === 0) {
      throw new Error('MangaFreak: no chapters for ' + slug);
    }
    return chapters;
  });
}

function getEpisodes(url, opts) { return getChapters(url, opts); }

function getDetail(url, opts) {
  var slug = _slugOf(url);
  return _get('/Manga/' + slug).then(function (html) {
    var title = html.match(/<h1>([\s\S]*?)<\/h1>/);
    if (!title) {
      throw new Error('MangaFreak: detail not found for ' + slug);
    }
    var cover = html.match(/property="og:image" content="([^"]+)"/);
    var descBlock = html.match(
      /manga_series_description"[^>]*>[\s\S]*?<p>([\s\S]*?)<\/p>/);
    var year = html.match(/Year Published:\s*([0-9]{4})/);
    var genres = [];
    var genreBlock = html.match(
      /series_sub_genre_list"[^>]*>([\s\S]*?)<\/div>/);
    if (genreBlock) {
      var gre = /href="\/Genre\/[^"]+"[^>]*>([^<]+)</g, gm;
      while ((gm = gre.exec(genreBlock[1])) !== null) {
        var g = _decode(gm[1]);
        if (g && genres.indexOf(g) < 0) genres.push(g);
      }
    }
    return {
      id: slug,
      title: _decode(title[1].replace(/<[^>]+>/g, '')),
      cover: cover ? cover[1] : null,
      coverHeaders: _imgHeaders(),
      url: slug,
      description: descBlock
        ? _decode(descBlock[1].replace(/<[^>]+>/g, ' ')) : '',
      status: /ON-GOING/.test(html) ? 'ongoing'
        : (/COMPLETED|Completed/.test(html) ? 'completed' : 'unknown'),
      genres: genres,
      studios: [],
      score: null,
      year: year ? year[1] : null,
      type: 'manga',
      sourceId: SOURCE_ID,
      episodes: _chapters(html)
    };
  });
}

function getPages(chapterUrl) {
  var s = String(chapterUrl || '');
  var path = s.indexOf('http') === 0
    ? s.replace(SITE, '')
    : '/' + s.replace(/^\/+|\/+$/g, '');
  return _get(path).then(function (html) {
    var out = [], seen = {};
    var re = /<img[^>]+src="(https:\/\/images\.mangafreak\.me\/mangas\/[^"]+\.(?:jpg|png|webp|jpeg))"/g;
    var u;
    while ((u = re.exec(html)) !== null) {
      if (seen[u[1]]) continue;
      seen[u[1]] = true;
      out.push({ url: u[1], headers: _imgHeaders() });
    }
    if (out.length === 0) {
      throw new Error('MangaFreak: page list not found');
    }
    return out;
  });
}
