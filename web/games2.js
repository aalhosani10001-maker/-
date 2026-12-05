// ألعاب الحركة: سحب وإفلات، فقاعات، بالونات، قطار
// سحب عنصر إلى هدف؛ onDrop يرجع صح/خطأ. الضغط بدون سحب يجرّب أول هدف (للأطفال الصغار)
function drag(el, sel, onDrop) {
  el.classList.add('drag');
  el.onpointerdown = e => {
    if (el.dataset.done) return;
    e.preventDefault(); el.setPointerCapture(e.pointerId);
    const x0 = e.clientX, y0 = e.clientY; let moved = false;
    el.style.transition = 'none'; el.classList.add('dragging'); Sfx.tap();
    el.onpointermove = m => {
      const dx = m.clientX - x0, dy = m.clientY - y0;
      if (Math.abs(dx) + Math.abs(dy) > 8) moved = true;
      el.style.transform = `translate(${dx}px,${dy}px) scale(1.12)`;
      document.querySelectorAll(sel).forEach(t => t.classList.remove('over'));
      const t = hit(m); if (t) t.classList.add('over');
    };
    el.onpointerup = el.onpointercancel = u => {
      el.onpointermove = el.onpointerup = el.onpointercancel = null; el.classList.remove('dragging');
      document.querySelectorAll(sel).forEach(t => t.classList.remove('over'));
      const t = moved ? hit(u) : null;
      el.style.transition = 'transform .3s'; el.style.transform = '';
      if (t && onDrop(t)) el.dataset.done = 1;
    };
  };
  const hit = e => { el.style.visibility = 'hidden'; const t = document.elementFromPoint(e.clientX, e.clientY); el.style.visibility = '';
    return t && t.closest(sel); };
}

Object.assign(Q, {
  // فقاعات تطلع لفوق: فرقع فقاعات الحرف المطلوب
  bubbles(st, G) {
    const L = tgt(G, D.letters, x => 'b:' + x[0]), t = P.bubbles(L), need = 5;
    let got = 0;
    prompt(st, t, sp(t, 'l:' + L[0]), h('span', { class: 'pletter' }, L[0]));
    const score = h('div', { class: 'score' }, '0 / ' + need);
    const sky = h('div', { class: 'sky' }); st.append(score, sky);
    const pool = [L, ...others(D.letters, 3, x => x === L)];
    const spawn = () => {
      if (!sky.isConnected) return clearInterval(tm);
      const ok = Math.random() < 0.45, x = ok ? L : pick(pool.slice(1));
      const b = h('button', { class: 'bubble-b', style: { left: (4 + Math.random() * 74) + '%', animationDuration: (6 + Math.random() * 3) + 's',
        background: `hsl(${rnd(360)} 90% 85% / .75)` } }, x[0]);
      b.onanimationend = () => b.remove();
      b.onpointerdown = () => {
        if (b.dataset.p) return;
        if (x === L) { b.dataset.p = 1; b.classList.add('popped'); Sfx.pop(); setTimeout(() => b.remove(), 300);
          score.textContent = ++got + ' / ' + need; wiggle(score);
          if (got === need) { clearInterval(tm); G.answer(true, null, 'b:' + L[0]); } }
        else { Sfx.no(); wiggle(b); }
      };
      sky.append(b);
    };
    const tm = setInterval(spawn, 850); spawn();
  },
  // أكمل الكلمة: اسحب الحرف الأول إلى مكانه
  complete(st, G, world, names) {
    let word, pic;
    if (names) { const n = tgt(G, D.names, x => 'cn:' + x[0]); word = n[0]; pic = n[1] === 'b' ? '👦' : '👧'; }
    else if (G.fix != null) { const x = pick(D.letters[G.fix][2]); word = x[0]; pic = x[1]; }
    else { const x = weighted(allWords(), y => 'cw:' + y.w); word = x.w; pic = x.e; }
    const f = firstL(word), t = P.complete();
    prompt(st, t, sp(t));
    const slot = h('span', { class: 'slot-l drop' }, '؟');
    st.append(h('div', { class: 'cword' }, emo(pic, 'big'), h('div', { class: 'wline' }, slot, h('span', null, plain(word).slice(1)))));
    const tiles = h('div', { class: 'tiles' });
    shuffle([f, ...others(D.letters.map(x => x[0]), 2, x => x === f)]).forEach(c => {
      const b = h('div', { class: 'tile-l' }, c);
      drag(b, '.slot-l', () => {
        if (c !== f) { G.answer(false, b, 'cw:' + word); return false; }
        slot.textContent = f; slot.classList.add('filled'); b.style.visibility = 'hidden';
        G.answer(true, null, 'cw:' + word, () => setTimeout(() => sayW(word), 600)); return true;
      });
      tiles.append(b);
    });
    st.append(tiles);
  },
  completeName(st, G, world) { Q.complete(st, G, world, true); },
  // أطعم الحيوان: اسحب أكله إلى فمه
  feed(st, G) {
    const keys = Object.keys(FOOD), k = weighted(keys, x => 'fd:' + x), a = D.animals.find(x => x[0] === k), t = P.feed(k);
    prompt(st, t, sp(t));
    const pet = h('div', { class: 'pet drop' }, a[1], h('span', { class: 'yum' }, '😋'));
    st.append(pet);
    const foods = [FOOD[k]]; keys.forEach(x => { if (foods.length < 3 && !foods.some(f => f[0] === FOOD[x][0])) foods.push(FOOD[x]); });
    const tray = h('div', { class: 'tiles' });
    shuffle(foods).forEach(fd => {
      const b = h('div', { class: 'tile-f' }, fd[0]);
      drag(b, '.pet', () => {
        if (fd !== FOOD[k]) { G.answer(false, b, 'fd:' + k); return false; }
        b.style.visibility = 'hidden'; pet.classList.add('eat');
        G.answer(true, null, 'fd:' + k, () => setTimeout(() => Voice.say(null, fd[1]), 600)); return true;
      });
      tray.append(b);
    });
    st.append(tray);
  },
  // فرقع عدد البالونات المطلوب — يعدّ معه بصوت
  balloons(st, G) {
    const n = 2 + rnd(7), t = P.balloons(n); let got = 0;
    prompt(st, t, sp(t), h('span', { class: 'pletter num' }, String(n)));
    const score = h('div', { class: 'score big' }, '0'), sky = h('div', { class: 'sky' }); st.append(score, sky);
    const spawn = () => {
      if (!sky.isConnected) return clearInterval(tm);
      const b = h('button', { class: 'balloon', style: `left:${4 + Math.random() * 76}%;animation-duration:${7 + Math.random() * 3}s;--c:${PAL[rnd(PAL.length)]}` });
      b.onanimationend = () => b.remove();
      b.onpointerdown = () => {
        if (b.dataset.p || got >= n) return;
        b.dataset.p = 1; b.classList.add('popped'); Sfx.pop(); setTimeout(() => b.remove(), 250);
        got++; score.textContent = got; wiggle(score); sayW(D.numbers[got - 1][1]);
        if (got === n) { clearInterval(tm); sky.classList.add('away'); setTimeout(() => G.answer(true, null, 'bl:' + n), 900); }
      };
      sky.append(b);
    };
    const tm = setInterval(spawn, 700); spawn(); spawn();
  },
  // قطار الأرقام: رتّب العربات من الأصغر
  order(st, G) {
    const start = 1 + rnd(6), nums = [0, 1, 2, 3, 4].map(i => start + i), t = P.order();
    prompt(st, t, sp(t));
    const train = h('div', { class: 'train' }, h('span', { class: 'engine' }, '🚂'),
      nums.map(v => h('div', { class: 'wagon drop', 'data-v': v })));
    st.append(train);
    const tiles = h('div', { class: 'tiles' }); let left = 5;
    shuffle(nums).forEach(v => {
      const b = h('div', { class: 'tile-n' }, String(v));
      drag(b, '.wagon', w => {
        if (w.dataset.v != v || w.textContent) { Sfx.no(); return false; }
        w.textContent = v; w.classList.add('filled'); b.style.visibility = 'hidden'; Sfx.pop(); sayW(D.numbers[v - 1][1]);
        if (--left === 0) { train.classList.add('go'); G.answer(true, null, 'or'); }
        return true;
      });
      tiles.append(b);
    });
    st.append(tiles);
  },
  // السلّتان: فواكه أو حيوانات
  sortKind(st, G) {
    const t = P.sortKind(); prompt(st, t, sp(t));
    const items = shuffle([...others(D.fruits, 3, () => false).map(x => [x, 'f']), ...others(D.animals, 3, () => false).map(x => [x, 'a'])]);
    sortBoard(st, G, [['f', '🧺', 'فَوَاكِه', '#FFE0EA'], ['a', '🏡', 'حَيَوَانَات', '#DDF4E4']], items);
  },
  // سلال الألوان
  sortColor(st, G) {
    const t = P.sortColor(); prompt(st, t, sp(t));
    const cols = ['أَحْمَر', 'أَصْفَر', 'أَخْضَر'];
    const items = shuffle(cols.flatMap(c => others(D.fruits.filter(f => f[2] === c), 2, () => false).map(f => [f, c])));
    sortBoard(st, G, cols.map(c => [c, '', c, D.colors.find(x => x[0] === c)[1]]), items);
  },
});

function sortBoard(st, G, baskets, items) {
  const row = h('div', { class: 'baskets' }, baskets.map(([id, ic, name, bg]) =>
    h('div', { class: 'basket drop', 'data-id': id, style: { background: bg } }, h('div', { class: 'bname' }, ic + ' ' + name), h('div', { class: 'bin' }))));
  const tray = h('div', { class: 'tiles' }); let left = items.length;
  items.forEach(([x, id]) => {
    const b = h('div', { class: 'tile-f' }, x[1]);
    drag(b, '.basket', bk => {
      if (bk.dataset.id !== id) { Sfx.no(); return false; }
      bk.querySelector('.bin').append(h('span', { class: 'pop-in' }, x[1])); b.remove(); Sfx.pop(); sayW(x[0]);
      if (--left === 0) G.answer(true, null, 'sort');
      return true;
    });
    tray.append(b);
  });
  st.append(row, tray);
}
