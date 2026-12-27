// معلوماتي — motion and light effects (pages 1.3.0).
// Small plain-JS ports of React Bits components (https://reactbits.dev, github.com/DavidHDev/react-bits):
// BlurText, CountUp, AnimatedList, AnimatedContent, SpotlightCard, ShinyText, StarBorder, ClickSpark, SoftAurora.
// React Bits: Copyright (c) 2026 David Haz — MIT + Commons Clause License Condition v1.0, used here as part of this app only.
// Everything is drawn with CSS transforms, opacity and one small canvas; nothing is loaded from the internet.
// If anything here fails, the pages work exactly as before without the effects.
(function () {
  'use strict';
  const mm = window.matchMedia;
  const reduce = !mm || mm('(prefers-reduced-motion: reduce)').matches;
  const raf = window.requestAnimationFrame;
  const on = !!(raf && mm && !reduce);
  if (on) document.documentElement.classList.add('fx');

  // ---------- BlurText: words come in one after another from a blur (words, never letters: Arabic letters join) ----------
  function blurText(el, step = 90) {
    if (!el || el.dataset.fxDone) return;
    el.dataset.fxDone = '1';
    if (/[A-Za-z]/.test(el.textContent)) return;  // split Latin words would swap places in a right-to-left line
    const walk = (node, i) => {
      for (const child of [...node.childNodes]) {
        if (child.nodeType === 3) {
          const parts = child.textContent.split(/(\s+)/);
          const frag = document.createDocumentFragment();
          for (const part of parts) {
            if (!part) continue;
            if (/^\s+$/.test(part)) { frag.appendChild(document.createTextNode(part)); continue; }
            const w = document.createElement('span');
            w.className = 'fx-word'; w.style.animationDelay = (i.n++ * step) + 'ms'; w.textContent = part;
            frag.appendChild(w);
          }
          child.replaceWith(frag);
        } else if (child.nodeType === 1) walk(child, i);
      }
    };
    walk(el, { n: 0 });
  }

  // ---------- CountUp: the digits roll like an odometer, then the plain number is put back ----------
  const shown = new Map();  // what each counter showed last, so a redraw with the same number does not roll again
  const spring = (() => {  // the same spring curve as React Bits' CountUp (overshoot 0.06)
    const log = Math.log(0.06), zeta = -log / Math.sqrt(Math.PI * Math.PI + log * log);
    const damped = Math.PI / 0.52, natural = damped / Math.sqrt(1 - zeta * zeta);
    const raw = (t) => 1 - Math.exp(-zeta * natural * t) * (Math.cos(damped * t) + ((zeta * natural) / damped) * Math.sin(damped * t));
    const residual = 1 - raw(1);
    return (t) => (t >= 1 ? 1 : raw(t) + residual * t * t * t);
  })();
  function countUp(el, key) {
    const to = Number(el.textContent.trim());
    if (!Number.isFinite(to) || to < 0) return;
    const from = shown.has(key) ? shown.get(key) : 0;
    shown.set(key, to);
    if (from === to) return;
    const a = String(Math.round(from)), b = String(Math.round(to));
    const len = Math.max(a.length, b.length);
    const pa = a.padStart(len, ' '), pb = b.padStart(len, ' ');
    const box = document.createElement('span'); box.className = 'fx-odo'; box.setAttribute('aria-label', b);
    const cols = [];
    for (let i = 0; i < len; i++) {
      const s = pa[i] === ' ' ? 0 : Number(pa[i]), e = pb[i] === ' ' ? 0 : Number(pb[i]);
      const rank = len - 1 - i;  // extra whole turns only for big changes, as in the original
      const turns = Math.min(Math.floor(Math.abs(to - from) / 10 ** (rank + 1)), Math.max(0, 3 - rank));
      const delta = ((e - s + 10) % 10) + 10 * turns;
      const col = document.createElement('span'); col.className = 'fx-col';
      if (pb[i] === ' ') col.classList.add('fx-gone');
      const strip = document.createElement('span'); strip.className = 'fx-strip';
      let digits = '';
      for (let k = 0; k <= delta + 2; k++) digits += `<span>${(s + k) % 10}</span>`;  // two spare digits for the spring's overshoot
      strip.innerHTML = digits;
      col.appendChild(strip); box.appendChild(col);
      cols.push({ strip, delta, delay: i * 70 });
    }
    el.textContent = ''; el.appendChild(box);
    const start = performance.now(), dur = 1100;
    const tick = (now) => {
      if (!box.isConnected) return;
      let done = true;
      for (const c of cols) {
        const t = Math.min(1, Math.max(0, (now - start - c.delay) / dur));
        if (t < 1) done = false;
        c.strip.style.transform = `translateY(${(-spring(t) * c.delta * 1.2).toFixed(3)}em)`;
      }
      if (done) { el.textContent = b; return; }
      raf(tick);
    };
    raf(tick);
  }

  // ---------- SpotlightCard: a soft light follows the finger on cards, with a brighter rim ----------
  const SPOT = '.stat, .tile, .btn, .drawer .row';
  let lit = null, fadeTimer = 0;
  function light(e) {
    const el = e.target.closest && e.target.closest(SPOT);
    if (!el) return;
    if (lit && lit !== el) lit.classList.remove('fx-lit');
    lit = el;
    const r = el.getBoundingClientRect();
    el.style.setProperty('--mx', (e.clientX - r.left).toFixed(1) + 'px');
    el.style.setProperty('--my', (e.clientY - r.top).toFixed(1) + 'px');
    el.classList.add('fx-lit');
    clearTimeout(fadeTimer);
  }
  function unlight() {
    clearTimeout(fadeTimer);
    const el = lit;
    fadeTimer = setTimeout(() => { if (el) el.classList.remove('fx-lit'); }, 260);
  }

  // ---------- ClickSpark: short lines burst from the point you tap ----------
  let sparkCanvas = null, sparks = [], sparking = false;
  function spark(x, y) {
    if (!sparkCanvas) {
      sparkCanvas = document.createElement('canvas'); sparkCanvas.className = 'fx-sparks'; sparkCanvas.setAttribute('aria-hidden', 'true');
      document.body.appendChild(sparkCanvas);
    }
    const now = performance.now();
    for (let i = 0; i < 8; i++) sparks.push({ x, y, a: (Math.PI * 2 * i) / 8, t: now });
    if (!sparking) { sparking = true; raf(drawSparks); }
  }
  function drawSparks(now) {
    const c = sparkCanvas, dpr = Math.min(3, window.devicePixelRatio || 1);
    const w = window.innerWidth, h = window.innerHeight;
    if (c.width !== Math.round(w * dpr) || c.height !== Math.round(h * dpr)) { c.width = Math.round(w * dpr); c.height = Math.round(h * dpr); }
    const ctx = c.getContext('2d');
    if (!ctx) { sparking = false; return; }
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, w, h);
    ctx.strokeStyle = '#74A9FF'; ctx.lineWidth = 2; ctx.lineCap = 'round';
    sparks = sparks.filter((s) => now - s.t < 420);
    for (const s of sparks) {
      const p = (now - s.t) / 420, e = p * (2 - p);  // ease-out
      const d = e * 26, len = 12 * (1 - e);
      ctx.globalAlpha = 1 - p;
      ctx.beginPath();
      ctx.moveTo(s.x + d * Math.cos(s.a), s.y + d * Math.sin(s.a));
      ctx.lineTo(s.x + (d + len) * Math.cos(s.a), s.y + (d + len) * Math.sin(s.a));
      ctx.stroke();
    }
    ctx.globalAlpha = 1;
    if (sparks.length) raf(drawSparks); else { ctx.clearRect(0, 0, w, h); sparking = false; }
  }

  if (on) {
    document.addEventListener('pointerdown', (e) => {
      light(e);
      const t = e.target.closest && e.target.closest('button, label, [data-go], [data-act]');
      if (t && !t.closest('.field, .search, .seg')) spark(e.clientX, e.clientY);
    }, { passive: true });
    document.addEventListener('pointermove', (e) => { if (lit && e.buttons) light(e); }, { passive: true });
    document.addEventListener('pointerup', unlight, { passive: true });
    document.addEventListener('pointercancel', unlight, { passive: true });
    window.addEventListener('scroll', () => { if (lit) lit.classList.remove('fx-lit'); }, { passive: true });
  }

  /** Called after every redraw. entered: a new page was opened; arrived: the records came in on the same page. */
  function after(app, { entered = false, arrived = false, path = '/' } = {}) {
    if (!on || !app) return;
    const main = app.querySelector('main');
    if (!main) return;
    if (entered) {
      main.classList.add('fx-enter');
      let i = 0;
      for (const block of main.children) block.style.setProperty('--fx-i', Math.min(i++, 12));
      blurText(main.querySelector('.greet h2'));
      blurText(main.querySelector('.hero .name'), 110);
    }
    if (entered || arrived) {
      main.querySelectorAll('.card').forEach((card) => {
        let n = 0;
        card.querySelectorAll(':scope > .row').forEach((row) => { row.classList.add('fx-pop'); row.style.setProperty('--fx-r', Math.min(n++, 14)); });
      });
    }
    main.querySelectorAll('.stat .num').forEach((el) => countUp(el, path + '|' + (el.nextElementSibling ? el.nextElementSibling.textContent : '')));
    const hero = main.querySelector('.card.hero');
    if (hero) hero.classList.add('fx-star');
    if (path === '/' && !main.querySelector('.fx-aurora')) {
      const a = document.createElement('div'); a.className = 'fx-aurora'; a.setAttribute('aria-hidden', 'true');
      a.innerHTML = '<i></i><i></i><i></i>';
      a.style.setProperty('--fx-t', -(performance.now() % 24000).toFixed(0) + 'ms');  // keeps drifting across redraws
      main.prepend(a);
    }
    const title = app.querySelector('.bar h1');
    if (title && path === '/') title.classList.add('fx-shiny');
    const drawer = app.querySelector('.drawer');
    if (drawer) {
      const name = drawer.querySelector('.head > div > div');
      if (name) name.classList.add('fx-shiny');
      let n = 0;
      drawer.querySelectorAll(':scope > .row').forEach((row) => row.style.setProperty('--fx-r', Math.min(n++, 14)));
    }
  }

  window.FX = { on, after };
})();
