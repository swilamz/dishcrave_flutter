'use strict';
(async () => {
  const config = await (await fetch('/admin/firebase-config.json')).json();
  firebase.initializeApp(config);
  const auth = firebase.auth();
  const functions = firebase.app().functions('europe-west1');

  const callStats = functions.httpsCallable('waitlistAdminStats');
  const callList = functions.httpsCallable('waitlistAdminList');
  const callUpdateStatus = functions.httpsCallable('waitlistAdminUpdateStatus');
  const callDelete = functions.httpsCallable('waitlistAdminDelete');
  const callExportCsv = functions.httpsCallable('waitlistAdminExportCsv');

  const el = id => document.getElementById(id);
  let nextCursor = null;
  let currentLocale = localStorage.getItem('dishcrave.website.locale') === 'ar' ? 'ar' : 'en';

  function setFeedback(type, msg) {
    const box = el('admin-feedback');
    box.className = `status-banner ${type === 'error' ? 'is-error' : type === 'success' ? 'is-success' : ''}`;
    box.textContent = msg || '';
  }

  function renderStats(data) {
    const t = data.totals || {};
    const items = [
      ['Total', t.all ?? 0],
      ['Consumers', t.consumer ?? 0],
      ['Businesses', t.business ?? 0],
      ['Confirmed', t.confirmed ?? 0],
      ['Pending Email', t.pendingConfirmation ?? 0],
      ['Invited', t.invited ?? 0],
      ['Unsubscribed', t.unsubscribed ?? 0],
    ];
    const grid = el('stats-grid');
    grid.replaceChildren();
    for (const [label, val] of items) {
      const box = document.createElement('div');
      box.className = 'stat-box';
      const strong = document.createElement('strong');
      strong.textContent = String(val);
      const span = document.createElement('span');
      span.textContent = label;
      box.append(strong, span);
      grid.append(box);
    }

    const breakdowns = el('breakdowns-grid');
    breakdowns.replaceChildren();
    const sections = [
      ['Top Cities (recent sample)', data.byCity || {}],
      ['Preferred Platform (consumers)', data.byPlatform || {}],
      ['Recent Daily Registrations', data.dailyTrend || {}],
    ];
    for (const [title, map] of sections) {
      const card = document.createElement('div');
      card.className = 'breakdown-card';
      const h3 = document.createElement('h3');
      h3.textContent = title;
      const ul = document.createElement('ul');
      ul.className = 'breakdown-list';
      const entries = Object.entries(map).slice(0, 8);
      if (!entries.length) {
        const li = document.createElement('li');
        li.textContent = 'No data yet';
        ul.append(li);
      } else {
        for (const [k, v] of entries) {
          const li = document.createElement('li');
          const s1 = document.createElement('span');
          s1.textContent = k;
          const s2 = document.createElement('strong');
          s2.textContent = String(v);
          li.append(s1, s2);
          ul.append(li);
        }
      }
      card.append(h3, ul);
      breakdowns.append(card);
    }
  }

  function renderRows(items, append = false) {
    const tbody = el('entries-body');
    if (!append) tbody.replaceChildren();

    if (!items.length && !append) {
      const tr = document.createElement('tr');
      const td = document.createElement('td');
      td.colSpan = 6;
      td.textContent = 'No matching waitlist entries.';
      tr.append(td);
      tbody.append(tr);
      return;
    }

    for (const item of items) {
      const tr = document.createElement('tr');

      const tdType = document.createElement('td');
      const badge = document.createElement('span');
      badge.className = 'badge';
      badge.textContent = item.type;
      tdType.append(badge);

      const tdMain = document.createElement('td');
      const emailEl = document.createElement('strong');
      emailEl.textContent = item.email;
      tdMain.append(emailEl);
      if (item.type === 'business') {
        const sub = document.createElement('div');
        sub.textContent = `${item.restaurantName} · ${item.contactName} (${item.role})`;
        tdMain.append(sub);
        if (item.phone) {
          const ph = document.createElement('div');
          ph.textContent = item.phone;
          tdMain.append(ph);
        }
      } else if (item.firstName) {
        const fn = document.createElement('div');
        fn.textContent = item.firstName;
        tdMain.append(fn);
      }

      const tdMeta = document.createElement('td');
      tdMeta.textContent = [item.city, item.platform].filter(Boolean).join(' · ') || '—';

      const tdStatus = document.createElement('td');
      tdStatus.textContent = `${item.status} (${item.confirmationStatus})`;

      const tdDate = document.createElement('td');
      tdDate.textContent = item.createdAt ? item.createdAt.slice(0, 10) : '—';

      const tdActions = document.createElement('td');
      const actions = document.createElement('div');
      actions.className = 'row-actions';

      const inviteBtn = document.createElement('button');
      inviteBtn.className = 'btn btn-primary btn-sm';
      inviteBtn.type = 'button';
      inviteBtn.textContent = 'Mark Invited';
      inviteBtn.addEventListener('click', async () => {
        await callUpdateStatus({ entryId: item.id, status: 'invited' });
        await loadAll();
      });

      const deleteBtn = document.createElement('button');
      deleteBtn.className = 'btn btn-secondary btn-sm';
      deleteBtn.type = 'button';
      deleteBtn.textContent = 'Delete';
      deleteBtn.addEventListener('click', async () => {
        if (!window.confirm(`Delete waitlist record for ${item.email}?`)) return;
        await callDelete({ entryId: item.id });
        await loadAll();
      });

      actions.append(inviteBtn, deleteBtn);
      tdActions.append(actions);

      tr.append(tdType, tdMain, tdMeta, tdStatus, tdDate, tdActions);
      tbody.append(tr);
    }
  }

  async function loadList(append = false) {
    const res = await callList({
      type: el('filter-type').value,
      status: el('filter-status').value,
      confirmationStatus: el('filter-confirm').value,
      search: el('filter-search').value.trim(),
      limit: 25,
      cursor: append ? nextCursor : null,
    });
    nextCursor = res.data.nextCursor;
    el('next-page-btn').hidden = !nextCursor;
    renderRows(res.data.items || [], append);
  }

  async function loadAll() {
    setFeedback('', '');
    const [statsRes] = await Promise.all([callStats(), loadList(false)]);
    renderStats(statsRes.data);
  }

  el('refresh-btn').addEventListener('click', () => loadList(false).catch(() => setFeedback('error', 'Failed to load list.')));
  el('next-page-btn').addEventListener('click', () => loadList(true).catch(() => setFeedback('error', 'Failed to load more.')));

  el('export-btn').addEventListener('click', async () => {
    try {
      const res = await callExportCsv({
        type: el('filter-type').value,
        status: el('filter-status').value,
      });
      const blob = new Blob([res.data.csv], { type: 'text/csv;charset=utf-8' });
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = `dishcrave-waitlist-${new Date().toISOString().slice(0, 10)}.csv`;
      a.click();
      URL.revokeObjectURL(url);
    } catch {
      setFeedback('error', 'Failed to export CSV.');
    }
  });

  el('admin-login-form').addEventListener('submit', async e => {
    e.preventDefault();
    try {
      await auth.signInWithEmailAndPassword(el('admin-email').value.trim(), el('admin-password').value);
      el('admin-password').value = '';
    } catch {
      setFeedback('error', 'Sign-in failed. Check your credentials.');
    }
  });

  el('admin-google-btn').addEventListener('click', async () => {
    try {
      await auth.signInWithPopup(new firebase.auth.GoogleAuthProvider());
    } catch {
      setFeedback('error', 'Google sign-in failed.');
    }
  });

  el('admin-signout').addEventListener('click', () => auth.signOut());
  el('admin-lang').addEventListener('click', () => {
    currentLocale = currentLocale === 'en' ? 'ar' : 'en';
    localStorage.setItem('dishcrave.website.locale', currentLocale);
    document.documentElement.lang = currentLocale;
    document.documentElement.dir = currentLocale === 'ar' ? 'rtl' : 'ltr';
    el('admin-lang').textContent = currentLocale === 'en' ? 'العربية' : 'English';
  });

  auth.onAuthStateChanged(async user => {
    el('admin-signout').hidden = !user;
    el('admin-signin').hidden = !!user;
    el('admin-dashboard').hidden = true;
    if (!user) return;
    try {
      const token = await user.getIdTokenResult(true);
      if (token.claims.admin !== true) {
        setFeedback('error', 'This account does not have Dishcrave administrator access.');
        return;
      }
      el('admin-dashboard').hidden = false;
      await loadAll();
    } catch {
      setFeedback('error', 'Unable to load waitlist administration data.');
    }
  });
})();
