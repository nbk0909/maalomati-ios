// معلوماتي — the app's pages. Data, encryption, camera and card reading are in the app (window.webkit.messageHandlers.native).
(function () {
  'use strict';
  const R = window.R;
  const $ = (sel, root = document) => root.querySelector(sel);
  const esc = (s) => String(s === null || s === undefined ? '' : s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

  // ---------- bridge ----------
  function native(method, args = {}) {
    const h = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.native;
    if (!h) return Promise.reject(new Error('هذه الصفحة تعمل داخل تطبيق معلوماتي فقط'));
    return h.postMessage({ method, args });
  }

  const S = { boot: null, persons: [], vehicles: [], loaded: false, loadError: '', photos: new Map(), drawer: false, draft: null, draftKey: '' };
  let areaIndex = new Map(), makeIndex = new Map();

  const can = (p) => !!(S.boot && S.boot.user.permissions.includes(p));
  const person = (id) => S.persons.find((p) => p.id === Number(id));
  const vehicle = (id) => S.vehicles.find((v) => v.id === Number(id));
  const lists = () => (S.boot ? S.boot.lists : {});

  // ---------- icons ----------
  const ICONS = {
    menu: '<path d="M4 7h16M4 12h16M4 17h16"/>', back: '<path d="M9 6l6 6-6 6"/>', chev: '<path d="M15 6l-6 6 6 6"/>',
    reload: '<path d="M20 12a8 8 0 1 1-2.3-5.7M20 4v5h-5"/>', plus: '<path d="M12 5v14M5 12h14"/>',
    card: '<rect x="3" y="5" width="18" height="14" rx="2"/><circle cx="9" cy="11" r="2"/><path d="M6 16c.6-1.4 1.7-2 3-2s2.4.6 3 2M14 10h4M14 13h3"/>',
    passport: '<rect x="5" y="3" width="14" height="18" rx="2"/><circle cx="12" cy="10" r="3"/><path d="M9 16h6"/>',
    license: '<rect x="3" y="6" width="18" height="12" rx="2"/><path d="M7 10h6M7 14h4"/>',
    car: '<path d="M5 16V12l2-5h10l2 5v4M5 16h14M5 16v2M19 16v2"/><circle cx="8" cy="14" r="1"/><circle cx="16" cy="14" r="1"/>',
    bell: '<path d="M6 16V11a6 6 0 1 1 12 0v5l2 2H4z"/><path d="M10 20h4"/>', user: '<circle cx="12" cy="8" r="4"/><path d="M4 21c1-4 4-6 8-6s7 2 8 6"/>',
    shield: '<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/><path d="M9 12l2 2 4-4"/>', gear: '<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M5 5l2 2M17 17l2 2M5 19l2-2M17 7l2-2"/>',
    server: '<rect x="4" y="4" width="16" height="7" rx="1.5"/><rect x="4" y="13" width="16" height="7" rx="1.5"/><path d="M8 7.5h.01M8 16.5h.01"/>',
    home: '<path d="M4 11l8-7 8 7v9H4z"/>', clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>', alert: '<circle cx="12" cy="12" r="9"/><path d="M12 7v6M12 16.5v.01"/>',
    folder: '<path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>', person: '<circle cx="12" cy="8" r="4"/><path d="M4 21c1-4 4-6 8-6s7 2 8 6"/>',
    house: '<path d="M4 11l8-7 8 7v9H4z"/><path d="M10 20v-5h4v5"/>', note: '<path d="M6 3h9l4 4v14H6z"/><path d="M9 12h7M9 16h5"/>',
    camera: '<path d="M4 8h3l2-3h6l2 3h3v11H4z"/><circle cx="12" cy="13" r="3.5"/>', photo: '<rect x="3" y="5" width="18" height="14" rx="2"/><circle cx="9" cy="10" r="1.5"/><path d="M4 18l5-5 4 4 3-3 4 4"/>',
    trash: '<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13"/>', check: '<path d="M5 12l5 5 9-10"/>', edit: '<path d="M4 20h4L19 9l-4-4L4 16z"/>',
    phone: '<path d="M5 4h4l2 5-3 2a12 12 0 0 0 5 5l2-3 5 2v4a2 2 0 0 1-2 2A17 17 0 0 1 3 6a2 2 0 0 1 2-2z"/>', chat: '<path d="M4 5h16v11H8l-4 4z"/>',
    search: '<circle cx="11" cy="11" r="6.5"/><path d="M16 16l4 4"/>', warn: '<path d="M12 4l9 16H3z"/><path d="M12 10v4M12 17v.01"/>',
    out: '<path d="M14 4h5v16h-5M10 8l-4 4 4 4M6 12h10"/>', close: '<path d="M6 6l12 12M18 6L6 18"/>', down: '<path d="M6 9l6 6 6-6"/>',
    grid: '<rect x="4" y="4" width="7" height="7" rx="1.5"/><rect x="13" y="4" width="7" height="7" rx="1.5"/><rect x="4" y="13" width="7" height="7" rx="1.5"/><rect x="13" y="13" width="7" height="7" rx="1.5"/>',
    screens: '<rect x="6" y="3" width="12" height="18" rx="2"/><path d="M10 18h4"/>',
    print: '<path d="M7 8V4h10v4M7 17H5a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2h-2"/><path d="M7 14h10v6H7z"/>',
  };
  const icon = (name) => `<svg class="i" viewBox="0 0 24 24">${ICONS[name] || ''}</svg>`;
  const docIcon = { civil_card: 'card', passport: 'passport', driving_license: 'license', vehicle_license: 'car' };

  // ---------- small views ----------
  const chip = (text, t = 'none') => (text ? `<span class="chip t-${t}">${esc(text)}</span>` : '');
  function row({ title, sub = '', badge = '', tone = 'none', iconName = null, toneIcon = null, avatar = null, href = null, action = null, arrow = true }) {
    const lead = avatar !== null ? `<span class="avatar">${esc(avatar)}</span>`
      : iconName ? `<span class="dot ${toneIcon ? 't-' + toneIcon : ''}">${icon(iconName)}</span>` : '';
    const attrs = href ? `data-go="${esc(href)}"` : action ? `data-act="${esc(action)}"` : '';
    return `<button class="row" ${attrs}>${lead}<span class="body"><div class="title">${esc(title)}</div>${sub ? `<div class="sub">${esc(sub)}</div>` : ''}</span>${chip(badge, tone)}${arrow ? `<span class="chev">${icon('chev')}</span>` : ''}</button>`;
  }
  const sectionTitle = (title, ic) => `<div class="section-title">${ic ? icon(ic) : ''}<span>${esc(title)}</span></div>`;

  /** rows: [label, value, tone?]; every field is shown, an empty one as «—» (a row whose value is null is left out).
   *  Two short items share a line, as in the app's InfoSection. */
  function info(title, ic, rows) {
    const shown = rows.filter((r) => r[1] !== null && r[1] !== undefined);
    const text = (r) => String(r[1]).trim();
    const short = (r) => r[0] && (r[0].length + (text(r) || '—').length) <= 22;
    let lines = '';
    for (let i = 0; i < shown.length; i++) {
      const cell = (r) => `<div class="cell">${r[0] ? `<span class="k">${esc(r[0])}: </span>` : ''}${text(r) ? `<span class="v selectable ${r[2] ? 'c-' + r[2] : ''}">${esc(text(r))}</span>` : '<span class="v muted">—</span>'}</div>`;
      if (i + 1 < shown.length && short(shown[i]) && short(shown[i + 1])) { lines += `<div class="line">${cell(shown[i])}${cell(shown[i + 1])}</div>`; i++; }
      else lines += `<div class="line">${cell(shown[i])}</div>`;
    }
    return `${sectionTitle(title, ic)}<div class="card info">${lines || '<div class="empty" style="padding:14px">لا توجد بيانات</div>'}</div>`;
  }

  function docStatusOf(doc) {
    const s = R.status(doc.expiryDate, doc.status);
    if (R.closedStatuses.includes(s)) return [s, 'none'];
    const d = R.until(doc.expiryDate);
    return [s, d === null ? 'none' : R.tone(d)];
  }

  function docRows(kind, doc) {
    const d = R.until(doc.expiryDate);
    const rows = [[R.docNumber[kind], doc.number]];
    if (kind === 'driving_license') rows.push(['نوع الرخصة', doc.licenseType]);
    rows.push(['تاريخ الإصدار', doc.issueDate || ''], ['تاريخ الانتهاء', doc.expiryDate || ''], ['المتبقي', R.daysText(d), d === null ? null : R.tone(d)]);
    if (kind === 'passport') rows.push(['دولة الإصدار', doc.issuingCountry], ['مكان الإصدار', doc.issuePlace]);
    else rows.push(['جهة الإصدار', doc.issuingAuthority]);
    rows.push(['الحالة', R.isRecorded(doc) ? docStatusOf(doc)[0] : '']);
    return rows;
  }

  function contactButtons(phone) {
    const d = R.phoneDigits(phone);
    if (!d) return '';
    return `<div class="btns"><button class="btn secondary" data-act="tel:${d}">${icon('phone')}اتصال</button><button class="btn secondary" data-act="wa:${d}">${icon('chat')}واتساب</button></div>`;
  }

  const loadingState = () => (!S.loaded ? '<div class="loading"><span class="spinner"></span>جارٍ تحميل البيانات…</div>'
    : S.loadError ? `<div class="note">${icon('warn')}<span>تعذر التحميل: ${esc(S.loadError)}</span></div>` : '');

  function bar(title, { back = true, left = '' } = {}) {
    const lead = back ? `<button class="btn-icon" data-act="back" aria-label="رجوع">${icon('back')}</button>`
      : `<button class="btn-icon" data-act="drawer" aria-label="القائمة">${icon('menu')}</button>`;
    return `<header class="bar">${lead}<h1>${esc(title)}</h1>${left || '<span class="spacer"></span>'}</header>`;
  }

  // ---------- toast, busy, dialogs ----------
  function flash(text) {
    const old = $('.toast'); if (old) old.remove();
    const t = document.createElement('div'); t.className = 'toast'; t.textContent = text; document.body.appendChild(t);
    setTimeout(() => t.remove(), 1700);
  }
  function busy(on) {
    let b = $('.busy');
    if (on && !b) { b = document.createElement('div'); b.className = 'busy'; b.innerHTML = '<span class="spinner"></span>'; document.body.appendChild(b); }
    if (!on && b) b.remove();
  }
  function dialog(title, text, buttons) {
    return new Promise((resolve) => {
      const shade = document.createElement('div'); shade.className = 'shade';
      const box = document.createElement('div'); box.className = 'dialog';
      box.innerHTML = `<h3>${esc(title)}</h3>${text ? `<div class="muted">${esc(text)}</div>` : ''}` +
        buttons.map((b, i) => `<button class="btn ${b.kind || ''}" data-i="${i}">${esc(b.title)}</button>`).join('');
      const done = (v) => { shade.remove(); box.remove(); resolve(v); };
      shade.onclick = () => done(null);
      box.onclick = (e) => { const b = e.target.closest('[data-i]'); if (b) done(buttons[Number(b.dataset.i)].value); };
      document.body.append(shade, box);
    });
  }
  const alertBox = (text) => dialog('تنبيه', text, [{ title: 'حسناً', kind: 'secondary', value: true }]);

  async function run(work) {
    busy(true);
    try { return await work(); } catch (e) { await alertBox(String(e && e.message ? e.message : e)); throw e; } finally { busy(false); }
  }

  // ---------- choice sheet ----------
  function choose(title, options, current, freeText = true) {
    return new Promise((resolve) => {
      const shade = document.createElement('div'); shade.className = 'shade';
      const sheet = document.createElement('div'); sheet.className = 'sheet';
      sheet.innerHTML = `<div class="sheet-head"><button class="btn-icon" data-x>${icon('close')}</button><h3>${esc(title)}</h3><span class="spacer" style="min-width:44px"></span></div>
        <div class="sheet-body"><div class="search">${icon('search')}<input type="search" placeholder="بحث" autocomplete="off"></div><div class="opts" style="display:flex;flex-direction:column;gap:8px"></div></div>`;
      const input = $('input', sheet), box = $('.opts', sheet);
      const draw = () => {
        const term = R.normalize(input.value);
        const shown = term ? options.filter((o) => R.normalize(o).includes(term)) : options;
        let html = '';
        const typed = input.value.trim();
        if (freeText && typed && !options.includes(typed)) html += `<button class="opt add" data-v="${esc(typed)}">استخدام «${esc(typed)}»</button>`;
        html += shown.slice(0, 400).map((o) => `<button class="opt ${o === current ? 'on' : ''}" data-v="${esc(o)}"><span>${esc(o)}</span>${o === current ? icon('check') : ''}</button>`).join('');
        if (current) html += '<button class="opt rm" data-v="">مسح القيمة</button>';
        box.innerHTML = html;
      };
      const done = (v) => { shade.remove(); sheet.remove(); resolve(v); };
      input.oninput = draw;
      shade.onclick = () => done(null);
      sheet.onclick = (e) => {
        if (e.target.closest('[data-x]')) return done(null);
        const b = e.target.closest('[data-v]'); if (b) done(b.dataset.v);
      };
      draw();
      document.body.append(shade, sheet);
    });
  }

  // ---------- form fields (bound to S.draft by path) ----------
  const get = (path) => path.split('.').reduce((o, k) => (o ? o[k] : undefined), S.draft);
  function set(path, value) {
    const keys = path.split('.'); let o = S.draft;
    for (let i = 0; i < keys.length - 1; i++) o = o[keys[i]];
    o[keys[keys.length - 1]] = value;
  }
  const textField = (label, path, { ltr = false, type = 'text', mode = '' } = {}) =>
    `<div class="field ${ltr ? 'ltr' : ''}"><label>${esc(label)}</label><input type="${type}" ${mode ? `inputmode="${mode}"` : ''} data-path="${path}" value="${esc(get(path) || '')}" autocomplete="off" autocapitalize="off" spellcheck="false"></div>`;
  const multiField = (label, path) => `<div class="field"><label>${esc(label)}</label><textarea data-path="${path}">${esc(get(path) || '')}</textarea></div>`;
  const dateField = (label, path) => `<div class="field"><label>${esc(label)}</label><input type="date" data-path="${path}" data-date="1" value="${esc(get(path) || '')}"></div>`;
  function choiceField(label, path, listName, { free = true, opts = null } = {}) {
    const v = get(path) || '';
    return `<div class="field"><label>${esc(label)}</label><button class="pick ${v ? '' : 'empty'}" data-choice="${path}" data-list="${esc(listName || '')}" data-free="${free ? 1 : 0}" data-label="${esc(label)}" ${opts ? `data-opts="${esc(JSON.stringify(opts))}"` : ''}><span>${esc(v || '—')}</span>${icon('down')}</button></div>`;
  }

  function docFields(kind, base) {
    let h = textField(R.docNumber[kind], `${base}.number`, { ltr: true, mode: kind === 'passport' ? '' : 'numeric' });
    if (kind === 'driving_license') h += choiceField('نوع الرخصة', `${base}.licenseType`, 'drivingLicenseTypes');
    h += dateField('تاريخ الإصدار', `${base}.issueDate`) + dateField('تاريخ الانتهاء', `${base}.expiryDate`);
    if (kind === 'passport') h += choiceField('دولة الإصدار', `${base}.issuingCountry`, 'countries') + choiceField('مكان الإصدار', `${base}.issuePlace`, 'passportIssuePlaces');
    else h += choiceField('جهة الإصدار', `${base}.issuingAuthority`, 'issuingAuthorities');
    h += choiceField('الحالة', `${base}.status`, 'documentStatus', { free: false });
    return h;
  }

  // ---------- pages ----------
  const routes = [];
  const page = (pattern, fn) => routes.push([pattern, fn]);

  function home() {
    const u = S.boot.user;
    const h = new Date().getHours();
    const days = S.boot.alertDays || 30;
    const exp = R.expiringItems(S, days);
    const expired = exp.filter((i) => (i.daysRemaining || 0) < 0).length;
    let html = bar('معلوماتي', { back: false, left: `<button class="btn-icon" data-act="reload">${icon('reload')}</button>` }) + '<main>';
    html += `<div class="greet"><h2>${h < 12 ? 'صباح الخير' : 'مساء الخير'}، ${esc(u.fullName || u.username)}</h2><div class="muted small">${esc(S.boot.status || '')}</div></div>` + loadingState();
    if (can('persons.view') || can('vehicles.view')) {
      const stat = (title, value, ic, t, href, enabled = true) => `<button class="stat" ${enabled ? `data-go="${href}"` : 'disabled'}><div><div class="num">${value}</div><div class="lbl">${esc(title)}</div></div><span class="dot ${t ? 't-' + t : ''}">${icon(ic)}</span></button>`;
      html += '<div class="grid2">' + stat('البطاقات المدنية', S.persons.length, 'card', '', '#/list/civil_card', can('persons.view')) +
        stat('المركبات', S.vehicles.length, 'car', '', '#/vehicles', can('vehicles.view')) +
        stat(`تنتهي خلال ${days} يوم`, exp.length - expired, 'clock', 'warn', '#/expiring') + stat('منتهية', expired, 'alert', 'bad', '#/expiring') + '</div>';
      html += sectionTitle('أقرب الانتهاءات', 'clock') + '<div class="card">';
      const near = exp.slice(0, 5);
      html += near.length ? near.map(expiryRow).join('') : `<div class="empty" style="padding:14px">${S.loaded ? 'لا توجد وثائق قريبة الانتهاء' : '…'}</div>`;
      if (exp.length > 5) html += `<button class="link-btn" data-go="#/expiring">عرض الكل (${exp.length})</button>`;
      html += '</div>';
    }
    html += sectionTitle('الأقسام', 'grid') + '<div class="grid3">' + menuItems().map((m) => `<button class="tile" ${m.href ? `data-go="${m.href}"` : `data-act="${m.act}"`}><span class="dot">${icon(m.icon)}</span><span>${esc(m.title)}</span></button>`).join('') + '</div>';
    html += `<div class="muted small center">معلوماتي · الإصدار ${esc(S.boot.appVersion)} · الصفحات ${esc(S.boot.ui)}</div></main>`;
    return html;
  }

  function menuItems() {
    const all = [
      { icon: 'card', title: 'البطاقات المدنية', perm: 'persons.view', href: '#/list/civil_card' },
      { icon: 'passport', title: 'الجوازات', perm: 'persons.view', href: '#/list/passport' },
      { icon: 'license', title: 'رخص القيادة', perm: 'persons.view', href: '#/list/driving_license' },
      { icon: 'car', title: 'رخص المركبات', perm: 'vehicles.view', href: '#/vehicles' },
      { icon: 'bell', title: 'التنبيهات', perm: 'notifications.send', act: 'native:alerts' },
      { icon: 'user', title: 'المستخدمون', perm: 'users.view', act: 'native:users' },
      { icon: 'shield', title: 'الأدوار والصلاحيات', perm: 'roles.view', act: 'native:roles' },
      { icon: 'gear', title: 'الإعدادات', perm: 'settings.edit', act: 'native:settings' },
    ];
    return all.filter((m) => can(m.perm));
  }

  function expiryRow(item) {
    const href = item.entity === 'vehicle_license' ? `#/vehicle/${item.entityId}` : item.entity === 'civil_card' ? `#/person/${item.entityId}` : `#/doc/${item.entity}/${item.entityId}`;
    return row({ title: item.ownerName || '-', sub: `${item.documentName} · ${item.expiryDate}`, badge: R.shortDays(item.daysRemaining), tone: R.tone(item.daysRemaining),
      iconName: docIcon[item.entity], toneIcon: R.tone(item.daysRemaining), href });
  }

  const listState = { search: '', filter: 0 };
  function listPage(kind) {
    const key = R.docKey[kind];
    const everyone = kind === 'civil_card';
    const recorded = everyone ? S.persons : S.persons.filter((p) => R.isRecorded(p[key]));
    const t = listState.search;
    const searched = recorded.filter((p) => everyone
      ? R.matches(t, p.fullName, p.civilId, p.phone, p.civilCard.number, p.passport.number, p.drivingLicense.number, p.sponsor, p.occupation)
      : R.matches(t, p.fullName, p.civilId, p[key].number));
    const shown = searched.filter((p) => {
      const d = R.until(p[key].expiryDate);
      if (listState.filter === 1) return (d === null ? 1 : d) < 0;
      if (listState.filter === 2) return d !== null && d >= 0 && d <= 30;
      return true;
    }).sort((a, b) => (a[key].expiryDate || '9999').localeCompare(b[key].expiryDate || '9999'));
    const add = everyone && can('persons.add') ? `<button class="btn-icon" data-go="#/person-form/new">${icon('plus')}</button>` : '';
    let html = bar(R.docList[kind], { left: add }) + '<main>';
    html += `<div class="search">${icon('search')}<input type="search" data-search="1" placeholder="${everyone ? 'بحث بالاسم أو الرقم المدني أو الهاتف…' : kind === 'passport' ? 'بحث بالاسم أو رقم الجواز…' : 'بحث بالاسم أو رقم الرخصة…'}" value="${esc(t)}"></div>`;
    html += `<div class="seg">${['الكل', 'منتهية', 'خلال ٣٠ يوم'].map((s, i) => `<button class="${listState.filter === i ? 'on' : ''}" data-filter="${i}">${s}</button>`).join('')}</div>`;
    html += loadingState() + `<div class="muted small">${shown.length} من ${recorded.length}</div><div class="card" id="list">`;
    html += listRows(kind, shown) + '</div></main>';
    return html;
  }
  function listRows(kind, shown) {
    const key = R.docKey[kind];
    if (!shown.length) return S.loaded ? '<div class="empty">لا توجد سجلات</div>' : '';
    return shown.map((p) => {
      const doc = p[key]; const d = R.until(doc.expiryDate);
      if (kind === 'civil_card') {
        return row({ title: p.fullName, sub: [`الرقم المدني: ${p.civilId}`, doc.expiryDate ? `ينتهي\u00A0${doc.expiryDate}` : ''].filter(Boolean).join(' · '),
          badge: R.shortDays(d), tone: R.tone(d), avatar: R.initials(p.fullName), href: `#/person/${p.id}` });
      }
      return row({ title: p.fullName, sub: [doc.number, doc.expiryDate ? `ينتهي\u00A0${doc.expiryDate}` : ''].filter(Boolean).join(' · '),
        badge: R.shortDays(d), tone: R.tone(d), iconName: docIcon[kind], toneIcon: R.tone(d), href: `#/doc/${kind}/${p.id}` });
    }).join('');
  }

  function photoHTML(id, name, size = 92) {
    const src = S.photos.get(id);
    if (src) return `<img class="photo" style="width:${size}px;height:${Math.round(size * 1.2)}px" src="${src}" alt="">`;
    return `<span class="avatar huge" data-photo="${id}" style="width:${size}px;height:${size}px">${esc(R.initials(name))}</span>`;
  }
  function loadPhoto(id) {
    if (S.photos.has(id)) return;
    S.photos.set(id, null);
    native('photo', { id }).then((src) => {
      if (!src) return;
      S.photos.set(id, src);
      document.querySelectorAll(`[data-photo="${id}"]`).forEach((el) => {
        const img = document.createElement('img'); img.className = 'photo'; img.src = src;
        img.style.width = el.style.width; img.style.height = Math.round(parseFloat(el.style.width) * 1.2) + 'px';
        el.replaceWith(img);
      });
    }).catch(() => {});
  }

  function personPage(id) {
    const p = person(id);
    const edit = p && can('persons.edit') ? `<button class="btn-text" data-go="#/person-form/${id}">تعديل</button>` : '';
    let html = bar('البطاقة المدنية', { left: edit }) + '<main>';
    if (!p) return html + loadingState() + (S.loaded ? '<div class="empty">تعذر العثور على الشخص</div>' : '') + '</main>';
    loadPhoto(p.id);
    const card = p.civilCard;
    const [st, t] = docStatusOf(card);
    html += `<div class="card hero">${photoHTML(p.id, p.fullName)}<div class="name">${esc(p.fullName)}</div><div class="muted small">الرقم المدني</div><div class="civil selectable">${esc(p.civilId)}</div>${R.isRecorded(card) ? chip([st, R.daysText(R.until(card.expiryDate))].filter(Boolean).join(' · '), t) : ''}</div>`;
    html += contactButtons(p.phone);
    if (can('persons.print')) html += `<button class="btn secondary" data-go="#/report/${p.id}">${icon('print')}طباعة التقرير</button>`;
    html += info('بيانات البطاقة', 'card', docRows('civil_card', card));
    html += info('البيانات الشخصية', 'person', [['الرقم المدني', p.civilId], ['الاسم الكامل', p.fullName], ['الاسم الأول', p.firstName], ['الاسم الثاني', p.secondName], ['الاسم الثالث', p.thirdName], ['اسم العائلة', p.lastName],
      ['الجنسية', p.nationality], ['الجنس', p.gender], ['اسم الكفيل', R.showsSponsor(p.nationality, p.sponsor) ? p.sponsor : null], ['المهنة', p.occupation],
      ['تاريخ الميلاد', p.birthDate || ''], ['فصيلة الدم', p.bloodType], ['الهاتف', p.phone], ['البريد الإلكتروني', p.email]]);
    html += info('العنوان', 'house', [['المحافظة', p.governorate], ['المنطقة', p.area], ['القطعة', p.block], ['الشارع', p.street], ['الجادة', p.avenue],
      ['القسيمة', p.plot], ['الدور', p.floor], ['الوحدة', p.unit], ['نوع السكن', p.housingType], ['الرقم الآلي', p.paci], ['العنوان الكامل', p.address]]);
    html += sectionTitle('الوثائق والمركبات', 'folder') + '<div class="card">';
    for (const kind of ['passport', 'driving_license']) {
      const doc = p[R.docKey[kind]]; const d = R.until(doc.expiryDate);
      html += row({ title: R.docTitle[kind], sub: R.isRecorded(doc) ? [doc.number, doc.expiryDate ? `ينتهي\u00A0${doc.expiryDate}` : ''].filter(Boolean).join(' · ') : 'غير مسجل',
        badge: R.shortDays(d), tone: R.tone(d), iconName: docIcon[kind], toneIcon: R.isRecorded(doc) ? R.tone(d) : null, href: `#/doc/${kind}/${p.id}` });
    }
    if (can('vehicles.view')) {
      for (const v of S.vehicles.filter((x) => x.ownerId === p.id)) {
        const d = R.until(v.license.expiryDate);
        html += row({ title: vehicleTitle(v), sub: `رقم اللوحة: ${v.plate}`, badge: R.shortDays(d), tone: R.tone(d), iconName: 'car', toneIcon: R.tone(d), href: `#/vehicle/${v.id}` });
      }
      if (can('vehicles.add')) html += row({ title: 'إضافة مركبة', iconName: 'plus', href: `#/vehicle-form/new?owner=${p.id}`, arrow: false });
    }
    html += '</div>';
    html += info('ملاحظات', 'note', [['', p.notes]]);
    if (can('persons.delete')) html += `<button class="btn danger" data-act="delete-person:${p.id}">${icon('trash')}حذف البطاقة المدنية وكل بيانات صاحبها</button>`;
    return html + '</main>';
  }

  function docPage(kind, id) {
    if (kind === 'civil_card') return personPage(id);
    const p = person(id);
    let html = bar(R.docTitle[kind]) + '<main>';
    if (!p) return html + loadingState() + '</main>';
    const doc = p[R.docKey[kind]];
    const [st, t] = docStatusOf(doc);
    html += `<div class="card hero"><span class="dot big t-${t}">${icon(docIcon[kind])}</span><div class="muted small">${R.docTitle[kind]}</div><div class="name">${esc(p.fullName)}</div>${R.isRecorded(doc) ? chip(st, t) : chip('غير مسجل')}</div>`;
    html += info(`بيانات ${R.docTitle[kind]}`, docIcon[kind], docRows(kind, doc));
    if (can('persons.edit')) html += `<button class="btn" data-go="#/doc-form/${kind}/${p.id}">${icon('edit')}${R.isRecorded(doc) ? 'تعديل' : 'إضافة'} ${R.docTitle[kind]}</button>`;
    html += `<div class="card">${row({ title: 'صفحة البطاقة المدنية', sub: p.civilId, avatar: R.initials(p.fullName), href: `#/person/${p.id}` })}</div>`;
    return html + contactButtons(p.phone) + '</main>';
  }

  // printed report: made when its page opens (report.js), then handed to the iPhone's share sheet, which prints it
  let report = null;  // { id, pages, file, photoFailed, error, sharing }

  function reportPage(id) {
    const p = person(id);
    let html = bar('طباعة التقرير') + '<main>';
    const note = (text) => `<div class="note">${icon('warn')}<span>${esc(text)}</span></div>`;
    if (!can('persons.print')) return html + note('ليست لديك صلاحية طباعة بيانات الأفراد.') + '</main>';
    if (!p) return html + loadingState() + (S.loaded ? '<div class="empty">تعذر العثور على الشخص</div>' : '') + '</main>';
    if (!report || report.id !== p.id) makeReport(p);
    if (report.error) return html + note(`تعذر تجهيز التقرير: ${report.error}`) + '</main>';
    if (!report.file) return html + '<div class="loading"><span class="spinner"></span>جارٍ تجهيز التقرير…</div></main>';
    html += `<button class="btn" data-act="print-report">${icon('print')}طباعة أو مشاركة PDF</button>`;
    html += '<div class="muted small center">في النافذة التي تظهر اختر «طباعة»، أو أرسل الملف بواتساب، أو احفظه في «الملفات».</div>';
    if (report.photoFailed) html += note('تعذر تحميل الصورة الشخصية، فالتقرير بدونها.');
    html += report.pages.map((src) => `<div class="paper" data-act="zoom-paper"><img src="${src}" alt=""></div>`).join('');
    return html + '<div class="muted small center">اضغط على الصفحة لتكبيرها.</div></main>';
  }

  async function makeReport(p) {
    const mine = report = { id: p.id, pages: [], file: null, photoFailed: false, error: '', sharing: 0 };
    try {
      let photo = S.photos.get(p.id), failed = false;
      if (!photo) {
        try { photo = await native('photo', { id: p.id }); } catch (_) { failed = true; }
        if (photo) S.photos.set(p.id, photo);
      }
      const made = await window.PersonReport.make(p, can('vehicles.view') ? S.vehicles.filter((v) => v.ownerId === p.id) : null, photo);
      Object.assign(mine, made, { photoFailed: failed || made.photoFailed });
    } catch (e) { mine.error = String(e && e.message ? e.message : e); }
    if (report === mine) render(true);
  }

  async function shareReport() {
    const mine = report;
    if (!mine || !mine.file || Date.now() - mine.sharing < 3000) return;  // not ready, or a double tap
    const files = [mine.file];
    if (!navigator.canShare || !navigator.canShare({ files })) {
      await alertBox('نافذة الطباعة والمشاركة غير متاحة على هذا الجهاز. قد يكون السبب أن وضع Lockdown Mode مفعّل في إعدادات الآيفون.');
      return;
    }
    mine.sharing = Date.now();
    try {
      await navigator.share({ files });  // the file alone: a title or a text would go along as a second item
    } catch (e) {
      const name = e && e.name, text = String((e && e.message) || e);
      if (name === 'AbortError' && !/reading/i.test(text)) return;  // the sheet was closed
      if (name === 'InvalidStateError') { location.reload(); return; }  // WebKit still counts an earlier sheet as open; a fresh page does not
      await alertBox(name === 'NotAllowedError' ? 'لم تفتح نافذة الطباعة. اضغط الزر مرة ثانية.' : `تعذر فتح نافذة الطباعة: ${text}`);
    } finally { mine.sharing = 0; }
  }

  // person form
  const emptyDoc = () => ({ id: null, number: '', issueDate: null, expiryDate: null, issuingAuthority: '', issuingCountry: '', issuePlace: '', licenseType: '', status: '' });
  const emptyPerson = () => ({ id: 0, civilId: '', firstName: '', secondName: '', thirdName: '', lastName: '', fullName: '', nationality: '', sponsor: '', occupation: '',
    gender: '', birthDate: null, phone: '', email: '', address: '', governorate: '', area: '', block: '', street: '', avenue: '', plot: '', floor: '', unit: '', paci: '',
    bloodType: '', housingType: '', notes: '', civilCard: emptyDoc(), passport: emptyDoc(), drivingLicense: emptyDoc() });
  const clone = (o) => JSON.parse(JSON.stringify(o));

  function startDraft(key, make) {
    if (S.draftKey !== key || !S.draft) { S.draftKey = key; S.draft = make(); }
  }

  function personForm(idText) {
    const id = idText === 'new' ? null : Number(idText);
    startDraft(`person:${idText}`, () => ({ person: id ? clone(person(id) || emptyPerson()) : emptyPerson(), photo: { mode: 'same', data: '' }, passportRead: false, preview: '' }));
    const d = S.draft, p = d.person;
    let html = bar(id ? 'تعديل البطاقة المدنية' : 'إضافة بطاقة مدنية', { left: '<button class="btn-text" data-act="save-person">حفظ</button>' }) + '<main>';
    const pic = d.preview ? `<img class="photo" style="width:80px;height:96px" src="${d.preview}">` : d.photo.mode === 'remove' || !id ? `<span class="avatar huge" style="width:80px;height:80px">${d.photo.mode === 'remove' ? esc(R.initials(p.fullName || p.firstName)) : '+'}</span>` : photoHTML(id, p.fullName, 80);
    if (id) loadPhoto(id);
    html += `<div class="card photo-row">${pic}<div class="acts"><button data-act="scan-person">${icon('camera')}قراءة البطاقة أو الجواز بالكاميرا</button>
      <label>${icon('photo')}اختيار صورة شخصية<input type="file" accept="image/*" data-file="photo" hidden></label>
      ${d.preview || id ? `<button class="rm" data-act="photo-remove">${icon('trash')}إزالة الصورة</button>` : ''}</div></div>`;
    if (d.notes && d.notes.length) html += `<div class="notes">${d.notes.map((n) => `<div class="note">${icon('warn')}<span>${esc(n)}</span></div>`).join('')}</div>`;
    if (d.passportRead) html += sectionTitle('جواز السفر', 'passport') + `<div class="card form-card">${docFields('passport', 'person.passport')}</div>`;
    html += sectionTitle('البيانات الأساسية', 'person') + '<div class="card form-card">' + textField('الرقم المدني *', 'person.civilId', { ltr: true, mode: 'numeric' }) +
      `<div class="pair">${textField('الأول *', 'person.firstName')}${textField('الثاني', 'person.secondName')}</div>` +
      `<div class="pair">${textField('الثالث', 'person.thirdName')}${textField('العائلة', 'person.lastName')}</div>` +
      textField('الاسم الكامل (اختياري)', 'person.fullName') + choiceField('الجنسية', 'person.nationality', 'nationalities') +
      (R.showsSponsor(p.nationality, p.sponsor) ? textField('اسم الكفيل', 'person.sponsor') : '') + textField('المهنة', 'person.occupation') +
      choiceField('الجنس', 'person.gender', 'genders', { free: false }) + dateField('تاريخ الميلاد', 'person.birthDate') +
      choiceField('فصيلة الدم', 'person.bloodType', 'bloodTypes', { free: false }) + '</div>';
    html += sectionTitle('التواصل', 'phone') + '<div class="card form-card">' + textField('الهاتف', 'person.phone', { ltr: true, type: 'tel' }) +
      textField('البريد الإلكتروني', 'person.email', { ltr: true, type: 'email' }) + '</div>';
    html += sectionTitle('البطاقة المدنية', 'card') + `<div class="card form-card">${docFields('civil_card', 'person.civilCard')}</div>`;
    html += sectionTitle('العنوان', 'house') + '<div class="card form-card">' + choiceField('المنطقة', 'person.area', 'kuwaitAreas') +
      choiceField('المحافظة', 'person.governorate', '', { opts: (lists().areasByGovernorate || []).map((g) => g[0]) }) +
      `<div class="pair">${textField('القطعة', 'person.block', { mode: 'numeric' })}${textField('الشارع', 'person.street')}</div>` +
      `<div class="pair">${textField('الجادة', 'person.avenue')}${textField('القسيمة / المنزل', 'person.plot')}</div>` +
      `<div class="pair">${textField('الدور', 'person.floor')}${textField('الوحدة', 'person.unit')}</div>` +
      choiceField('نوع السكن', 'person.housingType', 'housingTypes') + textField('الرقم الآلي للعنوان', 'person.paci', { ltr: true, mode: 'numeric' }) + '</div>';
    html += sectionTitle('ملاحظات', 'note') + `<div class="card form-card">${multiField('ملاحظات', 'person.notes')}</div>`;
    return html + `<button class="btn" data-act="save-person">${icon('check')}حفظ</button></main>`;
  }

  function applyCardScan(r) {
    const d = S.draft, p = d.person;
    const put = (v, k) => { if (v) p[k] = v; };
    ['civilId', 'firstName', 'secondName', 'thirdName', 'lastName', 'fullName', 'nationality', 'sponsor', 'occupation', 'floor', 'unit', 'housingType', 'gender', 'bloodType',
      'block', 'street', 'plot', 'paci'].forEach((k) => put(r[k], k));
    if (r.cardNumber) p.civilCard.number = r.cardNumber;
    if (r.birthDate) p.birthDate = r.birthDate;
    if (r.expiryDate) { p.civilCard.expiryDate = r.expiryDate; p.civilCard.status = R.liveStatus(r.expiryDate, p.civilCard.status); }
    if (r.area) {
      const hit = areaIndex.get(R.areaKey(r.area));
      p.area = hit ? hit[0] : r.area;
      if (hit) p.governorate = hit[1];
    }
    if (r.face) { d.photo = { mode: 'set', data: r.face }; d.preview = r.face; }
    if (r.passport) { p.passport = R.applyPassport(p.passport, r.passport); d.passportRead = true; }
    d.notes = (r.notes || []).concat(r.passport ? r.passport.notes || [] : []);
    flash(r.passport && !r.cardNumber ? 'تمت قراءة الجواز، راجع البيانات قبل الحفظ' : 'تمت قراءة البطاقة، راجع البيانات قبل الحفظ');
  }

  async function savePerson() {
    const d = S.draft;
    const input = clone(d.person);
    const documents = d.passportRead ? ['civil_card', 'passport'] : ['civil_card'];
    const newId = await run(() => native('savePerson', { person: input, documents, photo: d.photo }));
    if (d.photo.mode !== 'same') S.photos.delete(newId);
    S.draft = null; S.draftKey = '';
    flash('تم الحفظ');
    await reload();
    replace(`#/person/${newId}`);
  }

  // document form (passport / driving licence)
  function docForm(kind, idText) {
    const id = Number(idText);
    startDraft(`doc:${kind}:${id}`, () => {
      const p = person(id); const doc = clone(p ? p[R.docKey[kind]] : emptyDoc());
      if (!doc.status) doc.status = 'ساري';
      return { doc, owner: null, notes: [] };
    });
    const p = person(id);
    let html = bar(R.docTitle[kind], { left: '<button class="btn-text" data-act="save-doc">حفظ</button>' }) + '<main>';
    if (p) html += `<div style="font-size:18px;font-weight:700">${esc(p.fullName)}</div>`;
    if (kind === 'passport') html += `<button class="btn secondary" data-act="scan-passport">${icon('camera')}قراءة الجواز بالكاميرا</button>`;
    if (S.draft.notes.length) html += `<div class="notes">${S.draft.notes.map((n) => `<div class="note">${icon('warn')}<span>${esc(n)}</span></div>`).join('')}</div>`;
    html += sectionTitle(R.docTitle[kind], docIcon[kind]) + `<div class="card form-card">${docFields(kind, 'doc')}</div>`;
    return html + `<button class="btn" data-act="save-doc">${icon('check')}حفظ</button></main>`;
  }

  function applyPassportScan(r, id) {
    const pg = r && r.passport; if (!pg) return;
    const d = S.draft;
    d.doc = R.applyPassport(d.doc, pg);
    const notes = (pg.notes || []).slice();
    const owner = clone(person(id) || emptyPerson());
    let changed = false;
    if (!owner.nationality && pg.nationality) { owner.nationality = pg.nationality; changed = true; }
    else if (pg.nationality && R.normalize(owner.nationality) !== R.normalize(pg.nationality)) notes.push(`الجنسية في الجواز «${pg.nationality}» تختلف عن المسجلة «${owner.nationality}»: ما غيّرتها`);
    if (!owner.gender && pg.gender) { owner.gender = pg.gender; changed = true; }
    if (!owner.birthDate && pg.birthDate) { owner.birthDate = pg.birthDate; changed = true; }
    else if (pg.birthDate && owner.birthDate && pg.birthDate !== owner.birthDate) notes.push(`تاريخ الميلاد في الجواز ${pg.birthDate} يختلف عن المسجل ${owner.birthDate}: ما غيّرته`);
    if (changed) { d.owner = owner; notes.push('سيتم أيضاً حفظ البيانات الشخصية الفارغة من الجواز (الجنسية / الجنس / تاريخ الميلاد)'); }
    d.notes = notes;
    flash('تمت قراءة الجواز، راجع البيانات قبل الحفظ');
  }

  async function saveDoc(kind, id) {
    const d = S.draft;
    if (kind === 'passport' && d.owner) {
      const owner = clone(d.owner); owner.passport = clone(d.doc);
      await run(() => native('savePerson', { person: owner, documents: ['passport'], photo: { mode: 'same' } }));
    } else {
      await run(() => native('updateDocument', { personId: id, kind, doc: clone(d.doc) }));
    }
    S.draft = null; S.draftKey = '';
    flash('تم الحفظ');
    await reload();
    history.back();
  }

  // vehicles
  function vehicleTitle(v) { const t = `${v.make} ${v.model}`.trim(); return t || 'مركبة'; }
  const vState = { search: '' };
  function vehiclesPage() {
    const shown = S.vehicles.filter((v) => R.matches(vState.search, v.plate, v.make, v.model, v.chassis, v.license.number, (person(v.ownerId) || {}).fullName || ''));
    const add = can('vehicles.add') ? `<button class="btn-icon" data-go="#/vehicle-form/new">${icon('plus')}</button>` : '';
    let html = bar('رخص المركبات', { left: add }) + '<main>' + `<div class="search">${icon('search')}<input type="search" data-vsearch="1" placeholder="بحث برقم اللوحة أو الشركة أو المالك…" value="${esc(vState.search)}"></div>`;
    html += loadingState() + `<div class="muted small">${shown.length} مركبة</div><div class="card">`;
    html += shown.length ? shown.map((v) => { const d = R.until(v.license.expiryDate); return row({ title: vehicleTitle(v), sub: `${v.plate} · ${(person(v.ownerId) || {}).fullName || ''}`, badge: R.shortDays(d), tone: R.tone(d), iconName: 'car', toneIcon: R.tone(d), href: `#/vehicle/${v.id}` }); }).join('')
      : (S.loaded ? '<div class="empty">لا توجد مركبات</div>' : '');
    return html + '</div></main>';
  }

  function vehiclePage(id) {
    const v = vehicle(id);
    const edit = v && can('vehicles.edit') ? `<button class="btn-text" data-go="#/vehicle-form/${id}">تعديل</button>` : '';
    let html = bar('رخصة المركبة', { left: edit }) + '<main>';
    if (!v) return html + loadingState() + (S.loaded ? '<div class="empty">تعذر العثور على المركبة</div>' : '') + '</main>';
    const l = v.license, d = R.until(l.expiryDate), t = R.tone(d), ins = R.until(v.insuranceExpiry);
    html += `<div class="card hero"><span class="dot big t-${t}">${icon('car')}</span><div class="name">${esc(vehicleTitle(v))}</div><div class="civil">${esc(v.plate)}</div>${l.expiryDate ? chip([R.status(l.expiryDate, l.status), R.daysText(d)].filter(Boolean).join(' · '), t) : ''}</div>`;
    html += info('رخصة المركبة', 'license', [['رقم الرخصة', l.number], ['نوع التسجيل', l.registrationType], ['تاريخ الإصدار', l.issueDate || ''], ['تاريخ الانتهاء', l.expiryDate || ''],
      ['المتبقي', R.daysText(d), d === null ? null : t], ['جهة الإصدار', l.issuingAuthority]]);
    html += info('بيانات المركبة', 'car', [['رقم اللوحة', v.plate], ['الشركة', v.make], ['الطراز', v.model], ['سنة الصنع', v.year], ['اللون', v.color], ['رقم الشاصي', v.chassis],
      ['رقم المحرك', v.engine], ['انتهاء التأمين', v.insuranceExpiry || ''], ['التأمين', R.daysText(ins), ins === null ? null : R.tone(ins)], ['ملاحظات', v.notes]]);
    const o = person(v.ownerId);
    if (o) html += sectionTitle('المالك', 'person') + `<div class="card">${row({ title: o.fullName, sub: `الرقم المدني: ${o.civilId}`, avatar: R.initials(o.fullName), href: `#/person/${o.id}` })}</div>` + contactButtons(o.phone);
    if (can('vehicles.delete')) html += `<button class="btn danger" data-act="delete-vehicle:${v.id}">${icon('trash')}حذف المركبة</button>`;
    return html + '</main>';
  }

  function vehicleForm(idText, query) {
    const id = idText === 'new' ? null : Number(idText);
    startDraft(`vehicle:${idText}:${query.owner || ''}`, () => {
      const v = id ? clone(vehicle(id) || {}) : { id: 0, ownerId: 0, plate: '', make: '', model: '', year: '', color: '', chassis: '', engine: '', insuranceExpiry: null, notes: '',
        license: { id: null, number: '', issueDate: null, expiryDate: null, registrationType: '', issuingAuthority: '', status: '' } };
      if (query.owner && !v.ownerId) v.ownerId = Number(query.owner);
      return { vehicle: v };
    });
    const v = S.draft.vehicle, o = person(v.ownerId);
    const makes = (S.boot.catalog || []).map((m) => m.name);
    const models = ((S.boot.catalog || []).find((m) => m.name === (makeIndex.get(R.normalize(v.make)) || '')) || {}).models || [];
    let html = bar(id ? 'تعديل مركبة' : 'إضافة مركبة', { left: '<button class="btn-text" data-act="save-vehicle">حفظ</button>' }) + '<main>';
    html += sectionTitle('المركبة', 'car') + '<div class="card form-card">' +
      `<div class="field"><label>المالك *</label><button class="pick ${o ? '' : 'empty'}" data-act="pick-owner"><span>${esc(o ? `${o.fullName} · ${o.civilId}` : 'اختر المالك')}</span>${icon('down')}</button></div>` +
      textField('رقم اللوحة *', 'vehicle.plate', { ltr: true }) + choiceField('الشركة المصنعة', 'vehicle.make', '', { opts: makes.length ? makes : lists().vehicleMakes }) +
      choiceField('الطراز', 'vehicle.model', '', { opts: models }) +
      `<div class="pair">${textField('سنة الصنع', 'vehicle.year', { ltr: true, mode: 'numeric' })}${choiceField('اللون', 'vehicle.color', 'vehicleColors')}</div>` +
      textField('رقم الشاصي', 'vehicle.chassis', { ltr: true }) + textField('رقم المحرك', 'vehicle.engine', { ltr: true }) + dateField('انتهاء التأمين', 'vehicle.insuranceExpiry') + '</div>';
    html += sectionTitle('رخصة المركبة', 'license') + '<div class="card form-card">' + textField('رقم الرخصة', 'vehicle.license.number', { ltr: true }) +
      choiceField('نوع التسجيل', 'vehicle.license.registrationType', 'registrationTypes') + dateField('تاريخ الإصدار', 'vehicle.license.issueDate') +
      dateField('تاريخ الانتهاء', 'vehicle.license.expiryDate') + choiceField('جهة الإصدار', 'vehicle.license.issuingAuthority', 'issuingAuthorities') + '</div>';
    html += sectionTitle('ملاحظات', 'note') + `<div class="card form-card">${multiField('ملاحظات', 'vehicle.notes')}</div>`;
    return html + `<button class="btn" data-act="save-vehicle">${icon('check')}حفظ</button></main>`;
  }

  function expiringPage() {
    const base = S.boot.alertDays || 30;
    const days = expState.days < 0 ? base : expState.days;
    const items = R.expiringItems(S, days).filter((i) => R.matches(expState.search, i.ownerName, i.documentNumber, i.documentName));
    let html = bar('الوثائق قريبة الانتهاء') + '<main>' + `<div class="search">${icon('search')}<input type="search" data-esearch="1" placeholder="بحث بالاسم أو رقم الوثيقة…" value="${esc(expState.search)}"></div>`;
    html += `<div class="seg">${[[-1, `${base} يوم`], [7, '٧'], [60, '٦٠'], [90, '٩٠'], [365, 'سنة']].map(([v, t]) => `<button class="${expState.days === v ? 'on' : ''}" data-days="${v}">${t}</button>`).join('')}</div>`;
    html += loadingState() + `<div class="muted small">${items.length} وثيقة منتهية أو تنتهي خلال ${days} يوم</div><div class="card">`;
    html += items.length ? items.map(expiryRow).join('') : (S.loaded ? '<div class="empty">لا توجد وثائق قريبة الانتهاء</div>' : '');
    return html + '</div></main>';
  }
  const expState = { days: -1, search: '' };

  function drawerHTML() {
    const u = S.boot.user;
    let h = `<div class="shade" data-act="drawer-close"></div><nav class="drawer"><div class="head"><span class="dot">${icon('card')}</span><div><div style="font-size:20px;font-weight:700">معلوماتي</div><div class="muted small">${esc(u.fullName)}</div></div></div>`;
    h += row({ title: 'لوحة التحكم', iconName: 'grid', href: '#/', arrow: false });
    for (const m of menuItems()) h += m.href ? row({ title: m.title, iconName: m.icon, href: m.href, arrow: false }) : row({ title: m.title, iconName: m.icon, action: m.act, arrow: false });
    h += row({ title: 'السيرفر', iconName: 'server', action: 'native:server', arrow: false });
    h += row({ title: 'الشاشات القديمة', iconName: 'screens', action: 'use-native', arrow: false });
    h += '<div class="grow"></div>' + row({ title: 'خروج', iconName: 'out', toneIcon: 'bad', action: 'logout', arrow: false });
    h += `<div class="muted small" style="margin-top:6px">معلوماتي · الإصدار ${esc(S.boot.appVersion)} · الصفحات ${esc(S.boot.ui)}</div></nav>`;
    return h;
  }

  page(/^\/?$/, () => home());
  page(/^\/list\/(civil_card|passport|driving_license)$/, (m) => listPage(m[1]));
  page(/^\/person\/(\d+)$/, (m) => personPage(m[1]));
  page(/^\/doc\/(civil_card|passport|driving_license)\/(\d+)$/, (m) => docPage(m[1], m[2]));
  page(/^\/person-form\/(new|\d+)$/, (m) => personForm(m[1]));
  page(/^\/doc-form\/(passport|driving_license|civil_card)\/(\d+)$/, (m) => docForm(m[1], m[2]));
  page(/^\/vehicles$/, () => vehiclesPage());
  page(/^\/vehicle\/(\d+)$/, (m) => vehiclePage(m[1]));
  page(/^\/vehicle-form\/(new|\d+)$/, (m, q) => vehicleForm(m[1], q));
  page(/^\/expiring$/, () => expiringPage());
  page(/^\/report\/(\d+)$/, (m) => reportPage(m[1]));

  function current() {
    const raw = (location.hash || '#/').slice(1);
    const [path, qs] = raw.split('?');
    const query = Object.fromEntries(new URLSearchParams(qs || ''));
    return { path: path || '/', query };
  }

  function render(keepScroll = false) {
    if (!S.boot) return;
    const { path, query } = current();
    if (!/-form\//.test(path)) { S.draft = null; S.draftKey = ''; }
    if (!/^\/report\//.test(path)) report = null;
    const y = window.scrollY;
    let html = null;
    for (const [re, fn] of routes) { const m = path.match(re); if (m) { html = fn(m, query); break; } }
    if (html === null) { replace('#/'); return; }
    $('#app').innerHTML = html + (S.drawer ? drawerHTML() : '');
    window.scrollTo(0, keepScroll ? y : 0);
    const entered = path !== fxSeen.path, arrived = S.loaded && !fxSeen.loaded;
    fxSeen.path = path; fxSeen.loaded = S.loaded;
    try { if (window.FX) window.FX.after($('#app'), { entered, arrived, path }); } catch (_) { /* the effects are extras: the page stays as drawn */ }
  }
  const fxSeen = { path: null, loaded: false };

  const go = (hash) => { S.drawer = false; if (location.hash === hash) render(); else location.hash = hash; };
  const replace = (hash) => { S.drawer = false; if (location.hash === hash) render(); else location.replace(hash); };  // replaceState is refused for file pages

  async function reload() {
    try {
      const snap = await native('snapshot');
      S.persons = snap.persons || []; S.vehicles = snap.vehicles || []; S.loaded = true; S.loadError = '';
    } catch (e) { S.loaded = true; S.loadError = e.message || String(e); }
  }

  // ---------- events ----------
  document.addEventListener('click', async (e) => {
    const goEl = e.target.closest('[data-go]');
    if (goEl) { go(goEl.dataset.go); return; }
    const filter = e.target.closest('[data-filter]');
    if (filter) { listState.filter = Number(filter.dataset.filter); render(true); return; }
    const daysEl = e.target.closest('[data-days]');
    if (daysEl) { expState.days = Number(daysEl.dataset.days); render(true); return; }
    const pick = e.target.closest('[data-choice]');
    if (pick) {
      const path = pick.dataset.choice;
      const opts = pick.dataset.opts ? JSON.parse(pick.dataset.opts) : (lists()[pick.dataset.list] || []);
      const v = await choose(pick.dataset.label, opts, get(path) || '', pick.dataset.free === '1');
      if (v === null) return;
      if (path === 'person.area' && v) {
        const hit = areaIndex.get(R.areaKey(v));
        set(path, hit ? hit[0] : v);
        if (hit) set('person.governorate', hit[1]);
      } else if (path === 'vehicle.make' && v) {
        set(path, makeIndex.get(R.normalize(v)) || v);
      } else set(path, v);
      render(true);
      return;
    }
    const act = e.target.closest('[data-act]');
    if (!act) return;
    const a = act.dataset.act;
    const { path } = current();
    try {
      if (a === 'back') { S.draft = null; S.draftKey = ''; if (history.length > 1) history.back(); else go('#/'); }
      else if (a === 'drawer') { S.drawer = true; render(true); }
      else if (a === 'drawer-close') { S.drawer = false; render(true); }
      else if (a === 'reload') { S.loaded = false; render(true); await reload(); render(true); }
      else if (a.startsWith('native:')) { S.drawer = false; render(true); await native('openNative', { screen: a.slice(7) }); }
      else if (a === 'use-native') {
        const ok = await dialog('الرجوع للشاشات القديمة؟', 'تقدر ترجع للصفحات الجديدة من القائمة الجانبية في الشاشات القديمة.', [{ title: 'نعم', value: true }, { title: 'إلغاء', kind: 'secondary', value: false }]);
        if (ok) await native('useNative');
      }
      else if (a === 'logout') await native('logout');
      else if (a === 'print-report') await shareReport();
      else if (a === 'zoom-paper') act.classList.toggle('zoom');
      else if (a.startsWith('tel:')) await native('openURL', { url: `tel:+${a.slice(4)}` });
      else if (a.startsWith('wa:')) await native('openURL', { url: `https://wa.me/${a.slice(3)}` });
      else if (a.startsWith('delete-person:')) {
        const id = Number(a.split(':')[1]);
        if (S.vehicles.some((v) => v.ownerId === id)) { await alertBox('احذف مركبات هذا الشخص أولاً، أو انقلها لمالك آخر.'); return; }
        const ok = await dialog('حذف هذه البطاقة المدنية وكل بيانات صاحبها ووثائقه؟', 'لا يمكن التراجع عن الحذف.', [{ title: 'حذف نهائياً', kind: 'danger', value: true }, { title: 'إلغاء', kind: 'secondary', value: false }]);
        if (!ok) return;
        await run(() => native('deletePerson', { id }));
        flash('تم الحذف'); await reload(); replace('#/list/civil_card');
      } else if (a.startsWith('delete-vehicle:')) {
        const id = Number(a.split(':')[1]);
        const ok = await dialog('حذف هذه المركبة ورخصتها؟', '', [{ title: 'حذف نهائياً', kind: 'danger', value: true }, { title: 'إلغاء', kind: 'secondary', value: false }]);
        if (!ok) return;
        await run(() => native('deleteVehicle', { id }));
        flash('تم الحذف'); await reload(); replace('#/vehicles');
      } else if (a === 'save-person') await savePerson();
      else if (a === 'save-doc') { const m = path.match(/^\/doc-form\/(\w+)\/(\d+)$/); await saveDoc(m[1], Number(m[2])); }
      else if (a === 'save-vehicle') {
        const input = clone(S.draft.vehicle);
        await run(() => native('saveVehicle', { vehicle: input }));
        S.draft = null; S.draftKey = ''; flash('تم الحفظ'); await reload(); history.back();
      } else if (a === 'scan-person') {
        const r = await native('scan', { passport: false });
        if (r) { applyCardScan(r); render(true); }
      } else if (a === 'scan-passport') {
        const m = path.match(/^\/doc-form\/(\w+)\/(\d+)$/);
        const r = await native('scan', { passport: true });
        if (r) { applyPassportScan(r, Number(m[2])); render(true); }
      } else if (a === 'photo-remove') { S.draft.photo = { mode: 'remove', data: '' }; S.draft.preview = ''; render(true); }
      else if (a === 'pick-owner') {
        const names = S.persons.map((p) => `${p.fullName} · ${p.civilId}`);
        const v = await choose('المالك', names, '', false);
        if (v) { const i = names.indexOf(v); if (i >= 0) { S.draft.vehicle.ownerId = S.persons[i].id; render(true); } }
      }
    } catch (err) {
      if (!$('.dialog')) alertBox(String(err && err.message ? err.message : err));
    }
  });

  document.addEventListener('input', (e) => {
    const el = e.target;
    if (el.dataset.search) { listState.search = el.value; refocus('[data-search]'); return; }
    if (el.dataset.vsearch) { vState.search = el.value; refocus('[data-vsearch]'); return; }
    if (el.dataset.esearch) { expState.search = el.value; refocus('[data-esearch]'); return; }
    if (el.dataset.path && S.draft) {
      const value = el.dataset.date ? (el.value || null) : el.value;
      set(el.dataset.path, value);
      if (/\.expiryDate$/.test(el.dataset.path) && /^(person\.(civilCard|passport)|doc)$/.test(el.dataset.path.replace(/\.expiryDate$/, ''))) {
        const base = el.dataset.path.replace(/\.expiryDate$/, '');
        set(`${base}.status`, R.liveStatus(value, get(`${base}.status`) || ''));
        render(true);
      }
    }
  });
  document.addEventListener('change', (e) => {
    const el = e.target;
    if (el.dataset.file === 'photo' && el.files && el.files[0]) {
      const reader = new FileReader();
      reader.onload = () => { S.draft.photo = { mode: 'set', data: reader.result }; S.draft.preview = reader.result; render(true); };
      reader.readAsDataURL(el.files[0]);
    }
  });
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Enter' && e.target.type === 'search') e.target.blur();
  });

  /** Search boxes filter as you type: redraw the page and put the cursor back in the box. */
  function refocus(selector) {
    render(true);
    const input = $(selector);
    if (input) { input.focus(); const n = input.value.length; try { input.setSelectionRange(n, n); } catch (_) {} }
  }

  window.addEventListener('hashchange', () => { S.drawer = false; render(); });

  /** The app asks this before replacing the pages with a newer download: not while a form or a report is open. */
  window.maalomatiIdle = () => !/-form\/|^\/report\//.test(current().path) && !$('.sheet') && !$('.dialog');

  async function start() {
    try {
      S.boot = await native('boot');
      areaIndex = R.makeAreaIndex(S.boot.lists || {});
      makeIndex = R.makeMakeIndex(S.boot.catalog || []);
      window.maalomatiReady = true;
      render();
      await reload();
      render(true);
    } catch (e) {
      window.maalomatiError = 'boot: ' + (e && e.message ? e.message : e);
      $('#app').innerHTML = `<main style="padding-top:80px"><div class="note">${icon('warn')}<span>${esc(e.message || e)}</span></div></main>`;
    }
  }
  window.__maalomati = { S, render, go, applyCardScan, applyPassportScan, start };
  start();
})();
