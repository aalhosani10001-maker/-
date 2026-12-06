// للمعاينة في المتصفح فقط — داخل التطبيق يُستخدم الجزء الأصلي
if (!window.webkit || !window.webkit.messageHandlers) {
  const th = c => 'data:image/svg+xml,' + encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" width="60" height="60"><rect width="60" height="60" fill="${c}"/></svg>`);
  const F = [
    { id: 'a', name: 'IMG_4512.HEIC', kind: 'image', ext: 'HEIC', size: 2843000, w: 4032, h: 3024, thumb: th('#8ab') },
    { id: 'b', name: 'عقد الإيجار.pdf', kind: 'pdf', ext: 'PDF', size: 5420000, pages: 12, thumb: th('#eee') },
    { id: 'c', name: 'كشف حساب.pdf', kind: 'pdf', ext: 'PDF', size: 830000, pages: 3, locked: true },
  ];
  window.webkit = { messageHandlers: { native: { postMessage(m) {
    const r = v => setTimeout(() => Native._cb(m.id, v), 60);
    if (m.cmd === 'ready') r({ version: '1.0.0', lightCompress: true, formats: [
      { key: 'jpg', label: 'JPG', lossy: true }, { key: 'png', label: 'PNG', lossy: false }, { key: 'heic', label: 'HEIC', lossy: true },
      { key: 'tiff', label: 'TIFF', lossy: false }, { key: 'gif', label: 'GIF', lossy: false }, { key: 'bmp', label: 'BMP', lossy: false }] });
    else if (m.cmd === 'pickPhotos') r([F[0]]);
    else if (m.cmd === 'pickFiles') r([F[1], F[2]]);
    else if (m.cmd === 'run') r({ outputs: [{ ...F[1], id: 'o1', name: 'عقد الإيجار - مصغّر.pdf', size: 1210000 }], note: '' });
    else if (m.cmd === 'outputs') r([{ ...F[0], id: 'o2' }, { ...F[1], id: 'o3' }]);
    else if (m.cmd === 'diag') r('محوّل 1.0.0');
    else r(true);
  } } } };
}
