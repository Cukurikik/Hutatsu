// Uji perilaku UI halaman /pair (M1 snapshot kode) dengan DOM palsu.
// Jalankan: node tests/test_pair_ui.mjs  (dari root paket vercel/pair-tv)
// Membuktikan: info/approve terikat snapshot kode, respons info basi
// diabaikan, tombol nonaktif selama request, approve tidak pernah
// mengirim kode yang berbeda dari yang nama perangkatnya dilihat user.
import assert from 'node:assert';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const IDS = ['status', 'login-section', 'pair-section', 'approve-section',
  'device-name', 'code', 'sign-out-after', 'login-form', 'email', 'password',
  'code-form', 'approve', 'logout', 'login-submit', 'check-device'];

function makeEl() {
  return {
    hidden: false, value: '', textContent: '', disabled: false,
    checked: false, listeners: {},
    addEventListener(type, fn) { this.listeners[type] = fn; },
    dispatch(type) {
      if (this.listeners[type]) {
        this.listeners[type]({ preventDefault() {} });
      }
    },
    focus() {},
  };
}

// fetch terkendali: tiap panggilan dicatat, respons diselesaikan manual.
function harness() {
  const els = {};
  for (const id of IDS) els[id] = makeEl();
  els['login-section'].hidden = true;
  els['pair-section'].hidden = true;
  els['approve-section'].hidden = true;
  const calls = [];
  const pending = [];
  const fetchImpl = (path, options) => {
    const call = {
      path,
      body: options && options.body ? JSON.parse(options.body) : null,
    };
    calls.push(call);
    return new Promise((resolve) => {
      pending.push({
        call,
        respond(status, data) {
          resolve({ status, json: async () => data });
        },
      });
    });
  };
  const sandbox = {
    document: {
      documentElement: { lang: 'id' },
      getElementById: (id) => els[id],
    },
    window: {
      location: { search: '', pathname: '/pair/' },
      history: { replaceState() {} },
    },
    fetch: fetchImpl,
    URLSearchParams,
    console,
  };
  const src = readFileSync(new URL('../pair/pair.js', import.meta.url), 'utf8');
  vm.runInNewContext(src, sandbox);
  return { els, calls, pending };
}

const flush = async () => {
  for (let i = 0; i < 5; i += 1) await new Promise((r) => setImmediate(r));
};

async function signedIn() {
  const h = harness();
  assert.equal(h.pending[0].call.path, '/api/pair/session');
  h.pending.shift().respond(200, { authenticated: true });
  await flush();
  assert.equal(h.els['pair-section'].hidden, false);
  return h;
}

function typeCode(h, value) {
  h.els.code.value = value;
  h.els.code.dispatch('input');
}

let passed = 0;
async function check(name, fn) {
  await fn();
  passed += 1;
  console.log('ok -', name);
}

await check('M1 respons info basi diabaikan, tombol nonaktif selama request', async () => {
  const h = await signedIn();
  typeCode(h, 'ABCD2345');
  h.els['code-form'].dispatch('submit');
  assert.equal(h.pending.length, 1);
  assert.equal(h.pending[0].call.path, '/api/pair/info');
  assert.deepEqual(h.pending[0].call.body, { code: 'ABCD2345' });
  // Selama request: semua tombol nonaktif, submit ulang tidak menggandakan.
  for (const id of ['login-submit', 'check-device', 'approve', 'logout']) {
    assert.equal(h.els[id].disabled, true, id + ' harus nonaktif');
  }
  h.els['code-form'].dispatch('submit');
  assert.equal(h.pending.length, 1, 'submit ganda tidak membuat request baru');
  // User mengubah kode sebelum respons info tiba.
  typeCode(h, 'WXYZ6789');
  h.pending.shift().respond(200, { ok: true, deviceName: 'TV Milik Kode Lama' });
  await flush();
  assert.equal(h.els['approve-section'].hidden, true,
    'nama perangkat kode lama tidak boleh tampil untuk kode baru');
  assert.notEqual(h.els['device-name'].textContent, 'TV Milik Kode Lama');
  for (const id of ['check-device', 'approve']) {
    assert.equal(h.els[id].disabled, false, id + ' aktif lagi sesudah request');
  }
  // Klik approve (programatik) tidak mengirim apa pun: tidak ada snapshot.
  h.els.approve.dispatch('click');
  await flush();
  assert.equal(h.calls.filter((c) => c.path === '/api/pair/approve').length, 0);
});

await check('M1 approve terikat snapshot, batal bila kolom berubah', async () => {
  const h = await signedIn();
  typeCode(h, 'abcd-2345');
  h.els['code-form'].dispatch('submit');
  assert.deepEqual(h.pending[0].call.body, { code: 'ABCD2345' },
    'snapshot dinormalisasi seperti server');
  assert.equal(h.els.code.value, 'ABCD2345', 'kolom tampil kanonis');
  h.pending.shift().respond(200, { ok: true, deviceName: 'TV Ruang Tamu' });
  await flush();
  assert.equal(h.els['approve-section'].hidden, false);
  assert.equal(h.els['device-name'].textContent, 'TV Ruang Tamu');
  // Ubah kolom: approve section batal dan klik tidak mengirim kode baru.
  typeCode(h, 'WXYZ6789');
  assert.equal(h.els['approve-section'].hidden, true);
  h.els.approve.dispatch('click');
  await flush();
  assert.equal(h.calls.filter((c) => c.path === '/api/pair/approve').length, 0,
    'approve tidak boleh mengirim kode yang belum dilihat nama perangkatnya');
  // Info ulang untuk kode baru, lalu approve mengirim snapshot itu persis.
  h.els['code-form'].dispatch('submit');
  h.pending.shift().respond(200, { ok: true, deviceName: 'TV Kamar' });
  await flush();
  h.els.approve.dispatch('click');
  assert.equal(h.pending.length, 1);
  assert.equal(h.pending[0].call.path, '/api/pair/approve');
  assert.deepEqual(h.pending[0].call.body, { code: 'WXYZ6789' });
  assert.equal(h.els.approve.disabled, true, 'approve nonaktif selama request');
  h.els.approve.dispatch('click');
  assert.equal(h.pending.length, 1, 'klik ganda approve tidak menggandakan');
  h.pending.shift().respond(200, { ok: true });
  await flush();
  assert.equal(h.els.code.value, '', 'kolom dibersihkan sesudah approve');
  assert.equal(h.els['approve-section'].hidden, true);
  assert.ok(h.els.status.textContent.includes('Berhasil'));
});

await check('M1 ketikan baru selama approve tidak terhapus respons sukses', async () => {
  const h = await signedIn();
  typeCode(h, 'ABCD2345');
  h.els['code-form'].dispatch('submit');
  h.pending.shift().respond(200, { ok: true, deviceName: 'TV Ruang Tamu' });
  await flush();
  h.els.approve.dispatch('click');
  assert.deepEqual(h.pending[0].call.body, { code: 'ABCD2345' });
  typeCode(h, 'WXYZ6789');
  h.pending.shift().respond(200, { ok: true });
  await flush();
  assert.ok(h.els.status.textContent.includes('Berhasil'),
    'approve snapshot memang berhasil dan dilaporkan jujur');
  assert.equal(h.els.code.value, 'WXYZ6789',
    'ketikan baru user tidak terhapus oleh respons snapshot lama');
});

console.log('PROBE UI OK', passed);
