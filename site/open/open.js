'use strict';
/* Halaman /open/ Hutatsu: meneruskan tautan berbagi https ke aplikasi
 * lewat hutatsu://open?... dengan parameter yang sama persis.
 *
 * Parameter yang diteruskan (allowlist, urutan tetap):
 *   s   id sumber            (wajib)
 *   u   URL judul            (wajib, http(s)/zm://relatif saja)
 *   t   judul                (kosmetik)
 *   y   tipe a|m|g|n         (anime/film/manga/novel)
 *   c   URL sampul           (kosmetik)
 *   p   katalog asal         (kosmetik)
 *   se  season episode pin   (bilangan bulat 0..999)
 *   ep  nomor episode pin    (bilangan >0, boleh desimal .5)
 *   eid id episode persis    (teks, maks 512)
 *   ad  bukti judul dewasa   (hanya '1' yang diteruskan)
 *
 * Parameter identitas ganda (s/u/se/ep/eid/ad) menolak seluruh tautan:
 * dua nilai untuk satu identitas berarti tautan ambigu, dan aplikasi
 * (parse ketat ShareTarget) menolaknya juga — halaman ini tidak boleh
 * diam-diam memilih salah satu. Field kosmetik yang rusak dibuang,
 * tidak menolak. Parameter di luar allowlist tidak pernah diteruskan,
 * jadi token/tracking dari URL yang ditempel ulang tidak ikut masuk
 * ke aplikasi.
 *
 * Berkas ini juga diimpor tests-web/open-forward.test.cjs (node --test);
 * di browser ia memasang tombol + percobaan buka otomatis satu kali.
 */
var OPEN_PARAMS = ['s', 'u', 't', 'y', 'c', 'p', 'se', 'ep', 'eid', 'ad'];
var IDENTITY_PARAMS = { s: 1, u: 1, se: 1, ep: 1, eid: 1, ad: 1 };
var CAPS = { s: 256, u: 2048, t: 512, c: 2048, p: 256, eid: 512 };

function cleanCosmetic(value, cap) {
  if (typeof value !== 'string' || value.length === 0) return null;
  if (value.length > cap) return null;
  // Karakter kontrol tidak pernah sah di field tautan.
  for (var i = 0; i < value.length; i++) {
    var code = value.charCodeAt(i);
    if (code < 0x20 || code === 0x7f) return null;
  }
  return value;
}

function validTitleUrl(u) {
  if (!cleanCosmetic(u, CAPS.u)) return false;
  var lower = u.toLowerCase();
  if (lower.indexOf('https://') === 0 || lower.indexOf('http://') === 0) {
    return true;
  }
  if (lower.indexOf('zm://') === 0) return true;
  // Relatif terhadap sumber: tanpa skema dan bukan protocol-relative.
  if (u.indexOf('//') === 0) return false;
  return !/^[a-z][a-z0-9+.-]*:/i.test(u);
}

/* Bangun hutatsu://open?... dari query string halaman ini, atau null
 * bila tautan tidak sah (identitas hilang/ganda, URL berbahaya). */
function buildOpenLink(search) {
  var params;
  try {
    params = new URLSearchParams(search || '');
  } catch (e) {
    return null;
  }
  var out = new URLSearchParams();
  for (var i = 0; i < OPEN_PARAMS.length; i++) {
    var key = OPEN_PARAMS[i];
    var values = params.getAll(key);
    if (values.length === 0) continue;
    if (values.length > 1 && IDENTITY_PARAMS[key]) return null;
    var value = values[0];
    if (key === 'se') {
      if (!/^\d{1,3}$/.test(value)) return null;
      out.set(key, String(parseInt(value, 10)));
    } else if (key === 'ep') {
      if (!/^\d{1,6}(\.\d{1,3})?$/.test(value)) return null;
      var ep = parseFloat(value);
      if (!(ep > 0) || ep > 100000) return null;
      out.set(key, String(ep));
    } else if (key === 'ad') {
      // Hanya bukti dewasa eksplisit yang diteruskan; nilai lain
      // dibuang (bukan dianggap dewasa, bukan pula penolakan).
      if (value === '1') out.set(key, '1');
    } else if (key === 'y') {
      if (value === 'a' || value === 'm' || value === 'g' || value === 'n') {
        out.set(key, value);
      }
    } else if (key === 's' || key === 'u' || key === 'eid') {
      var cleaned = cleanCosmetic(value, CAPS[key]);
      if (!cleaned) return null;
      out.set(key, cleaned);
    } else {
      var cosmetic = cleanCosmetic(value, CAPS[key]);
      if (cosmetic) out.set(key, cosmetic);
    }
  }
  if (!out.get('s') || !out.get('u')) return null;
  if (!validTitleUrl(out.get('u'))) return null;
  return 'hutatsu://open?' + out.toString();
}

if (typeof module !== 'undefined' && module.exports) {
  module.exports = { buildOpenLink: buildOpenLink };
}

if (typeof document !== 'undefined') {
  var link = buildOpenLink(window.location.search);
  var button = document.getElementById('buka');
  var status = document.getElementById('status');
  if (link && button) {
    button.href = link;
    button.removeAttribute('aria-disabled');
    if (status) {
      status.textContent =
        'Membuka Hutatsu… Bila aplikasi tidak terbuka, ketuk tombol di bawah.';
    }
    // Satu percobaan otomatis; tombol tetap tersedia untuk ketukan
    // manual (browser sering memblokir skema kustom tanpa gestur).
    window.setTimeout(function () {
      window.location.href = link;
    }, 350);
  } else if (status) {
    status.textContent =
      'Tautan ini tidak lengkap atau tidak sah, jadi tidak diteruskan ke aplikasi.';
    if (button) button.setAttribute('aria-disabled', 'true');
  }
}
