// كل الجمل المنطوقة في مكان واحد — منها تُولَّد ملفات الصوت الطبيعي على خوادم البناء
const SUN = 'تثدذرزسشصضطظلن';
// تعريف الكلمة: الأسد / الدُّبّ
function def(w) {
  const c = w[0];
  if (SUN.includes(c)) { let i = 1; while (i < w.length && /[ً-ْ]/.test(w[i])) i++;
    return 'ال' + c + 'ّ' + w.slice(1).replace(/^ّ/, ''); }
  return 'الْ' + w;
}
const gv = (m, f) => (typeof S !== 'undefined' && S.g === 'g') ? f : m;

const P = {
  whereLetter: L => 'أَيْنَ حَرْفُ ' + L[1] + '؟',
  pickPic: L => 'أَيُّ صُورَةٍ تَبْدَأُ بِحَرْفِ ' + L[1] + '؟',
  where: w => 'أَيْنَ ' + def(w) + '؟',
  whereColor: c => 'أَيْنَ اللَّوْنُ ' + def(c) + '؟',
  shadow: () => 'لِمَنْ هَذَا الظِّلُّ؟',
  count: () => 'كَمْ عَدَدُهَا؟',
  firstLetter: n => 'بِأَيِّ حَرْفٍ يَبْدَأُ اسْمُ ' + n + '؟',
  connect: () => gv('وَصِّلِ الرَّقْمَ بِالعَدَد', 'وَصِّلِي الرَّقْمَ بِالعَدَد'),
  memory: () => gv('اِقْلِبْ بِطَاقَتَيْنِ مُتَشَابِهَتَيْن', 'اِقْلِبِي بِطَاقَتَيْنِ مُتَشَابِهَتَيْن'),
  trace: L => gv('اُرْسُمْ حَرْفَ ', 'اُرْسُمِي حَرْفَ ') + L[1] + gv(' بِإِصْبَعِك', ' بِإِصْبَعِكِ'),
  bubbles: L => gv('فَرْقِعْ فُقَاعَاتِ حَرْفِ ', 'فَرْقِعِي فُقَاعَاتِ حَرْفِ ') + L[1],
  complete: () => gv('ضَعِ الحَرْفَ النَّاقِصَ فِي مَكَانِه', 'ضَعِي الحَرْفَ النَّاقِصَ فِي مَكَانِه'),
  feed: a => gv('أَطْعِمِ ', 'أَطْعِمِي ') + def(a) + '. مَاذَا يَأْكُلُ؟',
  balloons: n => gv('فَرْقِعْ ', 'فَرْقِعِي ') + n + ' بَالُونَات',
  order: () => gv('رَتِّبِ الأَرْقَامَ مِنَ الأَصْغَرِ', 'رَتِّبِي الأَرْقَامَ مِنَ الأَصْغَرِ'),
  sortKind: () => gv('ضَعْ كُلَّ صُورَةٍ فِي سَلَّتِهَا', 'ضَعِي كُلَّ صُورَةٍ فِي سَلَّتِهَا'),
  sortColor: () => gv('ضَعْ كُلَّ وَاحِدَةٍ فِي سَلَّةِ لَوْنِهَا', 'ضَعِي كُلَّ وَاحِدَةٍ فِي سَلَّةِ لَوْنِهَا'),
  odd: () => 'أَيُّ وَاحِدٍ مُخْتَلِفٌ عَنِ البَاقِي؟',
  thisLetter: L => 'هَذَا حَرْفُ ' + L[1],
  lessonWords: () => gv('اِضْغَطْ عَلَى الصُّوَرِ وَاسْمَعْ', 'اِضْغَطِي عَلَى الصُّوَرِ وَاسْمَعِي'),
  newAnimal: a => a + gv(' جَاكْ فِي حَدِيقَتِك!', ' جَاچْ فِي حَدِيقَتِچ!'),
  welcome: () => 'أَهْلًا! مَا اسْمُكَ يَا بَطَل؟',
  journey: () => 'رِحْلَةُ الحُرُوف',
  garden: () => 'حَدِيقَتِي',
  fruitsKind: () => 'فَوَاكِه', animalsKind: () => 'حَيَوَانَات',
};

// طعام الحيوانات للعبة «أطعم الحيوان»
const FOOD = { 'أَسَد': ['🥩', 'لَحْم'], 'قِطَّة': ['🐟', 'سَمَك'], 'كَلْب': ['🦴', 'عَظْمَة'], 'حِصَان': ['🥕', 'جَزَر'],
  'بَقَرَة': ['🌿', 'عُشْب'], 'خَرُوف': ['🌿', 'عُشْب'], 'دَجَاجَة': ['🌽', 'ذُرَة'], 'بَطَّة': ['🍞', 'خُبْز'],
  'فِيل': ['🍌', 'مَوْز'], 'دُبّ': ['🍯', 'عَسَل'], 'نَحْلَة': ['🌸', 'زَهْرَة'], 'جَمَل': ['🌿', 'عُشْب'] };

// كل ما يُنطق (لصنع ملفات الصوت)
function allTexts() {
  const t = new Set(), add = x => x && t.add(x);
  D.letters.forEach(L => { add(L[1]); L[2].forEach(w => add(w[0])); add(P.whereLetter(L)); add(P.pickPic(L)); add(P.thisLetter(L)); });
  D.animals.forEach(a => { add(a[0]); add(a[2] + '. ' + a[3]); add(P.where(a[0])); });
  D.fruits.forEach(f => { add(f[0]); add('لَوْنُهَا ' + f[2]); add(P.where(f[0])); });
  D.shapes.forEach(s => { add(s[0]); add(s[2]); add(P.where(s[0])); });
  D.colors.forEach(c => { add(c[0]); add('مِثْل ' + c[2]); add(P.whereColor(c[0])); });
  D.names.forEach(n => { add(n[0]); add(P.firstLetter(n[0])); });
  D.numbers.forEach(n => { add(n[1]); add(P.balloons(n[0])); });
  D.worlds.forEach(w => add(w.t));
  Object.keys(FOOD).forEach(a => { add(FOOD[a][1]); });
  ['shadow', 'count', 'odd', 'journey', 'garden', 'welcome', 'fruitsKind', 'animalsKind'].forEach(k => add(P[k]()));
  for (const g of ['b', 'g']) {
    globalThis.S = { g };
    ['connect', 'memory', 'complete', 'order', 'sortKind', 'sortColor', 'lessonWords'].forEach(k => add(P[k]()));
    D.letters.forEach(L => { add(P.trace(L)); add(P.bubbles(L)); });
    Object.keys(FOOD).forEach(a => add(P.feed(a)));
    D.animals.forEach(a => add(P.newAnimal(a[0])));
    D.praise[g].forEach(p => add(spokenPraise(p))); D.retry[g].forEach(add);
  }
  Object.values(GAME_INFO).forEach(x => add(x[0]));
  return [...t];
}
const spokenPraise = p => p.replace(/ ?يَا \{n\}/, '');

// أسماء الألعاب ورموزها (تُنطق عند الضغط)
const GAME_INFO = {
  findLetter: ['أَيْنَ الحَرْف؟', '🔎'], pickPic: ['صُورَةٌ تَبْدَأُ بِالحَرْف', '🖼️'], trace: ['اُرْسُمِ الحَرْف', '✍️'],
  memory: ['الذَّاكِرَة', '🃏'], bubbles: ['فُقَاعَاتُ الحُرُوف', '🫧'], complete: ['أَكْمِلِ الكَلِمَة', '🧩'],
  whereIs: ['أَيْنَ هُوَ؟', '🔎'], shadow: ['لِمَنْ هَذَا الظِّلّ؟', '🌑'], feed: ['أَطْعِمِ الحَيَوَان', '🍽️'],
  odd: ['المُخْتَلِف', '🤔'], sortKind: ['السَّلَّتَان', '🧺'], sortColor: ['سِلَالُ الأَلْوَان', '🎨'],
  whereShape: ['أَيْنَ الشَّكْل؟', '🔺'], whereColor: ['أَيْنَ اللَّوْن؟', '🖍️'], firstLetter: ['أَوَّلُ حَرْف', '🔤'],
  completeName: ['أَكْمِلِ الاسْم', '🧩'], count: ['عُدَّ وَاخْتَر', '🧮'], balloons: ['البَالُونَات', '🎈'],
  order: ['قِطَارُ الأَرْقَام', '🚂'], connect: ['وَصِّل', '🔗'],
};
if (typeof module !== 'undefined') module.exports = { P, allTexts, def };
