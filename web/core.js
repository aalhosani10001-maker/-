// الأساسيات: الحفظ، المؤثرات، الصوت، أدوات الواجهة
const isNative = !!(window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.native);

/* ---------- جسر التطبيق ---------- */
const Native = { n: 0, cbs: {},
  call(cmd, extra = {}) {
    return new Promise(res => {
      const id = ++this.n; this.cbs[id] = res;
      window.webkit.messageHandlers.native.postMessage(Object.assign({ id, cmd }, extra));
      setTimeout(() => { if (this.cbs[id]) { delete this.cbs[id]; res(null); } }, 15000);
    });
  },
  _cb(id, r) { const f = this.cbs[id]; if (f) { delete this.cbs[id]; f(r); } },
};

/* ---------- الحالة والحفظ ---------- */
const S = Object.assign({ name: '', g: 'b', voice: 'f', tts: true, done: {}, stars: 0, garden: [], stats: {}, plays: 0 }, (() => {
  try { if (window.__STATE) return JSON.parse(window.__STATE); } catch (e) {}
  try { return JSON.parse(localStorage.getItem('abjad') || '{}'); } catch (e) { return {}; }
})());
let saveT;
function save() {
  clearTimeout(saveT);
  saveT = setTimeout(() => {
    const j = JSON.stringify(S);
    if (isNative) Native.call('save', { data: j });
    else try { localStorage.setItem('abjad', j); } catch (e) {}
  }, 300);
}

/* ---------- المؤثرات الصوتية (بدون ملفات) ---------- */
const Sfx = { ctx: null,
  ac() { if (!this.ctx) { const C = window.AudioContext || window.webkitAudioContext; if (C) this.ctx = new C(); }
         if (this.ctx && this.ctx.state === 'suspended') this.ctx.resume(); return this.ctx; },
  tone(f, d, type = 'sine', at = 0, v = 0.18) {
    const c = this.ac(); if (!c) return;
    const o = c.createOscillator(), g = c.createGain(), t = c.currentTime + at;
    o.type = type; o.frequency.setValueAtTime(f, t);
    g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(v, t + 0.02);
    g.gain.exponentialRampToValueAtTime(0.001, t + d);
    o.connect(g); g.connect(c.destination); o.start(t); o.stop(t + d + 0.05);
  },
  tap() { this.tone(660, 0.12, 'triangle', 0, 0.12); },
  pop() { this.tone(520, 0.08, 'sine'); this.tone(880, 0.12, 'sine', 0.05); },
  ok() { [523, 659, 784, 1047].forEach((f, i) => this.tone(f, 0.25, 'triangle', i * 0.08)); },
  no() { this.tone(330, 0.18, 'sine', 0, 0.12); this.tone(262, 0.25, 'sine', 0.15, 0.12); },
  flip() { this.tone(440, 0.07, 'square', 0, 0.05); },
  win() { [523, 659, 784, 659, 784, 1047, 1319].forEach((f, i) => this.tone(f, 0.3, 'triangle', i * 0.11, 0.16)); },
};

/* ---------- النطق: تسجيل الأب أولاً ثم صوت الجهاز ---------- */
const plain = s => s.replace(/[ً-ْٰ]/g, '');
const Voice = { keys: new Set(), cur: null, src: null, arVoice: null, db: null, idx: {}, bufs: {},
  async init() {
    fetch('voice/index.json').then(r => r.json()).then(j => this.idx = j).catch(() => {});
    if (isNative) { const k = await Native.call('list'); (k || []).forEach(x => this.keys.add(x)); }
    else { try { await this.openDb(); const all = await this.dbReq(s => s.getAllKeys()); (all || []).forEach(x => this.keys.add(x)); } catch (e) {} }
    const pick = () => {
      const vs = (window.speechSynthesis && speechSynthesis.getVoices() || []).filter(v => /^ar/i.test(v.lang));
      this.arVoice = vs.find(v => /enhanced|premium/i.test(v.name)) || vs[0] || null;
    };
    pick(); if (window.speechSynthesis) speechSynthesis.onvoiceschanged = pick;
  },
  stop() {
    this.tok = (this.tok || 0) + 1;
    if (this.cur) { try { this.cur.pause(); } catch (e) {} this.cur = null; }
    if (this.src) { try { this.src.stop(); } catch (e) {} this.src = null; }
    if (isNative) Native.call('stopPlay');
    if (window.speechSynthesis) speechSynthesis.cancel();
  },
  has(text) { return !!this.idx[text]; },
  packs: {}, // للمعاينة في المتصفح: كل الأصوات في ملف واحد
  async packed(v, h) {
    if (!this.packs[v]) this.packs[v] = fetch('voice/' + v + '.json').then(r => r.json());
    const b = atob((await this.packs[v])[h]), u = new Uint8Array(b.length);
    for (let i = 0; i < b.length; i++) u[i] = b.charCodeAt(i); return u.buffer;
  },
  // صوت طبيعي جاهز (فاطمة أو حمدان)
  async clip(text) {
    const h = this.idx[text]; if (!h) return false;
    const url = 'voice/' + (S.voice || 'f') + '/' + h + '.mp3', c = Sfx.ac(); if (!c) return false;
    const tok = this.tok;
    try {
      let buf = this.bufs[url];
      if (!buf) { const ab = window.VOICE_PACK ? await this.packed(S.voice || 'f', h) : await (await fetch(url)).arrayBuffer(); buf = this.bufs[url] = await new Promise((res, rej) => c.decodeAudioData(ab, res, rej)); }
      if (tok !== this.tok) return true;
      const s = c.createBufferSource(), g = c.createGain(); g.gain.value = 1.4;
      s.buffer = buf; s.connect(g); g.connect(c.destination); s.start(); this.src = s;
      return new Promise(res => { s.onended = () => res(true); });
    } catch (e) { return false; }
  },
  // الأولوية: تسجيل الأهل ← الصوت الطبيعي ← صوت الجهاز
  async say(key, text) {
    this.stop();
    if (key && this.keys.has(key)) return this.play(key);
    if (text && this.idx[text]) return this.clip(text);
    if (!S.tts || !window.speechSynthesis || !text) return;
    const u = new SpeechSynthesisUtterance(text);
    u.lang = 'ar-SA'; u.rate = 0.85; if (this.arVoice) u.voice = this.arVoice;
    speechSynthesis.speak(u);
  },
  async play(key) {
    if (isNative) return Native.call('play', { key });
    const b = await this.dbReq(s => s.get(key)); if (!b) return;
    const a = new Audio(URL.createObjectURL(b)); this.cur = a; a.play().catch(() => {});
  },
  /* التسجيل */
  rec: null, chunks: [],
  async start(key) {
    this.stop();
    if (isNative) return Native.call('rec', { key });
    const st = await navigator.mediaDevices.getUserMedia({ audio: true });
    this.chunks = []; this.rec = new MediaRecorder(st); this.rec._key = key;
    this.rec.ondataavailable = e => this.chunks.push(e.data); this.rec.start(); return true;
  },
  async end() {
    if (isNative) { const r = await Native.call('stopRec'); if (r) this.keys.add(r); return r; }
    const r = this.rec; if (!r) return null;
    return new Promise(res => {
      r.onstop = async () => {
        r.stream.getTracks().forEach(t => t.stop());
        const b = new Blob(this.chunks, { type: r.mimeType || 'audio/mp4' });
        await this.dbReq(s => s.put(b, r._key), 'readwrite'); this.keys.add(r._key); res(r._key);
      };
      r.stop(); this.rec = null;
    });
  },
  async remove(key) {
    this.keys.delete(key);
    if (isNative) return Native.call('del', { key });
    return this.dbReq(s => s.delete(key), 'readwrite');
  },
  openDb() { return new Promise((res, rej) => { const r = indexedDB.open('abjad', 1);
    r.onupgradeneeded = () => r.result.createObjectStore('v'); r.onsuccess = () => { this.db = r.result; res(); }; r.onerror = rej; }); },
  dbReq(fn, mode = 'readonly') { return new Promise((res, rej) => { if (!this.db) return res(null);
    const q = fn(this.db.transaction('v', mode).objectStore('v')); q.onsuccess = () => res(q.result); q.onerror = rej; }); },
};

/* ---------- أدوات الواجهة ---------- */
function h(tag, a, ...kids) {
  const e = document.createElement(tag);
  if (a) for (const k in a) {
    if (k.startsWith('on')) e.addEventListener(k.slice(2), a[k]);
    else if (k === 'style' && typeof a[k] === 'object') Object.assign(e.style, a[k]);
    else if (k === 'html') e.innerHTML = a[k];
    else e.setAttribute(k, a[k]);
  }
  kids.flat().forEach(c => c != null && e.append(c.nodeType ? c : document.createTextNode(c)));
  return e;
}
const $ = s => document.querySelector(s);
const rnd = n => Math.floor(Math.random() * n);
const shuffle = a => { a = a.slice(); for (let i = a.length - 1; i > 0; i--) { const j = rnd(i + 1); [a[i], a[j]] = [a[j], a[i]]; } return a; };
const pick = a => a[rnd(a.length)];
const nm = () => S.name || (S.g === 'g' ? 'بَطَلَة' : 'بَطَل');
const fill = s => s.replace('{n}', nm());

// اختيار ذكي: العنصر اللي يغلط فيه يطلع أكثر
function weighted(items, keyOf) {
  const w = items.map(it => { const s = S.stats[keyOf(it)] || { c: 0, w: 0 }; return Math.max(0.35, 1 + 2 * s.w - 0.4 * Math.min(s.c, 5)); });
  let t = w.reduce((a, b) => a + b, 0) * Math.random();
  for (let i = 0; i < items.length; i++) { t -= w[i]; if (t <= 0) return items[i]; }
  return items[items.length - 1];
}
function mark(key, ok) {
  const s = S.stats[key] || (S.stats[key] = { c: 0, w: 0 });
  if (ok) { s.c++; s.w = Math.max(0, s.w - 1); } else s.w++;
  save();
}

// فقاعة تشجيع + قصاصات ملونة
function cheer(ok, quiet) {
  const src = pick((ok ? D.praise : D.retry)[S.g]), t = fill(src);
  const b = h('div', { class: 'bubble ' + (ok ? 'good' : 'soft') }, t);
  document.body.append(b); setTimeout(() => b.remove(), 1700);
  if (ok) { Sfx.ok(); confetti(); const sp = spokenPraise(src); if (!quiet) setTimeout(() => Voice.say('p:' + plain(sp), sp), 350); }
  else { Sfx.no(); setTimeout(() => Voice.say('r:' + plain(t), t), 300); }
}
function confetti(big) {
  const c = h('canvas', { class: 'confetti' }); document.body.append(c);
  const x = c.getContext('2d'), W = c.width = innerWidth * 2, H = c.height = innerHeight * 2;
  const cols = ['#FF8A7A', '#FFD23F', '#5ED6A0', '#6FB7FF', '#B48CFF', '#FF9BC4'];
  const ps = Array.from({ length: big ? 160 : 70 }, () => ({ x: W / 2 + (Math.random() - .5) * W * .3, y: H * .45,
    vx: (Math.random() - .5) * 28, vy: -Math.random() * 34 - 10, r: 8 + Math.random() * 10, c: pick(cols), a: Math.random() * 6 }));
  let f = 0;
  (function loop() {
    x.clearRect(0, 0, W, H);
    ps.forEach(p => { p.vy += 1.1; p.x += p.vx; p.y += p.vy; p.a += .2;
      x.save(); x.translate(p.x, p.y); x.rotate(p.a); x.fillStyle = p.c; x.fillRect(-p.r / 2, -p.r / 4, p.r, p.r / 2); x.restore(); });
    if (++f < 90) requestAnimationFrame(loop); else c.remove();
  })();
}
