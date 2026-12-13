/// The partial CryptoJS surface Seanime providers may use:
/// `AES.encrypt/decrypt` plus `enc.Utf8/Base64/Hex/Latin1/
/// Utf16/Utf16LE` (the host's documented subset — not crypto-js
/// in full; MD5/SHA/PBKDF2 entry points are deliberately absent
/// and a provider needing them fails in isolation).
///
/// Implemented from the AES (FIPS-197), MD5 (RFC 1321), and
/// OpenSSL EVP_BytesToKey specifications so the passphrase form
/// (`Salted__` + salt, MD5-derived key/IV) interoperates with
/// what providers were written against. Evaluated only inside a
/// Seanime extension's own runtime; it holds no keys of Hutatsu's.
const String seanimeCryptoJs = r'''
(function() {
  // ---- byte helpers ----
  function utf8Bytes(str) {
    var s = unescape(encodeURIComponent(String(str)));
    var out = [];
    for (var i = 0; i < s.length; i++) out.push(s.charCodeAt(i) & 255);
    return out;
  }
  function utf8String(bytes) {
    var s = '';
    for (var i = 0; i < bytes.length; i++) s += String.fromCharCode(bytes[i] & 255);
    try { return decodeURIComponent(escape(s)); } catch (e) { return s; }
  }
  var B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  function b64Encode(bytes) {
    var out = '';
    for (var i = 0; i < bytes.length; i += 3) {
      var a = bytes[i], b = i + 1 < bytes.length ? bytes[i + 1] : 0,
          c = i + 2 < bytes.length ? bytes[i + 2] : 0;
      out += B64.charAt(a >> 2) + B64.charAt(((a & 3) << 4) | (b >> 4)) +
        (i + 1 < bytes.length ? B64.charAt(((b & 15) << 2) | (c >> 6)) : '=') +
        (i + 2 < bytes.length ? B64.charAt(c & 63) : '=');
    }
    return out;
  }
  function b64Decode(str) {
    var s = String(str).replace(/[^A-Za-z0-9+/=]/g, '');
    var out = [];
    for (var i = 0; i < s.length; i += 4) {
      var e1 = B64.indexOf(s.charAt(i)), e2 = B64.indexOf(s.charAt(i + 1));
      var e3 = s.charAt(i + 2) === '=' ? -1 : B64.indexOf(s.charAt(i + 2));
      var e4 = s.charAt(i + 3) === '=' ? -1 : B64.indexOf(s.charAt(i + 3));
      if (e1 < 0 || e2 < 0) break;
      out.push(((e1 << 2) | (e2 >> 4)) & 255);
      if (e3 >= 0) out.push((((e2 & 15) << 4) | (e3 >> 2)) & 255);
      if (e4 >= 0) out.push((((e3 & 3) << 6) | e4) & 255);
    }
    return out;
  }
  function hexEncode(bytes) {
    var out = '';
    for (var i = 0; i < bytes.length; i++) {
      var h = (bytes[i] & 255).toString(16);
      out += h.length === 1 ? '0' + h : h;
    }
    return out;
  }
  function hexDecode(str) {
    var s = String(str).replace(/[^0-9a-fA-F]/g, '');
    var out = [];
    for (var i = 0; i + 1 < s.length; i += 2) out.push(parseInt(s.substr(i, 2), 16));
    return out;
  }

  // ---- WordArray (the CryptoJS value shape providers pass around) ----
  function WordArray(bytes) {
    this._bytes = bytes ? bytes.slice() : [];
    this.sigBytes = this._bytes.length;
    this.words = [];
    for (var i = 0; i < this._bytes.length; i += 4) {
      var w = 0;
      for (var j = 0; j < 4; j++) {
        w = (w << 8) | (i + j < this._bytes.length ? this._bytes[i + j] : 0);
      }
      this.words.push(w | 0);
    }
  }
  WordArray.prototype.toString = function(enc) {
    if (!enc) return hexEncode(this._bytes);
    return enc.stringify(this);
  };
  WordArray.prototype.concat = function(other) {
    return new WordArray(this._bytes.concat(bytesOf(other)));
  };
  WordArray.prototype.clamp = function() { return this; };
  function bytesOf(value) {
    if (value == null) return [];
    if (value instanceof WordArray) return value._bytes.slice();
    if (typeof value === 'string') return utf8Bytes(value);
    if (value.words && typeof value.sigBytes === 'number') {
      var out = [];
      for (var i = 0; i < value.sigBytes; i++) {
        out.push((value.words[i >> 2] >>> (24 - (i % 4) * 8)) & 255);
      }
      return out;
    }
    if (value.length != null) return Array.prototype.slice.call(value);
    return [];
  }

  function encOf(parse, stringify) { return { parse: parse, stringify: stringify }; }
  var enc = {
    Utf8: encOf(
      function(s) { return new WordArray(utf8Bytes(s)); },
      function(w) { return utf8String(bytesOf(w)); }),
    Base64: encOf(
      function(s) { return new WordArray(b64Decode(s)); },
      function(w) { return b64Encode(bytesOf(w)); }),
    Hex: encOf(
      function(s) { return new WordArray(hexDecode(s)); },
      function(w) { return hexEncode(bytesOf(w)); }),
    Latin1: encOf(
      function(s) {
        var out = [];
        for (var i = 0; i < String(s).length; i++) out.push(String(s).charCodeAt(i) & 255);
        return new WordArray(out);
      },
      function(w) {
        var b = bytesOf(w), out = '';
        for (var i = 0; i < b.length; i++) out += String.fromCharCode(b[i]);
        return out;
      }),
    Utf16: encOf(
      function(s) {
        var out = [];
        for (var i = 0; i < String(s).length; i++) {
          var c = String(s).charCodeAt(i);
          out.push((c >> 8) & 255, c & 255);
        }
        return new WordArray(out);
      },
      function(w) {
        var b = bytesOf(w), out = '';
        for (var i = 0; i + 1 < b.length; i += 2) out += String.fromCharCode((b[i] << 8) | b[i + 1]);
        return out;
      }),
    Utf16LE: encOf(
      function(s) {
        var out = [];
        for (var i = 0; i < String(s).length; i++) {
          var c = String(s).charCodeAt(i);
          out.push(c & 255, (c >> 8) & 255);
        }
        return new WordArray(out);
      },
      function(w) {
        var b = bytesOf(w), out = '';
        for (var i = 0; i + 1 < b.length; i += 2) out += String.fromCharCode(b[i] | (b[i + 1] << 8));
        return out;
      })
  };

  // ---- MD5 (RFC 1321), only for EVP_BytesToKey ----
  function md5(input) {
    var S = [7,12,17,22,7,12,17,22,7,12,17,22,7,12,17,22,
             5,9,14,20,5,9,14,20,5,9,14,20,5,9,14,20,
             4,11,16,23,4,11,16,23,4,11,16,23,4,11,16,23,
             6,10,15,21,6,10,15,21,6,10,15,21,6,10,15,21];
    var K = [];
    for (var i = 0; i < 64; i++) K.push(Math.floor(Math.abs(Math.sin(i + 1)) * 4294967296));
    var bytes = input.slice();
    var bitLen = bytes.length * 8;
    bytes.push(128);
    while (bytes.length % 64 !== 56) bytes.push(0);
    for (var b = 0; b < 8; b++) bytes.push(Math.floor(bitLen / Math.pow(2, b * 8)) & 255);
    var a0 = 0x67452301, b0 = 0xefcdab89, c0 = 0x98badcfe, d0 = 0x10325476;
    function rotl(x, c) { return (x << c) | (x >>> (32 - c)); }
    for (var off = 0; off < bytes.length; off += 64) {
      var M = [];
      for (var j = 0; j < 16; j++) {
        M.push(bytes[off + j * 4] | (bytes[off + j * 4 + 1] << 8) |
               (bytes[off + j * 4 + 2] << 16) | (bytes[off + j * 4 + 3] << 24));
      }
      var A = a0, B = b0, C = c0, D = d0;
      for (var i2 = 0; i2 < 64; i2++) {
        var F, g;
        if (i2 < 16) { F = (B & C) | (~B & D); g = i2; }
        else if (i2 < 32) { F = (D & B) | (~D & C); g = (5 * i2 + 1) % 16; }
        else if (i2 < 48) { F = B ^ C ^ D; g = (3 * i2 + 5) % 16; }
        else { F = C ^ (B | ~D); g = (7 * i2) % 16; }
        F = (F + A + K[i2] + M[g]) | 0;
        A = D; D = C; C = B;
        B = (B + rotl(F, S[i2])) | 0;
      }
      a0 = (a0 + A) | 0; b0 = (b0 + B) | 0; c0 = (c0 + C) | 0; d0 = (d0 + D) | 0;
    }
    var out = [];
    [a0, b0, c0, d0].forEach(function(w) {
      for (var b2 = 0; b2 < 4; b2++) out.push((w >>> (b2 * 8)) & 255);
    });
    return out;
  }
  function evpBytesToKey(passBytes, salt, keyLen, ivLen) {
    var derived = [], block = [];
    while (derived.length < keyLen + ivLen) {
      block = md5(block.concat(passBytes, salt));
      derived = derived.concat(block);
    }
    return { key: derived.slice(0, keyLen), iv: derived.slice(keyLen, keyLen + ivLen) };
  }

  // ---- AES (FIPS-197) ----
  var sbox = new Array(256), invSbox = new Array(256);
  (function buildSbox() {
    var p = 1, q = 1;
    do {
      p = (p ^ (p << 1) ^ (p & 128 ? 27 : 0)) & 255;
      q ^= q << 1; q ^= q << 2; q ^= q << 4; q &= 255;
      q ^= q & 128 ? 9 : 0;
      var s = (q ^ ((q << 1) | (q >> 7)) ^ ((q << 2) | (q >> 6)) ^
               ((q << 3) | (q >> 5)) ^ ((q << 4) | (q >> 4)) ^ 0x63) & 255;
      sbox[p] = s;
    } while (p !== 1);
    sbox[0] = 0x63;
    for (var i = 0; i < 256; i++) invSbox[sbox[i]] = i;
  })();
  function xtime(a) { return ((a << 1) ^ (a & 128 ? 27 : 0)) & 255; }
  function gmul(a, b) {
    var r = 0;
    while (b) { if (b & 1) r ^= a; a = xtime(a); b >>= 1; }
    return r;
  }
  function expandKey(key) {
    var Nk = key.length / 4;
    if (Nk !== 4 && Nk !== 6 && Nk !== 8) throw new Error('CryptoJS AES: bad key size');
    var Nr = Nk + 6;
    var w = key.slice();
    var rcon = 1;
    for (var i = Nk; i < 4 * (Nr + 1); i++) {
      var t = w.slice((i - 1) * 4, i * 4);
      if (i % Nk === 0) {
        t = [sbox[t[1]] ^ rcon, sbox[t[2]], sbox[t[3]], sbox[t[0]]];
        rcon = xtime(rcon);
      } else if (Nk > 6 && i % Nk === 4) {
        t = [sbox[t[0]], sbox[t[1]], sbox[t[2]], sbox[t[3]]];
      }
      for (var j = 0; j < 4; j++) w.push(w[(i - Nk) * 4 + j] ^ t[j]);
    }
    return { w: w, Nr: Nr };
  }
  function addRoundKey(state, w, round) {
    for (var i = 0; i < 16; i++) state[i] ^= w[round * 16 + i];
  }
  function encryptBlock(block, expanded) {
    var state = block.slice();
    addRoundKey(state, expanded.w, 0);
    for (var round = 1; round <= expanded.Nr; round++) {
      for (var i = 0; i < 16; i++) state[i] = sbox[state[i]];
      var shifted = state.slice();
      for (var r = 0; r < 4; r++) {
        for (var c = 0; c < 4; c++) {
          shifted[c * 4 + r] = state[((c + r) % 4) * 4 + r];
        }
      }
      state = shifted;
      if (round < expanded.Nr) {
        for (var c2 = 0; c2 < 4; c2++) {
          var a = state.slice(c2 * 4, c2 * 4 + 4);
          state[c2 * 4]     = gmul(a[0], 2) ^ gmul(a[1], 3) ^ a[2] ^ a[3];
          state[c2 * 4 + 1] = a[0] ^ gmul(a[1], 2) ^ gmul(a[2], 3) ^ a[3];
          state[c2 * 4 + 2] = a[0] ^ a[1] ^ gmul(a[2], 2) ^ gmul(a[3], 3);
          state[c2 * 4 + 3] = gmul(a[0], 3) ^ a[1] ^ a[2] ^ gmul(a[3], 2);
        }
      }
      addRoundKey(state, expanded.w, round);
    }
    return state;
  }
  function decryptBlock(block, expanded) {
    var state = block.slice();
    addRoundKey(state, expanded.w, expanded.Nr);
    for (var round = expanded.Nr - 1; round >= 0; round--) {
      var shifted = state.slice();
      for (var r = 0; r < 4; r++) {
        for (var c = 0; c < 4; c++) {
          shifted[c * 4 + r] = state[((c - r + 4) % 4) * 4 + r];
        }
      }
      state = shifted;
      for (var i = 0; i < 16; i++) state[i] = invSbox[state[i]];
      addRoundKey(state, expanded.w, round);
      if (round > 0) {
        for (var c2 = 0; c2 < 4; c2++) {
          var a = state.slice(c2 * 4, c2 * 4 + 4);
          state[c2 * 4]     = gmul(a[0], 14) ^ gmul(a[1], 11) ^ gmul(a[2], 13) ^ gmul(a[3], 9);
          state[c2 * 4 + 1] = gmul(a[0], 9) ^ gmul(a[1], 14) ^ gmul(a[2], 11) ^ gmul(a[3], 13);
          state[c2 * 4 + 2] = gmul(a[0], 13) ^ gmul(a[1], 9) ^ gmul(a[2], 14) ^ gmul(a[3], 11);
          state[c2 * 4 + 3] = gmul(a[0], 11) ^ gmul(a[1], 13) ^ gmul(a[2], 9) ^ gmul(a[3], 14);
        }
      }
    }
    return state;
  }

  // Unsupported modes/paddings exist as named values so asking
  // for one throws honestly in aesCrypt instead of silently
  // falling back to CBC/Pkcs7 (undefined mode used to mean CBC).
  var mode = { CBC: { name: 'CBC' }, ECB: { name: 'ECB' },
               CFB: { name: 'CFB' }, OFB: { name: 'OFB' },
               CTR: { name: 'CTR' } };
  var pad = { Pkcs7: { name: 'Pkcs7' }, NoPadding: { name: 'NoPadding' },
              ZeroPadding: { name: 'ZeroPadding' },
              AnsiX923: { name: 'AnsiX923' },
              Iso10126: { name: 'Iso10126' },
              Iso97971: { name: 'Iso97971' } };

  function aesCrypt(data, key, iv, cfg, encrypting) {
    cfg = cfg || {};
    var modeName = cfg.mode == null ? 'CBC'
      : (cfg.mode.name || String(cfg.mode));
    if (modeName !== 'CBC' && modeName !== 'ECB') {
      throw new Error('CryptoJS AES: unsupported mode ' + modeName);
    }
    var padName = cfg.padding == null ? 'Pkcs7'
      : (cfg.padding.name || String(cfg.padding));
    if (padName !== 'Pkcs7' && padName !== 'NoPadding') {
      throw new Error('CryptoJS AES: unsupported padding ' + padName);
    }
    var expanded = expandKey(key);
    var ecb = modeName === 'ECB';
    var noPad = padName === 'NoPadding';
    var input = data.slice();
    if (encrypting && !noPad) {
      var padLen = 16 - (input.length % 16);
      for (var i = 0; i < padLen; i++) input.push(padLen);
    }
    if (input.length % 16 !== 0) throw new Error('CryptoJS AES: data not block aligned');
    var out = [];
    var prev = (iv || []).slice(0, 16);
    while (prev.length < 16) prev.push(0);
    for (var off = 0; off < input.length; off += 16) {
      var block = input.slice(off, off + 16);
      var result;
      if (encrypting) {
        if (!ecb) for (var j = 0; j < 16; j++) block[j] ^= prev[j];
        result = encryptBlock(block, expanded);
        prev = result;
      } else {
        result = decryptBlock(block, expanded);
        if (!ecb) for (var j2 = 0; j2 < 16; j2++) result[j2] ^= prev[j2];
        prev = block;
      }
      out = out.concat(result);
    }
    if (!encrypting && !noPad && out.length > 0) {
      var n = out[out.length - 1];
      if (n >= 1 && n <= 16 && n <= out.length) out = out.slice(0, out.length - n);
    }
    return out;
  }

  function CipherParams(ciphertext, salt, key, iv) {
    this.ciphertext = new WordArray(ciphertext);
    this.salt = salt ? new WordArray(salt) : undefined;
    this.key = key ? new WordArray(key) : undefined;
    this.iv = iv ? new WordArray(iv) : undefined;
  }
  CipherParams.prototype.toString = function(encArg) {
    if (encArg) return encArg.stringify(this.ciphertext);
    var bytes = this.ciphertext._bytes;
    if (this.salt) {
      bytes = utf8Bytes('Salted__').concat(this.salt._bytes, bytes);
    }
    return b64Encode(bytes);
  };

  var AES = {
    encrypt: function(message, key, cfg) {
      var data = bytesOf(message);
      if (typeof key === 'string') {
        var salt = [];
        for (var i = 0; i < 8; i++) salt.push(Math.floor(Math.random() * 256));
        var derived = evpBytesToKey(utf8Bytes(key), salt, 32, 16);
        var ct = aesCrypt(data, derived.key, derived.iv, cfg, true);
        return new CipherParams(ct, salt, derived.key, derived.iv);
      }
      var keyBytes = bytesOf(key);
      var ivBytes = cfg && cfg.iv ? bytesOf(cfg.iv) : [];
      return new CipherParams(
        aesCrypt(data, keyBytes, ivBytes, cfg, true), null, keyBytes, ivBytes);
    },
    decrypt: function(ciphertext, key, cfg) {
      var ctBytes, salt = null;
      if (typeof ciphertext === 'string') {
        var raw = b64Decode(ciphertext);
        if (raw.length > 16 && utf8String(raw.slice(0, 8)) === 'Salted__') {
          salt = raw.slice(8, 16);
          ctBytes = raw.slice(16);
        } else {
          ctBytes = raw;
        }
      } else if (ciphertext && ciphertext.ciphertext) {
        ctBytes = bytesOf(ciphertext.ciphertext);
        salt = ciphertext.salt ? bytesOf(ciphertext.salt) : null;
      } else {
        ctBytes = bytesOf(ciphertext);
      }
      if (typeof key === 'string') {
        if (!salt) throw new Error('CryptoJS AES: passphrase decrypt needs a salt');
        var derived = evpBytesToKey(utf8Bytes(key), salt, 32, 16);
        return new WordArray(aesCrypt(ctBytes, derived.key, derived.iv, cfg, false));
      }
      var ivBytes = cfg && cfg.iv ? bytesOf(cfg.iv) : [];
      return new WordArray(aesCrypt(ctBytes, bytesOf(key), ivBytes, cfg, false));
    }
  };

  var CryptoJS = { AES: AES, enc: enc, mode: mode, pad: pad,
                   lib: { WordArray: { create: function(b) { return new WordArray(bytesOf(b)); } } } };
  try {
    Object.defineProperty(globalThis, 'CryptoJS', {
      value: Object.freeze(CryptoJS), writable: false, configurable: false
    });
  } catch (e) { globalThis.CryptoJS = CryptoJS; }
})();
''';
