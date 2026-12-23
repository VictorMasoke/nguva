// The Nguva clock in SVG, built like the Mac app: the page is the dial, markers are raised and cast
// shadows, hands are bevelled, and on Night the lume glows. Units are the dial radius (100).
(() => {
  const NS = 'http://www.w3.org/2000/svg';
  const svg = document.getElementById('clock');
  const root = document.documentElement;
  const PALETTES = ['linen', 'sage', 'mist', 'clay', 'eucalyptus', 'indigo', 'olive', 'ember', 'night', 'harbour', 'lagoon', 'forest', 'iris', 'emerald', 'admiral', 'chalk', 'noir', 'cobalt', 'saffron', 'vermilion', 'bordeaux'];
  const DIALS = ['numerals', 'index', 'quiet', 'roman', 'sector', 'hairline'];
  const saved = localStorage.getItem('nguva.palette');
  const state = {
    palette: PALETTES.includes(saved) ? saved : 'linen',
    dial: DIALS.includes(localStorage.getItem('nguva.dial')) ? localStorage.getItem('nguva.dial') : 'numerals',
    type: localStorage.getItem('nguva.type') || 'jost',
  };

  const HANDS = {
    numerals: { hour: [50, 9, 4.4, 3, 'point'], minute: [86, 11, 3.2, 1.8, 'point'], sec: [90, 20, 0.6], cap: 7, secCap: 3.4, counter: [3, 15] },
    index:    { hour: [56, 9, 5.8, 5.2, 'flat'], minute: [88, 11, 4.2, 3.6, 'flat'], sec: [90, 22, 0.8], cap: 8.2, secCap: 4.4, counter: [6.6, 17] },
    quiet:    { hour: [50, 0, 2.8, 2.8, 'round'], minute: [84, 0, 1.9, 1.9, 'round'], sec: [86, 15, 0.5], cap: 4.8, secCap: 2.6, counter: [5.2, -68] },
    roman:    { hour: [50, 6, 1.4, 6.2, 'leaf'], minute: [80, 8, 1, 4.6, 'leaf'], sec: [90, 18, 0.5], cap: 5, secCap: 2.6, counter: [3, 13] },
    sector:   { hour: [52, 8, 3, 2, 'point'], minute: [86, 10, 2.2, 1.2, 'point'], sec: [92, 22, 0.45], cap: 4.6, secCap: 2.4, counter: null },
    hairline: { hour: [50, 0, 1.6, 1.6, 'round'], minute: [84, 0, 1.1, 1.1, 'round'], sec: [88, 12, 0.35], cap: 3, secCap: 1.8, counter: null },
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
  const deg = (a) => (a * 180 / Math.PI).toFixed(3);
  const pts = (list) => list.map(([x, y]) => `${x.toFixed(3)},${y.toFixed(3)}`).join(' ');

  let arms = {};
  let dateText;

  function filters(defs) {
    const f = (id, children) => {
      const n = el('filter', { id, x: '-60%', y: '-60%', width: '220%', height: '220%' }, defs);
      children(n);
    };
    f('cast', (n) => el('feDropShadow', { dx: 0.25, dy: 0.65, stdDeviation: 0.45, class: 'fs-cast' }, n));
    f('lift1', (n) => el('feDropShadow', { dx: 0.4, dy: 1, stdDeviation: 0.6, class: 'fs-cast' }, n));
    f('lift2', (n) => el('feDropShadow', { dx: 0.6, dy: 1.6, stdDeviation: 0.9, class: 'fs-cast' }, n));
    f('lift3', (n) => el('feDropShadow', { dx: 0.9, dy: 2.4, stdDeviation: 1.1, class: 'fs-cast' }, n));
    f('glow', (n) => el('feDropShadow', { dx: 0, dy: 0, stdDeviation: 1.8, class: 'fs-glow' }, n));
    const g = (id, stops) => {
      const n = el('radialGradient', { id, cx: '36%', cy: '34%', r: '75%' }, defs);
      stops.forEach(([o, cls]) => el('stop', { offset: o, class: cls }, n));
    };
    g('dome', [['0%', 'st-light'], ['55%', 'st-hand'], ['100%', 'st-dark']]);
    g('dome-accent', [['0%', 'st-accent-light'], ['55%', 'st-accent'], ['100%', 'st-accent-dark']]);
    g('dome-pin', [['0%', 'st-pin-light'], ['100%', 'st-pin-dark']]);
  }

  function build() {
    svg.textContent = '';
    const night = state.palette === 'night';
    const defs = el('defs', {}, svg);
    filters(defs);
    const tf = state.type;
    const font = `${FONT[tf]}, sans-serif`;
    const printed = el('g', {}, svg);
    const tick = (w, l, r, a, cls) => {
      const [x, y] = polar(r, a);
      el('rect', { x: -w / 2, y: -l / 2, width: w, height: l, rx: w * 0.2, class: cls, transform: `translate(${x} ${y}) rotate(${deg(a)})` }, printed);
    };
    const label = (s, x, y, size, cls, extra = {}) => {
      const t = el('text', { x, y, class: cls, 'font-family': font, 'font-size': size, 'text-anchor': 'middle', 'dominant-baseline': 'central', ...extra }, printed);
      t.textContent = s;
    };

    // Printed: minute track, numerals, minute numbers, signature.
    const ring = (r, cls) => el('circle', { r, class: 'ring ' + cls }, printed);
    const each60 = (fn) => { for (let i = 0; i < 60; i++) fn(i, i / 60 * 2 * Math.PI); };
    const dial = state.dial;
    if (dial === 'numerals' || dial === 'index') each60((i, a) => { if (i % 5) tick(0.45, 3.4, 92.5, a, 'minor'); });
    if (dial === 'quiet') each60((i, a) => { if (i % 5) { const [x, y] = polar(93, a); el('circle', { cx: x, cy: y, r: 0.4, class: 'minor' }, printed); } });
    if (dial === 'roman') {
      ring(90.5, 'strong'); ring(96.5, 'strong');
      each60((i, a) => tick(i % 5 ? 0.35 : 0.8, 6, 93.5, a, i % 5 ? 'minor' : 'ink'));
      const romans = ['XII', 'I', 'II', 'III', 'IIII', 'V', 'VI', 'VII', 'VIII', 'IX', 'X', 'XI'];
      romans.forEach((n, h) => {
        const a = h / 12 * 2 * Math.PI;
        const [x, y] = polar(79, a);
        label(n, x, y, 10.5 * SCALE[tf], 'num', { 'font-weight': WEIGHT[tf], transform: `rotate(${deg(a)} ${x.toFixed(3)} ${y.toFixed(3)})` });
      });
    }
    if (dial === 'sector') {
      ring(30, 'faint'); ring(78, 'strong'); ring(86, 'strong'); ring(95.5, 'strong');
      each60((i, a) => i % 5 ? tick(0.35, 9.5, 90.75, a, 'minor') : tick(0.7, 17.5, 86.75, a, 'ink'));
      for (let h = 1; h <= 12; h++) {
        if (h === 3) continue;
        const [x, y] = polar(69, h / 12 * 2 * Math.PI);
        label(h, x, y, 8.5 * SCALE[tf], 'num', { 'font-weight': WEIGHT[tf] });
      }
    }
    if (dial === 'hairline') each60((i, a) => i % 5 ? tick(0.3, 4, 93, a, 'minor') : tick(0.55, 9, 90.5, a, 'ink'));
    if (dial === 'numerals') {
      for (let h = 1; h <= 12; h++) {
        if (h === 3) continue;
        const [x, y] = polar(72, h / 12 * 2 * Math.PI);
        label(h, x, y, 14 * SCALE[tf], 'num', { 'font-weight': WEIGHT[tf] });
      }
    }
    const minsR = dial === 'roman' || dial === 'sector' ? 105 : 105.5;
    for (let m = 5; m <= 60; m += 5) {
      const [x, y] = polar(minsR, m / 60 * 2 * Math.PI);
      label(m, x, y, 4.3 * SCALE[tf], 'mins', { 'font-weight': WEIGHT[tf] });
    }
    const brandY = { numerals: -40, roman: -40, sector: -45 }[dial] ?? -48;
    label('NGUVA', 0, brandY, 3.2 * SCALE[tf], 'brand',
      { 'font-weight': tf === 'shoulders' ? 700 : 500, 'letter-spacing': 1.3 });

    // Date window at three o'clock.
    const windowAt = { numerals: 72, index: 56, quiet: 62, roman: 60, sector: 69, hairline: 68 }[state.dial];
    const w = el('g', { transform: `translate(${windowAt} 0)` }, printed);
    el('rect', { x: -9.5, y: -6.75, width: 19, height: 13.5, rx: 1.3, class: 'recess' }, w);
    el('rect', { x: -8.5, y: -5.75, width: 17, height: 11.5, rx: 0.7, class: 'wheel' }, w);
    el('rect', { x: -8.5, y: -5.75, width: 17, height: 2, class: 'shade' }, w);
    el('rect', { x: -8.5, y: 6.1, width: 17, height: 0.35, class: 'lip' }, w);
    dateText = el('text', {
      x: 0, y: 0.3, class: 'wheel-ink', 'font-family': font, 'font-size': 8.8 * SCALE[tf],
      'font-weight': tf === 'jost' ? 500 : tf === 'shoulders' ? 600 : 400, 'text-anchor': 'middle', 'dominant-baseline': 'central',
    }, w);
    dateText.textContent = new Date().getDate();

    // Applied: raised hour markers with a lit edge and a cast shadow.
    const markers = [];
    if (state.dial === 'numerals') for (let h = 0; h < 12; h++) markers.push([1.6, 7, 90, h / 12 * 2 * Math.PI, false]);
    if (state.dial === 'index') {
      for (let h = 1; h < 12; h++) markers.push([4.4, 19, 82.5, h / 12 * 2 * Math.PI, false]);
      markers.push([3.4, 19, null, -3.2, false], [3.4, 19, null, 3.2, false]);
    }
    if (state.dial === 'quiet') for (let h = 0; h < 12; h++) markers.push(h % 3 ? [3.4, 3.4, 86, h / 12 * 2 * Math.PI, true] : [2.6, 12, 84.5, h / 12 * 2 * Math.PI, true]);
    if (night && ['roman', 'sector', 'hairline'].includes(state.dial)) for (let h = 0; h < 12; h++) markers.push([2.6, 2.6, state.dial === 'roman' ? 86.5 : 82, h / 12 * 2 * Math.PI, true]);
    const applied = el('g', {}, svg);
    const shadowLayer = el('g', { filter: 'url(#cast)' }, applied);
    const lumeIn = night || state.dial === 'index';
    for (const [mw, ml, r, a, round] of markers) {
      const tr = r === null ? `translate(${a} -82)` : `translate(${polar(r, a).join(' ')}) rotate(${deg(a)})`;
      const rx = round ? Math.min(mw, ml) / 2 : Math.min(mw, ml) * 0.12;
      const box = { x: -mw / 2, y: -ml / 2, width: mw, height: ml, rx };
      el('rect', { ...box, class: 'body', transform: tr }, shadowLayer);
      const g = el('g', { transform: r === null ? `translate(${a - 0.22} -82.3)` : `translate(${(polar(r, a)[0] - 0.22).toFixed(3)} ${(polar(r, a)[1] - 0.3).toFixed(3)}) rotate(${deg(a)})` }, applied);
      el('rect', { ...box, class: 'edge' }, g);
      const b = el('g', { transform: tr }, applied);
      el('rect', { ...box, class: night ? 'steel' : 'body' }, b);
      if (lumeIn) {
        const ins = round ? Math.min(mw, ml) * 0.2 : mw * 0.24;
        const insY = round ? ins : ml * 0.08;
        el('rect', { x: -mw / 2 + ins, y: -ml / 2 + insY, width: mw - 2 * ins, height: ml - 2 * insY, rx: round ? (mw - 2 * ins) / 2 : rx * 0.5, class: 'lume', filter: night ? 'url(#glow)' : '' }, b);
      }
    }

    // Hands.
    const H = HANDS[state.dial];
    const hand = ([L, tail, wb, wt, tip], lift, hasLume) => {
      const b = wb / 2, t = wt / 2;
      const holder = el('g', { filter: `url(#${lift})` }, svg);
      const g = el('g', {}, holder);
      if (tip === 'leaf') {
        const id = 'clip' + Math.random().toString(36).slice(2);
        const T = L + tail, y = (f) => (tail - f * T).toFixed(3), w = t;
        const d = `M ${-b} ${tail} L ${b} ${tail} Q ${w * 0.9} ${y(0.3)} ${w} ${y(0.58)} Q ${w * 0.95} ${y(0.86)} 0 ${-L} ` +
          `Q ${-w * 0.95} ${y(0.86)} ${-w} ${y(0.58)} Q ${-w * 0.9} ${y(0.3)} ${-b} ${tail} Z`;
        const cp = el('clipPath', { id }, defs);
        el('path', { d }, cp);
        el('path', { d, class: 'hand' }, g);
        el('rect', { x: -w - 1, y: -L - 1, width: w + 1, height: T + 2, class: 'hand-light', 'clip-path': `url(#${id})` }, g);
      } else if (tip === 'round') {
        const id = 'clip' + Math.random().toString(36).slice(2);
        const cp = el('clipPath', { id }, defs);
        el('rect', { x: -b, y: -L, width: 2 * b, height: L + b, rx: b }, cp);
        el('rect', { x: -b, y: -L, width: 2 * b, height: L + b, rx: b, class: 'hand' }, g);
        el('rect', { x: -b, y: -L, width: b, height: L + b, class: 'hand-light', 'clip-path': `url(#${id})` }, g);
      } else {
        const neck = tip === 'point' ? -(L - t * 3) : -L;
                el('polygon', { points: pts([[0, tail], [-b, tail], [-t, neck], [0, -L]]), class: 'hand-light' }, g);
        el('polygon', { points: pts([[0, tail], [b, tail], [t, neck], [0, -L]]), class: 'hand' }, g);
      }
      if (hasLume) {
        const ya = 0.24 * L;
        const yb = tip === 'point' ? L - wt * 1.9 : L - wt * 0.35;
        const half = (y) => (b + (t - b) * (y + tail) / (L + tail)) * 0.52;
        let p;
        if (tip === 'leaf') {
          const lb = b * 0.2, lw = t * 0.24, y0 = -0.34 * L, y1 = -0.9 * L, T = y1 - y0, yy = (f) => (y0 + f * T).toFixed(3);
          p = el('path', { d: `M ${-lb} ${y0} L ${lb} ${y0} Q ${lw * 0.9} ${yy(0.3)} ${lw} ${yy(0.58)} Q ${lw * 0.95} ${yy(0.86)} 0 ${y1} Q ${-lw * 0.95} ${yy(0.86)} ${-lw} ${yy(0.58)} Q ${-lw * 0.9} ${yy(0.3)} ${-lb} ${y0} Z` }, g);
        } else if (tip === 'round') {
          const lw = wb * 0.5;
          p = el('rect', { x: -lw / 2, y: -(yb - lw * 0.3), width: lw, height: yb - ya - lw * 0.3, rx: lw / 2 }, g);
        } else {
          const list = [[-half(ya), -ya], [half(ya), -ya], [half(yb), -yb]];
          if (tip === 'point') list.push([0, -(yb + half(yb) * 1.6)]);
          list.push([-half(yb), -yb]);
          p = el('polygon', { points: pts(list) }, g);
        }
        p.setAttribute('class', 'lume' + (night ? '' : ' lume-day'));
        if (night) p.setAttribute('filter', 'url(#glow)');
      }
      return g;
    };
    arms.hour = hand(H.hour, 'lift1', night || state.dial === 'index');
    arms.min = hand(H.minute, 'lift2', night || state.dial === 'index');
    const cap = el('g', { filter: 'url(#lift2)' }, svg);
    el('circle', { r: H.cap / 2, fill: 'url(#dome)' }, cap);

    const holder = el('g', { filter: 'url(#lift3)' }, svg);
    arms.sec = el('g', {}, holder);
    const [sl, st, sw] = H.sec;
    el('rect', { x: -sw / 2, y: -sl, width: sw, height: sl + st, class: 'accent' }, arms.sec);
    el('rect', { x: -sw / 2, y: -sl, width: sw * 0.4, height: sl - 2, class: 'needle-light' }, arms.sec);
    if (H.counter) el('circle', { cx: 0, cy: H.counter[1], r: H.counter[0] / 2, class: 'accent' }, arms.sec);
    if (night) el('circle', { cx: 0, cy: state.dial === 'quiet' ? -68 : -70, r: 1.2, class: 'lume', filter: 'url(#glow)' }, arms.sec);
    el('circle', { r: H.secCap / 2, fill: 'url(#dome-accent)' }, svg);
    el('circle', { r: 0.8, fill: 'url(#dome-pin)' }, svg);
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
