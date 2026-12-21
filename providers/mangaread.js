// MangaRead provider (built-in) - https://www.mangaread.org
// Studied live 2026-12-21 (P0 RB3 isi ulang 20, sixth manga
// source): WordPress Madara, no bot challenge from plantain
// (MangaNato/MangaBats search = Cloudflare 403, blacklisted).
// Catalog: / (30 title cards), /page/2/ (29, disjoint), genre
// /genres/<slug>/ (12 cards, page/2 works, unknown genre 404),
// search /?s=<q>&post_type=wp-manga (one piece 12 cards,
// no-match 0 honestly). Card = a[href=/manga/<slug>/ title] +
// img src cover. Detail h1/og:image/summary__content/
// genres-content /genres/ links/OnGoing. Chapters POST
// /manga/<slug>/ajax/chapters/ (One Piece 1209,
// chapter-1202..chapter-1-romance-dawn, title suffixes).
// Chapter page: every page image one fetch (chapter-1: 54
// WP-manga jpgs, src whitespace-padded, bare GET 200 JPEG
// 161748 bytes ffd8ff, Referer sent anyway).

var SOURCE_ID = 'mangaread';
var SITE = 'https://www.mangaread.org';
var UA = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 ' +
  '(KHTML, like Gecko) Chrome/131.0 Safari/537.36';

function getInfo() {
  return { name: 'MangaRead', lang: 'en', baseUrl: SITE,
           logo: SITE + '/favicon.ico',
           type: 'manga', version: '1.0.0' };
}

function _get(path) {
  return fetch(SITE + path, { headers: { 'User-Agent': UA } })
    .then(function (r) {
      if (!r.ok) throw new Error('MangaRead: HTTP ' + r.status);
      return r.body || '';
    });
}

function _post(path) {
  return fetch(SITE + path, {
    method: 'POST',
    headers: { 'User-Agent': UA, 'Referer': SITE + path.replace('ajax/chapters/', '') }
  }).then(function (r) {
    if (!r.ok) throw new Error('MangaRead: HTTP ' + r.status);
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
  var out = [], seen = {};
  var re = /<a href="https:\/\/www\.mangaread\.org\/manga\/([a-z0-9-]+)\/" title="([^"]+)">/g;
  var m;
  while ((m = re.exec(html)) !== null) {
    var slug = m[1];
    if (slug === 'feed' || seen[slug]) continue;
    var seg = html.slice(m.index, m.index + 1200);
    var cover = seg.match(/<img[^>]+src="([^"]+)"/);
    seen[slug] = true;
    out.push({
      id: slug,
      title: _decode(m[2]),
      cover: cover ? cover[1] : null,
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
  var slug = String(genre).toLowerCase().replace(/\s+/g, '-');
  var path = '/genres/' + slug + '/' +
    (p > 1 ? 'page/' + p + '/' : '');
  return _get(path).then(function (html) {
    return _items(html, genre);
  });
}

function _newList(page) {
  var p = page || 1;
  var path = p > 1 ? '/page/' + p + '/' : '/';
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
    var out = [{ id: 'new', title: 'Recently Updated', items: rows[0] }];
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
      throw new Error('MangaRead: bad genre ' + genre);
    }
    return _genreList(genre, page || 1);
  }
  return _newList(page || 1);
}

function search(query, page, opts) {
  var q = String(query || '').trim();
  if (!q) return Promise.resolve([]);
  var p = page || 1;
  var path = '/?s=' + encodeURIComponent(q) + '&post_type=wp-manga' +
    (p > 1 ? '&paged=' + p : '');
  return _get(path).then(function (html) { return _items(html); });
}

function _slugOf(url) {
  var s = String(url || '');
  var m = s.match(/\/manga\/([a-z0-9-]+)/);
  if (m) return m[1];
  return s.replace(/^\/+|\/+$/g, '');
}

function getChapters(url, opts) {
  var slug = _slugOf(url);
  return _post('/manga/' + slug + '/ajax/chapters/')
    .then(function (html) {
      var out = [], seen = {};
      var re = new RegExp(
        'href="https://www\\.mangaread\\.org/manga/' + slug +
        '/(chapter-[0-9]+(?:-[0-9]+)?(?:-[a-z0-9-]+)?)/"[^>]*>([\\s\\S]*?)</a>', 'g');
      var m;
      while ((m = re.exec(html)) !== null) {
        if (seen[m[1]]) continue;
        seen[m[1]] = true;
        var title = _decode(m[2].replace(/<[^>]+>/g, ' '));
        var num = title.match(/Chapter\s+([0-9]+(?:\.[0-9]+)?)/i) ||
          m[1].match(/^chapter-([0-9]+)/);
        var number = num ? Number(num[1]) : 0;
        out.push({
          id: slug + '/' + m[1],
          title: title || ('Chapter ' + number),
          number: number,
          url: slug + '/' + m[1],
          date: null
        });
      }
      if (out.length === 0) {
        throw new Error('MangaRead: no chapters for ' + slug);
      }
      out.sort(function (a, b) { return a.number - b.number; });
      return out;
    });
}

function getEpisodes(url, opts) { return getChapters(url, opts); }

function getDetail(url, opts) {
  var slug = _slugOf(url);
  return Promise.all([_get('/manga/' + slug + '/'), getChapters(slug)])
    .then(function (parts) {
      var html = parts[0];
      var title = html.match(/<h1[^>]*>([\s\S]*?)<\/h1>/);
      var cover = html.match(/property="og:image" content="([^"]+)"/);
      var descBlock = html.match(
        /summary__content[^"]*">([\s\S]*?)<\/div>/);
      var desc = descBlock
        ? _decode(descBlock[1].replace(/<[^>]+>/g, ' '))
            .replace(/^A brief description of the manga [^:]+:\s*/, '')
        : '';
      var statusText = />\s*OnGoing\s*</.test(html) ? 'ongoing'
        : (/>\s*Completed\s*</.test(html) ? 'completed' : '');
      var genres = [];
      var genreBlock = html.match(
        /genres-content">([\s\S]*?)<\/div>/);
      if (genreBlock) {
        var gre = /genres\/[a-z0-9-]+\/"[^>]*>([^<]+)</g, gm;
        while ((gm = gre.exec(genreBlock[1])) !== null) {
          var g = _decode(gm[1]);
          if (g && genres.indexOf(g) < 0) genres.push(g);
        }
      }
      return {
        id: slug,
        title: title
          ? _decode(title[1].replace(/<[^>]+>/g, '')) : slug,
        cover: cover ? cover[1] : null,
        coverHeaders: _imgHeaders(),
        url: slug,
        description: desc,
        status: statusText.indexOf('ongoing') >= 0 ? 'ongoing'
          : (statusText.indexOf('completed') >= 0
            ? 'completed' : 'unknown'),
        genres: genres,
        studios: [],
        score: null,
        year: null,
        type: 'manga',
        sourceId: SOURCE_ID,
        episodes: parts[1]
      };
    });
}

function getPages(chapterUrl) {
  var s = String(chapterUrl || '');
  var path;
  if (s.indexOf('http') === 0) {
    path = s.replace(SITE, '');
  } else {
    path = '/manga/' + s.replace(/^\/+|\/+$/g, '') + '/';
  }
  return _get(path).then(function (html) {
    var out = [], seen = {};
    var re = /(?:src|data-src)="\s*(https:\/\/www\.mangaread\.org\/wp-content\/uploads\/WP-manga\/[^"\s]+\.(?:jpg|png|webp|jpeg))\s*"/g;
    var u;
    while ((u = re.exec(html)) !== null) {
      if (seen[u[1]]) continue;
      seen[u[1]] = true;
      out.push({ url: u[1], headers: _imgHeaders() });
    }
    if (out.length === 0) {
      throw new Error('MangaRead: page list not found');
    }
    return out;
  });
}
