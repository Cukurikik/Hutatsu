// Samehadaku provider (built-in streaming) — https://samehadaku.li
// Studied live 2026-12-22 from lime (Lucy P0 seed): home 200 443.882B,
// catalog links /anime/<slug>/, detail /anime/one-piece/ 200 lists
// episode links /<slug>-episode-<n>-subtitle-indonesia/, episode page
// 200 carries blogger iframe embed + base64 <option> server mirrors.
// Search: /?s=<q>. Pagination: /page/<n>/.

var SOURCE_ID = 'samehadaku';
var SITE = 'https://samehadaku.li';
var UA = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 ' +
  '(KHTML, like Gecko) Chrome/120.0 Safari/537.36';

function getInfo() {
  return { name: 'Samehadaku', lang: 'id', baseUrl: SITE,
           logo: SITE + '/favicon.ico', type: 'anime', version: '1.0.0' };
}

function _get(path) {
  return fetch(SITE + path, { headers: { 'User-Agent': UA } })
    .then(function (r) {
      if (!r.ok) throw new Error('Samehadaku: HTTP ' + r.status);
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
  var re = /href="https:\/\/samehadaku\.li\/anime\/([^"/]+)\/"[^>]*>([\s\S]*?)<\/a>/g;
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
      cover: img ? img[1] : null,
      url: slug,
      type: 'anime',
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
  return _get(p > 1 ? '/page/' + p + '/' : '/').then(_items);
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
  var p = page || 1;
  var path = (p > 1 ? '/page/' + p + '/' : '/') +
    '?s=' + encodeURIComponent(String(query || ''));
  return _get(path).then(_items);
}

function _slugOf(url) {
  var s = String(url || '');
  var m = s.match(/\/anime\/([^/?#]+)/);
  if (m) return m[1];
  return s.replace(/^\/+|\/+$/g, '');
}

function _episodes(html, slug) {
  var out = [], seen = {};
  var re = /href="https:\/\/samehadaku\.li\/([^"/]*episode[^"/]*)\/"/g;
  var m;
  while ((m = re.exec(html)) !== null) {
    var ep = m[1];
    if (slug && ep.indexOf(slug + '-episode') !== 0 && ep.indexOf(slug) !== 0) continue;
    if (seen[ep]) continue;
    seen[ep] = true;
    var num = ep.match(/episode-([0-9]+(?:\.[0-9]+)?)/);
    out.push({
      id: ep,
      title: 'Episode ' + (num ? num[1] : ep),
      number: num ? parseFloat(num[1]) : out.length + 1,
      url: ep,
      date: null
    });
  }
  out.sort(function (a, b) { return a.number - b.number; });
  return out;
}

function getEpisodes(url, opts) {
  var slug = _slugOf(url);
  return _get('/anime/' + slug + '/').then(function (html) {
    var eps = _episodes(html, slug);
    if (eps.length === 0) {
      throw new Error('Samehadaku: no episodes for ' + slug);
    }
    return eps;
  });
}

function getDetail(url, opts) {
  var slug = _slugOf(url);
  return _get('/anime/' + slug + '/').then(function (html) {
    var title = html.match(/property="og:title" content="([^"]+)"/) ||
      html.match(/<title>([^<]+)<\/title>/);
    var cover = html.match(/property="og:image" content="([^"]+)"/);
    var desc = html.match(/property="og:description" content="([^"]+)"/);
    return {
      id: slug,
      title: title ? _decode(title[1]).replace(/^Anime\s+/i, '')
        .replace(/\s*-\s*Samehadaku.*$/i, '') : slug,
      cover: cover ? cover[1] : null,
      url: slug,
      description: desc ? _decode(desc[1]) : '',
      status: 'unknown',
      genres: [],
      studios: [],
      year: null,
      type: 'anime',
      sourceId: SOURCE_ID,
      episodes: _episodes(html, slug)
    };
  });
}

function getVideoSources(episodeUrl) {
  var s = String(episodeUrl || '');
  var path = s.indexOf('http') === 0
    ? s.replace(SITE, '')
    : '/' + s.replace(/^\/+|\/+$/g, '') + '/';
  return _get(path).then(function (html) {
    var embeds = [], seen = {};
    var re = /<iframe[^>]*(?:data-litespeed-src|src)="(https?:\/\/[^"]+)"/gi;
    var m;
    while ((m = re.exec(html)) !== null) {
      if (!seen[m[1]]) { seen[m[1]] = true; embeds.push(m[1]); }
    }
    // Server mirrors hide in base64 <option value> iframe HTML.
    var ore = /<option[^>]*value="([A-Za-z0-9+/=]{40,})"/g;
    while ((m = ore.exec(html)) !== null) {
      try {
        var decoded = atob(m[1]);
        var im = decoded.match(/src="(https?:\/\/[^"]+)"/i);
        if (im && !seen[im[1]]) { seen[im[1]] = true; embeds.push(im[1]); }
      } catch (e) { /* not a server option */ }
    }
    if (embeds.length === 0) {
      throw new Error('Samehadaku: no embed on ' + path);
    }
    var jobs = embeds.map(function (embed) {
      return extractVideo(embed, { headers: { Referer: SITE + path } })
        .catch(function () { return []; });
    });
    return Promise.all(jobs).then(function (lists) {
      var out = [];
      for (var i = 0; i < lists.length; i++) {
        for (var j = 0; j < lists[i].length; j++) out.push(lists[i][j]);
      }
      if (out.length === 0) {
        // Mekanisme Hutatsu baru: only direct streams reach the player.
        // The embed HTML page is not playable by mpv; throw so failover
        // tries the next source instead of a dead embed.
        throw new Error('Samehadaku: no playable sources');
      }
      return out;
    });
  });
}
