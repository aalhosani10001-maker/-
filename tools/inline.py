# يجمع الصفحة في ملف واحد للمعاينة (الخطوط مضمّنة)
import re, base64, pathlib, sys
W = pathlib.Path(__file__).resolve().parent.parent / 'web'
html = (W / 'index.html').read_text()
css = (W / 'style.css').read_text()
css = re.sub(r'url\((fonts/[^)]+)\)', lambda m: 'url(data:font/woff2;base64,' + base64.b64encode((W / m.group(1)).read_bytes()).decode() + ')', css)
html = html.replace('<link rel="stylesheet" href="style.css">', '<style>' + css + '</style>')
html = re.sub(r'<script src="([^"]+)"></script>', lambda m: '<script>' + (W / m.group(1)).read_text() + '</script>', html)
html = html.replace('<script>', '<script>window.VOICE_PACK=1;</script><script>', 1)
out = pathlib.Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True); (out / 'index.html').write_text(html)
import json, shutil
(out / 'voice').mkdir(exist_ok=True); shutil.copy(W / 'voice' / 'index.json', out / 'voice' / 'index.json')
for v in 'fm':
    pack = {p.stem: base64.b64encode(p.read_bytes()).decode() for p in (W / 'voice' / v).glob('*.mp3')}
    (out / 'voice' / (v + '.json')).write_text(json.dumps(pack, separators=(',', ':')))
print(out, len(html) // 1024, 'KB')
