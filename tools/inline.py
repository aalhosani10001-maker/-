# يجمع الصفحة في ملف واحد للمعاينة (الخطوط مضمّنة)
import re, base64, pathlib, sys
W = pathlib.Path(__file__).resolve().parent.parent / 'web'
html = (W / 'index.html').read_text()
css = (W / 'style.css').read_text()
css = re.sub(r'url\((fonts/[^)]+)\)', lambda m: 'url(data:font/woff2;base64,' + base64.b64encode((W / m.group(1)).read_bytes()).decode() + ')', css)
html = html.replace('<link rel="stylesheet" href="style.css">', '<style>' + css + '</style>')
html = re.sub(r'<script src="([^"]+)"></script>', lambda m: '<script>' + (W / m.group(1)).read_text() + '</script>', html)
out = pathlib.Path(sys.argv[1]); out.write_text(html); print(out, len(html) // 1024, 'KB')
