"""cdn/books/<id>.json → cdn/books/<id>.head.json: the first chapters only
(≈60 KB) + total page count, so the reader opens a book instantly."""
import glob, json, os
for f in sorted(glob.glob('cdn/books/*.json')):
    if f.endswith('.head.json'):
        continue
    pages = json.load(open(f, encoding='utf-8'))
    head, size = [], 0
    for p in pages:
        head.append(p)
        size += len(json.dumps(p, ensure_ascii=False).encode())
        if size > 60000 and len(head) >= 2:
            break
    out = f[:-5] + '.head.json'
    json.dump({'total': len(pages), 'pages': head}, open(out, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    print(os.path.basename(out), len(head), '/', len(pages), os.path.getsize(out) // 1024, 'KB')
