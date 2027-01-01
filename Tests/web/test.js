// Built-in check, run in CI: node Tests/web/test.js Maalomati/Web (needs jsdom).
// Runs the pages in jsdom with a fake app bridge and made-up records; clicks through the main screens.
const { JSDOM } = require('jsdom');
const fs = require('fs');
const dir = process.argv[2];
const page = fs.readFileSync(dir + '/index.html', 'utf8');
const scripts = [...page.matchAll(/<script src="([^"]+)">/g)].map((m) => m[1]);
const html = page.replace(/<script src="[^"]+"><\/script>/g, '').replace(/<meta http-equiv[^>]+>/, '');
const dom = new JSDOM(html, { runScripts: 'outside-only', url: 'file:///app/index.html' });
const w = dom.window;
const calls = [];
const doc = (n, e, extra = {}) => Object.assign({ id: 1, number: n, issueDate: null, expiryDate: e, issuingAuthority: '', issuingCountry: '', issuePlace: '', licenseType: '', status: 'ساري' }, extra);
const people = [
  { id: 1, civilId: '285010100001', firstName: 'نموذج', secondName: '', thirdName: '', lastName: 'تجريبي', fullName: 'نموذج تجريبي', nationality: 'سريلانكي', sponsor: 'شركة المثال', occupation: 'مساح',
    gender: 'أنثى', birthDate: '1985-01-01', phone: '50000000', email: '', address: '', governorate: 'الفروانية', area: 'خيطان', block: '3', street: '1', avenue: '', plot: '2', floor: '', unit: '', paci: '',
    bloodType: 'O+', housingType: 'شقة', notes: '', civilCard: doc('123', '2020-01-01'), passport: doc('X1', '2030-02-14'), drivingLicense: doc('', null) },
  { id: 2, civilId: '290010100002', firstName: 'مثال', secondName: '', thirdName: '', lastName: 'ثان', fullName: 'مثال ثان', nationality: '', sponsor: '', occupation: '',
    gender: '', birthDate: null, phone: '', email: '', address: '', governorate: '', area: '', block: '', street: '', avenue: '', plot: '', floor: '', unit: '', paci: '',
    bloodType: '', housingType: '', notes: '', civilCard: doc('', null), passport: doc('', null), drivingLicense: doc('', null) },
];
const scanPassport = { passport: { number: 'X12345670', nationality: 'كويتي', gender: 'ذكر', birthDate: '1985-01-01', expiryDate: '2030-02-14', issueDate: '2020-02-15',
  issuingCountry: 'الكويت', issuePlace: 'الكويت', notes: [] }, notes: [], civilId: '', cardNumber: '' };
w.webkit = { messageHandlers: { native: { postMessage: async ({ method, args }) => {
  calls.push([method, args]);
  switch (method) {
    case 'boot': return { bridge: 1, appVersion: '3.1.0', ui: '1.0.0', alertDays: 30, status: 'متصل',
      user: { username: 'admin', fullName: 'المدير', permissions: ['persons.view', 'persons.add', 'persons.edit', 'persons.delete', 'persons.print', 'vehicles.view', 'vehicles.add', 'vehicles.edit', 'users.view', 'settings.edit'] },
      lists: { documentStatus: ['ساري', 'منتهي', 'مفقود', 'ملغي'], genders: ['ذكر', 'أنثى'], nationalities: ['كويتي', 'سريلانكي'], countries: ['الكويت'], passportIssuePlaces: ['الكويت'],
        issuingAuthorities: ['وزارة الداخلية'], areasByGovernorate: [['الفروانية', ['خيطان']]], areaAliases: {}, kuwaitAreas: ['خيطان'], housingTypes: ['شقة'], bloodTypes: ['O+'],
        drivingLicenseTypes: ['خاصة'], vehicleColors: ['أبيض'], registrationTypes: ['خصوصي'], vehicleMakes: ['تويوتا'] },
      catalog: [{ name: 'تويوتا', aliases: ['TOYOTA'], models: ['كامري'] }] };
    case 'snapshot': return { persons: JSON.parse(JSON.stringify(people)), vehicles: [{ id: 5, ownerId: 1, plate: '12/3456', make: 'تويوتا', model: 'كامري', year: '2020', color: '', chassis: '', engine: '', insuranceExpiry: null, notes: '',
      license: { id: 1, number: 'L1', issueDate: null, expiryDate: '2020-05-05', registrationType: '', issuingAuthority: '', status: '' } }] };
    case 'photo': return null;
    case 'scan': return scanPassport;
    case 'savePerson': return args.person.id || 9;
    default: return true;
  }
} } } };
w.scrollTo = () => {};
// jsdom has no canvas and no share sheet: a stand-in keeps the drawn texts, and what is shared is kept to be checked
const drawn = [], shared = [];
let shareError = null;
const fakeContext = new Proxy({ measureText: (t) => ({ width: [...String(t)].length * 20 }), fillText: (t) => { drawn.push(String(t)); } }, { get: (o, k) => (k in o ? o[k] : () => {}), set: () => true });
w.HTMLCanvasElement.prototype.getContext = () => fakeContext;
w.HTMLCanvasElement.prototype.toDataURL = (type) => `data:${type};base64,/9j/2Q==`;
w.navigator.canShare = (d) => !!(d.files && d.files.length);
w.navigator.share = async (d) => { if (shareError) throw shareError; shared.push(d); };
for (const f of scripts) w.eval(fs.readFileSync(dir + '/' + f, 'utf8'));
const tick = () => new Promise((r) => setTimeout(r, 30));
const text = () => w.document.getElementById('app').textContent;
let failures = 0;
const check = (name, ok) => { console.log((ok ? 'ok   ' : 'FAIL ') + name); if (!ok) failures++; };
const nav = async (h) => { w.location.hash = h; await tick(); };
const click = async (sel) => { const el = w.document.querySelector(sel); if (!el) throw new Error('no ' + sel); el.click(); await tick(); await tick(); };
(async () => {
  await tick(); await tick(); await tick();
  check('home shows greeting and civil cards tile', text().includes('مساء الخير') || text().includes('صباح الخير'));
  check('home has no «الأشخاص» section', !text().includes('الأشخاص'));
  check('home counts expired items', /منتهية/.test(text()));
  await nav('#/list/civil_card');
  check('civil cards list shows everyone (also without a card)', text().includes('نموذج تجريبي') && text().includes('مثال ثان') && text().includes('2 من 2'));
  await nav('#/person/1');
  check('person page merges card, personal, address, documents', ['بيانات البطاقة', 'البيانات الشخصية', 'العنوان', 'الوثائق والمركبات', 'شركة المثال', 'كامري'].every((t) => text().includes(t)));
  await nav('#/person/2');
  check('person page shows every field, empty ones too', ['فصيلة الدم', 'الجنس', 'تاريخ الميلاد', 'المهنة', 'البريد الإلكتروني', 'الجادة', 'الدور', 'الوحدة', 'نوع السكن', 'الرقم الآلي', 'جهة الإصدار', 'تاريخ الإصدار', 'ملاحظات'].every((t) => text().includes(t)) && text().includes('—'));
  check('sponsor row left out when it does not apply', !text().includes('اسم الكفيل'));
  await nav('#/doc/driving_license/2');
  check('licence page shows its empty fields', ['رقم الرخصة', 'نوع الرخصة', 'تاريخ الإصدار', 'جهة الإصدار'].every((t) => text().includes(t)));
  await nav('#/vehicle/5');
  check('vehicle page shows its empty fields', ['اللون', 'رقم الشاصي', 'رقم المحرك', 'انتهاء التأمين', 'نوع التسجيل'].every((t) => text().includes(t)));
  await nav('#/doc/passport/2');
  check('passport page for someone without a passport', text().includes('غير مسجل') && text().includes('إضافة جواز السفر'));
  await nav('#/doc-form/passport/2');
  await click('[data-act="scan-passport"]');
  const issue = w.document.querySelector('[data-path="doc.issueDate"]');
  check('passport reading fills the issue date field', issue && issue.value === '2020-02-15');
  check('a date field shows its date year first over the saved value', issue && issue.closest('.di').querySelector('.dv').textContent === '2020-02-15');
  issue.value = '2021-03-04'; check('a date field follows a new value', issue.value === '2021-03-04' && issue.closest('.di').querySelector('.dv').textContent === '2021-03-04');
  issue.value = '2020-02-15';
  check('passport reading fills number and expiry', w.document.querySelector('[data-path="doc.number"]').value === 'X12345670' && w.document.querySelector('[data-path="doc.expiryDate"]').value === '2030-02-14');
  check('empty personal details noted for saving', text().includes('سيتم أيضاً حفظ البيانات الشخصية الفارغة'));
  await click('[data-act="save-doc"]');
  const saved = calls.filter((c) => c[0] === 'savePerson').pop();
  check('save sends passport with issue date and fills empty nationality', saved && saved[1].person.passport.issueDate === '2020-02-15' && saved[1].person.nationality === 'كويتي' && saved[1].documents.join() === 'passport');
  await nav('#/person-form/1');
  const nat = w.document.querySelector('[data-path="person.sponsor"]');
  check('person form shows sponsor for non-Kuwaiti', !!nat);
  const civ = w.document.querySelector('[data-path="person.civilId"]'); civ.value = '285010100009'; civ.dispatchEvent(new w.Event('input', { bubbles: true }));
  await click('[data-act="save-person"]');
  const sp = calls.filter((c) => c[0] === 'savePerson').pop();
  check('person form saves edited civil ID', sp[1].person.civilId === '285010100009' && sp[1].documents.join() === 'civil_card');
  // the printed report
  const has = (...list) => list.every((t) => drawn.some((d) => d.includes(t)));
  const waitFor = async (sel) => { for (let i = 0; i < 40 && !w.document.querySelector(sel); i++) await tick(); return w.document.querySelector(sel); };
  await nav('#/person/1');
  check('dates on a page keep their order beside Arabic', [...w.document.querySelectorAll('bdi.dt[dir=ltr]')].some((e) => e.textContent === '1985-01-01'));
  check('person page has the print button', !!w.document.querySelector('[data-go="#/report/1"]'));
  await nav('#/report/1');
  const printButton = await waitFor('[data-act="print-report"]:not([disabled])');
  check('report page: preview and print button', !!printButton && w.document.querySelectorAll('.paper img').length === 1);
  check('report has the person, address, documents and vehicle', has('نموذج تجريبي', '285010100001', 'سريلانكي', 'خيطان', 'X1', 'كامري', '12/3456'));
  check('report writes dates year first', has('1985-01-01', '2030-02-14') && !has('01/01/1985'));
  check('report marks an expired card and an unrecorded licence', has('منتهي منذ', 'غير مسجل'));
  check('report numbers its pages', has('صفحة 1 من 1'));
  await click('[data-act="print-report"]');
  const sent = shared[0];
  check('printing hands over one PDF and nothing else', shared.length === 1 && Object.keys(sent).join() === 'files' && sent.files.length === 1 && sent.files[0].type === 'application/pdf' && /^تقرير .*\.pdf$/.test(sent.files[0].name));
  const pdf = Buffer.from(await new Promise((ok, no) => { const r = new w.FileReader(); r.onload = () => ok(r.result.split(',')[1]); r.onerror = no; r.readAsDataURL(sent.files[0]); }), 'base64').toString('latin1');
  const xref = Number((pdf.match(/startxref\n(\d+)\n%%EOF/) || [])[1]);
  const offsets = [...pdf.slice(xref).matchAll(/^(\d{10}) 00000 n $/gm)].map((m) => Number(m[1]));
  check('the PDF is well formed', pdf.startsWith('%PDF-1.') && pdf.slice(xref, xref + 4) === 'xref' && offsets.length > 5 && offsets.every((o, i) => pdf.slice(o).startsWith(`${i + 1} 0 obj`)));
  shareError = Object.assign(new Error('cancelled'), { name: 'AbortError' });
  await click('[data-act="print-report"]');
  check('closing the share sheet is not an error', !w.document.querySelector('.dialog'));
  shareError = Object.assign(new Error('late'), { name: 'NotAllowedError' });
  await click('[data-act="print-report"]');
  check('a refused share is explained', !!w.document.querySelector('.dialog'));
  await click('.dialog [data-i="0"]'); shareError = null;
  let finish = null; const share = w.navigator.share;
  w.navigator.share = (d) => { shared.push(d); return new Promise((ok) => { finish = ok; }); };
  shared.length = 0; await click('[data-act="print-report"]'); await click('[data-act="print-report"]');
  check('a double tap opens one share sheet', shared.length === 1);
  finish(); await tick(); await click('[data-act="print-report"]'); finish(); await tick();
  check('the report can be printed again', shared.length === 2);
  w.navigator.share = share;
  const canShare = w.navigator.canShare; w.navigator.canShare = undefined;
  await click('[data-act="print-report"]');
  check('a phone without sharing is told why', (w.document.querySelector('.dialog') || {}).textContent.includes('Lockdown'));
  await click('.dialog [data-i="0"]'); w.navigator.canShare = canShare;
  check('not idle on the report page', w.maalomatiIdle() === false);
  drawn.length = 0;
  await nav('#/report/2');
  await waitFor('[data-act="print-report"]:not([disabled])');
  check('report for someone with hardly any data', has('مثال ثان', '290010100002', 'لا توجد مركبات مسجلة', '—') && !has('undefined') && !has('null') && !has('NaN'));
  const permissions = w.__maalomati.S.boot.user.permissions;
  w.__maalomati.S.boot.user.permissions = permissions.filter((x) => x !== 'persons.print');
  await nav('#/person/1');
  check('no print button without the permission', !w.document.querySelector('[data-go="#/report/1"]'));
  drawn.length = 0; await nav('#/report/1'); await tick();
  check('no report without the permission', !drawn.length && !w.document.querySelector('[data-act="print-report"]'));
  w.__maalomati.S.boot.user.permissions = permissions;

  await nav('#/vehicles');
  check('vehicles list', text().includes('كامري') && text().includes('12/3456'));
  await nav('#/expiring');
  check('expiring list has the expired card and licence', text().includes('البطاقة المدنية') && text().includes('رخصة المركبة'));
  await nav('#/list/civil_card');
  const s = w.document.querySelector('[data-search]'); s.value = '29001'; s.dispatchEvent(new w.Event('input', { bubbles: true })); await tick();
  const lt = w.document.getElementById('list').textContent;
  check('search filters as you type', lt.includes('مثال ثان') && !lt.includes('نموذج تجريبي') && w.document.activeElement === w.document.querySelector('[data-search]'));
  check('idle outside forms', w.maalomatiIdle() === true);
  await nav('#/person-form/new');
  check('not idle in a form', w.maalomatiIdle() === false);
  console.log(failures ? `${failures} page check(s) failed` : 'all page checks passed');
  process.exit(failures ? 1 : 0);
})().catch((e) => { console.error(e); process.exit(1); });
