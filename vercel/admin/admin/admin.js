'use strict';
/* Panel admin C1 read-only. Token tidak pernah ada di JS ini: sesi hanya
 * cookie httpOnly server. Semua data tampil via textContent. */
(function () {
  var lang = document.body.getAttribute('data-lang') === 'en' ? 'en' : 'id';
  var T = {
    id: {
      unavailable: 'Panel admin belum tersedia (konfigurasi server belum lengkap).',
      loginFailed: 'Login gagal. Periksa email dan password.',
      mfaFailed: 'Kode MFA ditolak. Coba kode terbaru dari authenticator.',
      denied: 'Akses ditolak untuk akun ini.',
      loading: 'Memuat…',
      ready: 'Data hanya-baca termasking. Setiap muat tercatat di audit log.',
      yes: 'ya', no: 'tidak',
      profiles: 'Profil', rooms: 'Watch room', pairings: 'Pairing TV',
      pending: 'pending', approved: 'approved', consumed: 'consumed',
      admins: 'Admin allowlist', auditRows: 'Baris audit',
    },
    en: {
      unavailable: 'Admin panel is not available yet (server configuration incomplete).',
      loginFailed: 'Sign-in failed. Check email and password.',
      mfaFailed: 'MFA code rejected. Try the latest authenticator code.',
      denied: 'Access denied for this account.',
      loading: 'Loading…',
      ready: 'Masked read-only data. Every load is recorded in the audit log.',
      yes: 'yes', no: 'no',
      profiles: 'Profiles', rooms: 'Watch rooms', pairings: 'TV pairings',
      pending: 'pending', approved: 'approved', consumed: 'consumed',
      admins: 'Allowlisted admins', auditRows: 'Audit rows',
    },
  }[lang];

  function el(id) { return document.getElementById(id); }
  var statusEl = el('status');
  var sections = {
    login: el('login-section'), mfa: el('mfa-section'),
    denied: el('denied-section'), data: el('data-section'),
  };
  var logoutBtn = el('logout');
  var busy = false;

  function show(stage) {
    sections.login.hidden = stage !== 'login';
    sections.mfa.hidden = stage !== 'mfa';
    sections.denied.hidden = stage !== 'denied';
    sections.data.hidden = stage !== 'ready';
    logoutBtn.hidden = stage === 'login';
  }
  function setBusy(value) {
    busy = value;
    ['login-submit', 'mfa-submit', 'refresh', 'logout'].forEach(function (id) {
      var node = el(id);
      if (node) node.disabled = value;
    });
  }
  function request(path, options) {
    return fetch(path, Object.assign({
      credentials: 'same-origin',
      headers: { 'Content-Type': 'application/json' },
    }, options || {})).then(function (res) {
      return res.json().catch(function () { return {}; })
        .then(function (body) { return { status: res.status, body: body }; });
    });
  }
  function postJson(path, payload) {
    return request(path, { method: 'POST', body: JSON.stringify(payload) });
  }
  function cell(row, text) {
    var td = document.createElement('td');
    td.textContent = text === null || text === undefined || text === '' ? '—' : String(text);
    row.appendChild(td);
  }
  function fillRows(tbodyId, rows, columns) {
    var tbody = el(tbodyId);
    while (tbody.firstChild) tbody.removeChild(tbody.firstChild);
    rows.forEach(function (item) {
      var row = document.createElement('tr');
      columns.forEach(function (key) { cell(row, item[key]); });
      tbody.appendChild(row);
    });
  }
  function stat(label, value) {
    var wrap = document.createElement('div');
    var dt = document.createElement('dt');
    dt.textContent = label;
    var dd = document.createElement('dd');
    dd.textContent = String(value);
    wrap.appendChild(dt);
    wrap.appendChild(dd);
    el('overview').appendChild(wrap);
  }

  function clearNode(id) {
    var node = el(id);
    while (node && node.firstChild) node.removeChild(node.firstChild);
  }
  // Bersihkan password/kode MFA + DOM data termasking sesudah logout,
  // gagal, atau tahap bukan ready: tidak ada sisa data di halaman.
  function clearSensitive() {
    el('password').value = '';
    el('mfa-code').value = '';
    ['overview', 'users-body', 'profiles-body', 'pairings-body',
      'audit-body'].forEach(clearNode);
  }
  function clearAllClient() {
    clearSensitive();
    el('email').value = '';
  }

  function loadData() {
    if (busy) return Promise.resolve();
    setBusy(true);
    statusEl.textContent = T.loading;
    return Promise.all([
      request('/api/admin/overview'),
      request('/api/admin/users'),
      request('/api/admin/pairings'),
      request('/api/admin/audit'),
    ]).then(function (results) {
      var failed = results.some(function (r) { return r.status !== 200; });
      if (failed) {
        clearSensitive();
        var denied = results.some(function (r) { return r.status === 403; });
        show(denied ? 'denied' : 'login');
        statusEl.textContent = denied ? T.denied : T.unavailable;
        return;
      }
      var overview = results[0].body;
      var users = results[1].body;
      var pairings = results[2].body;
      var audit = results[3].body;
      var dl = el('overview');
      while (dl.firstChild) dl.removeChild(dl.firstChild);
      stat(T.profiles, overview.profiles);
      stat(T.rooms, overview.watch_rooms);
      stat(T.pairings, overview.pairings.total);
      stat(T.pending, overview.pairings.pending);
      stat(T.approved, overview.pairings.approved);
      stat(T.consumed, overview.pairings.consumed);
      stat(T.admins, overview.admins);
      stat(T.auditRows, overview.audit_rows);
      fillRows('users-body', (users.users || []).map(function (u) {
        return {
          id: u.id, email: u.email, created_at: u.created_at,
          last_sign_in_at: u.last_sign_in_at,
          confirmed: u.email_confirmed ? T.yes : T.no,
        };
      }), ['id', 'email', 'created_at', 'last_sign_in_at', 'confirmed']);
      fillRows('profiles-body', users.profiles || [],
        ['id', 'display_name', 'created_at']);
      fillRows('pairings-body', pairings.pairings || [],
        ['id', 'status', 'device_name', 'app_user_id', 'created_at']);
      fillRows('audit-body', audit.audit || [],
        ['created_at', 'actor', 'action', 'result', 'ip_hash']);
      show('ready');
      statusEl.textContent = T.ready;
    }).catch(function () {
      clearSensitive();
      statusEl.textContent = T.unavailable;
    }).then(function () { setBusy(false); });
  }

  function refreshStage() {
    return request('/api/admin/session').then(function (r) {
      if (r.status !== 200) {
        clearSensitive();
        show('login');
        statusEl.textContent = T.unavailable;
        return;
      }
      if (r.body.stage !== 'ready') clearSensitive();
      show(r.body.stage || 'login');
      if (r.body.stage === 'ready') return loadData();
      statusEl.textContent = r.body.stage === 'denied' ? T.denied : '';
    }).catch(function () {
      clearSensitive();
      show('login');
      statusEl.textContent = T.unavailable;
    });
  }

  el('login-form').addEventListener('submit', function (event) {
    event.preventDefault();
    if (busy) return;
    setBusy(true);
    postJson('/api/admin/login', {
      email: el('email').value.trim(),
      password: el('password').value,
    }).then(function (r) {
      clearAllClient();
      if (r.status === 200) {
        show('mfa');
        statusEl.textContent = '';
        el('mfa-code').focus();
      } else {
        statusEl.textContent = r.status === 503 ? T.unavailable : T.loginFailed;
      }
    }).catch(function () {
      clearAllClient();
      statusEl.textContent = T.unavailable;
    }).then(function () { setBusy(false); });
  });

  el('mfa-form').addEventListener('submit', function (event) {
    event.preventDefault();
    if (busy) return;
    setBusy(true);
    postJson('/api/admin/mfa', { code: el('mfa-code').value.trim() })
      .then(function (r) {
        clearAllClient();
        if (r.status === 200) {
          setBusy(false);
          return refreshStage();
        }
        statusEl.textContent = r.status === 503 ? T.unavailable : T.mfaFailed;
      }).catch(function () {
        clearAllClient();
        statusEl.textContent = T.unavailable;
      }).then(function () { setBusy(false); });
  });

  el('refresh').addEventListener('click', loadData);
  logoutBtn.addEventListener('click', function () {
    if (busy) return;
    setBusy(true);
    postJson('/api/admin/logout', {}).then(function () {
      clearAllClient();
      show('login');
      statusEl.textContent = '';
    }).catch(function () {
      clearAllClient();
      show('login');
      statusEl.textContent = '';
    }).then(function () { setBusy(false); });
  });

  refreshStage();
})();
