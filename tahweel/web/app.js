// محوّل — الواجهة: الرئيسية، شاشة الأداة، النتائج، الملفات الناتجة، الإعدادات
const Native = {
  _id: 0, _p: {},
  call(cmd, args) {
    return new Promise(res => {
      const id = ++this._id; this._p[id] = res;
      window.webkit.messageHandlers.native.postMessage({ cmd, id, args: args || {} });
    });
  },
  _cb(id, v) { const r = this._p[id]; delete this._p[id]; if (r) r(v); },
};

const $ = s => document.querySelector(s);
const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
function size(b) {
  if (!b && b !== 0) return '';
  if (b < 1024) return b + ' بايت';
  if (b < 1048576) return (b / 1024).toFixed(b < 10240 ? 1 : 0) + ' ك.ب';
  return (b / 1048576).toFixed(b < 10485760 ? 2 : 1) + ' م.ب';
}
function toast(msg, ms) {
  const t = $('#toast'); t.textContent = msg; t.classList.remove('hidden');
  clearTimeout(toast._t); toast._t = setTimeout(() => t.classList.add('hidden'), ms || 2600);
}
const store = {
  get(k, d) { try { const v = localStorage.getItem('t.' + k); return v ? JSON.parse(v) : d; } catch (e) { return d; } },
  set(k, v) { try { localStorage.setItem('t.' + k, JSON.stringify(v)); } catch (e) {} },
};

const App = {
  formats: [], version: '', lightCompress: false,
  screen: 'home', tool: null, files: [], opts: {}, pw: {}, outputs: [], sel: new Set(),

  async init() {
    const r = await Native.call('ready');
    this.formats = r.formats || []; this.version = r.version; this.mac = !!r.mac; this.lightCompress = !!r.lightCompress;
    this.render();
    document.addEventListener('click', e => this.onClick(e));
    document.addEventListener('input', e => this.onInput(e));
    if (r.incoming && r.incoming.length) this.onIncoming(r.incoming);
  },

  /* ---------- الرسم ---------- */
  render() {
    const html = this.screen === 'tool' ? this.toolView() : this.screen === 'outputs' ? this.outputsView() : this.homeView();
    $('#app').innerHTML = html;
  },

  homeView() {
    let h = `<div class="page">
      <div class="top"><h1>محوّل</h1><button class="icon-btn" data-act="settings" aria-label="الإعدادات">${I.gear}</button></div>
      <div class="hero"><div class="hero-ic">${I.sparkle}</div><div><b>كل تحويلات الصور والبي دي إف</b>
      <span>يعمل على جهازك بالكامل — بدون إنترنت ولا رفع للملفات.</span></div></div>`;
    for (const g of HOME) {
      h += `<div class="sec">${g.sec}</div><div class="grid">`;
      for (const k of g.items) {
        const t = TOOLS[k];
        h += `<button class="tool" data-act="open" data-k="${k}"><div class="ic" style="background:${t.color}">${I[t.icon]}</div>
          <b>${t.title}</b><span>${t.short}</span></button>`;
      }
      h += `</div>`;
    }
    h += `<div class="sec">ملفاتك</div><div class="card"><button class="row-link" data-act="outputs" style="width:100%">
      <span class="thumb" style="width:40px;height:40px">${I.folder}</span><span><b>الملفات الناتجة</b><br>
      <small style="color:var(--sub)">كل ما حوّلته — مشاركة، حفظ، حذف</small></span><span class="chev">${I.back.replace('M9 18l6-6-6-6', 'M15 18l-6-6 6-6')}</span></button></div></div>`;
    return h;
  },

  fileRow(f, i, opt) {
    const t = this.tool ? TOOLS[this.tool] : null;
    const th = f.thumb ? `<img src="${f.thumb}" alt="">` : (f.kind === 'pdf' ? I.pdf : I.photo);
    const meta = [`<span class="badge">${esc(f.ext || '')}</span>`, `<span>${size(f.size)}</span>`];
    if (f.kind === 'pdf' && f.pages) meta.push(`${f.pages} صفحة`);
    if (f.kind === 'image' && f.w) meta.push(`<span class="ltr">${f.w}×${f.h}</span>`);
    if (f.locked) meta.push(`<span class="badge warn">مقفول</span>`);
    else if (f.restricted) meta.push(`<span class="badge warn">مقيّد</span>`);
    let act = '';
    if (opt.order && this.files.length > 1) act += `<button data-act="up" data-i="${i}" aria-label="أعلى">${I.up}</button><button data-act="down" data-i="${i}" aria-label="أسفل">${I.down}</button>`;
    if (opt.remove) act += `<button data-act="rm" data-i="${i}" aria-label="حذف">${I.x}</button>`;
    if (opt.check) act = `<span class="check ${this.sel.has(f.id) ? 'on' : ''}" data-act="sel" data-id="${f.id}">${this.sel.has(f.id) ? I.check : ''}</span>`;
    const needPw = f.locked && t && !t.noPerFilePw && opt.remove;
    return `<li class="file"><div class="thumb" ${opt.preview ? `data-act="pv" data-id="${f.id}"` : ''}>${th}</div>
      <div class="finfo" ${opt.preview ? `data-act="pv" data-id="${f.id}"` : ''}><div class="fname">${esc(f.name)}</div><div class="fmeta">${meta.join('<span>·</span>')}</div>
      ${needPw ? `<input class="field pw" type="password" placeholder="كلمة سر هذا الملف" data-pw="${f.id}" value="${esc(this.pw[f.id] || '')}">` : ''}</div>
      <div class="fact">${act}</div></li>`;
  },

  toolView() {
    const t = TOOLS[this.tool], o = this.opts;
    const photos = t.accept !== 'pdf';
    let h = `<div class="page"><div class="top"><button class="icon-btn" data-act="home" aria-label="رجوع">${I.back}</button><h2>${t.title}</h2></div>
      <p class="lead">${t.lead}</p>
      <div class="card"><h3>الملفات${this.files.length ? ` (${this.files.length})` : ''}</h3><div class="add-row">
      ${photos ? `<button class="add-btn" data-act="pickPhotos">${I.photo}من الصور</button>` : ''}
      <button class="add-btn" data-act="pickFiles">${I.folder}من الملفات</button></div>`;
    if (!this.files.length) h += `<div class="empty">${t.min > 1 ? `أضف ${t.min} ملفات على الأقل` : 'أضف ملفاً أو أكثر'}${t.order ? ' — ورتّبها بالأسهم' : ''}</div>`;
    else h += `<ul class="files">${this.files.map((f, i) => this.fileRow(f, i, { order: t.order, remove: true })).join('')}</ul>`;
    h += `</div>`;
    const opts = t.opts().filter(x => !x.show || x.show(o));
    if (opts.length) {
      h += `<div class="card">`;
      for (const x of opts) h += this.optView(x, o);
      h += `</div>`;
    }
    const bad = this.invalid();
    h += `<div class="go-wrap"><button class="go" data-act="run" ${bad ? 'disabled' : ''}>${bad && this.files.length ? esc(bad) : t.go}</button></div></div>`;
    return h;
  },

  optView(x, o) {
    if (x.type === 'chips') {
      return `<div class="opt"><label class="t">${x.label}</label><div class="chips">${x.items.map(it =>
        `<button class="chip ${String(o[x.key]) === String(it.v) ? 'on' : ''}" data-act="chip" data-key="${x.key}" data-v="${esc(it.v)}">${esc(it.l)}${it.s ? `<small>${esc(it.s)}</small>` : ''}</button>`).join('')}</div>
        ${x.hint ? `<div class="hint">${x.hint}</div>` : ''}</div>`;
    }
    if (x.type === 'toggle') {
      return `<div class="opt"><div class="switch" data-act="tg" data-key="${x.key}"><span>${x.label}</span><span class="tg ${o[x.key] ? 'on' : ''}"></span></div></div>`;
    }
    const type = x.type === 'password' ? 'password' : 'text';
    return `<div class="opt"><label class="t">${x.label}</label><input class="field" type="${type}" ${x.num ? 'inputmode="numeric"' : ''} ${x.ltr ? 'dir="ltr" style="text-align:right"' : ''}
      placeholder="${esc(x.placeholder || '')}" data-opt="${x.key}" value="${esc(o[x.key] || '')}" autocomplete="off" autocorrect="off" autocapitalize="off" spellcheck="false"></div>`;
  },

  invalid() {
    const t = TOOLS[this.tool];
    if (this.files.length < t.min) return t.min > 1 ? `أضف ${t.min} ملفات على الأقل` : 'أضف ملفات';
    if (!t.noPerFilePw && this.files.some(f => f.locked && !this.pw[f.id])) return 'اكتب كلمة سر الملف المقفول';
    if (t.valid && !t.valid(this.opts)) return t.invalidMsg ? t.invalidMsg(this.opts) : 'أكمل الخيارات';
    return '';
  },

  /* ---------- التنقل ---------- */
  openTool(k, preset) {
    this.tool = k; this.screen = 'tool'; this.files = preset || []; this.pw = {};
    const saved = store.get('opts.' + k, {});
    const o = {};
    for (const x of TOOLS[k].opts()) {
      if (x.type === 'password') continue;
      const keep = saved[x.key] !== undefined && (x.type !== 'chips' || x.items.some(i => String(i.v) === String(saved[x.key])));
      o[x.key] = keep ? saved[x.key] : x.def;
      if (x.key === 'name') o.name = '';
    }
    this.opts = o; this.render(); scrollTo(0, 0);
  },
  goHome() {
    const ids = this.files.map(f => f.id);
    if (ids.length) Native.call('forget', { ids });
    this.files = []; this.screen = 'home'; this.tool = null; this.render(); scrollTo(0, 0);
  },

  addFiles(list) {
    const t = TOOLS[this.tool]; let skipped = 0;
    for (const f of list || []) {
      const ok = f.kind === 'pdf' ? t.accept !== 'image' : f.kind === 'image' ? t.accept !== 'pdf' : false;
      if (ok && !f.bad) this.files.push(f); else { skipped++; Native.call('forget', { ids: [f.id] }); }
    }
    if (skipped) toast(`تم تجاهل ${skipped} ملف غير مناسب لهذه الأداة`);
    this.render();
  },

  /* ---------- الأحداث ---------- */
  async onClick(e) {
    if (e.target.classList.contains('sheet-bg')) { this.closeSheet(); return; }
    const el = e.target.closest('[data-act]'); if (!el) return;
    const a = el.dataset.act, i = +el.dataset.i;
    switch (a) {
      case 'open': this.openTool(el.dataset.k); break;
      case 'home': this.goHome(); break;
      case 'settings': this.settings(); break;
      case 'outputs': this.openOutputs(); break;
      case 'pickPhotos': this.addFiles(await Native.call('pickPhotos')); break;
      case 'pickFiles': this.addFiles(await Native.call('pickFiles', { types: TOOLS[this.tool].accept })); break;
      case 'up': if (i > 0) { [this.files[i - 1], this.files[i]] = [this.files[i], this.files[i - 1]]; this.render(); } break;
      case 'down': if (i < this.files.length - 1) { [this.files[i + 1], this.files[i]] = [this.files[i], this.files[i + 1]]; this.render(); } break;
      case 'rm': Native.call('forget', { ids: [this.files[i].id] }); this.files.splice(i, 1); this.render(); break;
      case 'chip': {
        const x = TOOLS[this.tool].opts().find(q => q.key === el.dataset.key);
        const it = x.items.find(q => String(q.v) === el.dataset.v);
        this.opts[x.key] = it.v; this.saveOpts(); this.render(); break;
      }
      case 'tg': this.opts[el.dataset.key] = !this.opts[el.dataset.key]; this.saveOpts(); this.render(); break;
      case 'run': this.run(); break;
      case 'pv': {
        const list = this.resultFiles || this.outputs;
        const idx = list.findIndex(f => f.id === el.dataset.id);
        if (idx >= 0) Native.call('preview', { ids: list.map(f => f.id), index: idx });
        break;
      }
      case 'share': Native.call('share', { ids: this.actionIds() }); break;
      case 'saveFiles': Native.call('saveFiles', { ids: this.actionIds() }); break;
      case 'savePhotos': {
        const r = await Native.call('savePhotos', { ids: this.actionIds() });
        if (r && r.error) toast(r.error); else { toast(`تم حفظ ${r.saved} صورة في الصور`); Native.call('haptic', {}); }
        break;
      }
      case 'again': this.closeSheet(); this.resultFiles = null; Native.call('forget', { ids: this.files.map(f => f.id) }); this.files = []; this.pw = {}; this.render(); break;
      case 'closeSheet': this.closeSheet(); break;
      case 'sel': { const id = el.dataset.id; this.sel.has(id) ? this.sel.delete(id) : this.sel.add(id); this.render(); break; }
      case 'selAll': this.sel = this.sel.size === this.outputs.length ? new Set() : new Set(this.outputs.map(f => f.id)); this.render(); break;
      case 'del': this.deleteSelected(); break;
      case 'diag': this.showDiag(); break;
      case 'copyDiag': await Native.call('copy', { text: this._diag || '' }); toast('تم النسخ — الصقه في المحادثة'); break;
      case 'incomingTool': { const fs = this._incoming; this._incoming = null; this.closeSheet(); this.openTool(el.dataset.k, fs); break; }
    }
  },
  onInput(e) {
    const el = e.target;
    if (el.dataset.opt) {
      this.opts[el.dataset.opt] = el.value; this.saveOpts();
      this.refreshGo();
    } else if (el.dataset.pw) { this.pw[el.dataset.pw] = el.value; this.refreshGo(); }
  },
  refreshGo() {
    // نحدّث الزر فقط حتى لا تُغلق لوحة المفاتيح
    const b = document.querySelector('.go'); if (!b || this.screen !== 'tool') return;
    const bad = this.invalid(); b.disabled = !!bad;
    b.textContent = bad && this.files.length ? bad : TOOLS[this.tool].go;
  },
  saveOpts() {
    const o = { ...this.opts }; delete o.password; delete o.password2; delete o.name;
    store.set('opts.' + this.tool, o);
  },
  actionIds() {
    if (this.screen === 'outputs' && !this.resultFiles) return [...this.sel];
    return (this.resultFiles || []).map(f => f.id);
  },

  /* ---------- التشغيل ---------- */
  async run() {
    if (this.invalid()) return;
    const t = TOOLS[this.tool];
    document.activeElement && document.activeElement.blur();
    this.busy(true, t.go + '…');
    const r = await Native.call('run', { tool: t.native, ids: this.files.map(f => f.id), opts: t.build(this.opts), passwords: this.pw });
    this.busy(false);
    if (!r || r.error) { Native.call('haptic', { type: 'error' }); this.alert('تعذّر الإكمال', (r && r.error) || 'حدث خطأ غير متوقع'); return; }
    Native.call('haptic', {});
    this.showResult(t, r);
  },
  busy(on, text) {
    $('#busy').classList.toggle('hidden', !on);
    if (text) $('#busyText').textContent = text;
    $('#busyBar').style.width = '0';
  },
  onProgress(p) {
    const [d, t] = p; $('#busyBar').style.width = Math.round(d / Math.max(t, 1) * 100) + '%';
    $('#busyText').textContent = `${TOOLS[this.tool] ? TOOLS[this.tool].go : 'جارٍ العمل'}… ${d} من ${t}`;
  },

  showResult(t, r) {
    const outs = r.outputs || [];
    this.resultFiles = outs;
    let saving = '';
    if (t.compare && outs.length) {
      const before = r.before || (outs.length === this.files.length ? this.files.reduce((s, f) => s + f.size, 0) : 0);
      const after = r.after || outs.reduce((s, f) => s + f.size, 0);
      if (before && after < before) saving = `<div class="saving">من ${size(before)} إلى ${size(after)} — وفّرت ${Math.round((1 - after / before) * 100)}%</div>`;
    }
    const imgs = outs.some(f => f.kind === 'image');
    let h = `<div class="result-head">${outs.length ? `<div class="okc">${I.check}</div><b>تم! ${outs.length} ${outs.length === 1 ? 'ملف' : 'ملفات'}</b>` : '<b>لا توجد نتائج</b>'}${saving}</div>`;
    if (r.note) h += `<div class="note">${esc(r.note)}</div>`;
    if (outs.length) {
      h += `<div class="card"><ul class="files" style="margin:0">${outs.map((f, i) => this.fileRow(f, i, { preview: true })).join('')}</ul></div>
        <div class="btns"><button class="btn pri wide" data-act="share">${I.share}مشاركة</button>
        ${imgs ? `<button class="btn" data-act="savePhotos">${I.photo}حفظ في الصور</button>` : ''}
        <button class="btn ${imgs ? '' : 'wide'}" data-act="saveFiles">${I.folder}حفظ في الملفات</button>
        <button class="btn wide" data-act="again">تحويل ملفات أخرى</button></div>`;
    } else h += `<div class="btns"><button class="btn wide" data-act="closeSheet">رجوع</button></div>`;
    this.sheet(h);
  },

  /* ---------- الملفات الناتجة ---------- */
  async openOutputs() {
    this.screen = 'outputs'; this.sel = new Set(); this.resultFiles = null;
    this.outputs = await Native.call('outputs') || [];
    this.render(); scrollTo(0, 0);
  },
  outputsView() {
    const n = this.sel.size;
    let h = `<div class="page"><div class="top"><button class="icon-btn" data-act="home" aria-label="رجوع">${I.back}</button><h2>الملفات الناتجة</h2>
      ${this.outputs.length ? `<button class="chip" data-act="selAll">${n === this.outputs.length ? 'إلغاء التحديد' : 'تحديد الكل'}</button>` : ''}</div>
      <p class="lead">${this.mac ? 'تجدها أيضاً في مجلد المستندات داخل مجلد «محوّل».' : 'تجدها أيضاً في تطبيق الملفات داخل مجلد «محوّل».'} اضغط على الملف لمعاينته.</p>`;
    if (!this.outputs.length) h += `<div class="card"><div class="empty">لا توجد ملفات بعد</div></div>`;
    else h += `<div class="card"><ul class="files" style="margin:0">${this.outputs.map((f, i) => this.fileRow(f, i, { preview: true, check: true })).join('')}</ul></div>`;
    if (n) h += `<div class="go-wrap"><div class="btns" style="max-width:728px;margin:0 auto">
      <button class="btn pri" data-act="share">${I.share}مشاركة (${n})</button><button class="btn" data-act="saveFiles">${I.folder}حفظ في الملفات</button>
      ${this.outputs.some(f => this.sel.has(f.id) && f.kind === 'image') ? `<button class="btn" data-act="savePhotos">${I.photo}حفظ في الصور</button>` : ''}
      <button class="btn danger" data-act="del">${I.trash}حذف</button></div></div>`;
    return h + `</div>`;
  },
  async deleteSelected() {
    const ids = [...this.sel]; if (!ids.length) return;
    this.sheet(`<h2>حذف ${ids.length} ملف؟</h2><p class="lead">سيُحذف من الجهاز نهائياً.</p>
      <div class="btns"><button class="btn danger" id="yesDel">${I.trash}حذف</button><button class="btn" data-act="closeSheet">إلغاء</button></div>`);
    $('#yesDel').onclick = async () => {
      await Native.call('deleteOutputs', { ids }); this.closeSheet();
      this.outputs = this.outputs.filter(f => !this.sel.has(f.id)); this.sel = new Set(); this.render(); toast('تم الحذف');
    };
  },

  /* ---------- النوافذ ---------- */
  sheet(h) { $('#sheetBox').innerHTML = h; $('#sheet').classList.remove('hidden'); },
  closeSheet() {
    $('#sheet').classList.add('hidden');
    if (this.resultFiles && this.screen === 'tool') { /* نُبقي الملفات لتجربة خيارات أخرى */ }
    this.resultFiles = null;
  },
  alert(title, msg) { this.sheet(`<h2>${esc(title)}</h2><div class="note">${esc(msg)}</div><div class="btns"><button class="btn wide" data-act="closeSheet">حسناً</button></div>`); },
  settings() {
    this.sheet(`<h2>عن التطبيق</h2><div class="card">
      <div class="row-link"><span>الإصدار</span><b class="ltr">${esc(this.version)}</b></div>
      <div class="row-link"><span>كل العمل يتم على جهازك، ولا يُرفع أي ملف للإنترنت.</span></div>
      <div class="row-link"><span>${this.mac ? 'النتائج محفوظة في مجلد المستندات، داخل مجلد «محوّل».' : 'النتائج محفوظة داخل تطبيق الملفات: على جهازك، ثم مجلد «محوّل»، ثم «المخرجات».'}</span></div>
      <div class="row-link"><span>يمكنك فتح أي صورة أو ملف بي دي إف من تطبيق آخر عبر زر المشاركة ثم اختيار «محوّل».</span></div></div>
      <div class="btns"><button class="btn wide" data-act="diag">سجل التشخيص</button><button class="btn wide" data-act="closeSheet">إغلاق</button></div>`);
  },
  async showDiag() {
    this._diag = await Native.call('diag');
    this.sheet(`<h2>سجل التشخيص</h2><p class="lead">عند أي مشكلة: انسخه وأرسله في المحادثة.</p><div class="diag">${esc(this._diag)}</div>
      <div class="btns" style="margin-top:12px"><button class="btn pri" data-act="copyDiag">نسخ</button><button class="btn" data-act="closeSheet">إغلاق</button></div>`);
  },
  onIncoming(list) {
    const imgs = list.filter(f => f.kind === 'image').length, pdfs = list.filter(f => f.kind === 'pdf').length;
    const keys = pdfs && !imgs ? ['pdf2img', 'merge', 'split', 'compress', 'unlock', 'lock', 'img2pdf']
      : imgs && !pdfs ? ['imgconvert', 'imgcompress', 'img2pdf'] : ['img2pdf'];
    if (this.files.length) Native.call('forget', { ids: this.files.map(f => f.id) });
    this._incoming = list;
    this.sheet(`<h2>وصلتك ${list.length} ${list.length === 1 ? 'ملف' : 'ملفات'} — ماذا تريد؟</h2><div class="grid">${keys.map(k =>
      `<button class="tool" data-act="incomingTool" data-k="${k}"><div class="ic" style="background:${TOOLS[k].color}">${I[TOOLS[k].icon]}</div><b>${TOOLS[k].title}</b></button>`).join('')}</div>`);
  },
};

App.init();
