'use strict';
/*
 * Halaman /pair Hutatsu. Nol skrip pihak ketiga, nol storage.
 * Token sesi tidak pernah ada di sini (cookie httpOnly milik server route).
 * Prefill ?code= hanya mengisi kolom: tidak ada info/approve otomatis;
 * persetujuan selalu klik eksplisit sesudah nama perangkat tampil.
 */
(function () {
  var STRINGS = {
    id: {
      checking: 'Memeriksa sesi…',
      unavailable: 'Layanan pairing belum tersedia. Coba lagi nanti.',
      loginFailed: 'Login gagal. Periksa email dan kata sandi, lalu coba lagi.',
      loginRequired: 'Sesi berakhir. Login lagi untuk melanjutkan.',
      pairingFailed: 'Kode tidak dapat dipakai. Periksa kode di layar TV Anda, lalu coba lagi.',
      tooMany: 'Terlalu banyak percobaan. Tunggu beberapa menit, lalu coba lagi.',
      genericDevice: 'Perangkat TV',
      approved: 'Berhasil. TV Anda sekarang masuk dengan akun ini.',
      signedOut: 'Anda sudah keluar dari sesi web ini.',
      network: 'Jaringan bermasalah. Coba lagi.'
    },
    en: {
      checking: 'Checking session…',
      unavailable: 'Pairing is not available yet. Please try again later.',
      loginFailed: 'Sign-in failed. Check your email and password, then try again.',
      loginRequired: 'Your session ended. Sign in again to continue.',
      pairingFailed: 'That code cannot be used. Check the code on your TV screen, then try again.',
      tooMany: 'Too many attempts. Wait a few minutes, then try again.',
      genericDevice: 'TV device',
      approved: 'Done. Your TV is now signed in with this account.',
      signedOut: 'You have been signed out of this web session.',
      network: 'Network problem. Please try again.'
    }
  };
  var lang = document.documentElement.lang === 'en' ? 'en' : 'id';
  var t = STRINGS[lang];

  function el(id) { return document.getElementById(id); }
  var statusEl = el('status');
  var loginSection = el('login-section');
  var pairSection = el('pair-section');
  var approveSection = el('approve-section');
  var deviceNameEl = el('device-name');
  var codeInput = el('code');
  var signOutAfter = el('sign-out-after');

  function setStatus(message) { statusEl.textContent = message || ''; }
  function show(section) {
    loginSection.hidden = section !== 'login';
    pairSection.hidden = section !== 'pair';
    if (section !== 'pair') approveSection.hidden = true;
  }

  function postJson(path, payload) {
    return fetch(path, {
      method: 'POST',
      credentials: 'same-origin',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload)
    }).then(function (res) {
      return res.json().catch(function () { return {}; }).then(function (data) {
        return { status: res.status, data: data };
      });
    });
  }

  function errorMessage(result, fallback) {
    if (result.status === 503) return t.unavailable;
    if (result.status === 429) return t.tooMany;
    if (result.status === 401 && result.data.error === 'login_required') return t.loginRequired;
    return fallback;
  }

  // Prefill dari QR/tautan: isi kolom saja, lalu bersihkan URL supaya kode
  // tidak tertinggal di riwayat/log/referrer. TIDAK memanggil info/approve.
  (function prefill() {
    try {
      var params = new URLSearchParams(window.location.search);
      var raw = params.get('code');
      if (raw) {
        var clean = raw.replace(/[\s-]/g, '').toUpperCase()
          .replace(/[^ABCDEFGHJKLMNPQRSTUVWXYZ23456789]/g, '').slice(0, 8);
        if (clean) codeInput.value = clean;
      }
      if (window.location.search) {
        window.history.replaceState(null, '', window.location.pathname);
      }
    } catch (_) { /* prefill bersifat opsional */ }
  })();

  // Mengubah kode membatalkan tampilan persetujuan: nama perangkat yang
  // dilihat harus selalu milik kode yang akan disetujui.
  codeInput.addEventListener('input', function () {
    approveSection.hidden = true;
  });

  el('login-form').addEventListener('submit', function (event) {
    event.preventDefault();
    setStatus(t.checking);
    postJson('/api/pair/login', {
      email: el('email').value,
      password: el('password').value
    }).then(function (result) {
      el('password').value = '';
      if (result.status === 200 && result.data.ok === true) {
        setStatus('');
        show('pair');
        codeInput.focus();
      } else {
        setStatus(errorMessage(result, t.loginFailed));
        show('login');
      }
    }).catch(function () { setStatus(t.network); });
  });

  el('code-form').addEventListener('submit', function (event) {
    event.preventDefault();
    approveSection.hidden = true;
    setStatus(t.checking);
    postJson('/api/pair/info', { code: codeInput.value }).then(function (result) {
      if (result.status === 200 && result.data.ok === true) {
        // textContent saja: nama perangkat adalah data dari TV.
        deviceNameEl.textContent = result.data.deviceName || t.genericDevice;
        approveSection.hidden = false;
        setStatus('');
        el('approve').focus();
      } else if (result.status === 401) {
        setStatus(errorMessage(result, t.loginRequired));
        show('login');
      } else {
        setStatus(errorMessage(result, t.pairingFailed));
      }
    }).catch(function () { setStatus(t.network); });
  });

  // Satu-satunya jalur approve: klik eksplisit tombol ini.
  el('approve').addEventListener('click', function () {
    setStatus(t.checking);
    postJson('/api/pair/approve', { code: codeInput.value }).then(function (result) {
      if (result.status === 200 && result.data.ok === true) {
        approveSection.hidden = true;
        codeInput.value = '';
        if (signOutAfter.checked) {
          return postJson('/api/pair/logout', {}).then(function () {
            setStatus(t.approved + ' ' + t.signedOut);
            show('login');
          });
        }
        setStatus(t.approved);
        return null;
      }
      if (result.status === 401) {
        setStatus(errorMessage(result, t.loginRequired));
        show('login');
      } else {
        approveSection.hidden = true;
        setStatus(errorMessage(result, t.pairingFailed));
      }
      return null;
    }).catch(function () { setStatus(t.network); });
  });

  el('logout').addEventListener('click', function () {
    postJson('/api/pair/logout', {}).then(function () {
      setStatus(t.signedOut);
      show('login');
    }).catch(function () { setStatus(t.network); });
  });

  setStatus(t.checking);
  fetch('/api/pair/session', { credentials: 'same-origin' })
    .then(function (res) {
      return res.json().catch(function () { return {}; }).then(function (data) {
        return { status: res.status, data: data };
      });
    })
    .then(function (result) {
      if (result.status === 503) {
        setStatus(t.unavailable);
        show('login');
      } else if (result.data.authenticated === true) {
        setStatus('');
        show('pair');
      } else {
        setStatus('');
        show('login');
      }
    })
    .catch(function () {
      setStatus(t.network);
      show('login');
    });
})();
