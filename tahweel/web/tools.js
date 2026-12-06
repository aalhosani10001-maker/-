// تعريف الأدوات: ما تقبله من ملفات، وخياراتها، ونص الزر
const QUALITY_PDF = [
  { v: 'orig', l: 'أصلية', s: 'أعلى وضوح' },
  { v: 'mid', l: 'متوازنة', s: 'حجم أصغر' },
  { v: 'small', l: 'صغيرة', s: 'للإرسال' },
];
const QMAP = { orig: { quality: 0.92, maxPx: 0 }, mid: { quality: 0.78, maxPx: 2600 }, small: { quality: 0.6, maxPx: 1600 } };

function fmtItems(onlyLossy) {
  const notes = { jpg: 'الأكثر توافقاً', png: 'بلا فقدان', heic: 'صيغة الآيفون', webp: 'للمواقع', tiff: 'للطباعة', gif: 'للمتحركات', bmp: 'بلا ضغط', jp2: 'جودة عالية' };
  return (App.formats || []).filter(f => !onlyLossy || f.lossy).map(f => ({ v: f.key, l: f.label, s: notes[f.key] || '' }));
}

const TOOLS = {
  imgconvert: {
    title: 'تحويل صيغة الصور', short: 'منها صور الآيفون إلى جي بي جي', icon: 'convert', color: '#2f80ed', accept: 'image',
    lead: 'حوّل أي صورة إلى الصيغة التي تريدها — ومنها صور الآيفون (HEIC) إلى JPG أو PNG — مع الحفاظ على الجودة.',
    go: 'حوّل الصور', min: 1,
    opts: () => [
      { type: 'chips', key: 'fmt', label: 'الصيغة الجديدة', items: fmtItems(), def: 'jpg' },
      { type: 'chips', key: 'q', label: 'الجودة', def: 'high', show: o => (App.formats.find(f => f.key === o.fmt) || {}).lossy,
        items: [{ v: 'max', l: 'أعلى جودة' }, { v: 'high', l: 'عالية' }, { v: 'mid', l: 'متوسطة' }] },
      { type: 'toggle', key: 'keepMeta', label: 'الاحتفاظ بمعلومات الصورة (التاريخ والكاميرا)', def: true },
      { type: 'toggle', key: 'keepGPS', label: 'الاحتفاظ بموقع التصوير', def: false, show: o => o.keepMeta },
    ],
    build: o => ({ fmt: o.fmt, quality: { max: 0.97, high: 0.9, mid: 0.75 }[o.q], keepMeta: o.keepMeta, keepGPS: o.keepGPS }),
    native: 'imgconvert',
  },
  imgcompress: {
    title: 'تصغير حجم الصور', short: 'كل الصيغ، بأقل فقد في الجودة', icon: 'shrink', color: '#1f9d63', accept: 'image',
    lead: 'يقلل حجم الصور بكل أنواعها. المستوى الخفيف لا يظهر فرقه للعين، ويمكنك أيضاً تصغير الأبعاد.',
    go: 'صغّر الصور', min: 1,
    opts: () => [
      { type: 'chips', key: 'level', label: 'مستوى الضغط', def: 'light', items: [
        { v: 'light', l: 'خفيف', s: 'بلا فرق ملحوظ' }, { v: 'mid', l: 'متوسط', s: 'الأنسب غالباً' }, { v: 'strong', l: 'قوي', s: 'أصغر حجم' }] },
      { type: 'chips', key: 'maxPx', label: 'الأبعاد (أطول ضلع)', def: '0', items: [
        { v: '0', l: 'كما هي' }, { v: '3000', l: '3000' }, { v: '2048', l: '2048' }, { v: '1600', l: '1600' }, { v: '1080', l: '1080' }] },
      { type: 'chips', key: 'fmt', label: 'الصيغة', def: 'same', items: [
        { v: 'same', l: 'نفس الصيغة' }, ...fmtItems(true).filter(f => ['jpg', 'heic', 'webp'].includes(f.v))],
        hint: 'صيغة HEIC تعطي أصغر حجم بنفس الجودة. صور PNG لا تصغر كثيراً إلا بتصغير الأبعاد أو تحويلها.' },
      { type: 'toggle', key: 'keepMeta', label: 'الاحتفاظ بمعلومات الصورة (التاريخ والكاميرا)', def: true },
      { type: 'toggle', key: 'keepGPS', label: 'الاحتفاظ بموقع التصوير', def: false, show: o => o.keepMeta },
    ],
    build: o => ({ fmt: o.fmt, maxPx: +o.maxPx, quality: { light: 0.82, mid: 0.68, strong: 0.5 }[o.level], keepMeta: o.keepMeta, keepGPS: o.keepGPS }),
    native: 'imgcompress', compare: true,
  },
  pdf2img: {
    title: 'بي دي إف إلى صور', short: 'كل صفحة صورة بأي صيغة', icon: 'toImg', color: '#e5484d', accept: 'pdf',
    lead: 'يحوّل صفحات ملف البي دي إف إلى صور، بالصيغة والدقة التي تختارها.',
    go: 'حوّل إلى صور', min: 1,
    opts: () => [
      { type: 'chips', key: 'fmt', label: 'صيغة الصور', items: fmtItems(), def: 'jpg' },
      { type: 'chips', key: 'dpi', label: 'الدقة', def: '200', items: [
        { v: '96', l: 'للشاشة', s: '96' }, { v: '200', l: 'عالية', s: '200' }, { v: '300', l: 'للطباعة', s: '300' }] },
      { type: 'text', key: 'range', label: 'الصفحات', placeholder: 'كل الصفحات — أو مثلاً: 1-3, 5', ltr: true },
    ],
    build: o => ({ fmt: o.fmt, dpi: +o.dpi, quality: 0.92, range: o.range || '' }),
    native: 'pdf2img',
  },
  img2pdf: {
    title: 'صور إلى بي دي إف', short: 'صور وملفات في ملف واحد', icon: 'toPdf', color: '#f08c00', accept: 'any', order: true,
    lead: 'يجمع الصور (ويمكن إضافة ملفات بي دي إف معها) في ملف بي دي إف واحد بالترتيب الذي تحدده.',
    go: 'أنشئ ملف بي دي إف', min: 1,
    opts: () => [
      { type: 'chips', key: 'page', label: 'مقاس الصفحة', def: 'fit', items: [
        { v: 'fit', l: 'بمقاس الصورة' }, { v: 'a4', l: 'A4' }, { v: 'letter', l: 'Letter' }] },
      { type: 'chips', key: 'q', label: 'جودة الصور', def: 'orig', items: QUALITY_PDF },
      { type: 'toggle', key: 'margin', label: 'هامش أبيض حول الصور', def: false },
      { type: 'text', key: 'name', label: 'اسم الملف (اختياري)', placeholder: 'مثلاً: مستندات' },
    ],
    build: o => ({ page: o.page, margin: o.margin, name: o.name || '', ...QMAP[o.q] }),
    native: 'img2pdf',
  },
  merge: {
    title: 'دمج بي دي إف', short: 'عدة ملفات في ملف واحد', icon: 'merge', color: '#7c3aed', accept: 'pdf', order: true,
    lead: 'يدمج ملفات البي دي إف في ملف واحد بالترتيب الذي تحدده بالأسهم.',
    go: 'ادمج الملفات', min: 2,
    opts: () => [{ type: 'text', key: 'name', label: 'اسم الملف المدموج (اختياري)', placeholder: 'مثلاً: الملف الكامل' }],
    build: o => ({ name: o.name || '' }),
    native: 'merge',
  },
  split: {
    title: 'تقسيم بي دي إف', short: 'فصل الصفحات أو استخراجها', icon: 'split', color: '#0ea5a4', accept: 'pdf',
    lead: 'يقسم الملف إلى ملفات أصغر، أو يستخرج صفحات محددة في ملف مستقل.',
    go: 'قسّم الملف', min: 1,
    opts: () => [
      { type: 'chips', key: 'mode', label: 'طريقة التقسيم', def: 'each', items: [
        { v: 'each', l: 'كل صفحة ملف' }, { v: 'range', l: 'صفحات محددة' }, { v: 'every', l: 'كل عدد صفحات' }] },
      { type: 'text', key: 'range', label: 'الصفحات المطلوبة', placeholder: 'مثلاً: 1-3, 7', ltr: true, show: o => o.mode === 'range' },
      { type: 'text', key: 'every', label: 'عدد الصفحات في كل ملف', placeholder: 'مثلاً: 5', ltr: true, num: true, show: o => o.mode === 'every' },
    ],
    build: o => ({ mode: o.mode, range: o.range || '', every: +o.every || 1 }),
    valid: o => o.mode !== 'range' || (o.range || '').trim().length > 0,
    native: 'split',
  },
  compress: {
    title: 'تصغير حجم بي دي إف', short: 'للإرسال بالبريد والواتساب', icon: 'shrink', color: '#db2777', accept: 'pdf',
    lead: 'يقلل حجم ملف البي دي إف. المستوى الخفيف يحافظ على النص كما هو، والمستويات الأقوى تحوّل الصفحات إلى صور مضغوطة.',
    go: 'صغّر الملف', min: 1,
    opts: () => [
      { type: 'chips', key: 'level', label: 'مستوى الضغط', def: App.lightCompress ? '1' : '2', items: [
        ...(App.lightCompress ? [{ v: '1', l: 'خفيف', s: 'يحافظ على النص' }] : []),
        { v: '2', l: 'متوسط', s: 'وضوح جيد' }, { v: '3', l: 'قوي', s: 'حجم صغير' }, { v: '4', l: 'أقصى', s: 'أصغر حجم' }],
        hint: 'في المتوسط والقوي والأقصى لا يمكن تحديد النص أو نسخه بعد التصغير.' },
    ],
    build: o => ({ level: +o.level }),
    native: 'compress', compare: true,
  },
  unlock: {
    title: 'فتح قفل بي دي إف', short: 'إزالة كلمة السر والقيود', icon: 'unlock', color: '#475569', accept: 'pdf',
    lead: 'يزيل كلمة السر وقيود النسخ والطباعة. إذا كان الملف يطلب كلمة سر عند فتحه فاكتبها هنا.',
    go: 'افتح القفل', min: 1,
    opts: () => [{ type: 'password', key: 'password', label: 'كلمة السر', placeholder: 'اتركها فارغة إن كان القفل على النسخ والطباعة فقط' }],
    build: o => ({ password: o.password || '' }),
    native: 'unlock', noPerFilePw: true,
  },
  lock: {
    title: 'قفل بي دي إف', short: 'حماية الملف بكلمة سر', icon: 'lock', color: '#334155', accept: 'pdf',
    lead: 'يضع كلمة سر على الملف، فلا يُفتح إلا بها.',
    go: 'اقفل الملف', min: 1,
    opts: () => [
      { type: 'password', key: 'password', label: 'كلمة السر الجديدة', placeholder: 'اكتب كلمة السر' },
      { type: 'password', key: 'password2', label: 'أعد كتابتها', placeholder: 'للتأكيد' },
    ],
    build: o => ({ password: o.password }),
    valid: o => (o.password || '').length > 0 && o.password === o.password2,
    invalidMsg: o => !o.password ? 'اكتب كلمة السر' : 'كلمتا السر غير متطابقتين',
    native: 'lock',
  },
};

const HOME = [
  { sec: 'الصور', items: ['imgconvert', 'imgcompress'] },
  { sec: 'بي دي إف', items: ['pdf2img', 'img2pdf', 'merge', 'split', 'compress', 'unlock', 'lock'] },
];
