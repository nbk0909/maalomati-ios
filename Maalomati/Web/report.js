// معلوماتي — the printed report of one person: A4 pages drawn on the phone and a PDF made around them.
// No network and no library: the pages are not allowed to reach the internet.
(function (root) {
  'use strict';
  const R = root.R;

  // ---------- what the report says ----------
  const ARABIC = /[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]/;
  const LRM = '\u200E';  // keeps numbers and Latin text in order inside an Arabic line
  const RLM = '\u200F';  // after an Arabic text: WebKit draws a line that ends in a vowel mark (فنياً) too high without it
  const dmy = (iso) => (iso && iso.length >= 10 ? `${iso.slice(8, 10)}/${iso.slice(5, 7)}/${iso.slice(0, 4)}` : '');
  const joined = (list, sep) => [...new Set(list.map((s) => String(s || '').trim()).filter(Boolean))].join(sep);
  const inline = (s) => (ARABIC.test(s) ? s : LRM + s + LRM);

  /** Whether a document is valid, in words and a colour. Nothing is called valid without an expiry date. */
  function validity(doc, recorded) {
    const status = (doc.status || '').trim();
    if (R.closedStatuses.includes(status)) return { lines: [status], tone: 'bad' };
    if (!recorded) return { lines: ['غير مسجل'], tone: 'none' };
    const days = R.until(doc.expiryDate);
    if (days === null) return { lines: ['بدون تاريخ انتهاء'], tone: 'none' };
    return { lines: days > 0 ? ['ساري', R.daysText(days)] : [R.daysText(days)], tone: R.tone(days) };
  }

  /** Everything the report prints, as plain data. vehicles: null when the user may not see vehicles. */
  function content(p, vehicles, now) {
    const pad = (n) => String(n).padStart(2, '0');
    const card = p.civilCard, passport = p.passport, licence = p.drivingLicense;
    const personal = [['الجنسية', p.nationality], ['الجنس', p.gender], ['تاريخ الميلاد', dmy(p.birthDate)],
      ['فصيلة الدم', p.bloodType], ['الهاتف', p.phone], ['المهنة', p.occupation]];
    if (R.showsSponsor(p.nationality, p.sponsor)) personal.push(['اسم الكفيل', p.sponsor, 3]);
    personal.push(['البريد', p.email, 3]);
    return {
      name: p.fullName, civilId: p.civilId, card: validity(card, true),
      printed: `${pad(now.getDate())}/${pad(now.getMonth() + 1)}/${now.getFullYear()}`, time: `${pad(now.getHours())}:${pad(now.getMinutes())}`,
      personal,
      address: [['المحافظة', p.governorate], ['المنطقة', p.area], ['القطعة', p.block], ['الشارع', p.street], ['الجادة', p.avenue], ['القسيمة', p.plot],
        ['الدور', p.floor], ['الوحدة', p.unit], ['نوع السكن', p.housingType], ['الرقم الآلي', p.paci], ['العنوان الكامل', p.address, 2]],
      documents: [
        { title: 'البطاقة المدنية', number: p.civilId, under: `المسلسل: ${card.number ? inline(card.number) : '—'}`, issued: dmy(card.issueDate), expires: dmy(card.expiryDate),
          state: validity(card, true), place: card.issuingAuthority },
        { title: 'جواز السفر', number: passport.number, issued: dmy(passport.issueDate), expires: dmy(passport.expiryDate),
          state: validity(passport, R.isRecorded(passport)), place: joined([passport.issuingCountry, passport.issuePlace], ' / ') },
        { title: 'رخصة القيادة', kind: licence.licenseType, number: licence.number, issued: dmy(licence.issueDate), expires: dmy(licence.expiryDate),
          state: validity(licence, R.isRecorded(licence)), place: licence.issuingAuthority },
      ],
      vehicles: vehicles && vehicles.map((v) => {
        const l = v.license, insured = R.until(v.insuranceExpiry);
        const more = [['الشاصي', v.chassis], ['المحرك', v.engine], ['جهة الإصدار', l.issuingAuthority], ['تاريخ الإصدار', dmy(l.issueDate)], ['ملاحظات', v.notes]];
        return { title: joined([`${v.make} ${v.model}`], '') || 'مركبة', under: joined([v.year, v.color], ' · '), plate: v.plate, number: l.number, kind: l.registrationType,
          expires: dmy(l.expiryDate), state: validity(l, !!(l.number || l.expiryDate)), insurance: dmy(v.insuranceExpiry),
          insuranceState: insured === null ? null : { lines: [R.daysText(insured)], tone: R.tone(insured) },
          more: more.filter((m) => String(m[1] || '').trim()).map(([k, t]) => `${k}: ${inline(String(t).trim())}`).join('  ·  ') };
      }),
      notes: String(p.notes || '').trim(),
    };
  }

  // ---------- A4 pages, 300 dots per inch ----------
  const W = 2480, H = 3508, PT = 300 / 72;
  const mm = (n) => Math.round(n * W / 210);
  const LEFT = mm(13), RIGHT = W - mm(13), WIDTH = RIGHT - LEFT, TOP = mm(12), BOTTOM = H - mm(18), PAD = mm(1.8);
  const FONT = '-apple-system, "SF Arabic", "Geeza Pro", system-ui, sans-serif';
  const INK = '#111827', MUTED = '#5A6374', LINE = '#C5CDDA', SOFT = '#F3F6FA', ACCENT = '#1D4FB8', ACCENT_SOFT = '#E6EEFC';
  const TONE = { ok: '#15803D', warn: '#B45309', bad: '#B91C1C', none: MUTED };
  const style = (size, weight, color) => ({ size: Math.round(size * PT), line: Math.round(size * PT * 1.5), font: `${weight} ${Math.round(size * PT)}px ${FONT}`, color });
  const S = { title: style(17, 700, ACCENT), name: style(17, 700, INK), civil: style(15, 700, INK), section: style(12, 700, ACCENT), head: style(9.5, 700, ACCENT),
    label: style(9.5, 500, MUTED), value: style(10.5, 600, INK), small: style(8.5, 500, MUTED), initials: style(30, 700, ACCENT) };
  const tone = (t, size = 10) => style(size, 700, TONE[t]);

  /** Lays the content out and returns, for each page, the list of things to draw on ctx. */
  function layout(ctx, c, photo) {
    const pages = [];
    let ops = null, y = 0;

    const box = (x, top, w, h, color) => ops.push(() => { ctx.fillStyle = color; ctx.fillRect(x, top, w, h); });
    const across = (top, color = LINE, thick = 3) => box(LEFT, top, WIDTH, thick, color);
    const write = (text, x, base, s, align = 'right') => ops.push(() => {
      ctx.font = s.font; ctx.fillStyle = s.color; ctx.textBaseline = 'alphabetic';
      const arabic = ARABIC.test(text);
      ctx.direction = arabic ? 'rtl' : 'ltr'; ctx.textAlign = align;
      ctx.fillText(arabic ? text + RLM : text, x, base);
    });
    const widthOf = (text, s) => { ctx.font = s.font; return ctx.measureText(text).width; };

    /** The lines a text needs in the given width; a word longer than the line (an e-mail, a chassis number) is cut. */
    function wrap(text, s, width) {
      const out = [];
      for (const paragraph of String(text).split(/\r?\n/)) {
        let line = '';
        for (let word of paragraph.split(/\s+/).filter(Boolean)) {
          if (widthOf(line ? `${line} ${word}` : word, s) <= width) { line = line ? `${line} ${word}` : word; continue; }
          if (line) out.push(line);
          while (widthOf(word, s) > width) {
            const letters = [...word]; let n = letters.length - 1;
            while (n > 1 && widthOf(letters.slice(0, n).join(''), s) > width) n--;
            if (n < 1) break;
            out.push(letters.slice(0, n).join('')); word = letters.slice(n).join('');
          }
          line = word;
        }
        out.push(line);
      }
      return out;
    }

    /** A table row. cells (right to left): { w, fill, lines: [[text, style], …] }. open: without lines above and below. */
    function row(cells, { open = false } = {}) {
      const padY = mm(0.9);
      const laid = cells.map((cell) => {
        const lines = cell.lines.flatMap(([text, s]) => wrap(text, s, cell.w - 2 * PAD).map((t) => [t, s]));
        return { w: cell.w, fill: cell.fill, lines, h: lines.reduce((sum, l) => sum + l[1].line, 0) };
      });
      const h = open ? laid[0].h : Math.max(mm(7), ...laid.map((l) => l.h + 2 * padY));
      return { h, draw(top) {
        let x = RIGHT;
        for (const l of laid) { if (l.fill) box(x - l.w, top, l.w, h, l.fill); x -= l.w; }
        if (!open) { across(top); across(top + h); }
        x = RIGHT; box(x - 3, top, 3, h + 3, LINE);
        for (const l of laid) {
          let base = top + (h - l.h) / 2;
          for (const [text, s] of l.lines) { write(text, x - PAD, base + s.line * 0.71, s); base += s.line; }
          x -= l.w; box(x, top, 3, h + 3, LINE);
        }
      } };
    }

    /** Label and value pairs, three to a row: [label, value, how many of the three places it takes]. */
    function grid(fields) {
      const rows = [], label = Math.ceil(Math.max(...fields.map((f) => widthOf(f[0], S.label)))) + 2 * PAD + 2, edge = (n) => Math.round(WIDTH * n / 3);
      let list = [], used = 0;
      const flush = () => { if (list.length) { list[list.length - 1].span += 3 - used; rows.push(list); } list = []; used = 0; };
      for (const [name, value, span = 1] of fields) {
        if (used + span > 3) flush();
        list.push({ name, value: String(value || '').trim(), span }); used += span;
      }
      flush();
      return rows.map((items) => {
        let at = 0;
        return row(items.flatMap((f) => {
          const w = edge(at + f.span) - edge(at); at += f.span;
          return [{ w: label, fill: SOFT, lines: [[f.name, S.label]] }, { w: w - label, lines: [f.value ? [f.value, S.value] : ['—', S.label]] }];
        }));
      });
    }

    /** A table whose columns are as wide as their text needs. titles: a leading «=» keeps every line of the column whole. */
    function table(titles, items) {
      const sum = (list) => list.reduce((a, b) => a + b, 0), longest = (list) => Math.max(...list) + 2 * PAD + 4;
      const names = titles.map((t) => t.replace('=', ''));
      const full = names.map((t, i) => longest([widthOf(t, S.head), ...items.flatMap((c) => c[i].map(([x, s]) => widthOf(x, s)))]));
      const least = names.map((t, i) => (titles[i].startsWith('=') ? full[i]
        : longest([...t.split(' ').map((x) => widthOf(x, S.head)), ...items.flatMap((c) => c[i].flatMap(([x, s]) => String(x).split(/\s+/).map((one) => widthOf(one, s))))])));
      const spare = WIDTH - sum(full), over = WIDTH - sum(least), give = sum(full) - sum(least);
      const w = full.map((f, i) => Math.floor(spare >= 0 ? f + spare * f / sum(full) : over >= 0 ? least[i] + (give ? over * (f - least[i]) / give : 0) : WIDTH * least[i] / sum(least)));
      w[0] += WIDTH - sum(w);
      const cells = (list, fill) => list.map((lines, i) => ({ w: w[i], fill, lines }));
      return { head: row(cells(names.map((t) => [[t, S.head]]), ACCENT_SOFT)), rows: items.map((i) => row(cells(i))) };
    }
    const value = (text, under) => [[text || '—', text ? S.value : S.label], ...(under ? [[under, S.small]] : [])];
    const stateLines = (state) => state.lines.map((t, i) => [t, tone(state.tone, i ? 8.5 : 10)]);

    function newPage() {
      ops = []; pages.push(ops); y = TOP;
      if (pages.length > 1) {
        write(`تقرير البطاقة المدنية · ${c.name}`, RIGHT, y + mm(4), S.label);
        write(c.civilId, LEFT, y + mm(4), S.label, 'left');
        across(y + mm(6.5), ACCENT, 5); y += mm(11);
        return;
      }
      write('تقرير البطاقة المدنية', RIGHT, y + mm(6), S.title);
      const label = 'تاريخ الطباعة:', stamp = `${c.printed}   ${c.time}`;
      write(stamp, LEFT, y + mm(6), S.label, 'left'); write(label, LEFT + widthOf(stamp, S.label) + mm(2), y + mm(6), S.label, 'left');
      across(y + mm(10), ACCENT, 6); y += mm(14.5);

      const pw = mm(27), ph = mm(33);
      if (photo) {
        const top = y, scale = Math.max(pw / photo.naturalWidth, ph / photo.naturalHeight), sw = pw / scale, sh = ph / scale;
        ops.push(() => { ctx.imageSmoothingQuality = 'high'; ctx.drawImage(photo, (photo.naturalWidth - sw) / 2, (photo.naturalHeight - sh) / 2, sw, sh, RIGHT - pw, top, pw, ph); });
      } else {
        box(RIGHT - pw, y, pw, ph, ACCENT_SOFT); write(R.initials(c.name), RIGHT - pw / 2, y + ph / 2 + mm(3.5), S.initials, 'center');
      }
      for (const [x, top, w, h] of [[RIGHT - pw, y, pw, 3], [RIGHT - pw, y + ph - 3, pw, 3], [RIGHT - pw, y, 3, ph], [RIGHT - 3, y, 3, ph]]) box(x, top, w, h, LINE);

      const x = RIGHT - pw - mm(5), names = wrap(c.name, S.name, x - LEFT);
      const state = c.card.lines.join(' · '), number = 'الرقم المدني';
      const text = names.length * S.name.line + S.civil.line + S.value.line + mm(1), tall = Math.max(ph, text);
      let base = y + (tall - text) / 2;
      for (const n of names) { write(n, x, base + S.name.line * 0.71, S.name); base += S.name.line; }
      write(number, x, base + S.civil.line * 0.71, S.label); write(c.civilId, x - widthOf(number, S.label) - mm(3), base + S.civil.line * 0.71, S.civil); base += S.civil.line + mm(1);
      write(`البطاقة المدنية: ${state}`, x, base + S.value.line * 0.71, tone(c.card.tone, 10.5));
      y += tall + mm(4.5);
    }

    /** head: a row repeated on every page. margin: space inside the frame above and below rows without lines. */
    function section(title, rows, { head = null, margin = 0 } = {}) {
      const sides = () => { box(RIGHT - 3, y, 3, margin, LINE); box(LEFT, y, 3, margin, LINE); y += margin; };
      const start = (again) => {
        write(again ? `${title} (تابع)` : title, RIGHT, y + mm(4.7), S.section); y += mm(7);
        if (head) { head.draw(y); y += head.h; } else across(y);
        sides();
      };
      const end = () => { sides(); across(y); };
      if (y + mm(7) + (head ? head.h : 0) + rows[0].h + 2 * margin > BOTTOM) newPage();
      start(false);
      for (const r of rows) {
        if (y + r.h + margin > BOTTOM) { end(); newPage(); start(true); }
        r.draw(y); y += r.h;
      }
      end(); y += mm(3.6);
    }

    newPage();
    section('البيانات الشخصية', grid(c.personal));
    section('العنوان', grid(c.address));
    const docs = table(['=الوثيقة', '=الرقم', '=تاريخ الإصدار', '=تاريخ الانتهاء', '=الحالة', 'جهة الإصدار'],
      c.documents.map((d) => [value(d.title, d.kind), value(d.number, d.under), value(d.issued), value(d.expires), stateLines(d.state), value(d.place)]));
    section('الوثائق', docs.rows, { head: docs.head });
    if (c.vehicles && c.vehicles.length) {
      const cars = table(['المركبة', '=رقم اللوحة', 'رقم الرخصة', '=انتهاء الرخصة', '=الحالة', '=انتهاء التأمين'],
        c.vehicles.map((v) => [value(v.title, v.under), value(v.plate), value(v.number, v.kind), value(v.expires), stateLines(v.state),
          v.insurance ? [[v.insurance, S.value], ...v.insuranceState.lines.map((t) => [t, tone(v.insuranceState.tone, 8.5)])] : value('')]));
      const rows = cars.rows.map((r, i) => {  // the vehicle's other details stay with its row
        const more = c.vehicles[i].more && row([{ w: WIDTH, fill: SOFT, lines: [[c.vehicles[i].more, S.small]] }]);
        return more ? { h: r.h + more.h, draw(top) { r.draw(top); more.draw(top + r.h); } } : r;
      });
      section(`المركبات (${c.vehicles.length})`, rows, { head: cars.head });
    } else if (c.vehicles) section('المركبات', [row([{ w: WIDTH, lines: [['لا توجد مركبات مسجلة', S.label]] }])]);
    if (c.notes) section('ملاحظات', wrap(c.notes, S.value, WIDTH - 2 * PAD).map((t) => row([{ w: WIDTH, lines: [[t, S.value]] }], { open: true })), { margin: mm(1) });

    pages.forEach((page, i) => {
      ops = page;
      across(H - mm(14)); write('معلوماتي', RIGHT, H - mm(9.5), S.small); write(`صفحة ${i + 1} من ${pages.length}`, LEFT, H - mm(9.5), S.small, 'left');
    });
    return pages;
  }

  // ---------- the PDF: one JPEG on each A4 page ----------
  function pdf(images, title, now) {
    const parts = [], offsets = []; let at = 0;
    const add = (piece) => {
      let bytes = piece;
      if (typeof piece === 'string') { bytes = new Uint8Array(piece.length); for (let i = 0; i < piece.length; i++) bytes[i] = piece.charCodeAt(i); }
      parts.push(bytes); at += bytes.length;
    };
    const object = (body, stream) => {
      offsets.push(at);
      add(`${offsets.length} 0 obj\n${body}\n`);
      if (stream) { add('stream\n'); add(stream); add('\nendstream\n'); }
      add('endobj\n');
    };
    const pad = (n) => String(n).padStart(2, '0');
    const offset = -now.getTimezoneOffset(), zone = `${offset < 0 ? '-' : '+'}${pad(Math.floor(Math.abs(offset) / 60))}'${pad(Math.abs(offset) % 60)}'`;
    const made = `D:${now.getFullYear()}${pad(now.getMonth() + 1)}${pad(now.getDate())}${pad(now.getHours())}${pad(now.getMinutes())}${pad(now.getSeconds())}${zone}`;
    const hex = (text) => `<FEFF${Array.from({ length: text.length }, (_, i) => text.charCodeAt(i).toString(16).toUpperCase().padStart(4, '0')).join('')}>`;

    add('%PDF-1.4\n%\u00E2\u00E3\u00CF\u00D3\n');
    object('<< /Type /Catalog /Pages 2 0 R /Lang (ar) /ViewerPreferences << /Direction /R2L /DisplayDocTitle true >> >>');
    object(`<< /Type /Pages /Count ${images.length} /Kids [${images.map((_, i) => `${4 + 3 * i} 0 R`).join(' ')}] >>`);
    object(`<< /Title ${hex(title)} /Creator ${hex('معلوماتي')} /CreationDate (${made}) >>`);
    images.forEach((jpeg, i) => {
      const n = 4 + 3 * i, draw = 'q 595.28 0 0 841.89 0 0 cm /Im Do Q';
      object(`<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595.28 841.89] /Resources << /XObject << /Im ${n + 2} 0 R >> >> /Contents ${n + 1} 0 R >>`);
      object(`<< /Length ${draw.length} >>`, draw);
      object(`<< /Type /XObject /Subtype /Image /Width ${W} /Height ${H} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ${jpeg.length} >>`, jpeg);
    });
    const start = at;
    add(`xref\n0 ${offsets.length + 1}\n0000000000 65535 f \n${offsets.map((o) => `${String(o).padStart(10, '0')} 00000 n \n`).join('')}`);
    add(`trailer\n<< /Size ${offsets.length + 1} /Root 1 0 R /Info 3 0 R >>\nstartxref\n${start}\n%%EOF\n`);
    const out = new Uint8Array(at); let i = 0;
    for (const p of parts) { out.set(p, i); i += p.length; }
    return out;
  }

  const bytesOf = (dataURL) => { const s = atob(dataURL.slice(dataURL.indexOf(',') + 1)), b = new Uint8Array(s.length); for (let i = 0; i < s.length; i++) b[i] = s.charCodeAt(i); return b; };
  const picture = (src) => new Promise((resolve) => { const img = new Image(); img.onload = () => resolve(img.naturalWidth ? img : null); img.onerror = () => resolve(null); img.src = src; });
  const canvas = (w, h) => { const el = document.createElement('canvas'); el.width = w; el.height = h; return el; };

  /** → { pages: small images for the screen, file: the PDF, photoFailed } */
  async function make(p, vehicles, photo) {
    const now = new Date(), title = `تقرير ${String(p.fullName || p.civilId).replace(/[\\/:*?"<>|\u0000-\u001F]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 80)}`;
    const image = photo ? await picture(photo) : null;
    const sheet = canvas(W, H), ctx = sheet.getContext('2d'), small = canvas(W / 2, H / 2), smallCtx = small.getContext('2d');
    if (!ctx || !smallCtx) throw new Error('لا توجد ذاكرة كافية لتجهيز التقرير');
    smallCtx.imageSmoothingQuality = 'high';
    const jpegs = [], pages = [];
    for (const ops of layout(ctx, content(p, vehicles, now), image)) {
      ctx.fillStyle = '#FFFFFF'; ctx.fillRect(0, 0, W, H);
      for (const draw of ops) draw();
      jpegs.push(bytesOf(sheet.toDataURL('image/jpeg', 0.92)));
      smallCtx.drawImage(sheet, 0, 0, W / 2, H / 2); pages.push(small.toDataURL('image/jpeg', 0.85));
      await new Promise((r) => setTimeout(r, 0));  // the screen stays alive between pages
    }
    sheet.width = sheet.height = small.width = small.height = 0;  // iOS frees a canvas's memory only when it is emptied
    return { pages, file: new File([pdf(jpegs, title, now)], `${title}.pdf`, { type: 'application/pdf' }), photoFailed: !!photo && !image };
  }

  root.PersonReport = { make, content, pdf };
})(typeof window !== 'undefined' ? window : globalThis);
