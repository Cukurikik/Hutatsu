'use strict';
/*
 * Hutatsu Vercel V2 — UI halaman auth email (vanilla, same-origin saja).
 *
 * - Halaman confirm: token_hash dibaca dari URL lalu URL DIBERSIHKAN
 *   seketika (history.replaceState) sebelum apa pun; token hanya hidup di
 *   variabel memori halaman ini, tidak pernah disimpan ke storage/cookie.
 *   GET halaman ini tidak memverifikasi apa pun (anti-prefetch scanner
 *   email); verifikasi hanya POST dari klik tombol eksplisit. Konsekuensi
 *   jujur: memuat ulang halaman sesudah URL dibersihkan menghilangkan
 *   token dari memori — halaman memperingatkan dan menawarkan minta
 *   tautan baru.
 * - Parameter next/redirect dari URL tidak dibaca. Tujuan sesudah sukses
 *   datang dari server (peta tetap per type) dan tetap divalidasi terhadap
 *   allowlist path lokal sebelum navigasi.
 * - Nol skrip pihak ketiga, nol pelacakan, nol storage di rute auth.
 */
(function () {
  var lang = document.documentElement.lang === 'en' ? 'en' : 'id';
  var page = document.body.getAttribute('data-page');
  var statusEl = document.getElementById('status');

  var STR = {
    id: {
      working: 'Memproses…',
      mailSent: 'Jika email itu terdaftar, tautan telah dikirim. ' +
        'Periksa kotak masuk (dan folder spam), lalu buka tautannya. ' +
        'Tautan berlaku terbatas dan hanya bisa dipakai sekali.',
      tooMany: 'Terlalu banyak permintaan. Coba lagi nanti.',
      unavailable: 'Layanan email akun belum tersedia. Coba lagi nanti.',
      captcha: 'Verifikasi tambahan diperlukan tetapi belum tersedia ' +
        'di halaman ini. Coba lagi nanti.',
      confirmRecovery: 'Tekan tombol di bawah untuk melanjutkan reset ' +
        'kata sandi. Jangan muat ulang halaman ini sebelum selesai.',
      confirmEmail: 'Tekan tombol di bawah untuk mengonfirmasi email ' +
        'akun Hutatsu Anda. Jangan muat ulang halaman ini sebelum selesai.',
      confirmInvalid: 'Tautan ini tidak lengkap. Minta tautan baru di ' +
        'bawah, lalu buka tautan terbaru dari email Anda.',
      confirmFailed: 'Tautan tidak bisa dipakai: mungkin sudah ' +
        'kedaluwarsa, sudah dipakai, atau tidak valid. Coba tekan tombol ' +
        'sekali lagi, atau minta tautan baru di bawah.',
      passwordMismatch: 'Kata sandi baru dan ulangannya tidak sama.',
      passwordShort: 'Kata sandi minimal 8 karakter.',
      passwordRejected: 'Kata sandi ditolak. Pakai minimal 8 karakter ' +
        'dan jangan memakai kata sandi lama.',
      sessionExpired: 'Sesi reset sudah berakhir. Minta tautan reset ' +
        'baru, lalu buka tautan terbaru dari email Anda.',
      sessionsNotRevoked: 'Kata sandi berhasil diubah, tetapi sesi di ' +
        'perangkat lain belum tentu tercabut dan masih mungkin aktif ' +
        'hingga 1 jam. Masuk lagi di aplikasi Hutatsu dengan kata sandi ' +
        'baru; bila Anda mencurigai perangkat lain, segera ganti kata ' +
        'sandi lagi dari aplikasi.',
      genericError: 'Terjadi kesalahan. Coba lagi.'
    },
    en: {
      working: 'Working…',
      mailSent: 'If that email is registered, a link has been sent. ' +
        'Check your inbox (and spam folder), then open the link. ' +
        'Links expire and can be used only once.',
      tooMany: 'Too many requests. Please try again later.',
      unavailable: 'Account email service is not available yet. ' +
        'Please try again later.',
      captcha: 'Extra verification is required but is not available ' +
        'on this page yet. Please try again later.',
      confirmRecovery: 'Press the button below to continue resetting ' +
        'your password. Do not reload this page before you finish.',
      confirmEmail: 'Press the button below to confirm the email for ' +
        'your Hutatsu account. Do not reload this page before you finish.',
      confirmInvalid: 'This link is incomplete. Request a new link ' +
        'below, then open the newest link from your email.',
      confirmFailed: 'This link cannot be used: it may have expired, ' +
        'already been used, or be invalid. Try the button once more, ' +
        'or request a new link below.',
      passwordMismatch: 'The new password and its repeat do not match.',
      passwordShort: 'Password must be at least 8 characters.',
      passwordRejected: 'Password rejected. Use at least 8 characters ' +
        'and do not reuse the old password.',
      sessionExpired: 'The reset session has ended. Request a new ' +
        'reset link, then open the newest link from your email.',
      sessionsNotRevoked: 'Your password has been changed, but sessions ' +
        'on other devices may not have been revoked and could stay ' +
        'active for up to 1 hour. Sign in again in the Hutatsu app with ' +
        'the new password; if you suspect another device, change your ' +
        'password again from the app right away.',
      genericError: 'Something went wrong. Please try again.'
    }
  };
  var t = STR[lang];

  function setStatus(text) {
    if (statusEl) statusEl.textContent = text;
  }

  // Tujuan hanya path auth lokal dari allowlist tetap. Nilai lain dari
  // respons (atau URL) tidak pernah dinavigasi.
  var ALLOWED_REDIRECTS = [
    '/auth/update-password/', '/auth/update-password/en/',
    '/auth/confirmed/', '/auth/confirmed/en/',
    '/auth/reset-complete/', '/auth/reset-complete/en/'
  ];
  function goTo(redirect) {
    if (ALLOWED_REDIRECTS.indexOf(redirect) < 0) {
      setStatus(t.genericError);
      return;
    }
    window.location.replace(redirect);
  }

  function postJson(path, body) {
    return fetch(path, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body)
    }).then(function (res) {
      return res.json().catch(function () { return {}; })
        .then(function (data) { return { status: res.status, data: data }; });
    });
  }

  function mailError(status, data) {
    if (status === 429) return t.tooMany;
    if (status === 503) return t.unavailable;
    if (data && data.error === 'captcha_required') return t.captcha;
    return t.genericError;
  }

  if (page === 'forgot') {
    var form = document.getElementById('mail-form');
    var emailInput = document.getElementById('email');
    var resetBtn = document.getElementById('reset-submit');
    var resendBtn = document.getElementById('resend-submit');
    var busy = false;
    function sendMail(path) {
      if (busy) return;
      busy = true;
      resetBtn.disabled = true;
      resendBtn.disabled = true;
      setStatus(t.working);
      postJson(path, { email: emailInput.value, lang: lang })
        .then(function (r) {
          // Respons generik server: pesan kondisional yang sama ada/
          // tidak ada akun (anti-enumerasi).
          setStatus(r.status === 200 ? t.mailSent : mailError(r.status, r.data));
        })
        .catch(function () { setStatus(t.genericError); })
        .then(function () {
          busy = false;
          resetBtn.disabled = false;
          resendBtn.disabled = false;
        });
    }
    form.addEventListener('submit', function (event) {
      event.preventDefault();
      sendMail('/api/auth/forgot');
    });
    resendBtn.addEventListener('click', function () {
      if (!emailInput.value || !emailInput.checkValidity()) {
        emailInput.reportValidity();
        return;
      }
      sendMail('/api/auth/resend');
    });
  }

  if (page === 'confirm') {
    var params = new URLSearchParams(window.location.search);
    var tokenHash = params.get('token_hash') || '';
    var type = params.get('type') || '';
    // Bersihkan token dari URL seketika: riwayat browser, screenshot, dan
    // salin-tempel URL tidak lagi membawa token. Token hanya di memori.
    window.history.replaceState(null, '', window.location.pathname);
    var introEl = document.getElementById('confirm-intro');
    var confirmBtn = document.getElementById('confirm-submit');
    var validShape = (type === 'recovery' || type === 'email') &&
      /^[A-Za-z0-9_-]{20,200}$/.test(tokenHash) &&
      tokenHash.indexOf('pkce_') !== 0;
    if (!validShape) {
      introEl.textContent = t.confirmInvalid;
      confirmBtn.disabled = true;
    } else {
      introEl.textContent = type === 'recovery'
        ? t.confirmRecovery : t.confirmEmail;
      confirmBtn.textContent = type === 'recovery'
        ? (lang === 'en' ? 'Continue password reset' : 'Lanjutkan reset kata sandi')
        : (lang === 'en' ? 'Confirm my email' : 'Konfirmasi email saya');
    }
    var confirming = false;
    confirmBtn.addEventListener('click', function () {
      if (!validShape || confirming) return;
      confirming = true;
      confirmBtn.disabled = true;
      setStatus(t.working);
      // Satu-satunya panggilan verifikasi: dari klik eksplisit ini.
      postJson('/api/auth/confirm',
        { token_hash: tokenHash, type: type, lang: lang })
        .then(function (r) {
          if (r.status === 200 && r.data && r.data.ok) {
            tokenHash = '';
            goTo(r.data.redirect);
            return;
          }
          confirming = false;
          confirmBtn.disabled = false;
          setStatus(r.status === 429 ? t.tooMany
            : r.status === 503 ? t.unavailable
            : t.confirmFailed);
        })
        .catch(function () {
          confirming = false;
          confirmBtn.disabled = false;
          setStatus(t.confirmFailed);
        });
    });
  }

  if (page === 'update-password') {
    var updateForm = document.getElementById('update-form');
    var passwordInput = document.getElementById('password');
    var repeatInput = document.getElementById('password-repeat');
    var updateBtn = document.getElementById('update-submit');
    var updating = false;
    updateForm.addEventListener('submit', function (event) {
      event.preventDefault();
      if (updating) return;
      if (passwordInput.value.length < 8) {
        setStatus(t.passwordShort);
        return;
      }
      if (passwordInput.value !== repeatInput.value) {
        setStatus(t.passwordMismatch);
        return;
      }
      updating = true;
      updateBtn.disabled = true;
      setStatus(t.working);
      postJson('/api/auth/update-password',
        { password: passwordInput.value, lang: lang })
        .then(function (r) {
          passwordInput.value = '';
          repeatInput.value = '';
          if (r.status === 200 && r.data && r.data.ok) {
            if (r.data.sessions_revoked === false) {
              // Revoke parsial: jangan auto-redirect ke halaman yang
              // mengklaim sesi tercabut. Peringatkan jujur di sini;
              // tombol tetap nonaktif karena sesi reset sudah dibuang.
              setStatus(t.sessionsNotRevoked);
              return;
            }
            goTo(r.data.redirect);
            return;
          }
          updating = false;
          updateBtn.disabled = false;
          setStatus(r.status === 401 ? t.sessionExpired
            : r.status === 429 ? t.tooMany
            : r.status === 503 ? t.unavailable
            : r.status === 400 ? t.passwordRejected
            : t.genericError);
        })
        .catch(function () {
          passwordInput.value = '';
          repeatInput.value = '';
          updating = false;
          updateBtn.disabled = false;
          setStatus(t.genericError);
        });
    });
  }
})();
