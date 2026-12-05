// الشاشات والتنقل
const W = id => D.worlds.find(w => w.id === id);
const wk = s => 'w:' + plain(s);          // مفتاح تسجيل كلمة
const sayW = s => Voice.say(wk(s), s);
let stack = [];

function go(fn, ...args) { stack.push([fn, args]); draw(); }
function back() { Sfx.tap(); Voice.stop(); if (stack.length > 1) stack.pop(); draw(); }
function home() { stack = [[homeScreen, []]]; draw(); }
function draw() {
  const [fn, args] = stack[stack.length - 1];
  document.querySelectorAll('.overlay').forEach(o => o.remove());
  const app = $('#app'); app.innerHTML = ''; app.append(fn(...args)); app.scrollTop = 0;
}

function bar(title, color) {
  return h('div', { class: 'bar' },
    h('button', { class: 'round', onclick: back, 'aria-label': 'رجوع' }, '➜'),
    h('div', { class: 'title', style: { color: color || '' } }, title),
    h('div', { class: 'stars' }, '⭐ ', String(S.stars)));
}

/* ---------- البداية ---------- */
function setupScreen() {
  let g = S.g;
  const inp = h('input', { class: 'name', placeholder: 'اكتب الاسم هنا', value: S.name, maxlength: 14 });
  const bb = h('button', { class: 'gbtn' + (g === 'b' ? ' on' : ''), onclick: () => { g = 'b'; bb.classList.add('on'); gb.classList.remove('on'); Sfx.tap(); } }, '👦', h('span', null, 'وَلَد'));
  const gb = h('button', { class: 'gbtn' + (g === 'g' ? ' on' : ''), onclick: () => { g = 'g'; gb.classList.add('on'); bb.classList.remove('on'); Sfx.tap(); } }, '👧', h('span', null, 'بِنْت'));
  setTimeout(() => Voice.say(null, P.welcome()), 600);
  return h('div', { class: 'setup' },
    h('div', { class: 'logo bounce' }, 'أَبْجَد'),
    h('p', { class: 'sub' }, 'نَتَعَلَّمُ وَنَلْعَبُ مَعًا'),
    h('div', { class: 'card setupcard' },
      h('label', null, 'مَا اسْمُ البَطَل؟'), inp,
      h('div', { class: 'grow' }, bb, gb),
      h('button', { class: 'big go', onclick: () => {
        S.name = inp.value.trim(); S.g = g; S.setup = 1; save(); Sfx.win(); confetti(true); home();
      } }, 'يَلَّا نَبْدَأ ✨')));
}

/* ---------- الرئيسية ---------- */
function homeScreen() {
  let holdT;
  const gear = h('button', { class: 'round gear', 'aria-label': 'ركن الأهل',
    onpointerdown: () => { gear.classList.add('holding'); holdT = setTimeout(() => { gear.classList.remove('holding'); go(parentsScreen); }, 1500); },
    onpointerup: () => { clearTimeout(holdT); gear.classList.remove('holding'); },
    onpointerleave: () => { clearTimeout(holdT); gear.classList.remove('holding'); } }, '⚙️');
  const hi = (S.g === 'g' ? 'أَهْلًا يَا ' : 'أَهْلًا يَا ') + nm() + ' 👋';
  return h('div', { class: 'home' },
    h('div', { class: 'top' }, gear, h('div', { class: 'stars' }, '⭐ ', String(S.stars))),
    h('div', { class: 'hello' }, hi),
    h('div', { class: 'logo small' }, 'أَبْجَد'),
    h('button', { class: 'journey-btn pop-in', onclick: () => { Sfx.pop(); Voice.say(null, P.journey()); go(journeyScreen); } },
      h('span', { class: 'jic' }, '🚀'), h('span', null, h('b', null, 'رِحْلَةُ الحُرُوف'), h('small', null, 'حَرْف ' + (Object.keys(S.done).length + 1 > 28 ? 28 : Object.keys(S.done).length + 1) + ' مِنْ 28')), h('span', { class: 'jgo' }, '▶')),
    h('div', { class: 'worlds' }, D.worlds.map((w, i) =>
      h('button', { class: 'world pop-in', style: { background: w.bg, animationDelay: i * 60 + 'ms' },
        onclick: () => { Sfx.pop(); sayW(w.t); go(worldScreen, w.id); } },
        h('div', { class: 'wic', style: { color: w.fg } }, w.ic),
        h('div', { class: 'wt', style: { color: w.fg } }, w.t)))),
    h('button', { class: 'garden-btn', onclick: () => { Sfx.pop(); Voice.say(null, P.garden()); go(gardenScreen); } },
      '🌳 حَدِيقَتِي ', h('span', null, S.garden.length + ' / ' + D.animals.length)));
}

/* ---------- عالم ---------- */
const GAMES = {
  letters: ['findLetter', 'pickPic', 'bubbles', 'complete', 'trace', 'memory'],
  animals: ['whereIs', 'feed', 'shadow', 'odd', 'sortKind', 'memory'],
  fruits: ['whereIs', 'sortColor', 'shadow', 'odd', 'sortKind', 'memory'],
  shapes: ['whereShape', 'whereColor', 'sortColor'],
  names: ['firstLetter', 'completeName'],
  numbers: ['count', 'balloons', 'order', 'connect'],
};

function worldScreen(id) {
  const w = W(id);
  const grid = h('div', { class: 'grid ' + id });
  const tile = (inner, on, extra = {}) => h('button', Object.assign({ class: 'tile', onclick: e => { Sfx.pop(); wiggle(e.currentTarget); on(); } }, extra), inner);

  if (id === 'letters') D.letters.forEach((L, i) => grid.append(tile(h('span', { class: 'ltr' }, L[0]), () => go(letterScreen, i), { style: { background: tint(i) } })));
  if (id === 'animals') D.animals.forEach(a => grid.append(tile([h('span', { class: 'emo' }, a[1]), h('span', { class: 'lbl' }, a[0])], () => itemCard(a[1], a[0], a[2], a[3], a))));
  if (id === 'fruits') D.fruits.forEach(f => grid.append(tile([h('span', { class: 'emo' }, f[1]), h('span', { class: 'lbl' }, f[0])], () => itemCard(f[1], f[0], 'لَوْنُهَا ' + f[2]))));
  if (id === 'shapes') {
    D.shapes.forEach((s, i) => grid.append(tile([h('span', { class: 'shp', html: shapeSvg(s[1], PAL[i % PAL.length]) }), h('span', { class: 'lbl' }, s[0])], () => itemCard(shapeSvg(s[1], PAL[i % PAL.length]), s[0], s[2], null, true))));
    D.colors.forEach(c => grid.append(tile([h('span', { class: 'dot', style: { background: c[1] } }), h('span', { class: 'lbl' }, c[0])], () => itemCard(`<span class="dot big" style="background:${c[1]}"></span>`, c[0], 'مِثْل ' + c[2], null, true))));
  }
  if (id === 'names') D.names.forEach(n => grid.append(tile([h('span', { class: 'emo' }, n[1] === 'b' ? '👦' : '👧'), h('span', { class: 'lbl nm' }, h('b', null, firstL(n[0])), plain(n[0]).slice(1))],
    () => itemCard(n[1] === 'b' ? '👦' : '👧', n[0], 'يَبْدَأُ بِحَرْفِ ' + D.letters.find(L => L[0] === firstL(n[0]))[1]))));
  if (id === 'numbers') D.numbers.forEach(n => grid.append(tile([h('span', { class: 'num' }, String(n[0])), h('span', { class: 'lbl' }, n[1])], () => go(numberScreen, n[0] - 1))));

  return h('div', { class: 'world-screen' }, bar(w.t, w.fg),
    h('div', { class: 'sect' }, 'اِلْعَب 🎮'),
    h('div', { class: 'games' }, GAMES[id].map((g, k) =>
      h('button', { class: 'gamecard pop-in', style: { background: w.bg, animationDelay: k * 50 + 'ms' },
        onclick: e => { Sfx.pop(); wiggle(e.currentTarget); Voice.say(null, GAME_INFO[g][0]); setTimeout(() => startGame(g, id), 700); } },
        h('span', { class: 'gic' }, GAME_INFO[g][1]), h('span', { class: 'gt', style: { color: w.fg } }, GAME_INFO[g][0])))),
    h('div', { class: 'sect' }, 'تَعَرَّف 👀'), grid);
}

/* بطاقة عنصر كبيرة */
function itemCard(pic, name, line, animal, isHtml) {
  Voice.stop();
  const picEl = h('div', { class: 'cardpic bounce' }); if (isHtml) picEl.innerHTML = pic; else picEl.textContent = pic;
  const close = () => { Voice.stop(); ov.remove(); };
  const ov = h('div', { class: 'overlay', onclick: e => { if (e.target === ov) close(); } },
    h('div', { class: 'card big-card pop-in' },
      picEl, h('div', { class: 'cardname' }, name), line ? h('div', { class: 'cardline' }, line) : null,
      h('div', { class: 'row' },
        h('button', { class: 'pill', onclick: () => { Sfx.tap(); sayW(name); wiggle(picEl); } }, '🔊 الاسْم'),
        animal ? h('button', { class: 'pill alt', onclick: () => { Sfx.tap(); wiggle(picEl); Voice.say('s:' + plain(name), animal[2] + '. ' + animal[3]); } }, '🎵 صَوْتُه') : null),
      h('button', { class: 'x', onclick: close }, '✕')));
  document.body.append(ov); setTimeout(() => sayW(name), 200);
}

/* صفحة الحرف */
function letterScreen(i, onNext) {
  const L = D.letters[i];
  const say = () => Voice.say('l:' + L[0], L[1]);
  setTimeout(() => onNext ? Voice.say(Voice.keys.has('l:' + L[0]) ? 'l:' + L[0] : null, P.thisLetter(L)) : say(), 300);
  const big = h('button', { class: 'bigletter bounce', style: { color: PAL[i % PAL.length] }, onclick: e => { Sfx.tap(); wiggle(e.currentTarget); say(); } }, L[0]);
  return h('div', { class: 'letter-screen' }, onNext ? h('div', { class: 'bar' }, h('button', { class: 'round', onclick: back }, '➜'), h('div', { class: 'title', style: { color: W('letters').fg } }, 'حَرْفُ ' + L[1]), h('div')) : bar('حَرْفُ ' + L[1], W('letters').fg),
    h('div', { class: 'lhead' },
      h('button', { class: 'round nav', disabled: i === 0 || onNext ? '' : null, onclick: () => { stack.pop(); go(letterScreen, i - 1); } }, '➜'),
      big,
      h('button', { class: 'round nav flip', disabled: i === D.letters.length - 1 || onNext ? '' : null, onclick: () => { stack.pop(); go(letterScreen, i + 1); } }, '➜')),
    h('div', { class: 'forms' }, forms(L[0]).map(f => h('span', null, f))),
    h('div', { class: 'words' }, L[2].map(([wd, e]) => h('button', { class: 'word', onclick: ev => { Sfx.pop(); wiggle(ev.currentTarget); sayW(wd); } },
      h('span', { class: 'emo' }, e), h('span', { class: 'lbl' }, h('b', null, firstL(wd)), plain(wd).slice(1))))),
    onNext ? h('button', { class: 'big go tgo', onclick: () => { Sfx.pop(); onNext(); } }, 'يَلَّا نَلْعَب ⬅️')
      : h('button', { class: 'big go tgo', onclick: () => { Sfx.pop(); startGame('trace', 'letters', { fix: i, rounds: 1 }); } }, '✍️ ' + P.trace(L)));
}

/* صفحة الرقم: تعدّ معه */
function numberScreen(i) {
  const n = D.numbers[i];
  const pile = h('div', { class: 'pile' });
  const run = () => {
    pile.innerHTML = '';
    for (let k = 0; k < n[0]; k++) setTimeout(() => { Sfx.tone(440 + k * 60, 0.15, 'triangle'); pile.append(h('span', { class: 'pop-in' }, n[2])); }, 350 * k);
    setTimeout(() => Voice.say('w:' + plain(n[1]), n[1]), 350 * n[0] + 200);
  };
  setTimeout(run, 250);
  return h('div', { class: 'number-screen' }, bar('الرَّقْم ' + n[0], W('numbers').fg),
    h('div', { class: 'lhead' },
      h('button', { class: 'round nav', disabled: i === 0 ? '' : null, onclick: () => { stack.pop(); go(numberScreen, i - 1); } }, '➜'),
      h('button', { class: 'bignum bounce', onclick: () => { Sfx.tap(); run(); } }, String(n[0])),
      h('button', { class: 'round nav flip', disabled: i === 9 ? '' : null, onclick: () => { stack.pop(); go(numberScreen, i + 1); } }, '➜')),
    h('div', { class: 'cardname' }, n[1]), pile);
}

/* الحديقة: مكافآت يجمعها */
function gardenScreen() {
  return h('div', { class: 'garden' }, bar('حَدِيقَتِي 🌳', '#2FA36B'),
    h('p', { class: 'sub' }, 'كُلُّ مَا تُنْهِي لُعْبَةً يَجِيكَ حَيَوَانٌ جَدِيد!'),
    h('div', { class: 'grid animals' }, D.animals.map((a, i) => S.garden.includes(i)
      ? h('button', { class: 'tile', onclick: e => { Sfx.pop(); wiggle(e.currentTarget); itemCard(a[1], a[0], a[2], a[3], a); } }, h('span', { class: 'emo' }, a[1]), h('span', { class: 'lbl' }, a[0]))
      : h('div', { class: 'tile locked' }, h('span', { class: 'emo' }, a[1]), h('span', { class: 'lbl' }, '؟')))));
}

/* ---------- مساعدات ---------- */
const PAL = ['#FF7A6B', '#3BC46D', '#5B8CFF', '#FFB020', '#B46CFF', '#FF6FA8', '#20B8C8'];
const TINTS = ['#FFE3D3', '#DDF4E4', '#E3E6FF', '#FFF2C4', '#F0E2FF', '#FFE0EA', '#D6F3F6'];
const tint = i => TINTS[i % TINTS.length];
const firstL = s => { const p = plain(s); return p[0] === 'إ' || p[0] === 'آ' ? 'أ' : p[0]; };
function wiggle(el) { el.classList.remove('wiggle'); void el.offsetWidth; el.classList.add('wiggle'); }
const JOIN_NONE = 'اأإآدذرزوؤء';
function forms(c) { // أشكال الحرف: منفصل، أول، وسط، آخر
  const t = 'ـ';
  return JOIN_NONE.includes(c) ? [c, t + c] : [c, c + t, t + c + t, t + c];
}
function shapeSvg(k, c) {
  const P = {
    circle: '<circle cx="50" cy="50" r="40"/>', square: '<rect x="12" y="12" width="76" height="76" rx="6"/>',
    triangle: '<path d="M50 10 L92 88 L8 88 Z"/>', rect: '<rect x="25" y="8" width="50" height="84" rx="5"/>',
    oval: '<ellipse cx="50" cy="50" rx="30" ry="42"/>', star: '<path d="M50 6l12.6 27.4 29.9 3.4-22.3 20.2 6.1 29.5L50 71.6 23.7 86.5l6.1-29.5L7.5 36.8l29.9-3.4z"/>',
    crescent: '<path d="M60 10A40 40 0 1 0 60 90A30 40 0 0 1 60 10Z"/>', heart: '<path d="M50 88S8 62 8 34a20 20 0 0 1 42-8a20 20 0 0 1 42 8c0 28-42 54-42 54z"/>',
    diamond: '<path d="M50 6 L86 50 L50 94 L14 50 Z"/>', half: '<path d="M8 66a42 42 0 0 1 84 0z"/>',
  };
  return `<svg viewBox="0 0 100 100" fill="${c}">${P[k]}</svg>`;
}
