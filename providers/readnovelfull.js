// ReadNovelFull provider (built-in novel) — https://readnovelfull.com
// Studied live 2026-12-22 from lime (Lucy P0 seed): home 200 57.100B
// with /<slug>.html novel links + /<slug>/chapter-<n>-<...>.html latest
// chapters; detail /dark-magus-returns.html 200 lists chapter links;
// chapter page 200 carries text in #chr-content. NovelBin was 503
// three times from lime and novelfull/royalroad/lightnovelpub were
// Cloudflare 403 (blacklist) — this was the proven-live alternative.
// Search: /search?keyword=<q> (site form). Catalog paging: /?page=<n>
// is not proven; popular() serves the home latest list per page via
// /latest-release-novel?page=<n> fallback to home on failure.

var SOURCE_ID = 'readnovelfull';
var SITE = 'https://readnovelfull.com';
var UA = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 ' +
  '(KHTML, like Gecko) Chrome/120.0 Safari/537.36';

function getInfo() {
  return { name: 'ReadNovelFull', lang: 'en', baseUrl: SITE,
           logo: SITE + '/favicon.ico', type: 'novel', version: '1.0.0' };
}

function _get(path) {
  return fetch(SITE + path, { headers: { 'User-Agent': UA } })
    .then(function (r) {
      if (!r.ok) throw new Error('ReadNovelFull: HTTP ' + r.status);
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

function _items(html) {
  var out = [], seen = {};
  var re = /href="\/([a-z0-9][a-z0-9-]*)\.html"[^>]*>([\s\S]*?)<\/a>/g;
  var m;
  while ((m = re.exec(html)) !== null) {
    var slug = m[1];
    if (seen[slug]) continue;
    var title = _decode(m[2].replace(/<[^>]+>/g, ''));
    var img = m[2].match(/<img[^>]*(?:data-src|src)="([^"]+)"/);
    if (!title && !img) continue;
    seen[slug] = true;
    out.push({
      id: slug,
      title: title || slug.replace(/-/g, ' '),
      cover: img ? (img[1].indexOf('http') === 0 ? img[1] : SITE + img[1])
        : null,
      url: slug,
      type: 'novel',
      sourceId: SOURCE_ID,
      status: 'unknown',
      genres: []
    });
  }
  return out;
}

function popular(opts) {
  opts = opts || {};
  var p = opts.page || 1;
  if (p <= 1) return _get('/').then(_items);
  return _get('/latest-release-novel?page=' + p).then(_items)
    .catch(function () { return []; });
}

function getHome(opts) {
  return popular(opts).then(function (items) {
    return [{ id: 'latest', title: 'Latest Updates', items: items }];
  });
}

function getHomePage(rowId, page, opts) {
  return popular({ page: page || 1 });
}

function search(query, page, opts) {
  var path = '/search?keyword=' +
    encodeURIComponent(String(query || ''));
  return _get(path).then(_items);
}

function _slugOf(url) {
  var s = String(url || '').replace(SITE, '');
  var m = s.match(/^\/?([a-z0-9][a-z0-9-]*)(?:\.html)?(?:\/|$)/);
  if (m) return m[1];
  return s.replace(/^\/+|\/+$/g, '').replace(/\.html$/, '');
}

function _chapters(html, slug) {
  var out = [], seen = {};
  var re = new RegExp(
    'href="/' + slug.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') +
    '/(chapter-([0-9]+(?:\\.[0-9]+)?)-[^"]*)\\.html"[^>]*>' +
    '([\\s\\S]*?)</a>', 'g');
  var m;
  while ((m = re.exec(html)) !== null) {
    if (seen[m[1]]) continue;
    seen[m[1]] = true;
    out.push({
      id: slug + '/' + m[1],
      title: _decode(m[3].replace(/<[^>]+>/g, '')) ||
        ('Chapter ' + m[2]),
      number: parseFloat(m[2]),
      url: slug + '/' + m[1],
      date: null
    });
  }
  out.sort(function (a, b) { return a.number - b.number; });
  return out;
}

function getChapters(url, opts) {
  var slug = _slugOf(url);
  return _get('/' + slug + '.html').then(function (html) {
    var eps = _chapters(html, slug);
    if (eps.length === 0) {
      throw new Error('ReadNovelFull: no chapters for ' + slug);
    }
    return eps;
  });
}

function getEpisodes(url, opts) { return getChapters(url, opts); }

function getDetail(url, opts) {
  var slug = _slugOf(url);
  return _get('/' + slug + '.html').then(function (html) {
    var title = html.match(/property="og:title" content="([^"]+)"/) ||
      html.match(/<title>([^<]+)<\/title>/);
    var cover = html.match(/property="og:image" content="([^"]+)"/);
    var desc = html.match(/property="og:description" content="([^"]+)"/);
    return {
      id: slug,
      title: title ? _decode(title[1])
        .replace(/^Read\s+/i, '')
        .replace(/\s+novel online free.*$/i, '') : slug,
      cover: cover ? cover[1] : null,
      url: slug,
      description: desc ? _decode(desc[1]) : '',
      status: 'unknown',
      genres: [],
      studios: [],
      year: null,
      type: 'novel',
      sourceId: SOURCE_ID,
      episodes: _chapters(html, slug)
    };
  });
}

function getText(chapterUrl) {
  var s = String(chapterUrl || '').replace(SITE, '');
  s = s.replace(/^\/+|\/+$/g, '').replace(/\.html$/, '');
  var path = '/' + s + '.html';
  return _get(path).then(function (html) {
    var start = html.indexOf('id="chr-content"');
    if (start < 0) throw new Error('ReadNovelFull: text not found ' + path);
    var rest = html.slice(start);
    var end = rest.indexOf('id="chapter-comment-box"');
    var body = end > 0 ? rest.slice(0, end) : rest;
    var title = html.match(/<title>([^<]+)<\/title>/);
    return {
      title: title ? _decode(title[1]) : null,
      html: body
    };
  });
}
