const $ = (id) => document.getElementById(id);

let toastTimer = null;
function showToast(msg, isError = false) {
  const el = $('toast');
  el.textContent = msg;
  el.classList.toggle('error', isError);
  el.classList.remove('hidden');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => el.classList.add('hidden'), 3500);
}

async function api(method, path, body) {
  const opts = {
    method,
    credentials: 'same-origin',
    headers: { 'X-PlanTree-Admin': '1' },
  };
  if (body !== undefined) {
    opts.headers['Content-Type'] = 'application/json';
    opts.body = JSON.stringify(body);
  }
  const res = await fetch(path, opts);
  if (res.status === 204) return null;
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    throw new Error(data.message || data.error || `请求失败 (${res.status})`);
  }
  return data;
}

function bindPasswordToggles(root = document) {
  root.querySelectorAll('.pw-toggle').forEach((btn) => {
    btn.addEventListener('click', () => {
      const input = document.getElementById(btn.dataset.target);
      if (!input) return;
      const showing = input.type === 'text';
      input.type = showing ? 'password' : 'text';
      btn.textContent = showing ? '显示' : '隐藏';
    });
  });
}

function fmtTime(ms) {
  if (!ms) return '-';
  return new Date(ms).toLocaleString('zh-CN', { hour12: false });
}

function fmtBytes(n) {
  if (!n) return '0 B';
  if (n < 1024) return `${n} B`;
  if (n < 1024 * 1024) return `${(n / 1024).toFixed(1)} KB`;
  return `${(n / (1024 * 1024)).toFixed(2)} MB`;
}

function openModal(title, builder) {
  $('modal-title').textContent = title;
  const body = $('modal-body');
  body.replaceChildren();
  builder(body);
  bindPasswordToggles(body);
  $('modal-dialog').showModal();
}

function closeModal() {
  $('modal-dialog').close();
}

function switchTab(name) {
  document.querySelectorAll('.nav-btn').forEach((b) => {
    b.classList.toggle('active', b.dataset.tab === name);
  });
  document.querySelectorAll('.tab-panel').forEach((p) => {
    p.classList.toggle('hidden', p.id !== `tab-${name}`);
  });
  if (name === 'dashboard') loadDashboard();
  if (name === 'users') loadUsers();
  if (name === 'mail') loadSettings();
}

async function loadDashboard() {
  try {
    const d = await api('GET', '/admin/api/dashboard');
    const grid = $('stats-grid');
    grid.replaceChildren();
    const cards = [
      ['总用户数', `${d.auth.total_users}`],
      ['正常 / 已绑邮箱', `${d.auth.active_users} / ${d.auth.email_bound_users}`],
      ['活跃设备会话', `${d.auth.active_sessions}`],
      ['存活任务 / 总任务', `${d.store.live_tasks} / ${d.store.total_tasks}`],
      ['同步提交数', `${d.store.total_commits}`],
      ['数据库大小', fmtBytes(d.db_size_bytes)],
    ];
    for (const [label, val] of cards) {
      const card = document.createElement('div');
      card.className = 'stat-card';
      const l = document.createElement('div');
      l.className = 'stat-label';
      l.textContent = label;
      const v = document.createElement('div');
      v.className = 'stat-val';
      v.textContent = val;
      card.append(l, v);
      grid.append(card);
    }
    const meta = $('meta-grid');
    meta.replaceChildren();
    const rows = [
      ['服务端版本', d.server_version],
      ['同步世代 (sync_epoch)', d.sync_epoch],
      ['开放注册', d.allow_registration ? '已开启' : '已关闭'],
      ['注册邮箱验证', d.require_email_verification ? '强制开启' : '未开启'],
      ['SMTP 邮件服务', d.smtp_configured ? '已配置' : '未配置'],
      ['受信任代理网段数', `${d.trusted_proxies_count}`],
      ['幂等缓存批次数', `${d.store.processed_batches}`],
    ];
    for (const [k, v] of rows) {
      const dt = document.createElement('dt');
      dt.textContent = k;
      const dd = document.createElement('dd');
      dd.textContent = v;
      meta.append(dt, dd);
    }
  } catch (e) {
    showToast(e.message, true);
  }
}

async function loadUsers() {
  try {
    const q = encodeURIComponent($('user-search').value.trim());
    const data = await api('GET', `/admin/api/users?q=${q}`);
    const tbody = $('users-tbody');
    tbody.replaceChildren();
    if (!data.users.length) {
      const tr = document.createElement('tr');
      const td = document.createElement('td');
      td.colSpan = 7;
      td.className = 'muted';
      td.textContent = '暂无匹配用户。';
      tr.append(td);
      tbody.append(tr);
      return;
    }
    for (const u of data.users) {
      const tr = document.createElement('tr');
      const addCell = (text) => {
        const td = document.createElement('td');
        td.textContent = text;
        tr.append(td);
        return td;
      };
      addCell(u.username);
      addCell(u.email ? `${u.email}${u.email_verified_at ? ' ✓' : ''}` : '未绑定');
      const statusTd = document.createElement('td');
      const badge = document.createElement('span');
      badge.className = `badge ${u.disabled_at ? 'danger' : 'ok'}`;
      badge.textContent = u.disabled_at ? '已禁用' : '正常';
      statusTd.append(badge);
      tr.append(statusTd);
      addCell(`${u.active_sessions}`);
      addCell(`${u.live_tasks}`);
      addCell(fmtTime(u.created_at));

      const opTd = document.createElement('td');
      const ops = document.createElement('div');
      ops.className = 'actions';
      const mkBtn = (label, cls, fn) => {
        const b = document.createElement('button');
        b.type = 'button';
        b.className = `btn small-btn ${cls}`;
        b.textContent = label;
        b.addEventListener('click', fn);
        return b;
      };
      ops.append(
        mkBtn('设备', '', () => showUserSessions(u)),
        mkBtn('重置密码', '', () => showResetPassword(u)),
        mkBtn(u.disabled_at ? '启用' : '禁用', u.disabled_at ? '' : 'danger', async () => {
          try {
            await api('POST', `/admin/api/users/${u.id}/status`, { disabled: !u.disabled_at });
            showToast(u.disabled_at ? '已启用账号' : '已禁用并踢下线');
            loadUsers();
          } catch (e) { showToast(e.message, true); }
        }),
      );
      opTd.append(ops);
      tr.append(opTd);
      tbody.append(tr);
    }
  } catch (e) {
    showToast(e.message, true);
  }
}

function makeField(labelText, inputEl) {
  const label = document.createElement('label');
  label.className = 'field';
  const span = document.createElement('span');
  span.textContent = labelText;
  label.append(span, inputEl);
  return label;
}

function makePasswordField(id, labelText) {
  const wrap = document.createElement('div');
  wrap.className = 'pw-wrap';
  const input = document.createElement('input');
  input.id = id;
  input.type = 'password';
  input.required = true;
  const toggle = document.createElement('button');
  toggle.type = 'button';
  toggle.className = 'pw-toggle';
  toggle.dataset.target = id;
  toggle.textContent = '显示';
  wrap.append(input, toggle);
  return { field: makeField(labelText, wrap), input };
}

function showCreateUser() {
  openModal('新建用户', (body) => {
    const form = document.createElement('form');
    form.className = 'stack';
    const userInput = document.createElement('input');
    userInput.type = 'text';
    userInput.required = true;
    userInput.placeholder = '3–32 位字母、数字或下划线';
    const emailInput = document.createElement('input');
    emailInput.type = 'email';
    emailInput.placeholder = '可选：绑定邮箱';
    const pw = makePasswordField('new-user-pw', '初始密码（至少 8 位，字母/数字/符号三选二）');
    const submit = document.createElement('button');
    submit.type = 'submit';
    submit.className = 'btn primary';
    submit.textContent = '创建用户';
    form.append(
      makeField('用户名', userInput),
      makeField('邮箱（可选）', emailInput),
      pw.field,
      submit,
    );
    form.addEventListener('submit', async (ev) => {
      ev.preventDefault();
      try {
        await api('POST', '/admin/api/users', {
          username: userInput.value.trim(),
          email: emailInput.value.trim(),
          password: pw.input.value,
        });
        closeModal();
        showToast('用户已创建');
        loadUsers();
      } catch (e) { showToast(e.message, true); }
    });
    body.append(form);
  });
}

function showResetPassword(user) {
  openModal(`重置密码 · ${user.username}`, (body) => {
    const form = document.createElement('form');
    form.className = 'stack';
    const tip = document.createElement('p');
    tip.className = 'muted small';
    tip.textContent = '重置密码后该用户全部在线设备将被强制下线。';
    const pw = makePasswordField('reset-user-pw', '新密码（至少 8 位，字母/数字/符号三选二）');
    const submit = document.createElement('button');
    submit.type = 'submit';
    submit.className = 'btn danger';
    submit.textContent = '确认重置并踢下线';
    form.append(tip, pw.field, submit);
    form.addEventListener('submit', async (ev) => {
      ev.preventDefault();
      try {
        await api('POST', `/admin/api/users/${user.id}/reset-password`, { new_password: pw.input.value });
        closeModal();
        showToast('已重置密码并踢下线全部设备');
        loadUsers();
      } catch (e) { showToast(e.message, true); }
    });
    body.append(form);
  });
}

async function showUserSessions(user) {
  try {
    const data = await api('GET', `/admin/api/users/${user.id}/sessions`);
    openModal(`在线设备 · ${user.username}`, (body) => {
      if (!data.sessions.length) {
        const p = document.createElement('p');
        p.className = 'muted';
        p.textContent = '当前没有活跃设备会话。';
        body.append(p);
        return;
      }
      for (const s of data.sessions) {
        const row = document.createElement('div');
        row.className = 'header-row';
        const info = document.createElement('div');
        const title = document.createElement('div');
        title.textContent = s.device_name;
        const sub = document.createElement('div');
        sub.className = 'muted small';
        sub.textContent = `最近活跃：${fmtTime(s.last_used_at)}`;
        info.append(title, sub);
        const kick = document.createElement('button');
        kick.type = 'button';
        kick.className = 'btn small-btn danger';
        kick.textContent = '踢下线';
        kick.addEventListener('click', async () => {
          try {
            await api('DELETE', `/admin/api/sessions/${s.id}`);
            showToast('已吊销该设备会话');
            closeModal();
            loadUsers();
          } catch (e) { showToast(e.message, true); }
        });
        row.append(info, kick);
        body.append(row);
      }
      const kickAll = document.createElement('button');
      kickAll.type = 'button';
      kickAll.className = 'btn danger';
      kickAll.textContent = '踢下线全部设备';
      kickAll.addEventListener('click', async () => {
        try {
          await api('POST', `/admin/api/users/${user.id}/revoke-sessions`);
          showToast('已踢下线该用户全部设备');
          closeModal();
          loadUsers();
        } catch (e) { showToast(e.message, true); }
      });
      body.append(kickAll);
    });
  } catch (e) { showToast(e.message, true); }
}

async function loadSettings() {
  try {
    const s = await api('GET', '/admin/api/settings');
    $('set-allow-reg').checked = !!s.allow_registration;
    $('set-require-email').checked = !!s.require_email_verification;
    $('set-site-name').value = s.site_name || 'PlanTree';
    $('smtp-host').value = s.smtp.host || '';
    $('smtp-port').value = s.smtp.port || '';
    $('smtp-tls').value = s.smtp.tls_mode || 'implicit_tls';
    $('smtp-user').value = s.smtp.username || '';
    $('smtp-pass').value = '';
    $('smtp-pw-badge').classList.toggle('hidden', !s.smtp.has_password);
    $('smtp-from').value = s.smtp.from_address || '';
    $('smtp-from-name').value = s.smtp.from_name || 'PlanTree';
  } catch (e) { showToast(e.message, true); }
}

function collectSMTPPatch() {
  return {
    host: $('smtp-host').value.trim(),
    port: parseInt($('smtp-port').value, 10) || 0,
    tls_mode: $('smtp-tls').value,
    username: $('smtp-user').value.trim(),
    password: $('smtp-pass').value,
    from_address: $('smtp-from').value.trim(),
    from_name: $('smtp-from-name').value.trim(),
  };
}

async function init() {
  bindPasswordToggles(document);
  $('modal-close').addEventListener('click', closeModal);
  document.querySelectorAll('.nav-btn').forEach((b) => {
    b.addEventListener('click', () => switchTab(b.dataset.tab));
  });
  $('refresh-dashboard-btn').addEventListener('click', loadDashboard);
  $('prune-btn').addEventListener('click', async () => {
    try {
      const r = await api('POST', '/admin/api/prune');
      showToast(`已清理 ${r.auth_pruned} 条过期凭据/验证码，${r.batch_pruned} 条过期同步缓存`);
      loadDashboard();
    } catch (e) { showToast(e.message, true); }
  });
  $('open-create-user-btn').addEventListener('click', showCreateUser);
  let searchTimer = null;
  $('user-search').addEventListener('input', () => {
    clearTimeout(searchTimer);
    searchTimer = setTimeout(loadUsers, 220);
  });
  $('settings-form').addEventListener('submit', async (ev) => {
    ev.preventDefault();
    try {
      await api('PUT', '/admin/api/settings', {
        allow_registration: $('set-allow-reg').checked,
        require_email_verification: $('set-require-email').checked,
        site_name: $('set-site-name').value.trim(),
        smtp: collectSMTPPatch(),
      });
      showToast('设置已保存并立即生效');
      loadSettings();
    } catch (e) { showToast(e.message, true); }
  });
  $('send-test-email-btn').addEventListener('click', async () => {
    const to = $('test-email-to').value.trim();
    if (!to) { showToast('请先输入测试收件邮箱', true); return; }
    try {
      await api('POST', '/admin/api/settings/test-email', { to, smtp: collectSMTPPatch() });
      showToast('测试邮件发送成功，请查收！');
    } catch (e) { showToast(e.message, true); }
  });
  $('download-backup-btn').addEventListener('click', async () => {
    try {
      const res = await fetch('/admin/api/backup', {
        method: 'POST',
        credentials: 'same-origin',
        headers: { 'X-PlanTree-Admin': '1' },
      });
      if (!res.ok) throw new Error(`备份失败 (${res.status})`);
      const blob = await res.blob();
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = `plantree-backup-${Date.now()}.sqlite`;
      a.click();
      URL.revokeObjectURL(url);
      showToast('备份已开始下载');
    } catch (e) { showToast(e.message, true); }
  });
  $('admin-pw-form').addEventListener('submit', async (ev) => {
    ev.preventDefault();
    if ($('admin-new-pw').value !== $('admin-confirm-pw').value) {
      showToast('两次输入的新密码不一致', true);
      return;
    }
    try {
      await api('POST', '/admin/api/admin/password', {
        current_password: $('admin-cur-pw').value,
        new_password: $('admin-new-pw').value,
      });
      showToast('管理员密码已修改，请重新登录');
      setTimeout(() => location.reload(), 600);
    } catch (e) { showToast(e.message, true); }
  });
  $('logout-btn').addEventListener('click', async () => {
    await api('POST', '/admin/api/logout').catch(() => {});
    location.reload();
  });
  $('login-form').addEventListener('submit', async (ev) => {
    ev.preventDefault();
    $('login-error').classList.add('hidden');
    try {
      const res = await api('POST', '/admin/api/login', {
        username: $('login-username').value.trim(),
        password: $('login-password').value,
      });
      $('login-view').classList.add('hidden');
      $('app-view').classList.remove('hidden');
      $('admin-name').textContent = `管理员：${res.admin.username}`;
      switchTab('dashboard');
    } catch (e) {
      $('login-error').textContent = e.message;
      $('login-error').classList.remove('hidden');
    }
  });

  try {
    const st = await api('GET', '/admin/api/status');
    if (!st.configured) {
      $('unconfigured-view').classList.remove('hidden');
    } else if (st.authenticated) {
      $('app-view').classList.remove('hidden');
      $('admin-name').textContent = `管理员：${st.admin.username}`;
      switchTab('dashboard');
    } else {
      $('login-view').classList.remove('hidden');
    }
  } catch (e) {
    showToast(e.message, true);
  }
}

init();
