// Provider Hutatsu - keluarga TOROFLIX (anichin.co.uk + mirror).
//
// Bukti probe (docs/probe/raw/):
//   toroflix1.html       anichin.co.uk/?s=naruto   200 190379B -> search = ?s=
//   toroflix3.html       episode 200 -> iframe src="about:blank" (lazy) +
//                        data-lazy-src="https://anichin.co.uk/?trembed=0&#038;trid=3956&#038;trtype=2"
//   d_anichin_co_uk.html article.TPost.A (series), article.TPost.B (episode),
//                        h2.EpSerie, span.EpNum, div.Title
//   v1_anichin_space.html 200 (mirror, branding Anichin)
//
// Perubahan v1.0.2: entity di-decode (&#038; -> &) dan sumber di-dedupe pakai kunci
// URL kanonik (query disortir), sehingga sumber trembed tidak dobel; about:blank dibuang.

var SOURCE_ID = 'toroflix';
var VERSION = '1.0.3';
var MIRRORS = ['https://anichin.co.uk', 'https://v1.anichin.space'];
var UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

var NAV_TITLES = ['home', 'beranda', 'about', 'tentang', 'contact', 'kontak', 'faq',
  'login', 'register', 'search', 'cari', 'anime', 'animelist', 'anime list', 'donghua',
  'genre', 'genres', 'menu', 'episode', 'episodes', 'series', 'next', 'prev', 'previous',
  'semua', 'all'];

function getInfo() {
  return { name: 'Anichin (ToroFlix)', lang: 'id', baseUrl: MIRRORS[0],
           mirrors: MIRRORS, logo: MIRRORS[0] + '/favicon.ico',
           type: 'anime', version: VERSION };
}

function siteOf(opts) {
  var h = (opts && opts.host) || MIRRORS[0];
  return String(h).replace(/\/+$/, '');
}

function clean(s) {
  return String(s == null ? '' : s).replace(/\s+/g, ' ').trim();
}

function unesc(s) {
  return clean(s).replace(/&amp;/gi, '&').replace(/&#0?38;/g, '&')
    .replace(/&#0?39;/g, "'").replace(/&quot;/gi, '"').replace(/&apos;/gi, "'")
    .replace(/&nbsp;/gi, ' ').replace(/&#8211;/g, '-')
    .replace(/&#8217;/g, "'").replace(/&#8216;/g, "'")
    .replace(/&#(\d+);/g, function (mm, d) {
      var c = parseInt(d, 10);
      return (c > 31 && c < 65536) ? String.fromCharCode(c) : ' ';
    });
}

function stripTags(html) {
  return unesc(String(html == null ? '' : html).replace(/<[^>]*>/g, ' '));
}

function attrOf(tag, name) {
  var re = new RegExp(name + '\\s*=\\s*("([^"]*)"|\'([^\']*)\'|([^\\s>]+))', 'i');
  var m = String(tag || '').match(re);
  if (!m) return '';
  return unesc(m[2] || m[3] || m[4] || '');
}

// Absolut: http(s), protocol-relative //host/path, atau path relatif.
// Buang about:, data:, javascript:, mailto:, anchor murni (#).
function absolute(href, site) {
  var u = clean(href);
  if (!u || u.charAt(0) === '#') return '';
  if (/^(javascript|mailto|data|about|tel):/i.test(u)) return '';
  if (/^https?:\/\//i.test(u)) return u;
  if (u.indexOf('//') === 0) return 'https:' + u;
  if (u.charAt(0) === '/') return site + '/' + u.replace(/^\/+/, '');
  return site + '/' + u.replace(/^\.?\//, '');
}

// Kunci dedupe: URL sama walau urutan parameter query berbeda (trembed &#038; vs &).
function canonicalKey(url) {
  var s = String(url || '');
  var qi = s.indexOf('?');
  if (qi < 0) return s.toLowerCase().replace(/\/+$/, '');
  var base = s.substring(0, qi).toLowerCase().replace(/\/+$/, '');
  var params = s.substring(qi + 1).split('&');
  var pairs = [];
  for (var i = 0; i < params.length; i++) if (params[i]) pairs.push(params[i]);
  pairs.sort();
  return base + '?' + pairs.join('&');
}

function slugOf(url) {
  var path = String(url).replace(/^https?:\/\/[^/]+/i, '').replace(/[?#].*$/, '');
  var parts = path.split('/');
  for (var i = parts.length - 1; i >= 0; i--) if (parts[i]) return parts[i];
  return String(url);
}

function chunks(html, tag, classNeedle) {
  var out = [];
  var open = new RegExp('<' + tag + '(\\s[^>]*)?>', 'gi');
  var needle = String(classNeedle || '').toLowerCase();
  var s = String(html || '');
  var low = s.toLowerCase();
  var m;
  while ((m = open.exec(s)) !== null) {
    if (needle && m[0].toLowerCase().indexOf(needle) < 0) continue;
    var from = m.index + m[0].length;
    var end = low.indexOf('</' + tag, from);
    if (end < 0) continue;
    out.push(s.substring(from, end));
  }
  return out;
}

function linksOf(chunk) {
  var out = [];
  var re = /<a\b([^>]*)>([\s\S]*?)<\/a>/gi, m;
  while ((m = re.exec(String(chunk || ''))) !== null) {
    out.push({ attrs: m[1], inner: m[2] });
  }
  return out;
}

function titleOf(inner, attrs) {
  var m = String(inner || '').match(
    /<(?:div|h2|h3|span)\b[^>]*class="[^"]*Title[^"]*"[^>]*>([\s\S]*?)<\/(?:div|h2|h3|span)>/i);
  var t = m ? clean(stripTags(m[1])) : '';
  if (!t) {
    m = String(inner || '').match(/<h[1-6]\b[^>]*>([\s\S]*?)<\/h[1-6]>/i);
    t = m ? clean(stripTags(m[1])) : '';
  }
  if (!t) t = clean(stripTags(inner));
  if (!t || t.length < 2) t = clean(attrOf(attrs, 'title'));
  return t;
}

function pickCover(chunk, site) {
  var m = String(chunk || '').match(/<img\b[^>]*>/i);
  if (!m) return '';
  var tag = m[0];
  var src = attrOf(tag, 'data-src') || attrOf(tag, 'data-lazy-src') ||
            attrOf(tag, 'data-original') || attrOf(tag, 'src');
  return absolute(src, site);
}

function makeCard(attrs, inner, site) {
  var url = absolute(attrOf(attrs, 'href'), site);
  var title = titleOf(inner, attrs);
  if (!url || !title) return null;                       // tanpa judul+URL -> buang
  if (NAV_TITLES.indexOf(title.toLowerCase()) >= 0) return null; // link nav -> buang
  if (!/^https?:\/\//i.test(url)) return null;
  return { id: SOURCE_ID + ':' + slugOf(url), title: title, url: url,
           cover: pickCover(inner, site), type: 'anime', sourceId: SOURCE_ID };
}

// Kartu TOROFLIX = article.TPost (A series / B episode); nav tidak punya class ini.
function cardsFrom(html, site) {
  var list = chunks(html, 'article', 'TPost');
  if (!list.length) list = chunks(html, 'div', 'TPost');
  var out = [], seen = {};
  for (var i = 0; i < list.length; i++) {
    var links = linksOf(list[i]);
    if (!links.length) continue;
    var c = makeCard(links[0].attrs, links[0].inner, site);
    if (!c) continue;
    var k = canonicalKey(c.url);
    if (seen[k]) continue;
    seen[k] = 1;
    out.push(c);
  }
  return out.slice(0, 40);
}

function metaOf(html, key) {
  var re = /<meta\b[^>]*>/gi;
  var s = String(html || '');
  var k = String(key).toLowerCase();
  var m;
  while ((m = re.exec(s)) !== null) {
    var tag = m[0];
    var name = (attrOf(tag, 'property') || attrOf(tag, 'name') || attrOf(tag, 'itemprop')).toLowerCase();
    if (name === k) return unesc(attrOf(tag, 'content'));
  }
  return '';
}

function headingOf(html) {
  var m = String(html || '').match(/<h1\b[^>]*>([\s\S]*?)<\/h1>/i);
  return m ? clean(stripTags(m[1])) : '';
}

function coverOf(html, site) {
  var og = metaOf(html, 'og:image');
  if (og) return absolute(og, site);
  var m = String(html || '').match(/<img\b[^>]*>/i);
  return m ? pickCover(m[0], site) : '';
}

function genresOf(html, site) {
  var out = [], seen = {};
  var re = /<a\b[^>]*href\s*=\s*["']([^"']+)["'][^>]*>([\s\S]*?)<\/a>/gi;
  var s = String(html || '');
  var m;
  while ((m = re.exec(s)) !== null) {
    if (String(m[1]).toLowerCase().indexOf('genre') < 0) continue;
    var t = stripTags(m[2]);
    if (t && !seen[t]) { seen[t] = 1; out.push(t); }
  }
  return out;
}

function innerClass(chunk, cls) {
  var re = new RegExp('<(?:h[1-6]|div|span)\\b[^>]*class="[^"]*' + cls +
    '[^"]*"[^>]*>([\\s\\S]*?)</(?:h[1-6]|div|span)>', 'i');
  var m = String(chunk || '').match(re);
  return m ? clean(stripTags(m[1])) : '';
}

function epiNumber(title, url) {
  var m = String(title).match(/episode\s*([0-9]+(?:\.[0-9]+)?)/i) ||
          String(url).match(/episode[-_]?([0-9]+(?:\.[0-9]+)?)/i);
  return m ? m[1] : '';
}

// Episode TOROFLIX: h2.EpSerie + span.EpNum di anchor yang href-nya memuat 'episode'.
function episodesOf(html, site) {
  var out = [], seen = {};
  var re = /<a\b([^>]*)>([\s\S]*?)<\/a>/gi;
  var s = String(html || '');
  var m;
  while ((m = re.exec(s)) !== null) {
    var href = attrOf(m[1], 'href');
    if (!/episode|\/ep\d|-ep\d/i.test(href)) continue;
    var url = absolute(href, site);
    if (!url || !/^https?:\/\//i.test(url)) continue;
    var k = canonicalKey(url);
    if (seen[k]) continue;
    seen[k] = 1;
    var series = innerClass(m[2], 'EpSerie');
    var num = innerClass(m[2], 'EpNum');
    var label = clean(stripTags(m[2]));
    var e = epiNumber(label || series, url);
    var title = series ? clean(series + (num ? ' Episode ' + clean(num) : '')) : '';
    if (!title) title = label || ('Episode ' + (e || out.length + 1));
    out.push({ id: SOURCE_ID + ':' + slugOf(url), title: title, number: e,
               url: url, type: 'anime', sourceId: SOURCE_ID });
  }
  return out;
}

function getPage(url, opts) {
  var site = siteOf(opts);
  return fetch(String(url), {
    headers: { 'User-Agent': UA, 'Referer': site + '/', 'Accept': 'text/html' }
  }).then(function (res) { return (res && typeof res.text === 'function') ? res.text() : ((res && res.body) ? res.body : ''); });
}

function pageUrl(site, page) {
  var n = (page && page > 1) ? page : 1;
  return n > 1 ? site + '/page/' + n + '/' : site + '/';
}

function getHome() {
  return [];
}

function getHomePage(rowId, page, opts) {
  var site = siteOf(opts);
  return getPage(pageUrl(site, page), opts).then(function (html) { return cardsFrom(html, site); });
}

function popular(opts) {
  var site = siteOf(opts);
  return getPage(site + '/', opts).then(function (html) { return cardsFrom(html, site); });
}

// Search TOROFLIX terbukti dari probe: /?s=<kata> (toroflix1.html, 200).
function search(query, page, opts) {
  var site = siteOf(opts);
  var n = (page && page > 1) ? page : 1;
  var url = site + '/?s=' + encodeURIComponent(clean(query)) + (n > 1 ? '&paged=' + n : '');
  return getPage(url, opts).then(function (html) { return cardsFrom(html, site); });
}

function getDetail(url, opts) {
  var site = siteOf(opts);
  return getPage(url, opts).then(function (html) {
    var title = metaOf(html, 'og:title') || headingOf(html);
    return { id: SOURCE_ID + ':' + slugOf(url), title: clean(title), url: String(url),
             cover: coverOf(html, site),
             description: metaOf(html, 'og:description') || metaOf(html, 'description'),
             status: '', genres: genresOf(html, site), type: 'anime', sourceId: SOURCE_ID,
             episodes: episodesOf(html, site) };
  });
}

function getEpisodes(seriesUrl, opts) {
  var site = siteOf(opts);
  return getPage(seriesUrl, opts).then(function (html) { return episodesOf(html, site); });
}

// Sumber video: iframe/video/source/embed (data-lazy-src didahulukan, bukti toroflix3)
// + URL media langsung. about:blank dan data: sudah dibuang oleh absolute().
function videoSources(html, site) {
  var headers = { 'User-Agent': UA, 'Referer': site + '/', 'Accept': 'text/html' };
  var out = [], seen = {};
  function add(src) {
    var u = absolute(src, site);
    if (!u || !/^https?:\/\//i.test(u)) return;
    var k = canonicalKey(u);
    if (seen[k]) return;                     // dedupe: &#038; vs & jadi satu
    seen[k] = 1;
    out.push({ url: u, quality: '',
               container: /\.m3u8(\?|$)/i.test(u) ? 'hls' : 'mp4',
               headers: headers, kind: 'sub', audioLang: 'id', subtitles: [] });
  }
  var s = String(html || '');
  var re = /<(?:iframe|video|source|embed)\b[^>]*>/gi, m;
  while ((m = re.exec(s)) !== null) {
    add(attrOf(m[0], 'data-lazy-src') || attrOf(m[0], 'data-src') || attrOf(m[0], 'src'));
  }
  var re2 = /https?:\/\/[^"'<>\s]+\.m3u8[^"'<>\s]*/gi;
  while ((m = re2.exec(s)) !== null) add(m[0]);
  var re3 = /https?:\/\/[^"'<>\s]+\.(?:mp4|webm)[^"'<>\s]*/gi;
  while ((m = re3.exec(s)) !== null) add(m[0]);
  return out;
}

function getVideoSources(episodeUrl, opts) {
  var url = clean(episodeUrl);
  var site = siteOf(opts);
  var headers = { 'User-Agent': UA, 'Referer': site + '/', 'Accept': 'text/html' };
  var fallback = function () {
    return (typeof extractVideo === 'function')
      ? Promise.resolve(extractVideo(url, { headers: headers })) : Promise.resolve([]);
  };
  return getPage(url, opts).then(function (html) {
    var found = videoSources(html, site);
    return fallback().then(function (ex) {
      var all = found.concat(ex && ex.length ? ex : []);
      var out = [], seen = {};
      for (var i = 0; i < all.length; i++) {
        var s2 = all[i];
        if (!s2 || !s2.url) continue;
        var k = canonicalKey(s2.url);
        if (seen[k]) continue;
        seen[k] = 1;
        out.push(s2);
      }
      return out;
    });
  }).catch(function () { return fallback(); });
}
