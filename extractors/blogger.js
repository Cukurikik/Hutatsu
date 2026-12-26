// Blogger video embed extractor (blogger.com/video.g?token=...).
// Samehadaku/Anoboy episode pages embed Blogger; without this extractor
// extractVideo rejected the host and providers handed the embed HTML
// page itself to mpv, which cannot play it (video never started).
// Studied live 2026-12-27: embed page 200 carries googlevideo.com/
// videoplayback URLs escaped as &quot; \u003d \u0026, itag 18 (360p)
// and 22 (720p), each duplicated; the FIRST url per itag answers
// 302 -> 206 video/mp4 with Referer https://www.blogger.com/ + a
// browser UA, the duplicate set and any no-Referer request answer 403.
// URLs are IP-bound (ip= param): extraction must happen on the same
// device that plays them, which is exactly the provider runtime.

var ITAG_QUALITY = { '18': '360p', '22': '720p', '37': '1080p',
                     '59': '480p', '78': '480p' };
var BLOGGER_UA = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 ' +
  '(KHTML, like Gecko) Chrome/120.0 Safari/537.36';

function getInfo() {
  return { id: 'blogger', name: 'Blogger', version: '1.0.0',
           hosts: ['blogger.com', 'www.blogger.com'] };
}

function _parse(html) {
  var s = String(html || '')
    .replace(/&quot;/g, '"').replace(/&amp;/g, '&')
    .replace(/\\u003d/g, '=').replace(/\\u0026/g, '&')
    .replace(/\\\//g, '/');
  var re = /https:\/\/[a-z0-9.-]*googlevideo\.com\/videoplayback\?[^"'\s\]]+/g;
  var seen = {}, out = [], m;
  while ((m = re.exec(s)) !== null) {
    var url = m[0].replace(/[",]+$/, '');
    var im = url.match(/[?&]itag=(\d+)/);
    if (!im) continue; // no itag: not a playable rendition
    var itag = im[1];
    if (seen[itag]) continue; // first per itag wins; duplicates 403
    if (!ITAG_QUALITY[itag]) continue; // unknown/webm-only rendition
    seen[itag] = true;
    out.push({
      url: url,
      quality: ITAG_QUALITY[itag],
      label: 'Blogger ' + ITAG_QUALITY[itag],
      container: 'mp4',
      headers: { Referer: 'https://www.blogger.com/',
                 'User-Agent': BLOGGER_UA },
      kind: 'sub', audioLang: 'ja', subtitles: []
    });
  }
  out.sort(function (a, b) {
    return parseInt(b.quality, 10) - parseInt(a.quality, 10);
  });
  return out;
}
globalThis.__bloggerParse = _parse;

function extract(url, opts) {
  opts = opts || {};
  var kind = opts.kind || 'sub';
  var lang = opts.audioLang || (kind === 'dub' ? 'en' : 'ja');
  var headers = { 'User-Agent': BLOGGER_UA };
  if (opts.headers && opts.headers.Referer) {
    headers.Referer = opts.headers.Referer;
  }
  return fetch(url, { headers: headers }).then(function (r) {
    if (!r.ok) throw new Error('Blogger: HTTP ' + r.status);
    return _parse(r.body || '').map(function (s) {
      s.kind = kind; s.audioLang = lang; return s;
    });
  });
}
