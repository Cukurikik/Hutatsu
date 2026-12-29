// Provider Hutatsu - keluarga TAILWIND (anichin.help, Tailwind murni).
//
// Bukti probe (docs/probe/raw/):
//   anichin_help.html    200 288708B -> form action="https://anichin.help/search" method="GET",
//                            input type=search name="q" placeholder="Cari donghua..."
//                            kartu <a class="card-netflix ..."> + <h3> + <img>
//   f_help_q.html        200 45175B  -> /search?q=renegade, <h3> "Renegade Immortal",
//                            "Renegade Immortal Movie: Battle Of The Gods", ...
//   d_help_ri.html       200 109859B -> halaman seri: <a href=".../renegade-immortal-episode-1"
//                            data-n="1" class="ept">, chip class="eplist-chip", JSON-LD
//
// v1.0.3: perbandingan host episode dibetulkan. Sebelumnya host disimpan sebagai
// "https://anichin.help" lalu dibandingkan dengan "anichin.help" (tanpa skema), jadi
// SEMUA episode dibuang -> episodes 0 padahal HTML punya -episode-1..-episode-173.

var SOURCE_ID = 'tailwind';
var VERSION = '1.0.4';
var MIRRORS = ['https://anichin.help'];
var UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

var NAV_TITLES = ['home', 'beranda', 'about', 'tentang', 'contact', 'kontak', 'faq',
  'login', 'register', 'search', 'cari', 'anime', 'genre', 'genres', 'donghua', 'menu',
  'episode', 'episodes', 'series', 'next', 'prev', 'previous', 'semua', 'all'];

function getInfo() {
  return { name: 'Anichin (Tailwind)', lang: 'id', baseUrl: MIRRORS[0],
           mirrors: MIRRORS, logo: MIRRORS[0] + '/favicon.ico',
           type: 'anime', version: VERSION };
}

function siteOf(opts) {
  var h = (opts && opts.host) || MIRRORS[0];
  return String(h).replace(/\/+$/, '');
}

// Nama host saja (tanpa skema) - dipakai untuk perbandingan same-site.
function hostOf(u) {
  var m = /^(https?:\/\/[^/]+)/i.exec(String(u || ''));
  return m ? m[1].toLowerCase() : '';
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
// Buang about:, data:, javascript:, mailto:, tel:, anchor murni (#).
function absolute(href, site) {
  var u = clean(href);
  if (!u || u.charAt(0) === '#') return '';
  if (/^(javascript|mailto|data|about|tel):/i.test(u)) return '';
  if (/^https?:\/\//i.test(u)) return u;
  if (u.indexOf('//') === 0) return 'https:' + u;
  if (u.charAt(0) === '/') return site + '/' + u.replace(/^\/+/, '');
  return site + '/' + u.replace(/^\.?\//, '');
}

function canonicalKey(url) {
  var s = String(url || '');
  var qi = s.indexOf('?');
  if (qi < 0) return s.toLowerCase().replace(/\/+$/, '');
  var base = s.substring(0, qi).toLowerCase().replace(/\/+$/, '');
  var pairs = s.substring(qi + 1).split('&').filter(function (p) { return !!p; });
  pairs.sort();
  return base + '?' + pairs.join('&');
}

function slugOf(url) {
  var path = String(url).replace(/^https?:\/\/[^/]+/i, '').replace(/[?#].*$/, '');
  var parts = path.split('/');
  for (var i = parts.length - 1; i >= 0; i--) if (parts[i]) return parts[i];
  return String(url);
}

function anchors(html) {
  var out = [];
  var open = /<a\b[^>]*>/gi;
  var s = String(html || '');
  var low = s.toLowerCase();
  var m;
  while ((m = open.exec(s)) !== null) {
    var from = m.index + m[0].length;
    var end = low.indexOf('</a', from);
    if (end < 0) continue;
    out.push({ tag: m[0], body: s.substring(from, end) });
  }
  return out;
}

// Judul kartu TAILWIND: <h3> (bukti f_help_q), fallback h1-h6, title, aria-label.
function titleOf(a) {
  var body = String(a.body || '');
  var m = body.match(/<h[1-6]\b[^>]*>([\s\S]*?)<\/h[1-6]>/i);
  var t = m ? clean(stripTags(m[1])) : '';
  if (!t || t.length < 2) t = clean(stripTags(body));
  if (!t || t.length < 2) t = clean(attrOf(a.tag, 'title'));
  if (!t || t.length < 2) t = clean(attrOf(a.tag, 'aria-label'));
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

// Kartu sah: anchor punya <h3> ATAU <img>, URL ke halaman (bukan root/logo),
// bukan judul navigasi.
function makeCard(a, site) {
  var body = String(a.body || '');
  var low = body.toLowerCase();
  if (low.indexOf('<h3') < 0 && low.indexOf('<img') < 0) return null;
  var url = absolute(attrOf(a.tag, 'href'), site);
  if (!url || !/^https?:\/\//i.test(url)) return null;
  var path = url.replace(/^https?:\/\/[^/]+/i, '').replace(/[?#].*$/, '');
  if (!path || path === '/') return null;      // root = homepage/logo -> buang
  var title = titleOf(a);
  if (!title || title.length < 2) return null;
  if (NAV_TITLES.indexOf(title.toLowerCase()) >= 0) return null;
  return { id: SOURCE_ID + ':' + slugOf(url), title: title, url: url,
           cover: pickCover(body, site), type: 'anime', sourceId: SOURCE_ID };
}

function cardsFrom(html, site) {
  var out = [], seen = {};
  var list = anchors(html);
  for (var i = 0; i < list.length; i++) {
    var c = makeCard(list[i], site);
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

// Episode TAILWIND (bukti d_help_ri.html): <a href=".../renegade-immortal-episode-N"
// data-n="N" class="ept"> dan chip class="eplist-chip". Nomor diambil dari data-n.
function episodesOf(html, site) {
  var out = [], seen = {};
  var host = hostOf(site);
  var re = /<a\b([^>]*)>([\s\S]*?)<\/a>/gi;
  var s = String(html || '');
  var m;
  while ((m = re.exec(s)) !== null) {
    var href = attrOf(m[1], 'href');
    if (!/episode|\/ep\d|-ep\d/i.test(href)) continue;
    var url = absolute(href, site);
    if (!url || !/^https?:\/\//i.test(url)) continue;
    if (host && hostOf(url) !== host) continue;     // host lain -> buang
    var k = canonicalKey(url);
    if (seen[k]) continue;
    seen[k] = 1;
    var body = String(m[2]);
    var hh = body.match(/<h[1-6]\b[^>]*>([\s\S]*?)<\/h[1-6]>/i);
    var label = hh ? clean(stripTags(hh[1])) : clean(stripTags(body));
    if (label.toLowerCase().indexOf('prev') === 0 || label.toLowerCase().indexOf('next') === 0) continue;
    var dn = clean(attrOf(m[1], 'data-n'));
    var num = (label.match(/episode\s*([0-9]+(?:\.[0-9]+)?)/i) ||
               url.match(/episode[-_]?([0-9]+(?:\.[0-9]+)?)/i) ||
               dn.match(/^([0-9]+(?:\.[0-9]+)?)$/));
    out.push({ id: SOURCE_ID + ':' + slugOf(url),
               title: label || ('Episode ' + (num ? num[1] : out.length + 1)),
               number: num ? num[1] : String(out.length + 1),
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

// Search TAILWIND terbukti dari form asli: action="/search" method="GET", input name="q"
// (anichin_help.html) dan /search?q=renegade 200 dengan <h3> hasil nyata (f_help_q.html).
function search(query, page, opts) {
  var site = siteOf(opts);
  var n = (page && page > 1) ? page : 1;
  var url = site + '/search?q=' + encodeURIComponent(clean(query)) + (n > 1 ? '&page=' + n : '');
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

// Sumber video: iframe/video/source/embed + URL media langsung, dedupe kanonik.
function videoSources(html, site) {
  var headers = { 'User-Agent': UA, 'Referer': site + '/', 'Accept': 'text/html' };
  var out = [], seen = {};
  function add(src) {
    var u = absolute(src, site);
    if (!u || !/^https?:\/\//i.test(u)) return;
    var k = canonicalKey(u);
    if (seen[k]) return;
    seen[k] = 1;
    out.push({ url: u, quality: '',
               container: /\.m3u8(\?|$)/i.test(u) ? 'hls' : 'mp4',
               headers: headers, kind: 'sub', audioLang: 'id', subtitles: [] });
  }
  var s = String(html || '');
  var re = /<(?:iframe|video|source|embed)\b[^>]*>/gi, m;
  while ((m = re.exec(s)) !== null) {
    add(attrOf(m[0], 'data-litespeed-src') || attrOf(m[0], 'data-lazy-src') ||
        attrOf(m[0], 'data-src') || attrOf(m[0], 'src'));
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
