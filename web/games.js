// محرك الألعاب + ألعاب الاختيار واللوحات
const ROUNDS = { trace: 3, connect: 3, memory: 1, bubbles: 1, sortKind: 1, sortColor: 1, order: 2, balloons: 3 };

function startGame(type, world, opts) { go(gameScreen, type, world, opts || {}); }

function gameScreen(type, world, opts) {
  const total = opts.rounds || ROUNDS[type] || 5, w = W(world);
  const G = { i: 0, first: true, busy: false, fix: opts.fix, world };
  const dots = h('div', { class: 'dots' }, Array.from({ length: total }, () => h('i')));
  const stage = h('div', { class: 'stage' });
  const el = h('div', { class: 'game' }, bar(GAME_INFO[type][0], w.fg), total > 1 ? dots : null, stage);

  G.answer = (ok, btn, key, after) => {
    if (G.busy) return;
    if (key) mark(key, ok && G.first);
    if (ok) {
      G.busy = true; if (btn) btn.classList.add('right');
      if (G.first) { S.stars++; save(); }
      cheer(true, !!after); if (after) after();
      setTimeout(() => {
        if (!el.isConnected) return;
        dots.children[G.i] && dots.children[G.i].classList.add('done'); G.i++; G.first = true; G.busy = false;
        if (G.i < total) return ask();
        opts.onDone ? opts.onDone() : finish(type, world, opts);
      }, 1700);
    } else {
      G.first = false; if (btn) { btn.classList.remove('shake'); void btn.offsetWidth; btn.classList.add('shake'); }
      cheer(false);
    }
  };
  const ask = () => { stage.innerHTML = ''; Voice.stop(); Q[type](stage, G, world); };
  setTimeout(ask, 0);
  return el;
}

/* أدوات مشتركة */
function opt(content, ok, G, key, cls, after) {
  const b = h('button', { class: 'opt ' + (cls || '') });
  if (typeof content === 'string' && content.startsWith('<')) b.innerHTML = content; else b.append(content);
  b.onclick = () => { Sfx.tap(); G.answer(ok, b, key, after); };
  return b;
}
const sp = (text, rec) => () => rec && Voice.keys.has(rec) ? Voice.say(rec) : Voice.say(null, text);
function prompt(stage, text, speak, extra) {
  stage.append(h('div', { class: 'prompt' },
    h('button', { class: 'round spk', 'aria-label': 'اسمع', onclick: () => { Sfx.tap(); speak(); } }, '🔊'),
    h('div', { class: 'ptext' }, text), extra || null));
  setTimeout(speak, 350);
}
const others = (list, n, not) => shuffle(list.filter(x => !not(x))).slice(0, n);
const tgt = (G, list, keyFn) => G.fix != null ? list[G.fix] : weighted(list, keyFn);
const allWords = () => D.letters.flatMap(L => L[2].map(x => ({ w: x[0], e: x[1], L: L[0] })));
const listOf = world => world === 'animals' ? D.animals : D.fruits;
const emo = (e, c) => h('span', { class: 'emo ' + (c || '') }, e);

const Q = {
  findLetter(st, G) {
    const L = tgt(G, D.letters, x => 'l:' + x[0]), t = P.whereLetter(L);
    prompt(st, t, sp(t, 'l:' + L[0]));
    st.append(h('div', { class: 'opts four' }, shuffle([L, ...others(D.letters, 3, x => x === L)]).map(x =>
      opt(h('span', { class: 'ltr', style: { color: PAL[D.letters.indexOf(x) % PAL.length] } }, x[0]), x === L, G, 'l:' + L[0]))));
  },
  pickPic(st, G) {
    const L = tgt(G, D.letters, x => 'l:' + x[0]), right = pick(L[2]), t = P.pickPic(L);
    prompt(st, t, sp(t, 'l:' + L[0]), h('span', { class: 'pletter' }, L[0]));
    const used = new Set([right[1]]);
    const wrong = shuffle(allWords().filter(x => x.L !== L[0])).filter(x => !used.has(x.e) && used.add(x.e)).slice(0, 2);
    st.append(h('div', { class: 'opts three' }, shuffle([{ w: right[0], e: right[1], ok: true }, ...wrong]).map(x =>
      opt(emo(x.e), !!x.ok, G, 'l:' + L[0], '', () => setTimeout(() => sayW(x.w), 700)))));
  },
  whereIs(st, G, world) {
    const list = listOf(world), T = tgt(G, list, x => wk(x[0])), t = P.where(T[0]);
    prompt(st, t, sp(t, wk(T[0])));
    st.append(h('div', { class: 'opts three' }, shuffle([T, ...others(list, 2, x => x === T)]).map(x => opt(emo(x[1]), x === T, G, wk(T[0])))));
  },
  shadow(st, G, world) {
    const list = listOf(world), T = tgt(G, list, x => 'sh:' + x[0]), t = P.shadow();
    prompt(st, t, sp(t));
    const sh = h('div', { class: 'shadow' }, T[1]); st.append(sh);
    st.append(h('div', { class: 'opts three' }, shuffle([T, ...others(list, 2, x => x === T)]).map(x => opt(emo(x[1]), x === T, G, 'sh:' + T[0], '',
      () => { sh.classList.add('lit'); setTimeout(() => sayW(T[0]), 700); }))));
  },
  odd(st, G, world) {
    const main = listOf(world), other = world === 'animals' ? D.fruits : D.animals;
    const three = others(main, 3, () => false), odd1 = pick(other), t = P.odd();
    prompt(st, t, sp(t));
    st.append(h('div', { class: 'opts four' }, shuffle([...three.map(x => [x, false]), [odd1, true]]).map(([x, ok]) =>
      opt(emo(x[1]), ok, G, 'odd:' + world, '', () => setTimeout(() => sayW(odd1[0]), 700)))));
  },
  whereShape(st, G) {
    const T = tgt(G, D.shapes, x => wk(x[0])), t = P.where(T[0]);
    prompt(st, t, sp(t, wk(T[0])));
    st.append(h('div', { class: 'opts three' }, shuffle([T, ...others(D.shapes, 2, x => x === T)]).map((x, i) =>
      opt(shapeSvg(x[1], PAL[(i * 2 + 1) % PAL.length]), x === T, G, wk(T[0]), 'shp'))));
  },
  whereColor(st, G) {
    const T = tgt(G, D.colors, x => wk(x[0])), t = P.whereColor(T[0]);
    prompt(st, t, sp(t, wk(T[0])));
    st.append(h('div', { class: 'opts four' }, shuffle([T, ...others(D.colors, 3, x => x === T)]).map(x =>
      opt(h('span', { class: 'dot big', style: { background: x[1] } }), x === T, G, wk(T[0])))));
  },
  firstLetter(st, G) {
    const T = tgt(G, D.names, x => 'fl:' + x[0]), f = firstL(T[0]), t = P.firstLetter(T[0]);
    prompt(st, t, sp(t));
    st.append(h('div', { class: 'namecard' }, emo(T[1] === 'b' ? '👦' : '👧'), h('span', { class: 'nmbig' }, h('b', null, '؟'), plain(T[0]).slice(1))));
    st.append(h('div', { class: 'opts three' }, shuffle([f, ...others(D.letters.map(x => x[0]), 2, x => x === f)]).map(x =>
      opt(h('span', { class: 'ltr' }, x), x === f, G, 'fl:' + T[0], '', () => { st.querySelector('.nmbig b').textContent = f; setTimeout(() => sayW(T[0]), 700); }))));
  },
  count(st, G) {
    const T = tgt(G, D.numbers, x => 'c:' + x[0]), t = P.count();
    prompt(st, t, sp(t));
    st.append(h('div', { class: 'pile' }, Array.from({ length: T[0] }, (_, k) => h('span', { class: 'pop-in', style: { animationDelay: k * 80 + 'ms' } }, T[2]))));
    st.append(h('div', { class: 'opts three' }, shuffle([T, ...others(D.numbers, 2, x => x === T)]).map(x =>
      opt(h('span', { class: 'num' }, String(x[0])), x === T, G, 'c:' + T[0], '', () => setTimeout(() => sayW(T[1]), 700)))));
  },
  connect(st, G) {
    const set = shuffle(D.numbers.slice(0, 6)).slice(0, 3), t = P.connect();
    prompt(st, t, sp(t));
    const box = h('div', { class: 'connect' }), svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    const L = h('div', { class: 'col' }), R = h('div', { class: 'col' });
    let sel = null, done = 0;
    const link = (a, b, c) => {
      const r0 = box.getBoundingClientRect(), ra = a.getBoundingClientRect(), rb = b.getBoundingClientRect();
      const ln = document.createElementNS('http://www.w3.org/2000/svg', 'line');
      const ax = ra.left < rb.left ? ra.right : ra.left, bx = ra.left < rb.left ? rb.left : rb.right;
      ln.setAttribute('x1', ax - r0.left); ln.setAttribute('y1', ra.top + ra.height / 2 - r0.top);
      ln.setAttribute('x2', bx - r0.left); ln.setAttribute('y2', rb.top + rb.height / 2 - r0.top);
      ln.setAttribute('stroke', c); svg.append(ln);
    };
    const tap = b => {
      if (b.classList.contains('right')) return; Sfx.tap();
      if (!sel || sel.parentNode === b.parentNode) { if (sel) sel.classList.remove('sel'); sel = b; b.classList.add('sel'); return; }
      if (sel.dataset.n === b.dataset.n) {
        const c = PAL[done % PAL.length]; link(sel, b, c); [sel, b].forEach(x => { x.classList.remove('sel'); x.classList.add('right'); x.style.borderColor = c; });
        sayW(D.numbers[b.dataset.n - 1][1]); Sfx.pop(); sel = null;
        if (++done === 3) G.answer(true, null, null);
      } else { sel.classList.remove('sel'); G.answer(false, b, null); sel = null; }
    };
    set.forEach(n => L.append(h('button', { class: 'cbtn grp', 'data-n': n[0], onclick: e => tap(e.currentTarget) }, n[2].repeat(n[0]))));
    shuffle(set).forEach(n => R.append(h('button', { class: 'cbtn', 'data-n': n[0], onclick: e => tap(e.currentTarget) }, h('span', { class: 'num' }, String(n[0])))));
    box.append(svg, R, L); st.append(box);
  },
  memory(st, G, world) {
    const t = P.memory(); prompt(st, t, sp(t));
    const pairs = world === 'letters'
      ? shuffle(D.letters).slice(0, 6).map(L => { const x = pick(L[2]); return [{ s: L[0], c: 'ltr' }, { s: x[1], c: 'emo', w: x[0] }]; })
      : shuffle(listOf(world)).slice(0, 6).map(x => [{ s: x[1], c: 'emo', w: x[0] }, { s: x[1], c: 'emo', w: x[0] }]);
    const cards = shuffle(pairs.flatMap((p, i) => p.map(c => Object.assign({ id: i }, c))));
    let open = [], left = 6, lock = false;
    st.append(h('div', { class: 'mem' }, cards.map(c => {
      const b = h('button', { class: 'mc' }, h('div', { class: 'back' }, '⭐'), h('div', { class: 'face ' + c.c }, c.s));
      b.onclick = () => {
        if (lock || b.classList.contains('open')) return;
        Sfx.flip(); b.classList.add('open'); open.push([b, c]);
        if (open.length < 2) return;
        const [[b1, c1], [b2, c2]] = open; open = [];
        if (c1.id === c2.id) {
          Sfx.ok(); setTimeout(() => { b1.classList.add('match'); b2.classList.add('match'); }, 250);
          const w = c1.w || c2.w; if (w) setTimeout(() => sayW(w), 300);
          if (--left === 0) setTimeout(() => G.answer(true, null, null), 800);
        } else { lock = true; setTimeout(() => { b1.classList.remove('open'); b2.classList.remove('open'); lock = false; }, 900); }
      };
      return b;
    })));
  },
  trace(st, G) {
    const L = G.fix != null ? D.letters[G.fix] : weighted(D.letters, x => 'tr:' + x[0]), t = P.trace(L);
    prompt(st, t, sp(t, 'l:' + L[0]));
    const size = Math.max(200, Math.min(innerWidth - 40, innerHeight - 170, 440)), px = Math.round(size * 2);
    const mk = c => h('canvas', { class: c, width: px, height: px, style: { width: size + 'px', height: size + 'px' } });
    const cv = mk('trace'), ink = mk('ink');
    const wrap = h('div', { class: 'tracewrap', style: { width: size + 'px', height: size + 'px' } }, cv, ink);
    const area = h('div', { class: 'trace-area' }, wrap); st.append(area);
    const g = cv.getContext('2d'), k = ink.getContext('2d'), font = `800 ${px * 0.62}px Baloo, sans-serif`;
    let mask = null, total = 0;
    document.fonts.load(font).finally(() => {
      g.font = font; g.textAlign = 'center'; g.direction = 'rtl';
      const m = g.measureText(L[0]), hgt = m.actualBoundingBoxAscent + m.actualBoundingBoxDescent;
      const y = px / 2 + (m.actualBoundingBoxAscent - hgt / 2);
      g.fillStyle = '#EDE7FF'; g.fillText(L[0], px / 2, y);
      g.setLineDash([10, 14]); g.lineWidth = 5; g.strokeStyle = '#B9A8F0'; g.strokeText(L[0], px / 2, y);
      // قناع موسّع: الرسم القريب من الحرف يُحسب صحيح (الطفل يرسم تقريبياً)
      const d = g.getImageData(0, 0, px, px).data, n = px / 8; mask = new Uint8Array(n * n); const core = [];
      for (let yy = 0; yy < n; yy++) for (let xx = 0; xx < n; xx++) if (d[(yy * 8 * px + xx * 8) * 4 + 3] > 40) core.push(yy * n + xx);
      total = core.length; const R = 6;
      core.forEach(i => { const cy = (i / n) | 0, cx = i % n;
        for (let dy = -R; dy <= R; dy++) for (let dx = -R; dx <= R; dx++) { const y2 = cy + dy, x2 = cx + dx;
          if (y2 >= 0 && y2 < n && x2 >= 0 && x2 < n && mask[y2 * n + x2] !== 2) mask[y2 * n + x2] = 1; } });
      core.forEach(i => mask[i] = 2);
    });
    let drawing = false, last = null, hue = rnd(360);
    const pos = e => { const r = ink.getBoundingClientRect(); return [(e.clientX - r.left) * 2, (e.clientY - r.top) * 2]; };
    ink.onpointerdown = e => { drawing = true; last = pos(e); ink.setPointerCapture(e.pointerId); };
    ink.onpointermove = e => {
      if (!drawing) return; const p = pos(e); hue = (hue + 3) % 360;
      k.strokeStyle = `hsl(${hue} 85% 60%)`; k.lineWidth = px * 0.075; k.lineCap = k.lineJoin = 'round';
      k.beginPath(); k.moveTo(last[0], last[1]); k.lineTo(p[0], p[1]); k.stroke(); last = p;
    };
    let tries = 0;
    const check = manual => {
      if (!mask || !total) return;
      const d = k.getImageData(0, 0, px, px).data, n = px / 8; let hit = 0, inkN = 0, out = 0;
      for (let yy = 0; yy < n; yy++) for (let xx = 0; xx < n; xx++) {
        if (d[(yy * 8 * px + xx * 8) * 4 + 3] <= 40) continue;
        const m = mask[yy * n + xx]; inkN++; if (!m) out++; if (m === 2) hit++;
      }
      const cov = hit / total, spill = inkN ? out / inkN : 1;
      // تقريبي يكفي: يغطي ثلث الحرف تقريباً ومعظم رسمه حول الحرف
      const good = manual ? (cov > 0.18 && spill < 0.8) || (++tries >= 2 && inkN > 20) : cov > 0.4 && spill < 0.6;
      if (good) { ink.onpointerdown = null; drawing = false; wrap.classList.add('glow'); G.answer(true, null, 'tr:' + L[0]); }
      else if (manual) { Voice.say(null, P.trace(L)); wiggle(wrap); }
    };
    ink.onpointerup = ink.onpointercancel = () => { drawing = false; check(false); };
    area.append(h('div', { class: 'row tbtns' },
      h('button', { class: 'pill alt', onclick: () => { Sfx.tap(); k.clearRect(0, 0, px, px); } }, '🧽 اِمْسَح'),
      h('button', { class: 'pill', onclick: () => check(true) }, '✅ خَلَّصْت')));
  },
};

/* نهاية اللعبة: حيوان جديد في الحديقة */
function finish(type, world, opts) {
  const a = rewardAnimal();
  S.plays++; save(); Sfx.win(); confetti(true);
  const ov = h('div', { class: 'overlay' }, h('div', { class: 'card big-card pop-in' },
    h('div', { class: 'cardline' }, '🎉 ' + fill(pick(D.praise[S.g]))),
    h('div', { class: 'cardpic bounce' }, a ? a[1] : '🏆'),
    h('div', { class: 'cardname' }, a ? P.newAnimal(a[0]) : 'كُلّ الحَيَوَانَات فِي الحَدِيقَة!'),
    h('div', { class: 'row' },
      h('button', { class: 'pill', onclick: () => { ov.remove(); stack.pop(); startGame(type, world, opts); } }, '🔁 مَرَّة ثَانِيَة'),
      h('button', { class: 'pill alt', onclick: () => { ov.remove(); back(); } }, '🏠 رُجُوع'))));
  document.body.append(ov);
  if (a) setTimeout(() => Voice.say(null, P.newAnimal(a[0])), 900);
}
function rewardAnimal() {
  const free = D.animals.map((_, i) => i).filter(i => !S.garden.includes(i));
  if (!free.length) return null;
  S.garden.push(free[0]); save(); return D.animals[free[0]];
}
