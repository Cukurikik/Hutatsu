// MangaDex provider (built-in) — https://mangadex.org, API https://api.mangadex.org
// Studied live 2026-12-21 (P0 RB3): the API bot-challenges browser
// User-Agents, so every request carries an app UA. Catalog/search/detail/
// chapter-feed/at-home page images are all plain JSON endpoints; chapters
// with pages == 0 are external-only (unreadable here) and are filtered out.
// Chapter feed pagination re-studied live 2026-12-21 (isi ulang 9):
// long series exceed the old 1000-offset cap (Meitantei Conan en+id
// total 2605 feed rows, chapters to 1170; One Piece Official Colored
// total 1356) so the newest chapters were unreachable. The API window
// is from+size <= 10000 (offset 10000 = HTTP 400), so collect to
// offset 9900, fetching remaining pages in parallel batches of 8.
// Catalog re-studied live 2026-12-21 (isi ulang 10): _list filtered
// contentRating safe+suggestive and language en only, hiding titles
// the chapter feed already serves (all ratings, en+id). Measured:
// safe+suggestive/en total 49580, all ratings/en 69815, all
// ratings/en+id 70560; the top erotica title was absent from search
// under the old filter (total 2, not found) and present with all
// ratings (total 4, found; feed 46 readable chapters, at-home 5
// page files). No age/rating gate: list every rating, en+id, and
// report isAdult truthfully as metadata.

var SOURCE_ID = 'mangadex';
var API = 'https://api.mangadex.org';
var SITE = 'https://mangadex.org';
var UA = 'Hutatsu/2.3.7';
var PAGE_SIZE = 24;

function getInfo() {
  return { name: 'MangaDex', lang: 'en', baseUrl: SITE,
           logo: SITE + '/favicon.ico', type: 'manga', version: '1.0.0' };
}

function _qs(pairs) {
  var out = [];
  for (var i = 0; i < pairs.length; i++) {
    out.push(encodeURIComponent(pairs[i][0]) + '=' + encodeURIComponent(pairs[i][1]));
  }
  return out.join('&');
}

function _get(path) {
  return fetch(API + path, { headers: { 'User-Agent': UA, 'Accept': 'application/json' } })
    .then(function (r) {
      if (!r.ok) throw new Error('MangaDex: HTTP ' + r.status);
      try { return JSON.parse(r.body || 'null'); }
      catch (e) { throw new Error('MangaDex: bad JSON (' + r.status + ')'); }
    });
}

function _title(attrs) {
  var t = attrs.title || {};
  if (t.en) return t.en;
  if (t['ja-ro']) return t['ja-ro'];
  if (t.id) return t.id;
  for (var k in t) { if (t[k]) return t[k]; }
  var alts = attrs.altTitles || [];
  for (var i = 0; i < alts.length; i++) {
    if (alts[i].en) return alts[i].en;
  }
  return 'Untitled';
}

function _englishTitle(attrs) {
  var alts = attrs.altTitles || [];
  for (var i = 0; i < alts.length; i++) {
    if (alts[i].en) return alts[i].en;
  }
  return null;
}

function _cover(manga, size) {
  var rels = manga.relationships || [];
  for (var i = 0; i < rels.length; i++) {
    if (rels[i].type === 'cover_art' && rels[i].attributes && rels[i].attributes.fileName) {
      return 'https://uploads.mangadex.org/covers/' + manga.id + '/' +
        rels[i].attributes.fileName + '.' + size + '.jpg';
    }
  }
  return null;
}

function _genres(attrs) {
  var out = [], tags = attrs.tags || [];
  for (var i = 0; i < tags.length; i++) {
    var n = tags[i].attributes && tags[i].attributes.name;
    if (n && n.en) out.push(n.en);
  }
  return out;
}

function _item(manga) {
  var a = manga.attributes || {};
  return {
    id: manga.id,
    title: _title(a),
    englishTitle: _englishTitle(a),
    cover: _cover(manga, 256),
    url: manga.id,
    type: 'manga',
    sourceId: SOURCE_ID,
    status: a.status || 'unknown',
    isAdult: a.contentRating === 'erotica' ||
      a.contentRating === 'pornographic',
    releaseYear: a.year || null,
    genres: _genres(a)
  };
}

function _list(orderKey, page, extra) {
  var pairs = [
    ['limit', PAGE_SIZE],
    ['offset', ((page || 1) - 1) * PAGE_SIZE],
    ['includes[]', 'cover_art'],
    ['contentRating[]', 'safe'],
    ['contentRating[]', 'suggestive'],
    ['contentRating[]', 'erotica'],
    ['contentRating[]', 'pornographic'],
    ['availableTranslatedLanguage[]', 'en'],
    ['availableTranslatedLanguage[]', 'id'],
    ['hasAvailableChapters', 'true'],
    ['order[' + orderKey + ']', 'desc']
  ];
  if (extra) pairs = pairs.concat(extra);
  return _get('/manga?' + _qs(pairs)).then(function (j) {
    var data = (j && j.data) || [], out = [];
    for (var i = 0; i < data.length; i++) out.push(_item(data[i]));
    return out;
  });
}

function popular(opts) {
  opts = opts || {};
  return _list('followedCount', opts.page || 1);
}

function getHome(opts) {
  opts = opts || {};
  return Promise.all([
    _list('followedCount', 1),
    _list('latestUploadedChapter', 1)
  ]).then(function (rows) {
    return [
      { id: 'popular', title: 'Popular Manga', items: rows[0] },
      { id: 'latest', title: 'Latest Updates', items: rows[1] }
    ];
  });
}

function getHomePage(rowId, page, opts) {
  if (rowId === 'latest') return _list('latestUploadedChapter', page || 1);
  return _list('followedCount', page || 1);
}

function search(query, page, opts) {
  return _list('relevance', page || 1, [['title', String(query || '')]]);
}

function _idOf(url) {
  var s = String(url || '');
  var parts = s.split('/');
  for (var i = parts.length - 1; i >= 0; i--) {
    if (parts[i]) return parts[i];
  }
  return s;
}

function _feedPage(mangaId, offset, langs) {
  var pairs = [
    ['limit', 100],
    ['offset', offset],
    ['order[chapter]', 'asc'],
    ['contentRating[]', 'safe'],
    ['contentRating[]', 'suggestive'],
    ['contentRating[]', 'erotica'],
    ['contentRating[]', 'pornographic']
  ];
  for (var i = 0; i < langs.length; i++) {
    pairs.push(['translatedLanguage[]', langs[i]]);
  }
  return _get('/manga/' + mangaId + '/feed?' + _qs(pairs));
}

function _collectChapters(mangaId, langs, maxOffset) {
  // First page tells the feed total; remaining pages (100 rows each)
  // are fetched in parallel batches so a 2605-row series is 27
  // requests in ~4 rounds, not 27 sequential round trips. Page order
  // is preserved before _episodes dedupes by chapter number.
  return _feedPage(mangaId, 0, langs).then(function (first) {
    var data = (first && first.data) || [];
    var total = (first && first.total) || data.length;
    var offsets = [];
    for (var o = 100; o < total && o <= maxOffset; o += 100) {
      offsets.push(o);
    }
    var pages = [data];
    function batch(i) {
      if (i >= offsets.length) return Promise.resolve(pages);
      var slice = offsets.slice(i, i + 8);
      return Promise.all(slice.map(function (offset) {
        return _feedPage(mangaId, offset, langs).then(function (j) {
          return (j && j.data) || [];
        });
      })).then(function (rows) {
        pages = pages.concat(rows);
        return batch(i + slice.length);
      });
    }
    return batch(0).then(function (rows) {
      var all = [];
      for (var i = 0; i < rows.length; i++) all = all.concat(rows[i]);
      return all;
    });
  });
}

function _episodes(raw) {
  // One row per chapter number: English wins, then Indonesian, then any
  // other language. External-only chapters (pages == 0) cannot be read
  // in-app and are dropped instead of shown as dead rows.
  var rank = { en: 0, id: 1 };
  var byChapter = {};
  var order = [];
  for (var i = 0; i < raw.length; i++) {
    var c = raw[i], a = c.attributes || {};
    if (!a.pages || a.externalUrl) continue;
    var key = a.chapter == null ? ('id:' + c.id) : String(a.chapter);
    var r = rank[a.translatedLanguage] == null ? 2 : rank[a.translatedLanguage];
    if (!byChapter[key]) { byChapter[key] = { c: c, r: r }; order.push(key); }
    else if (r < byChapter[key].r) byChapter[key] = { c: c, r: r };
  }
  var out = [];
  for (var j = 0; j < order.length; j++) {
    var ch = byChapter[order[j]].c, at = ch.attributes || {};
    var num = at.chapter == null ? null : parseFloat(at.chapter);
    var title = at.title ? String(at.title) : '';
    out.push({
      id: ch.id,
      title: (num == null ? 'Chapter' : 'Chapter ' + at.chapter) +
        (title ? ' — ' + title : ''),
      number: num,
      url: ch.id,
      date: at.publishAt || null
    });
  }
  out.sort(function (x, y) {
    var a = x.number == null ? 1e9 : x.number;
    var b = y.number == null ? 1e9 : y.number;
    return a - b;
  });
  return out;
}

function getChapters(url, opts) {
  var mangaId = _idOf(url);
  return _collectChapters(mangaId, ['en', 'id'], 9900).then(function (raw) {
    var eps = _episodes(raw);
    if (eps.length > 0) return eps;
    // Nothing readable in en/id (common for licensed titles): fall back
    // to whatever language actually has pages rather than an empty list.
    return _collectChapters(mangaId, [], 9900).then(_episodes);
  });
}

function getEpisodes(url, opts) { return getChapters(url, opts); }

function getDetail(url, opts) {
  var mangaId = _idOf(url);
  var pairs = [['includes[]', 'cover_art'], ['includes[]', 'author'], ['includes[]', 'artist']];
  return Promise.all([
    _get('/manga/' + mangaId + '?' + _qs(pairs)),
    getChapters(mangaId, opts)
  ]).then(function (res) {
    var manga = res[0].data, a = manga.attributes || {};
    var desc = a.description || {};
    var studios = [], rels = manga.relationships || [];
    for (var i = 0; i < rels.length; i++) {
      if ((rels[i].type === 'author' || rels[i].type === 'artist') &&
          rels[i].attributes && rels[i].attributes.name &&
          studios.indexOf(rels[i].attributes.name) < 0) {
        studios.push(rels[i].attributes.name);
      }
    }
    return {
      id: manga.id,
      title: _title(a),
      englishTitle: _englishTitle(a),
      cover: _cover(manga, 512),
      url: manga.id,
      description: desc.en || desc.id || '',
      status: a.status || 'unknown',
      isAdult: a.contentRating === 'erotica' ||
        a.contentRating === 'pornographic',
      genres: _genres(a),
      studios: studios,
      year: a.year ? String(a.year) : null,
      type: 'manga',
      sourceId: SOURCE_ID,
      episodes: res[1]
    };
  });
}

function getPages(chapterUrl) {
  var chapterId = _idOf(chapterUrl);
  return _get('/at-home/server/' + chapterId).then(function (j) {
    var ch = (j && j.chapter) || {};
    var files = ch.data || [];
    var out = [];
    for (var i = 0; i < files.length; i++) {
      out.push({
        url: j.baseUrl + '/data/' + ch.hash + '/' + files[i],
        headers: { 'User-Agent': UA }
      });
    }
    if (out.length === 0) throw new Error('MangaDex: chapter has no pages');
    return out;
  });
}
