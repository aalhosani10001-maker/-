// ركن الأهل: الاسم، الإعدادات، وتسجيل الأصوات بصوت الأب أو الأم
function parentsScreen() {
  const inp = h('input', { class: 'name', value: S.name, maxlength: 14, oninput: () => { S.name = inp.value.trim(); save(); } });
  const seg = (on, a, b, set) => {
    const x = h('button', { class: 'seg' + (on ? ' on' : ''), onclick: () => { set(true); x.classList.add('on'); y.classList.remove('on'); save(); } }, a);
    const y = h('button', { class: 'seg' + (!on ? ' on' : ''), onclick: () => { set(false); y.classList.add('on'); x.classList.remove('on'); save(); } }, b);
    return h('div', { class: 'segs' }, x, y);
  };
  let sure = false;
  const reset = h('button', { class: 'pill danger', onclick: () => {
    if (!sure) { sure = true; reset.textContent = 'مُتَأَكِّد؟ اِضْغَطْ مَرَّة ثَانِيَة'; return; }
    S.stars = 0; S.garden = []; S.stats = {}; S.plays = 0; save(); reset.textContent = 'تَمَّ ✔'; } }, 'تَصْفِير النُّجُوم وَالحَدِيقَة');

  const groups = [
    ['الحُرُوف', () => D.letters.map(L => [L[0] + '  ' + L[1], [['l:' + L[0], L[1]]]])],
    ['كَلِمَات الحُرُوف', () => D.letters.flatMap(L => L[2].map(x => [x[1] + '  ' + x[0], [[wk(x[0]), x[0]]]]))],
    ['الحَيَوَانَات (الاسْم وَالصَّوْت)', () => D.animals.map(a => [a[1] + '  ' + a[0], [[wk(a[0]), a[0]], ['s:' + plain(a[0]), a[2], '🎵']]])],
    ['الفَوَاكِه وَالخُضَار', () => D.fruits.map(f => [f[1] + '  ' + f[0], [[wk(f[0]), f[0]]]])],
    ['الأَشْكَال وَالأَلْوَان', () => [...D.shapes, ...D.colors].map(s => [s[0], [[wk(s[0]), s[0]]]])],
    ['الأَسْمَاء', () => D.names.map(n => [n[0], [[wk(n[0]), n[0]]]])],
    ['الأَرْقَام', () => D.numbers.map(n => [n[0] + '  ' + n[1], [[wk(n[1]), n[1]]]])],
    ['عَنَاوِين العَوَالِم', () => D.worlds.map(w => [w.t, [[wk(w.t), w.t]]])],
    ['عِبَارَات التَّشْجِيع', () => [...D.praise[S.g].map(p => ['p:', spokenPraise(p)]), ...D.retry[S.g].map(p => ['r:', p])]
      .map(([k, t]) => [t, [[k + plain(t), t]]])],
  ];

  return h('div', { class: 'parents' }, bar('رُكْن الأَهْل', '#6B5BD2'),
    h('div', { class: 'card pcard' },
      h('label', null, 'اسْم الطِّفْل'), inp,
      h('label', null, 'وَلَد أَوْ بِنْت'), seg(S.g === 'b', '👦 وَلَد', '👧 بِنْت', v => S.g = v ? 'b' : 'g'),
      h('label', null, 'صَوْتُ التَّطْبِيق'), seg(S.voice !== 'm', '👩 فَاطِمَة', '👨 حَمْدَان', v => { S.voice = v ? 'f' : 'm'; Voice.bufs = {}; Voice.say(null, 'أَحْسَنْت'); }),
      h('label', null, 'صَوْتُ الجِهَاز لِلجُمَلِ النَّادِرَة'), seg(S.tts, 'نَعَم', 'لَا', v => S.tts = v)),
    h('div', { class: 'card pcard' },
      h('div', { class: 'ph' }, '🎙️ سَجِّلْ بِصَوْتِك'),
      h('p', { class: 'hint' }, 'اِخْتِيَارِي: التَّطْبِيقُ فِيهِ صَوْتٌ طَبِيعِيّ. وَإِذَا سَجَّلْتَ بِصَوْتِكَ يَسْمَعُ الطِّفْلُ صَوْتَكَ بَدَلَه. اِضْغَطْ 🎙️ وَتَكَلَّم، ثُمَّ ⏹️ لِلحِفْظ. التَّسْجِيلُ يَبْقَى فِي الجِهَازِ فَقَط.'),
      groups.map(([title, rows]) => recGroup(title, rows))),
    h('div', { class: 'card pcard' }, reset, h('p', { class: 'hint' }, 'أَبْجَد — الإِصْدَار 1.1.1')));
}

function recGroup(title, rows) {
  const body = h('div', { class: 'rbody' });
  const count = () => rows().reduce((n, r) => n + r[1].filter(s => Voice.keys.has(s[0])).length, 0);
  const total = rows().reduce((n, r) => n + r[1].length, 0);
  const cnt = h('span', { class: 'cnt' });
  const upd = () => cnt.textContent = count() + ' / ' + total;
  upd();
  const head = h('button', { class: 'rhead', onclick: () => {
    if (body.childElementCount) { body.innerHTML = ''; return; }
    rows().forEach(([label, slots]) => body.append(h('div', { class: 'rrow' }, h('span', { class: 'rl' }, label), slots.map(s => recSlot(s, upd)))));
  } }, h('span', null, title), cnt);
  return h('div', { class: 'rgroup' }, head, body);
}

let recording = null;
function recSlot([key, text, icon], upd) {
  const box = h('span', { class: 'slot' });
  const paint = () => {
    box.innerHTML = '';
    const has = Voice.keys.has(key);
    const rec = h('button', { class: 'mini rec' + (recording === key ? ' on' : '') }, recording === key ? '⏹️' : (icon || '🎙️'));
    rec.onclick = async () => {
      if (recording === key) { recording = null; await Voice.end(); Sfx.pop(); paint(); upd(); return; }
      if (recording) return;
      try { const ok = await Voice.start(key); if (ok === false) return; recording = key; paint(); }
      catch (e) { alertBox('مَا قِدَرْت أَفْتَح المَايْك. تَأَكَّدْ مِنَ السَّمَاح لِلتَّطْبِيق.'); }
    };
    box.append(rec);
    if (has && recording !== key) {
      box.append(h('button', { class: 'mini', onclick: () => Voice.play(key) }, '▶️'),
        h('button', { class: 'mini', onclick: async () => { await Voice.remove(key); paint(); upd(); } }, '🗑️'));
    } else if (!has && recording !== key) box.append(h('button', { class: 'mini ghost', onclick: () => Voice.say(null, text) }, '🔈'));
  };
  paint(); return box;
}
function alertBox(t) { const b = h('div', { class: 'bubble soft' }, t); document.body.append(b); setTimeout(() => b.remove(), 2600); }
