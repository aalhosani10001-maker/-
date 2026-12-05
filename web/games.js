// الألعاب: محرك واحد + أنواع الأسئلة
const TITLES = { findLetter: 'أَيْنَ الحَرْف؟', pickPic: 'صُورَة تَبْدَأ بِالحَرْف', trace: 'اُرْسُمِ الحَرْف', memory: 'الذَّاكِرَة',
  whereIs: 'أَيْنَ؟', shadow: 'لِمَنْ هَذَا الظِّلّ؟', whereShape: 'أَيْنَ الشَّكْل؟', whereColor: 'أَيْنَ اللَّوْن؟',
  firstLetter: 'بِأَيِّ حَرْفٍ يَبْدَأ؟', count: 'عُدّ وَاخْتَر', connect: 'وَصِّل' };
const ROUNDS = { trace: 3, connect: 3, memory: 1 };

function startGame(type, world, arg) { go(gameScreen, type, world, arg); }

function gameScreen(type, world, arg) {
  const total = ROUNDS[type] || 5, w = W(world);
  const G = { i: 0, first: true, busy: false, arg };
  const dots = h('div', { class: 'dots' }, Array.from({ length: total }, () => h('i')));
  const stage = h('div', { class: 'stage' });
  const el = h('div', { class: 'game' }, bar(TITLES[type], w.fg), total > 1 ? dots : null, stage);

  G.answer = (ok, btn, key, after) => {
    if (G.busy) return;
    if (key) mark(key, ok && G.first);
    if (ok) {
      G.busy = true; if (btn) btn.classList.add('right');
      if (G.first) { S.stars++; save(); }
      cheer(true, !!after); if (after) after();
      setTimeout(() => { dots.children[G.i] && dots.children[G.i].classList.add('done'); G.i++; G.first = true; G.busy = false;
        G.i >= total ? finish(type, world, arg) : ask(); }, 1600);
    } else {
      G.first = false; if (btn) { btn.classList.remove('shake'); void btn.offsetWidth; btn.classList.add('shake'); }
      cheer(false);
    }
  };
  const ask = () => { stage.innerHTML = ''; Voice.stop(); Q[type](stage, G, world); };
  setTimeout(ask, 0);
  return el;
}

// زر خيار
function opt(content, ok, G, key, cls, after) {
  const b = h('button', { class: 'opt ' + (cls || '') });
  if (typeof content === 'string' && content.startsWith('<')) b.innerHTML = content; else b.append(content);
  b.onclick = () => { Sfx.tap(); G.answer(ok, b, key, after); };
  return b;
}
// سطر السؤال مع زر إعادة الصوت
function prompt(stage, text, speak, extra) {
  stage.append(h('div', { class: 'prompt' },
    h('button', { class: 'round spk', onclick: () => { Sfx.tap(); speak(); } }, '🔊'),
    h('div', { class: 'ptext' }, text), extra || null));
  setTimeout(speak, 300);
}
function others(list, n, not) { return shuffle(list.filter(x => !not(x))).slice(0, n); }
const allWords = () => D.letters.flatMap(L => L[2].map(x => ({ w: x[0], e: x[1], L: L[0] })));

const Q = {
  findLetter(st, G) {
    const L = weighted(D.letters, x => 'l:' + x[0]);
    const t = 'أَيْنَ حَرْفُ ' + L[1] + '؟';
    prompt(st, t, () => Voice.keys.has('l:' + L[0]) ? Voice.say('l:' + L[0]) : Voice.say(null, t));
    const os = shuffle([L, ...others(D.letters, 3, x => x === L)]);
    st.append(h('div', { class: 'opts four' }, os.map(x => opt(h('span', { class: 'ltr', style: { color: PAL[D.letters.indexOf(x) % PAL.length] } }, x[0]), x === L, G, 'l:' + L[0]))));
  },
  pickPic(st, G) {
    const L = weighted(D.letters, x => 'l:' + x[0]);
    const right = pick(L[2]);
    const t = 'أَيُّ صُورَةٍ تَبْدَأُ بِحَرْفِ ' + L[1] + '؟';
    prompt(st, t, () => Voice.keys.has('l:' + L[0]) ? Voice.say('l:' + L[0]) : Voice.say(null, t), h('span', { class: 'pletter' }, L[0]));
    const used = new Set([right[1]]);
    const wrong = shuffle(allWords().filter(x => x.L !== L[0])).filter(x => !used.has(x.e) && used.add(x.e)).slice(0, 2);
    const os = shuffle([{ w: right[0], e: right[1], ok: true }, ...wrong]);
    st.append(h('div', { class: 'opts three' }, os.map(x => opt(h('span', { class: 'emo' }, x.e), !!x.ok, G, 'l:' + L[0], '', () => setTimeout(() => sayW(x.w), 900)))));
  },
  whereIs(st, G, world) {
    const list = world === 'animals' ? D.animals : D.fruits;
    const T = weighted(list, x => wk(x[0]));
    const t = 'أَيْنَ ' + T[0] + '؟';
    prompt(st, t, () => Voice.keys.has(wk(T[0])) ? Voice.say(wk(T[0])) : Voice.say(null, t));
    const os = shuffle([T, ...others(list, 2, x => x === T)]);
    st.append(h('div', { class: 'opts three' }, os.map(x => opt(h('span', { class: 'emo' }, x[1]), x === T, G, wk(T[0])))));
  },
  shadow(st, G, world) {
    const list = world === 'animals' ? D.animals : D.fruits;
    const T = weighted(list, x => 'sh:' + x[0]);
    const t = 'لِمَنْ هَذَا الظِّلُّ؟';
    prompt(st, t, () => Voice.say(null, t));
    const sh = h('div', { class: 'shadow' }, T[1]); st.append(sh);
    const os = shuffle([T, ...others(list, 2, x => x === T)]);
    st.append(h('div', { class: 'opts three' }, os.map(x => opt(h('span', { class: 'emo' }, x[1]), x === T, G, 'sh:' + T[0], '',
      () => { sh.classList.add('lit'); setTimeout(() => sayW(T[0]), 900); }))));
  },
  whereShape(st, G) {
    const T = weighted(D.shapes, x => wk(x[0]));
    const t = 'أَيْنَ ' + T[0] + '؟';
    prompt(st, t, () => Voice.keys.has(wk(T[0])) ? Voice.say(wk(T[0])) : Voice.say(null, t));
    const os = shuffle([T, ...others(D.shapes, 2, x => x === T)]);
    st.append(h('div', { class: 'opts three' }, os.map((x, i) => opt(shapeSvg(x[1], PAL[(i * 2 + 1) % PAL.length]), x === T, G, wk(T[0]), 'shp'))));
  },
  whereColor(st, G) {
    const T = weighted(D.colors, x => wk(x[0]));
    const t = 'أَيْنَ اللَّوْنُ ' + T[0] + '؟';
    prompt(st, t, () => Voice.keys.has(wk(T[0])) ? Voice.say(wk(T[0])) : Voice.say(null, t));
    const os = shuffle([T, ...others(D.colors, 3, x => x === T)]);
    st.append(h('div', { class: 'opts four' }, os.map(x => opt(h('span', { class: 'dot big', style: { background: x[1] } }), x === T, G, wk(T[0])))));
  },
  firstLetter(st, G) {
    const T = weighted(D.names, x => 'fl:' + x[0]);
    const f = firstL(T[0]);
    const t = 'بِأَيِّ حَرْفٍ يَبْدَأُ اسْمُ ' + T[0] + '؟';
    prompt(st, t, () => Voice.keys.has(wk(T[0])) ? Voice.say(wk(T[0])) : Voice.say(null, t));
    st.append(h('div', { class: 'namecard' }, h('span', { class: 'emo' }, T[1] === 'b' ? '👦' : '👧'), h('span', { class: 'nmbig' }, h('b', null, '؟'), plain(T[0]).slice(1))));
    const os = shuffle([f, ...others(D.letters.map(x => x[0]), 2, x => x === f)]);
    st.append(h('div', { class: 'opts three' }, os.map(x => opt(h('span', { class: 'ltr' }, x), x === f, G, 'fl:' + T[0], '',
      () => { st.querySelector('.nmbig b').textContent = f; setTimeout(() => sayW(T[0]), 900); }))));
  },
  count(st, G) {
    const T = weighted(D.numbers, x => 'c:' + x[0]);
    const t = 'كَمْ عَدَدُهَا؟';
    prompt(st, t, () => Voice.say(null, t));
    st.append(h('div', { class: 'pile' }, Array.from({ length: T[0] }, (_, k) => h('span', { class: 'pop-in', style: { animationDelay: k * 80 + 'ms' } }, T[2]))));
    const os = shuffle([T, ...others(D.numbers, 2, x => x === T)]);
    st.append(h('div', { class: 'opts three' }, os.map(x => opt(h('span', { class: 'num' }, String(x[0])), x === T, G, 'c:' + T[0], '',
      () => setTimeout(() => Voice.say('w:' + plain(T[1]), T[1]), 900)))));
  },
  connect(st, G) {
    const set = shuffle(D.numbers.slice(0, 6)).slice(0, 3);
    const t = 'وَصِّلِ الرَّقْمَ بِالعَدَدِ';
    prompt(st, t, () => Voice.say(null, t));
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
        Voice.say('w:' + plain(D.numbers[b.dataset.n - 1][1]), D.numbers[b.dataset.n - 1][1]); Sfx.pop(); sel = null;
        if (++done === 3) G.answer(true, null, null);
      } else { sel.classList.remove('sel'); G.answer(false, b, null); sel = null; }
    };
    set.forEach(n => L.append(h('button', { class: 'cbtn grp', 'data-n': n[0], onclick: e => tap(e.currentTarget) }, n[2].repeat(n[0]))));
    shuffle(set).forEach(n => R.append(h('button', { class: 'cbtn', 'data-n': n[0], onclick: e => tap(e.currentTarget) }, h('span', { class: 'num' }, String(n[0])))));
    box.append(svg, R, L); st.append(box);
  },
  memory(st, G, world) {
    const t = 'اِقْلِبْ بِطَاقَتَيْنِ مُتَشَابِهَتَيْن';
    prompt(st, t, () => Voice.say(null, t));
    let pairs;
    if (world === 'letters') pairs = shuffle(D.letters).slice(0, 6).map(L => { const x = pick(L[2]); return [{ s: L[0], c: 'ltr' }, { s: x[1], c: 'emo', w: x[0] }]; });
    else pairs = shuffle(world === 'animals' ? D.animals : D.fruits).slice(0, 6).map(x => [{ s: x[1], c: 'emo', w: x[0] }, { s: x[1], c: 'emo', w: x[0] }]);
    const cards = shuffle(pairs.flatMap((p, i) => p.map(c => Object.assign({ id: i }, c))));
    let open = [], left = 6, lock = false;
    const grid = h('div', { class: 'mem' }, cards.map(c => {
      const b = h('button', { class: 'mc' }, h('div', { class: 'back' }, '⭐'), h('div', { class: 'face ' + c.c }, c.s));
      b.onclick = () => {
        if (lock || b.classList.contains('open')) return;
        Sfx.flip(); b.classList.add('open'); open.push([b, c]);
        if (open.length < 2) return;
        const [[b1, c1], [b2, c2]] = open; open = [];
        if (c1.id === c2.id) {
          Sfx.ok(); setTimeout(() => { b1.classList.add('match'); b2.classList.add('match'); }, 250);
          const w = c1.w || c2.w; if (w) setTimeout(() => sayW(w), 300);
          if (--left === 0) setTimeout(() => G.answer(true, null, null), 700);
        } else { lock = true; setTimeout(() => { b1.classList.remove('open'); b2.classList.remove('open'); lock = false; }, 900); }
      };
      return b;
    }));
    st.append(grid);
  },
  trace(st, G) {
    const li = G.arg != null ? (G.arg + G.i) % D.letters.length : D.letters.indexOf(weighted(D.letters, x => 'tr:' + x[0]));
    const L = D.letters[li];
    const t = 'اُرْسُمْ حَرْفَ ' + L[1] + ' بِإِصْبَعِك';
    prompt(st, t, () => Voice.keys.has('l:' + L[0]) ? Voice.say('l:' + L[0]) : Voice.say(null, t));
    const size = Math.max(200, Math.min(innerWidth - 40, innerHeight - 170, 440)), px = Math.round(size * 2);
    const cv = h('canvas', { class: 'trace', width: px, height: px, style: { width: size + 'px', height: size + 'px' } });
    const ink = h('canvas', { class: 'ink', width: px, height: px, style: { width: size + 'px', height: size + 'px' } });
    const wrap = h('div', { class: 'tracewrap', style: { width: size + 'px', height: size + 'px' } }, cv, ink);
    const area = h('div', { class: 'trace-area' }, wrap); st.append(area);
    const g = cv.getContext('2d'), k = ink.getContext('2d');
    const font = `800 ${px * 0.62}px Baloo, sans-serif`;
    let mask = null, total = 0;
    document.fonts.load(font).finally(() => {
      g.font = font; g.textAlign = 'center'; g.direction = 'rtl';
      const m = g.measureText(L[0]), hgt = m.actualBoundingBoxAscent + m.actualBoundingBoxDescent;
      const y = px / 2 + (m.actualBoundingBoxAscent - hgt / 2);
      g.fillStyle = '#EDE7FF'; g.fillText(L[0], px / 2, y);
      g.setLineDash([10, 14]); g.lineWidth = 5; g.strokeStyle = '#B9A8F0'; g.strokeText(L[0], px / 2, y);
      const d = g.getImageData(0, 0, px, px).data; mask = new Uint8Array(px * px / 64);
      for (let yy = 0; yy < px; yy += 8) for (let xx = 0; xx < px; xx += 8) if (d[(yy * px + xx) * 4 + 3] > 40) { mask[(yy / 8) * (px / 8) + xx / 8] = 1; total++; }
    });
    let drawing = false, last = null, hue = rnd(360);
    const pos = e => { const r = ink.getBoundingClientRect(); return [(e.clientX - r.left) * 2, (e.clientY - r.top) * 2]; };
    ink.onpointerdown = e => { drawing = true; last = pos(e); ink.setPointerCapture(e.pointerId); };
    ink.onpointermove = e => {
      if (!drawing) return; const p = pos(e); hue = (hue + 3) % 360;
      k.strokeStyle = `hsl(${hue} 85% 60%)`; k.lineWidth = px * 0.075; k.lineCap = k.lineJoin = 'round';
      k.beginPath(); k.moveTo(last[0], last[1]); k.lineTo(p[0], p[1]); k.stroke(); last = p;
    };
    const check = manual => {
      if (!mask || !total) return;
      const d = k.getImageData(0, 0, px, px).data; let hit = 0, ink1 = 0, out = 0;
      for (let yy = 0; yy < px; yy += 8) for (let xx = 0; xx < px; xx += 8) {
        const on = d[(yy * px + xx) * 4 + 3] > 40, m = mask[(yy / 8) * (px / 8) + xx / 8];
        if (on) { ink1++; if (!m) out++; } if (on && m) hit++;
      }
      const cov = hit / total, spill = ink1 ? out / ink1 : 1;
      if (cov > 0.55 && spill < 0.55) { ink.onpointerdown = null; drawing = false; wrap.classList.add('glow'); G.answer(true, null, 'tr:' + L[0]); }
      else if (manual) { G.answer(false, null, 'tr:' + L[0]); k.clearRect(0, 0, px, px); }
    };
    ink.onpointerup = ink.onpointercancel = () => { drawing = false; check(false); };
    area.append(h('div', { class: 'row tbtns' },
      h('button', { class: 'pill alt', onclick: () => { Sfx.tap(); k.clearRect(0, 0, px, px); } }, '🧽 اِمْسَح'),
      h('button', { class: 'pill', onclick: () => check(true) }, '✅ خَلَّصْت')));
  },
};

/* نهاية الجولة: مكافأة في الحديقة */
function finish(type, world, arg) {
  let newA = null;
  const free = D.animals.map((_, i) => i).filter(i => !S.garden.includes(i));
  if (free.length) { newA = free[0]; S.garden.push(newA); }
  S.plays++; save(); Sfx.win(); confetti(true);
  const a = newA != null ? D.animals[newA] : null;
  const ov = h('div', { class: 'overlay' }, h('div', { class: 'card big-card pop-in' },
    h('div', { class: 'cardline' }, '🎉 ' + fill(pick(D.praise[S.g]))),
    a ? h('div', { class: 'cardpic bounce' }, a[1]) : h('div', { class: 'cardpic bounce' }, '🏆'),
    h('div', { class: 'cardname' }, a ? a[0] + (S.g === 'g' ? ' جَاچ فِي حَدِيقَتِچ!' : ' جَاك فِي حَدِيقَتِك!') : 'كُلّ الحَيَوَانَات فِي الحَدِيقَة!'),
    h('div', { class: 'row' },
      h('button', { class: 'pill', onclick: () => { ov.remove(); stack.pop(); startGame(type, world, arg); } }, '🔁 مَرَّة ثَانِيَة'),
      h('button', { class: 'pill alt', onclick: () => { ov.remove(); back(); } }, '🏠 رُجُوع'))));
  document.body.append(ov);
  if (a) setTimeout(() => sayW(a[0]), 900);
}
