// معلوماتي — dates on the screen, in one place: every date of the pages is shown in R.DATE, in the right order beside
// Arabic words and on one line. Date fields too: iOS writes them in the phone's own style, so our text lies over them.
// The pages are watched, so no screen has to call this. What is saved stays as it was (2027-01-30).
(function () {
  'use strict';
  const R = window.R;
  const SKIP = { TEXTAREA: 1, SCRIPT: 1, STYLE: 1, TITLE: 1 };
  const EMPTY = R.DATE.replace('yyyy', 'سنة').replace('mm', 'شهر').replace('dd', 'يوم');

  function inText(node) {
    const parent = node.parentElement, text = node.nodeValue;
    if (!parent || text.length < 10 || SKIP[parent.tagName] || parent.classList.contains('dt')) return;
    if (parent.tagName === 'OPTION' || parent.namespaceURI !== 'http://www.w3.org/1999/xhtml') {  // these hold text only
      const marked = R.markDates(text); if (marked !== text) node.nodeValue = marked;
      return;
    }
    const parts = R.eachDate(text, (iso) => `\0${iso}\0`).split('\0');
    if (parts.length < 2) return;
    node.replaceWith(...parts.map((part, i) => {
      if (i % 2 === 0) return part;
      const el = document.createElement('bdi'); el.className = 'dt'; el.dir = 'ltr'; el.textContent = R.showDate(part);
      return el;
    }).filter(Boolean));
  }

  const own = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value');
  const done = new WeakSet();
  function field(input) {
    if (done.has(input)) return;
    done.add(input);
    const box = document.createElement('span'), shown = document.createElement('span');
    box.className = 'di'; shown.className = 'dv'; shown.setAttribute('aria-hidden', 'true');
    input.replaceWith(box); box.append(input, shown);
    const paint = () => { const iso = own.get.call(input); shown.textContent = iso ? R.showDate(iso) : EMPTY; shown.classList.toggle('none', !iso); };
    Object.defineProperty(input, 'value', { configurable: true, get() { return own.get.call(input); }, set(v) { own.set.call(input, v); paint(); } });
    for (const event of ['input', 'change']) input.addEventListener(event, paint);
    paint();
  }

  function scan(root) {
    if (root.nodeType === 3) { inText(root); return; }
    if (root.nodeType !== 1 || SKIP[root.tagName]) return;
    const texts = [], walk = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
    while (walk.nextNode()) texts.push(walk.currentNode);
    texts.forEach(inText);
    if (root.matches('input[type=date]')) field(root);
    root.querySelectorAll('input[type=date]').forEach(field);
  }

  scan(document.body);
  new MutationObserver((list) => {
    for (const m of list) {
      if (m.type === 'characterData') inText(m.target);
      else m.addedNodes.forEach((n) => { if (n.isConnected) scan(n); });
    }
  }).observe(document.body, { childList: true, subtree: true, characterData: true });
})();
