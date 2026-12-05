# يصنع ملف صوت طبيعي لكل جملة (صوت إماراتي: فاطمة وحمدان) — يعمل على خوادم البناء
import asyncio, hashlib, json, os, sys
import edge_tts
ROOT = os.path.join(os.path.dirname(__file__), '..', 'web', 'voice')
VOICES = {'f': 'ar-AE-FatimaNeural', 'm': 'ar-AE-HamdanNeural'}
texts = json.load(open(sys.argv[1]))
idx = {t: hashlib.sha1(t.encode()).hexdigest()[:12] for t in texts}
sem = asyncio.Semaphore(8); made = fail = 0

async def one(v, t, h):
    global made, fail
    out = os.path.join(ROOT, v, h + '.mp3')
    if os.path.exists(out) and os.path.getsize(out) > 500: return
    async with sem:
        for k in range(4):
            try:
                await edge_tts.Communicate(t, VOICES[v], rate='-8%').save(out + '.tmp')
                if os.path.getsize(out + '.tmp') > 500: os.replace(out + '.tmp', out); made += 1; return
            except Exception as e:
                await asyncio.sleep(2 + k * 3)
        fail += 1; print('فشل:', v, t)

async def main():
    for v in VOICES: os.makedirs(os.path.join(ROOT, v), exist_ok=True)
    await asyncio.gather(*[one(v, t, h) for v in VOICES for t, h in idx.items()])
    keep = set(h + '.mp3' for h in idx.values())
    for v in VOICES:
        for f in os.listdir(os.path.join(ROOT, v)):
            if f not in keep: os.remove(os.path.join(ROOT, v, f))
    json.dump(idx, open(os.path.join(ROOT, 'index.json'), 'w'), ensure_ascii=False, separators=(',', ':'))
    print(f'أصوات جديدة: {made} — فشل: {fail} — المجموع: {len(idx)}')
asyncio.run(main())
