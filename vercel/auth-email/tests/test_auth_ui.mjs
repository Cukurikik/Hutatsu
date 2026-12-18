// Uji perilaku UI halaman auth (DOM palsu, tanpa jaringan).
// Jalankan: node tests/test_auth_ui.mjs  (dari root paket vercel/auth-email)
// Membuktikan: GET confirm tidak memverifikasi (nol fetch saat muat),
// token dibersihkan dari URL seketika, verifikasi hanya dari klik,
// next jahat tidak dibaca, tujuan jahat dari respons tidak dinavigasi,
// form forgot generik, update password cek mismatch sebelum kirim.
import assert from 'node:assert';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const SOURCE = readFileSync(new URL('../auth/auth.js', import.meta.url), 'utf8');
const TOKEN_HASH = 'a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6';

function makeEl() {
  return {
    hidden: false, value: '', textContent: '', disabled: false,
    listeners: {},
    addEventListener(type, fn) { this.listeners[type] = fn; },
    dispatch(type) {
      if (this.listeners[type]) {
        this.listeners[type]({ preventDefault() {} });
      }
    },
    checkValidity() { return this.value.includes('@'); },
    reportValidity() { this.reported = true; },
    focus() {},
  };
}

function harness({ page, lang = 'id', search = '', pathname }) {
  const ids = ['status', 'mail-form', 'email', 'reset-submit',
    'resend-submit', 'confirm-intro', 'confirm-submit', 'update-form',
    'password', 'password-repeat', 'update-submit'];
  const els = {};
  for (const id of ids) els[id] = makeEl();
  const calls = [];
  const pending = [];
  const replaced = [];
  const navigated = [];
  const sandbox = {
    document: {
      documentElement: { lang },
      body: { getAttribute: (name) => (name === 'data-page' ? page : null) },
      getElementById: (id) => els[id] || null,
    },
    window: {
      location: {
        search, pathname,
        replace: (url) => navigated.push(url),
      },
      history: {
        replaceState: (state, title, url) => replaced.push(url),
      },
    },
    fetch: (path, options) => {
      const call = { path, body: JSON.parse(options.body) };
      calls.push(call);
      return new Promise((resolve) => {
        pending.push({
          call,
          respond(status, data) {
            resolve({ status, json: async () => data });
          },
        });
      });
    },
    URLSearchParams,
    console,
  };
  sandbox.window.fetch = sandbox.fetch;
  vm.createContext(sandbox);
  vm.runInContext(SOURCE, sandbox);
  return { els, calls, pending, replaced, navigated };
}
const tick = () => new Promise((resolve) => setImmediate(resolve));

let passed = 0;
async function check(name, fn) {
  await fn();
  passed += 1;
  console.log('ok -', name);
}

await check('confirm: muat halaman nol fetch, URL dibersihkan, klik baru POST', async () => {
  const h = harness({
    page: 'confirm',
    search: '?token_hash=' + TOKEN_HASH +
      '&type=recovery&next=https://evil.example/phish',
    pathname: '/auth/confirm/',
  });
  assert.equal(h.calls.length, 0, 'GET interstitial tidak memverifikasi');
  assert.deepEqual(h.replaced, ['/auth/confirm/'],
    'token dibersihkan dari URL seketika');
  assert.ok(h.els['confirm-intro'].textContent.includes('reset'));
  h.els['confirm-submit'].dispatch('click');
  assert.equal(h.calls.length, 1);
  assert.equal(h.calls[0].path, '/api/auth/confirm');
  assert.deepEqual(h.calls[0].body,
    { token_hash: TOKEN_HASH, type: 'recovery', lang: 'id' },
    'next jahat tidak diteruskan');
  assert.equal(h.els['confirm-submit'].disabled, true);
  // Klik kedua selama request: tidak ada POST ganda.
  h.els['confirm-submit'].dispatch('click');
  assert.equal(h.calls.length, 1);
  h.pending[0].respond(200, { ok: true, redirect: '/auth/update-password/' });
  await tick(); await tick();
  assert.deepEqual(h.navigated, ['/auth/update-password/']);
});

await check('confirm: tujuan jahat dari respons tidak dinavigasi', async () => {
  const h = harness({
    page: 'confirm', lang: 'en',
    search: '?token_hash=' + TOKEN_HASH + '&type=email',
    pathname: '/auth/confirm/en/',
  });
  h.els['confirm-submit'].dispatch('click');
  h.pending[0].respond(200, { ok: true, redirect: 'https://evil.example/' });
  await tick(); await tick();
  assert.deepEqual(h.navigated, []);
  assert.ok(h.els.status.textContent.length > 0);
});

await check('confirm: tautan tidak lengkap tombol nonaktif, nol fetch', async () => {
  for (const search of ['', '?type=recovery',
                        '?token_hash=pendek&type=recovery',
                        '?token_hash=' + TOKEN_HASH + '&type=magiclink']) {
    const h = harness({ page: 'confirm', search, pathname: '/auth/confirm/' });
    assert.equal(h.els['confirm-submit'].disabled, true, search);
    h.els['confirm-submit'].dispatch('click');
    assert.equal(h.calls.length, 0, search);
    assert.deepEqual(h.replaced, ['/auth/confirm/']);
  }
});

await check('confirm: error generik, tombol aktif lagi untuk coba ulang', async () => {
  const h = harness({
    page: 'confirm',
    search: '?token_hash=' + TOKEN_HASH + '&type=email',
    pathname: '/auth/confirm/',
  });
  h.els['confirm-submit'].dispatch('click');
  h.pending[0].respond(400, { error: 'confirm_failed' });
  await tick(); await tick();
  assert.equal(h.els['confirm-submit'].disabled, false);
  assert.ok(h.els.status.textContent.includes('minta tautan baru'));
  assert.deepEqual(h.navigated, []);
});

await check('forgot: submit generik kondisional, resend jalur sendiri', async () => {
  const h = harness({ page: 'forgot', pathname: '/auth/forgot-password/' });
  h.els.email.value = 'a@example.com';
  h.els['mail-form'].dispatch('submit');
  assert.equal(h.calls.length, 1);
  assert.equal(h.calls[0].path, '/api/auth/forgot');
  assert.equal(h.els['reset-submit'].disabled, true);
  h.pending[0].respond(200, { ok: true });
  await tick(); await tick(); await tick();
  assert.ok(h.els.status.textContent.includes('Jika email itu terdaftar'));
  assert.equal(h.els['reset-submit'].disabled, false);
  h.els['resend-submit'].dispatch('click');
  assert.equal(h.calls.length, 2);
  assert.equal(h.calls[1].path, '/api/auth/resend');
  h.pending[1].respond(429, { error: 'too_many_attempts' });
  await tick(); await tick(); await tick();
  assert.ok(h.els.status.textContent.includes('Terlalu banyak'));
});

await check('update: mismatch/short nol fetch, sukses navigasi allowlist', async () => {
  const h = harness({
    page: 'update-password', pathname: '/auth/update-password/',
  });
  h.els.password.value = 'kata-sandi-baru';
  h.els['password-repeat'].value = 'berbeda-sekali';
  h.els['update-form'].dispatch('submit');
  assert.equal(h.calls.length, 0);
  assert.ok(h.els.status.textContent.includes('tidak sama'));
  h.els.password.value = 'pendek';
  h.els['password-repeat'].value = 'pendek';
  h.els['update-form'].dispatch('submit');
  assert.equal(h.calls.length, 0);
  h.els.password.value = 'kata-sandi-baru';
  h.els['password-repeat'].value = 'kata-sandi-baru';
  h.els['update-form'].dispatch('submit');
  assert.equal(h.calls.length, 1);
  assert.equal(h.calls[0].path, '/api/auth/update-password');
  h.pending[0].respond(200, { ok: true, redirect: '/auth/reset-complete/' });
  await tick(); await tick();
  assert.deepEqual(h.navigated, ['/auth/reset-complete/']);
  assert.equal(h.els.password.value, '', 'kolom kata sandi dibersihkan');
});

await check('update: sessions_revoked:false peringatan jujur tanpa redirect', async () => {
  const h = harness({
    page: 'update-password', pathname: '/auth/update-password/',
  });
  h.els.password.value = 'kata-sandi-baru';
  h.els['password-repeat'].value = 'kata-sandi-baru';
  h.els['update-form'].dispatch('submit');
  assert.equal(h.calls.length, 1);
  h.pending[0].respond(200, {
    ok: true, sessions_revoked: false, redirect: '/auth/reset-complete/',
  });
  await tick(); await tick();
  assert.deepEqual(h.navigated, [], 'tidak auto-redirect klaim tercabut');
  assert.ok(h.els.status.textContent.includes('berhasil diubah'));
  assert.ok(h.els.status.textContent.includes('perangkat lain'));
  assert.ok(h.els.status.textContent.includes('1 jam'));
  assert.equal(h.els['update-submit'].disabled, true,
    'sesi reset sudah dibuang, tombol tetap nonaktif');
  // sessions_revoked:true tetap navigasi allowlist.
  const h2 = harness({
    page: 'update-password', lang: 'en',
    pathname: '/auth/update-password/en/',
  });
  h2.els.password.value = 'kata-sandi-baru';
  h2.els['password-repeat'].value = 'kata-sandi-baru';
  h2.els['update-form'].dispatch('submit');
  h2.pending[0].respond(200, {
    ok: true, sessions_revoked: true, redirect: '/auth/reset-complete/en/',
  });
  await tick(); await tick();
  assert.deepEqual(h2.navigated, ['/auth/reset-complete/en/']);
});

console.log('UI PROBE OK ' + passed + '/' + passed);
