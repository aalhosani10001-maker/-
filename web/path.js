// رحلة الحروف: محطة لكل حرف، وكل محطة درس قصير متدرّج
const LESSON = [['intro'], ['findLetter', 3], ['pickPic', 3], ['bubbles', 1], ['trace', 1], ['complete', 2]];

function journeyScreen() {
  const doneN = Object.keys(S.done).length;
  const map = h('div', { class: 'path' });
  D.letters.forEach((L, i) => {
    const st = S.done[i] ? 'done' : i === firstOpen() ? 'cur' : i < firstOpen() ? 'done' : 'lock';
    const node = h('button', { class: 'station ' + st, style: { marginInlineStart: (Math.sin(i * 0.9) * 32 + 32) + '%', background: st === 'lock' ? '' : tint(i) },
      onclick: () => { if (st === 'lock') { Sfx.no(); wiggle(node); return; } Sfx.pop(); startLesson(i); } },
      h('span', { class: 'ltr' }, L[0]), st === 'done' ? h('i', null, '⭐') : st === 'lock' ? h('i', null, '🔒') : null);
    map.append(node);
  });
  setTimeout(() => { const c = map.querySelector('.cur'); if (c) c.scrollIntoView({ block: 'center', behavior: 'smooth' }); }, 300);
  return h('div', { class: 'journey' }, bar(P.journey(), '#E8734A'),
    h('div', { class: 'jhead' }, h('div', { class: 'jbar' }, h('i', { style: { width: (doneN / 28 * 100) + '%' } })), h('span', null, doneN + ' / 28')), map);
}
const firstOpen = () => { let i = 0; while (S.done[i]) i++; return Math.min(i, 27); };

function startLesson(li) { stack.push([lessonStep, [li, 0]]); draw(); }
function nextStep(li, k) {
  stack.pop();
  if (k >= LESSON.length) return lessonDone(li);
  stack.push([lessonStep, [li, k]]); draw();
}
function lessonStep(li, k) {
  const [type, rounds] = LESSON[k];
  const wrapEl = h('div', { class: 'lesson' }, h('div', { class: 'lsteps' }, LESSON.map((_, j) => h('i', { class: j < k ? 'done' : j === k ? 'now' : '' }))));
  if (type === 'intro') { wrapEl.append(letterScreen(li, () => nextStep(li, k + 1))); return wrapEl; }
  wrapEl.append(gameScreen(type, 'letters', { fix: li, rounds, onDone: () => nextStep(li, k + 1) }));
  return wrapEl;
}
function lessonDone(li) {
  S.done[li] = 1; const a = rewardAnimal(); S.stars += 3; save(); Sfx.win(); confetti(true);
  draw();
  const ov = h('div', { class: 'overlay' }, h('div', { class: 'card big-card pop-in' },
    h('div', { class: 'cardpic bounce' }, a ? a[1] : '🏆'),
    h('div', { class: 'cardname' }, 'حَرْفُ ' + D.letters[li][1] + ' ✔'),
    a ? h('div', { class: 'cardline' }, P.newAnimal(a[0])) : null,
    h('div', { class: 'row' }, h('button', { class: 'pill', onclick: () => { ov.remove(); if (li < 27) startLesson(li + 1); } }, 'الحَرْفُ التَّالِي ⬅️'),
      h('button', { class: 'pill alt', onclick: () => ov.remove() }, '🗺️ الخَرِيطَة'))));
  document.body.append(ov);
  setTimeout(() => Voice.say(null, a ? P.newAnimal(a[0]) : spokenPraise(pick(D.praise[S.g]))), 700);
}
