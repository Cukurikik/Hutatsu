// Nimegami provider (built-in streaming) — https://nimegami.id
// Studied live 2026-12-22 from lime (Lucy P0 seed): catalog
// /anime/?sort=updated 200 233.181B with relative /<slug>-sub-indo/
// links and ?page=<n> pagination; detail /<slug>-sub-indo/ 200 carries
// #episode_<n> anchors and krakenfiles embed-video URLs in page data.
// Episode url shape: <slug>#episode_<n>; getVideoSources re-reads the
// detail page and resolves that episode's embeds in document order.

var SOURCE_ID = 'nimegami';
var SITE = 'https://nimegami.id';
var UA = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 ' +
  '(KHTML, like Gecko) Chrome/120.0 Safari/537.36';

function getInfo() {
  return { name: 'Nimegami', lang: 'id', baseUrl: SITE,
           logo: SITE + '/favicon.ico', type: 'anime', version: '1.0.0' };
}

function _get(path) {
  return fetch(SITE + path, { headers: { 'User-Agent': UA } })
    .then(function (r) {
      if (!r.ok) throw new Error('Nimegami: HTTP ' + r.status);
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

var _RESERVED = {
  anime: 1, 'anime-terbaik': 1, akun: 1, apk: 1, bookmark: 1,
  disclaimer: 1, genre: 1, history: 1, '': 1
};

function _items(html) {
  var out = [], seen = {};
  var re = /href="\/([a-z0-9][a-z0-9-]*)\/"[^>]*>([\s\S]*?)<\/a>/g;
  var m;
  while ((m = re.exec(html)) !== null) {
    var slug = m[1];
    if (seen[slug] || _RESERVED[slug]) continue;
    if (slug.indexOf('-sub-indo') < 0 && slug.indexOf('-subtitle') < 0) {
      continue;
    }
    var title = _decode(m[2].replace(/<[^>]+>/g, ''));
    var img = m[2].match(/<img[^>]*(?:data-src|src)="([^"]+)"/);
    seen[slug] = true;
    out.push({
      id: slug,
      title: title || slug.replace(/-sub-indo$/, '').replace(/-/g, ' '),
      cover: img ? (img[1].indexOf('http') === 0 ? img[1] : SITE + img[1])
        : null,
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
  var path = '/anime/?sort=updated' + (p > 1 ? '&page=' + p : '');
  return _get(path).then(_items);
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
  var path = '/anime/?search=' +
    encodeURIComponent(String(query || '')) + (p > 1 ? '&page=' + p : '');
  return _get(path).then(_items);
}

function _slugOf(url) {
  var s = String(url || '').split('#')[0];
  s = s.replace(SITE, '');
  return s.replace(/^\/+|\/+$/g, '');
}

function _episodes(html, slug) {
  var out = [], seen = {};
  var re = /href="#episode_([0-9]+(?:\.[0-9]+)?)"/g;
  var m;
  while ((m = re.exec(html)) !== null) {
    if (seen[m[1]]) continue;
    seen[m[1]] = true;
    out.push({
      id: slug + '#episode_' + m[1],
      title: 'Episode ' + m[1],
      number: parseFloat(m[1]),
      url: slug + '#episode_' + m[1],
      date: null
    });
  }
  out.sort(function (a, b) { return a.number - b.number; });
  return out;
}

function getEpisodes(url, opts) {
  var slug = _slugOf(url);
  return _get('/' + slug + '/').then(function (html) {
    var eps = _episodes(html, slug);
    if (eps.length === 0) {
      throw new Error('Nimegami: no episodes for ' + slug);
    }
    return eps;
  });
}

function getDetail(url, opts) {
  var slug = _slugOf(url);
  return _get('/' + slug + '/').then(function (html) {
    var title = html.match(/property="og:title" content="([^"]+)"/) ||
      html.match(/<title>([^<]+)<\/title>/);
    var cover = html.match(/property="og:image" content="([^"]+)"/);
    var desc = html.match(/property="og:description" content="([^"]+)"/);
    return {
      id: slug,
      title: title ? _decode(title[1])
        .replace(/\s*Sub Indo.*$/i, '').replace(/\s*\|.*$/, '') : slug,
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
  var slug = _slugOf(s);
  var epMatch = s.match(/#episode_([0-9]+(?:\.[0-9]+)?)/);
  var epNum = epMatch ? parseFloat(epMatch[1]) : null;
  return _get('/' + slug + '/').then(function (html) {
    // Embeds appear in episode order in the page data; when the
    // episode is known, keep the embeds after its anchor when the
    // anchor exists, else fall back to all embeds.
    var scope = html;
    if (epNum !== null) {
      var anchor = html.indexOf('id="episode_' + epMatch[1] + '"');
      if (anchor < 0) anchor = html.indexOf('#episode_' + epMatch[1]);
      if (anchor >= 0) scope = html.slice(anchor);
    }
    // Direct MP4 downloads per episode (Ep_0001_720p.mp4 shape):
    // prefer the file matching the requested episode number.
    var mp4s = [], mseen = {};
    var mre = /https?:\/\/[^"'\\ ]+\.mp4/g;
    var mm;
    while ((mm = mre.exec(html)) !== null) {
      if (!mseen[mm[0]]) { mseen[mm[0]] = true; mp4s.push(mm[0]); }
    }
    if (mp4s.length) {
      var picked = mp4s;
      if (epNum !== null) {
        var pad = ('0000' + Math.floor(epNum)).slice(-4);
        var exact = mp4s.filter(function (u) {
          return u.indexOf('Ep_' + pad) >= 0 ||
            u.indexOf('episode-' + Math.floor(epNum)) >= 0;
        });
        if (exact.length) picked = exact;
      }
      return picked.slice(0, 4).map(function (u) {
        var q = u.match(/(\d{3,4}p)/);
        return { url: u, quality: q ? q[1] : 'mp4',
                 label: 'Nimegami ' + (q ? q[1] : 'MP4'),
                 headers: { Referer: SITE + '/' + slug + '/' } };
      });
    }
    var embeds = [], seen = {};
    var re = /https?:\/\/[a-z0-9.-]+\/(?:embed-video|embed|v|e)\/[A-Za-z0-9_-]+/g;
    var m;
    while ((m = re.exec(scope)) !== null && embeds.length < 8) {
      if (!seen[m[0]]) { seen[m[0]] = true; embeds.push(m[0]); }
    }
    if (embeds.length === 0 && scope !== html) {
      // Anchor scoping missed (embeds precede anchors on some pages):
      // fall back to every embed on the detail page.
      re.lastIndex = 0;
      while ((m = re.exec(html)) !== null && embeds.length < 8) {
        if (!seen[m[0]]) { seen[m[0]] = true; embeds.push(m[0]); }
      }
    }
    if (embeds.length === 0) {
      throw new Error('Nimegami: no embed for ' + s);
    }
    var jobs = embeds.map(function (embed) {
      return extractVideo(embed, { headers: { Referer: SITE + '/' + slug + '/' } })
        .catch(function () { return []; });
    });
    return Promise.all(jobs).then(function (lists) {
      var out = [];
      for (var i = 0; i < lists.length; i++) {
        for (var j = 0; j < lists[i].length; j++) out.push(lists[i][j]);
      }
      if (out.length === 0) {
        return embeds.map(function (embed) {
          return { url: embed, quality: 'embed', label: 'Nimegami embed',
                   headers: { Referer: SITE + '/' + slug + '/' } };
        });
      }
      return out;
    });
  });
}
