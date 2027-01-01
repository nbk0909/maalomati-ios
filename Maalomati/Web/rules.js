// معلوماتي — rules shared by the pages (ported from Models.swift / Store.swift). No network, no storage.
(function (root) {
  'use strict';
  const pad = (n) => String(n).padStart(2, '0');

  function todayISO() {
    const d = new Date();
    return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
  }

  function parseISO(iso) {
    if (!iso || iso.length < 10) return null;
    const [y, m, d] = iso.slice(0, 10).split('-').map(Number);
    if (!y || !m || !d) return null;
    return Date.UTC(y, m - 1, d);
  }

  /** Days from today to the date (negative when it has passed), or null. */
  function until(iso) {
    const t = parseISO(iso);
    const now = parseISO(todayISO());
    if (t === null || now === null) return null;
    return Math.round((t - now) / 86400000);
  }

  function addDays(iso, days) {
    const t = parseISO(iso);
    const d = new Date(t + days * 86400000);
    return `${d.getUTCFullYear()}-${pad(d.getUTCMonth() + 1)}-${pad(d.getUTCDate())}`;
  }

  // ---------- how a date looks, everywhere in the pages and in the report ----------
  const DATE = 'yyyy-mm-dd';
  const validDate = (iso) => { const t = parseISO(iso); return t !== null && new Date(t).toISOString().slice(0, 10) === iso; };
  const showDate = (iso) => (iso && iso.length >= 10 ? DATE.replace('yyyy', iso.slice(0, 4)).replace('mm', iso.slice(5, 7)).replace('dd', iso.slice(8, 10)) : '');
  /** Every ISO date inside a text goes through f. */
  const eachDate = (text, f) => (text.length < 10 ? text
    : text.replace(/(^|[^\w./-])(\d{4}-\d\d-\d\d)(?![\w/-])/g, (all, before, iso) => (validDate(iso) ? before + f(iso) : all)));
  /** For text that is drawn, not laid out: the marks keep a date's order after an Arabic word (without them 2027-01-30 shows as 30-01-2027). */
  const markDates = (text) => eachDate(text, (iso) => `\u200E${showDate(iso)}\u200F`);

  const closedStatuses = ['مفقود', 'ملغي'];

  function status(expiry, current) {
    const s = (current || '').trim();
    if (closedStatuses.includes(s)) return s;
    if (!expiry) return s || 'ساري';
    return expiry < todayISO() ? 'منتهي' : 'ساري';
  }

  function liveStatus(expiry, current) {
    if (closedStatuses.includes(current) || !expiry) return current;
    return expiry < todayISO() ? 'منتهي' : 'ساري';
  }

  function normalize(text) {
    const map = { 'أ': 'ا', 'إ': 'ا', 'آ': 'ا', 'ٱ': 'ا', 'ة': 'ه', 'ى': 'ي', 'ؤ': 'و', 'ئ': 'ي', 'ـ': '' };
    let out = '';
    for (const ch of String(text || '').trim().toLowerCase()) {
      const m = ch in map ? map[ch] : ch;
      for (const c of m) if (/[\p{L}\p{N}]/u.test(c)) out += c;
    }
    return out;
  }

  function isKuwaiti(nationality) {
    const key = normalize(nationality);
    return key.startsWith('كويت') || key === 'الكويت';
  }

  function needsSponsor(nationality) {
    const key = normalize(nationality);
    return key !== '' && !key.startsWith('كويت') && key !== 'الكويت';
  }

  function showsSponsor(nationality, sponsor) {
    return !isKuwaiti(nationality) && (needsSponsor(nationality) || (sponsor || '').trim() !== '');
  }

  function matches(term, ...values) {
    const t = (term || '').trim().toLowerCase();
    if (!t) return true;
    return values.some((v) => String(v || '').toLowerCase().includes(t));
  }

  function phoneDigits(phone) {
    let d = String(phone || '').replace(/[^0-9]/g, '');
    if (d.startsWith('00')) d = d.slice(2);
    if (d.length === 8) d = '965' + d;
    return d;
  }

  function initials(name) {
    const words = String(name || '').split(' ').filter(Boolean);
    if (!words.length) return '؟';
    let last = words.length > 1 ? words[words.length - 1] : '';
    if (last.startsWith('ال') && last.length > 3) last = last.slice(2);
    return [...words[0]][0] + (last ? [...last][0] : '');
  }

  function daysText(days) {
    if (days === null || days === undefined) return '';
    if (days < 0) return `منتهي منذ ${-days} يوم`;
    if (days === 0) return 'ينتهي اليوم';
    return `باقي ${days} يوم`;
  }

  function shortDays(days) {
    if (days === null || days === undefined) return '';
    if (days < 0) return 'منتهي';
    if (days === 0) return 'اليوم';
    return days <= 10 ? `${days} أيام` : `${days} يوم`;
  }

  /** 'ok' | 'warn' | 'bad' | 'none' — the colour of a badge. */
  function tone(days) {
    if (days === null || days === undefined) return 'none';
    if (days < 0) return 'bad';
    if (days === 0) return 'warn';
    return 'ok';
  }

  function fullName(explicit, parts) {
    const t = (explicit || '').trim();
    if (t) return t;
    return parts.map((p) => (p || '').trim()).filter(Boolean).join(' ');
  }

  function isRecorded(doc) { return !!(doc && ((doc.number || '') !== '' || doc.expiryDate)); }

  const docTitle = { civil_card: 'البطاقة المدنية', passport: 'جواز السفر', driving_license: 'رخصة القيادة' };
  const docList = { civil_card: 'البطاقات المدنية', passport: 'الجوازات', driving_license: 'رخص القيادة' };
  const docNumber = { civil_card: 'الرقم المسلسل', passport: 'رقم الجواز', driving_license: 'رقم الرخصة' };
  const docKey = { civil_card: 'civilCard', passport: 'passport', driving_license: 'drivingLicense' };

  function expiringItems(snapshot, days) {
    const limit = addDays(todayISO(), days);
    const items = [];
    const add = (entity, id, owner, phone, name, number, expiry) => {
      if (!expiry || expiry > limit) return;
      items.push({ entity, entityId: id, ownerName: owner, ownerPhone: phone, documentName: name, documentNumber: number,
        expiryDate: expiry, daysRemaining: until(expiry), id: `${entity}-${id}` });
    };
    const persons = new Map(snapshot.persons.map((p) => [p.id, p]));
    for (const p of snapshot.persons) {
      add('civil_card', p.id, p.fullName, p.phone, 'البطاقة المدنية', p.civilCard.number, p.civilCard.expiryDate);
      add('passport', p.id, p.fullName, p.phone, 'جواز السفر', p.passport.number, p.passport.expiryDate);
      add('driving_license', p.id, p.fullName, p.phone, 'رخصة القيادة', p.drivingLicense.number, p.drivingLicense.expiryDate);
    }
    for (const v of snapshot.vehicles) {
      const o = persons.get(v.ownerId);
      add('vehicle_license', v.id, o ? o.fullName : '', o ? o.phone : '', 'رخصة المركبة', v.license.number || v.plate, v.license.expiryDate);
    }
    return items.sort((a, b) => (a.expiryDate + a.ownerName).localeCompare(b.expiryDate + b.ownerName));
  }

  // areas and vehicle makes (Catalog in Models.swift)
  function areaKey(text) {
    let key = normalize(text);
    for (const prefix of ['ضاحيه', 'مدينه']) {
      if (key.startsWith(prefix) && key.length > prefix.length + 2) key = key.slice(prefix.length);
    }
    return key;
  }

  function makeAreaIndex(lists) {
    const index = new Map();
    for (const [gov, areas] of lists.areasByGovernorate || []) {
      for (const area of areas) if (!index.has(areaKey(area))) index.set(areaKey(area), [area, gov]);
    }
    for (const [alias, area] of Object.entries(lists.areaAliases || {})) {
      const target = index.get(areaKey(area));
      if (target && !index.has(areaKey(alias))) index.set(areaKey(alias), target);
    }
    return index;
  }

  function makeMakeIndex(catalog) {
    const index = new Map();
    for (const item of catalog || []) {
      for (const k of [item.name, ...(item.aliases || [])]) if (!index.has(normalize(k))) index.set(normalize(k), item.name);
    }
    return index;
  }

  /** Passport fields from a reading; fields not read keep their value. */
  function applyPassport(doc, p) {
    const out = Object.assign({}, doc);
    if (p.number) out.number = p.number;
    if (p.issueDate) out.issueDate = p.issueDate;
    if (p.expiryDate) {
      out.expiryDate = p.expiryDate;
      out.status = liveStatus(p.expiryDate, out.status || 'ساري');
    }
    if (p.issuingCountry) out.issuingCountry = p.issuingCountry;
    if (p.issuePlace) out.issuePlace = p.issuePlace;
    return out;
  }

  const R = { todayISO, until, addDays, status, liveStatus, normalize, isKuwaiti, needsSponsor, showsSponsor, matches,
    phoneDigits, initials, daysText, shortDays, tone, fullName, isRecorded, docTitle, docList, docNumber, docKey,
    expiringItems, areaKey, makeAreaIndex, makeMakeIndex, applyPassport, closedStatuses,
    DATE, showDate, eachDate, markDates };
  root.R = R;
  if (typeof module !== 'undefined') module.exports = R;
})(typeof window !== 'undefined' ? window : globalThis);
