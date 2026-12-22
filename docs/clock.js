// The Nguva clock in SVG: the same geometry as the Mac app, in units of the dial's radius (100).
(() => {
  const NS = 'http://www.w3.org/2000/svg';
  const svg = document.getElementById('clock');
  const root = document.documentElement;
  const state = {
    palette: localStorage.getItem('nguva.palette') || 'chalk',
    dial: localStorage.getItem('nguva.dial') || 'numerals',
    type: localStorage.getItem('nguva.type') || 'jost',
  };

  const HANDS = {
    numerals: { hourL: 50, hourW: 4.6, minL: 88, minW: 3, tail: 7, secL: 86, secW: 0.9, secTail: 20, round: false, cap: 7.2, secCap: 4.2 },
    index:    { hourL: 56, hourW: 6.2, minL: 88, minW: 4.4, tail: 9, secL: 88, secW: 1.05, secTail: 24, round: false, cap: 8.8, secCap: 5 },
    quiet:    { hourL: 50, hourW: 3.2, minL: 82, minW: 2.1, tail: 0, secL: 84, secW: 0.65, secTail: 14, round: true, cap: 5, secCap: 3 },
  };
  const FONT = { jost: "'Jost'", instrument: "'Instrument Serif'", shoulders: "'Big Shoulders Display'" };
  const SCALE = { jost: 1, instrument: 1.16, shoulders: 1.12 };
  const WEIGHT = { jost: 400, instrument: 400, shoulders: 500 };

  const el = (name, attrs = {}, parent) => {
    const n = document.createElementNS(NS, name);
    for (const k in attrs) n.setAttribute(k, attrs[k]);
    if (parent) parent.appendChild(n);
    return n;
  };
  const polar = (r, a) => [r * Math.sin(a), -r * Math.cos(a)];
  const bar = (g, w, l, r, a, cls, round) => {
    const [x, y] = polar(r, a);
    el('rect', {
      x: -w / 2, y: -l / 2, width: w, height: l, rx: round ? w / 2 : w * 0.12, class: cls,
      transform: `translate(${x.toFixed(3)} ${y.toFixed(3)}) rotate(${(a * 180 / Math.PI).toFixed(3)})`,
    }, g);
  };

  let arms = {};
  let dateText;

  function build() {
    svg.textContent = '';
    const defs = el('defs', {}, svg);
    const f = el('filter', { id: 'lift', x: '-20%', y: '-20%', width: '140%', height: '140%' }, defs);
    el('feDropShadow', { dx: 0, dy: 3, stdDeviation: 4.5, 'flood-color': '#000', class: 'fs-dial' }, f);
    const hf = el('filter', { id: 'hand', x: '-50%', y: '-50%', width: '200%', height: '200%' }, defs);
    el('feDropShadow', { dx: 0.5, dy: 1.4, stdDeviation: 1.1, 'flood-color': '#000', class: 'fs-hand' }, hf);

    el('circle', { r: 100, class: 'dial', filter: 'url(#lift)' }, svg);
    const marks = el('g', {}, svg);
    const tf = state.type;
    const font = `${FONT[tf]}, sans-serif`;
    let windowAt = 60, brandY = -42;

    if (state.dial === 'numerals') {
      for (let i = 0; i < 60; i++) {
        const a = i / 60 * 2 * Math.PI;
        if (i % 5 === 0) bar(marks, 1.6, 7, 90.5, a, 'ink');
        else bar(marks, 0.65, 3.4, 92.3, a, 'minor');
      }
      for (let h = 1; h <= 12; h++) {
        if (h === 3) continue;
        const [x, y] = polar(70, h / 12 * 2 * Math.PI);
        const t = el('text', {
          x, y, class: 'num', 'font-family': font, 'font-weight': WEIGHT[tf], 'font-size': 15 * SCALE[tf],
          'text-anchor': 'middle', 'dominant-baseline': 'central',
        }, marks);
        t.textContent = h;
      }
      windowAt = 70; brandY = -40;
    } else if (state.dial === 'index') {
      for (let i = 0; i < 60; i++) if (i % 5) bar(marks, 0.65, 3.2, 92.5, i / 60 * 2 * Math.PI, 'minor');
      for (let h = 1; h < 12; h++) bar(marks, 4.6, 20, 83, h / 12 * 2 * Math.PI, 'ink');
      for (const dx of [-3.4, 3.4]) el('rect', { x: dx - 1.8, y: -93, width: 3.6, height: 20, rx: 0.4, class: 'ink' }, marks);
      windowAt = 56; brandY = -50;
    } else {
      for (let h = 0; h < 12; h++) {
        const a = h / 12 * 2 * Math.PI;
        if (h % 3 === 0) bar(marks, 2.6, 13, 84, a, 'ink', true);
        else { const [x, y] = polar(86, a); el('circle', { cx: x, cy: y, r: 1.7, class: 'ink' }, marks); }
      }
      windowAt = 60; brandY = -50;
    }

    const brand = el('text', {
      x: 0, y: brandY, class: 'brand', 'font-family': font, 'font-size': 4.2 * SCALE[tf],
      'font-weight': tf === 'shoulders' ? 700 : 500, 'letter-spacing': 1.5, 'text-anchor': 'middle', 'dominant-baseline': 'central',
    }, marks);
    brand.textContent = 'NGUVA';

    // Date window at three o'clock.
    const w = el('g', { transform: `translate(${windowAt} 0)` }, marks);
    el('rect', { x: -10, y: -7, width: 20, height: 14, rx: 1.4, class: 'recess' }, w);
    el('rect', { x: -8.95, y: -5.95, width: 17.9, height: 11.9, rx: 0.8, class: 'wheel' }, w);
    el('rect', { x: -8.95, y: -5.95, width: 17.9, height: 1.6, class: 'shade' }, w);
    dateText = el('text', {
      x: 0, y: 0.3, class: 'wheel-ink', 'font-family': font, 'font-size': 9.2 * SCALE[tf],
      'font-weight': tf === 'jost' ? 500 : tf === 'shoulders' ? 600 : 400, 'text-anchor': 'middle', 'dominant-baseline': 'central',
    }, w);
    dateText.textContent = new Date().getDate();

    const H = HANDS[state.dial];
    const hand = (len, wid, tail, cls, extras = []) => {
      const holder = el('g', { filter: 'url(#hand)' }, svg);
      const g = el('g', {}, holder);
      el('rect', { x: -wid / 2, y: -len, width: wid, height: len + tail, rx: H.round ? wid / 2 : wid * 0.14, class: cls }, g);
      for (const [r, y] of extras) el('circle', { cx: 0, cy: y, r, class: cls }, g);
      return g;
    };
    arms.hour = hand(H.hourL, H.hourW, H.tail, 'ink');
    arms.min = hand(H.minL, H.minW, H.tail, 'ink');
    el('circle', { r: H.cap / 2, class: 'ink' }, svg);
    const extras = [[H.secCap / 2, 0]];
    if (state.dial === 'index') extras.push([3.1, 17]);
    if (state.dial === 'quiet') extras.push([2.5, -68]);
    arms.sec = hand(H.secL, H.secW, H.secTail, 'accent', extras);
    el('circle', { r: 0.8, class: 'pin' }, svg);
  }

  const reduce = window.matchMedia('(prefers-reduced-motion: reduce)');
  function frame() {
    const d = new Date();
    const s = d.getSeconds() + (reduce.matches ? 0 : d.getMilliseconds() / 1000);
    const m = d.getMinutes() + s / 60;
    const h = (d.getHours() % 12) + m / 60;
    arms.sec.setAttribute('transform', `rotate(${(s * 6).toFixed(3)})`);
    arms.min.setAttribute('transform', `rotate(${(m * 6).toFixed(3)})`);
    arms.hour.setAttribute('transform', `rotate(${(h * 30).toFixed(3)})`);
    if (dateText.textContent != d.getDate()) dateText.textContent = d.getDate();
  }
  function loop() { frame(); reduce.matches ? setTimeout(loop, 1000 - Date.now() % 1000) : requestAnimationFrame(loop); }

  function apply() {
    root.dataset.palette = state.palette;
    for (const b of document.querySelectorAll('[data-set]')) {
      const [k, v] = b.dataset.set.split(':');
      b.setAttribute('aria-pressed', state[k] === v);
    }
    const label = document.getElementById('now-showing');
    if (label) {
      const t = (k) => document.querySelector(`[data-set="${k}:${state[k]}"]`)?.dataset.name || '';
      label.textContent = `${t('palette')} · ${t('dial')} · ${t('type')}`;
    }
    build();
    frame();
  }

  document.addEventListener('click', (e) => {
    const b = e.target.closest('[data-set]');
    if (!b) return;
    const [k, v] = b.dataset.set.split(':');
    state[k] = v;
    localStorage.setItem('nguva.' + k, v);
    apply();
  });

  (document.fonts ? document.fonts.ready : Promise.resolve()).then(() => { apply(); loop(); });
  apply();
})();
